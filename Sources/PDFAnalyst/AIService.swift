import Foundation
import Security

// Optional AI assistant: provider settings, Keychain storage for API keys, and a small
// client for OpenAI-compatible chat APIs and Anthropic's Messages API. Off until the user
// turns it on in Settings. No UI here, so Tests/ops_check.swift exercises the same code.

enum AIProvider: String, CaseIterable {
  case openAI, anthropic, openRouter, nousPortal, ollama, custom

  var title: String {
    switch self {
    case .openAI: return "OpenAI"
    case .anthropic: return "Anthropic (Claude)"
    case .openRouter: return "OpenRouter (Hermes, Llama, Mistral and more)"
    case .nousPortal: return "Nous Portal or Hermes Agent"
    case .ollama: return "Ollama (runs on this Mac)"
    case .custom: return "Other OpenAI-compatible service"
    }
  }

  var defaultBaseURL: String {
    switch self {
    case .openAI: return "https://api.openai.com/v1"
    case .anthropic: return "https://api.anthropic.com/v1"
    case .openRouter: return "https://openrouter.ai/api/v1"
    case .nousPortal: return "http://localhost:8642/v1"
    case .ollama: return "http://localhost:11434/v1"
    case .custom: return ""
    }
  }

  /// A sensible starting model. "Load Models" in Settings lists what the account offers.
  var defaultModel: String {
    switch self {
    case .openAI: return ""
    case .anthropic: return "claude-sonnet-5-5"
    case .openRouter: return "nousresearch/hermes-4-405b"
    case .nousPortal: return "hermes-agent"
    case .ollama: return ""
    case .custom: return ""
    }
  }

  var needsKey: Bool { self != .ollama }
  var keyIsOptional: Bool { self == .nousPortal || self == .custom || self == .ollama }
  var baseURLEditable: Bool { self == .nousPortal || self == .ollama || self == .custom }
  var isAnthropic: Bool { self == .anthropic }

  /// Where to get a key, shown as a link in Settings.
  var keyPage: URL? {
    switch self {
    case .openAI: return URL(string: "https://platform.openai.com/api-keys")
    case .anthropic: return URL(string: "https://console.anthropic.com/settings/keys")
    case .openRouter: return URL(string: "https://openrouter.ai/keys")
    case .nousPortal: return URL(string: "https://portal.nousresearch.com")
    case .ollama: return URL(string: "https://ollama.com/download")
    case .custom: return nil
    }
  }

  /// Rough amount of document text to send. Local models have small context windows.
  var documentCharacterBudget: Int { self == .ollama ? 16_000 : 120_000 }
}

// MARK: - settings

struct AIConfig {
  var provider: AIProvider
  var baseURL: String
  var model: String
  var apiKey: String?
}

enum AISettings {
  private static var d: UserDefaults { .standard }
  private static let enabledKey = "PDFAnalyst.AI.enabled"
  private static let providerKey = "PDFAnalyst.AI.provider"

  /// Off by default. Nothing is ever sent anywhere unless this is on.
  static var isEnabled: Bool {
    get { d.bool(forKey: enabledKey) }
    set { d.set(newValue, forKey: enabledKey); NotificationCenter.default.post(name: changed, object: nil) }
  }
  static let changed = Notification.Name("PDFAnalyst.AI.settingsChanged")

  static var provider: AIProvider {
    get { AIProvider(rawValue: d.string(forKey: providerKey) ?? "") ?? .openRouter }
    set { d.set(newValue.rawValue, forKey: providerKey) }
  }
  static func baseURL(for p: AIProvider) -> String {
    d.string(forKey: "PDFAnalyst.AI.baseURL.\(p.rawValue)") ?? p.defaultBaseURL
  }
  static func setBaseURL(_ s: String, for p: AIProvider) { d.set(s, forKey: "PDFAnalyst.AI.baseURL.\(p.rawValue)") }
  static func model(for p: AIProvider) -> String {
    d.string(forKey: "PDFAnalyst.AI.model.\(p.rawValue)") ?? p.defaultModel
  }
  static func setModel(_ s: String, for p: AIProvider) { d.set(s, forKey: "PDFAnalyst.AI.model.\(p.rawValue)") }

  static func config(for p: AIProvider = provider) -> AIConfig {
    AIConfig(provider: p, baseURL: baseURL(for: p), model: model(for: p), apiKey: Keychain.get(account: p.rawValue))
  }
}

/// API keys live in the login Keychain, never in preferences or files.
enum Keychain {
  static let service = "PDF Analyst AI"

  static func get(account: String, service: String = service) -> String? {
    let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
                            kSecAttrAccount as String: account, kSecReturnData as String: true,
                            kSecMatchLimit as String: kSecMatchLimitOne]
    var out: CFTypeRef?
    guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let data = out as? Data else { return nil }
    return String(data: data, encoding: .utf8)
  }

  @discardableResult
  static func set(_ value: String, account: String, service: String = service) -> Bool {
    delete(account: account, service: service)
    guard !value.isEmpty else { return true }
    let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
                            kSecAttrAccount as String: account, kSecValueData as String: Data(value.utf8),
                            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlocked]
    return SecItemAdd(q as CFDictionary, nil) == errSecSuccess
  }

  static func delete(account: String, service: String = service) {
    let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
                            kSecAttrAccount as String: account]
    SecItemDelete(q as CFDictionary)
  }
}

// MARK: - conversation

struct AIToolCall {
  var id: String
  var name: String
  var arguments: [String: Any]
}

struct AIMessage {
  enum Role: String { case user, assistant }
  var role: Role
  var text: String
  var toolCalls: [AIToolCall] = []
  /// Results for the previous assistant message's tool calls: (call id, result text).
  var toolResults: [(String, String)] = []
}

struct AITool {
  var name: String
  var description: String
  /// JSON Schema for the arguments.
  var parameters: [String: Any]
}

struct AIReply {
  var text: String
  var toolCalls: [AIToolCall]
}

struct AIError: Error, LocalizedError {
  var message: String
  var errorDescription: String? { message }
}

enum AIClient {

  private static func endpoint(_ config: AIConfig, _ path: String) throws -> URL {
    let base = config.baseURL.trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
    guard !base.isEmpty, let url = URL(string: base + path), url.scheme == "https" || url.scheme == "http" else {
      throw AIError(message: "Enter the service's web address (base URL) in Settings.")
    }
    // Keys only travel over HTTPS, except to a server on this Mac.
    if url.scheme == "http" && !["localhost", "127.0.0.1", "::1"].contains(url.host ?? "") {
      throw AIError(message: "Use an https:// address. Plain http is only allowed for servers on this Mac.")
    }
    return url
  }

  private static func headers(_ config: AIConfig, into r: inout URLRequest) {
    r.setValue("application/json", forHTTPHeaderField: "Content-Type")
    let key = config.apiKey?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    if config.provider.isAnthropic {
      r.setValue(key, forHTTPHeaderField: "x-api-key")
      r.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
    } else if !key.isEmpty {
      r.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
    }
    if config.provider == .openRouter {
      r.setValue("https://github.com/jacobcowanr/PDFAnalyst", forHTTPHeaderField: "HTTP-Referer")
      r.setValue("PDF Analyst", forHTTPHeaderField: "X-Title")
    }
  }

  /// Builds the HTTP request for one chat turn.
  static func request(_ config: AIConfig, system: String, messages: [AIMessage], tools: [AITool]) throws -> URLRequest {
    guard !config.model.trimmingCharacters(in: .whitespaces).isEmpty else {
      throw AIError(message: "Choose a model in Settings ▸ AI Assistant.")
    }
    if config.provider.needsKey && !config.provider.keyIsOptional && (config.apiKey ?? "").isEmpty {
      throw AIError(message: "Add your \(config.provider.title) API key in Settings ▸ AI Assistant.")
    }
    var body: [String: Any] = ["model": config.model]
    let url: URL
    if config.provider.isAnthropic {
      url = try endpoint(config, "/messages")
      body["system"] = system
      body["max_tokens"] = 4096
      body["messages"] = messages.map { m -> [String: Any] in
        var blocks: [[String: Any]] = m.toolResults.map { ["type": "tool_result", "tool_use_id": $0.0, "content": $0.1] }
        if !m.text.isEmpty { blocks.append(["type": "text", "text": m.text]) }
        for c in m.toolCalls { blocks.append(["type": "tool_use", "id": c.id, "name": c.name, "input": c.arguments]) }
        return ["role": m.role.rawValue, "content": blocks]
      }
      if !tools.isEmpty {
        body["tools"] = tools.map { ["name": $0.name, "description": $0.description, "input_schema": $0.parameters] }
      }
    } else {
      url = try endpoint(config, "/chat/completions")
      var out: [[String: Any]] = [["role": "system", "content": system]]
      for m in messages {
        for (id, result) in m.toolResults { out.append(["role": "tool", "tool_call_id": id, "content": result]) }
        if m.role == .assistant && !m.toolCalls.isEmpty {
          out.append(["role": "assistant", "content": m.text,
                      "tool_calls": m.toolCalls.map { c in
                        ["id": c.id, "type": "function",
                         "function": ["name": c.name, "arguments": jsonString(c.arguments)]] as [String: Any] }])
        } else if !m.text.isEmpty {
          out.append(["role": m.role.rawValue, "content": m.text])
        }
      }
      body["messages"] = out
      if !tools.isEmpty {
        body["tools"] = tools.map { ["type": "function",
                                     "function": ["name": $0.name, "description": $0.description, "parameters": $0.parameters]] }
      }
    }
    var r = URLRequest(url: url, timeoutInterval: 180)
    r.httpMethod = "POST"
    headers(config, into: &r)
    r.httpBody = try JSONSerialization.data(withJSONObject: body)
    return r
  }

  /// Reads a chat response (or an error body) from either API.
  static func parse(_ data: Data, provider: AIProvider) throws -> AIReply {
    guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
      throw AIError(message: "The service sent a response PDF Analyst couldn't read.")
    }
    if let err = json["error"] {
      let msg = (err as? [String: Any])?["message"] as? String ?? (err as? String) ?? "Unknown error"
      throw AIError(message: msg)
    }
    if provider.isAnthropic {
      let blocks = json["content"] as? [[String: Any]] ?? []
      let text = blocks.filter { $0["type"] as? String == "text" }.compactMap { $0["text"] as? String }.joined(separator: "\n")
      let calls = blocks.filter { $0["type"] as? String == "tool_use" }.map {
        AIToolCall(id: $0["id"] as? String ?? UUID().uuidString, name: $0["name"] as? String ?? "",
                   arguments: $0["input"] as? [String: Any] ?? [:])
      }
      return AIReply(text: text, toolCalls: calls)
    }
    guard let choice = (json["choices"] as? [[String: Any]])?.first, let msg = choice["message"] as? [String: Any] else {
      throw AIError(message: "The service sent an empty reply.")
    }
    var text = msg["content"] as? String ?? ""
    // Some local reasoning models wrap their thinking in <think> tags; keep only the answer.
    if let r = text.range(of: "</think>") { text = String(text[r.upperBound...]) }
    let calls = (msg["tool_calls"] as? [[String: Any]] ?? []).compactMap { c -> AIToolCall? in
      guard let f = c["function"] as? [String: Any], let name = f["name"] as? String else { return nil }
      var args: [String: Any] = [:]
      if let s = f["arguments"] as? String, let d = s.data(using: .utf8) {
        args = (try? JSONSerialization.jsonObject(with: d) as? [String: Any]) ?? [:]
      } else if let o = f["arguments"] as? [String: Any] { args = o }
      return AIToolCall(id: c["id"] as? String ?? UUID().uuidString, name: name, arguments: args)
    }
    return AIReply(text: text.trimmingCharacters(in: .whitespacesAndNewlines), toolCalls: calls)
  }

  @MainActor static func send(_ config: AIConfig, system: String, messages: [AIMessage], tools: [AITool] = []) async throws -> AIReply {
    let req = try request(config, system: system, messages: messages, tools: tools)
    let (data, resp) = try await URLSession.shared.data(for: req)
    if let http = resp as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
      throw AIError(message: friendly(status: http.statusCode, detail: errorText(data)))
    }
    return try parse(data, provider: config.provider)
  }

  /// Model names the account can use.
  @MainActor static func listModels(_ config: AIConfig) async throws -> [String] {
    var r = URLRequest(url: try endpoint(config, "/models"), timeoutInterval: 30)
    headers(config, into: &r)
    let (data, resp) = try await URLSession.shared.data(for: r)
    if let http = resp as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
      throw AIError(message: friendly(status: http.statusCode, detail: errorText(data)))
    }
    let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
    let list = (json?["data"] as? [[String: Any]] ?? json?["models"] as? [[String: Any]] ?? [])
    return list.compactMap { ($0["id"] ?? $0["name"]) as? String }.sorted()
  }

  private static func errorText(_ data: Data) -> String {
    if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
      if let e = json["error"] as? [String: Any], let m = e["message"] as? String { return m }
      if let m = json["error"] as? String { return m }
      if let m = json["message"] as? String { return m }
    }
    return String(data: data.prefix(300), encoding: .utf8) ?? ""
  }

  static func friendly(status: Int, detail: String) -> String {
    switch status {
    case 401, 403: return "The API key was refused. Check it in Settings ▸ AI Assistant. (\(detail))"
    case 404: return "The service couldn't find that model or address. Check Settings ▸ AI Assistant. (\(detail))"
    case 429: return "The service says you've hit a rate or spending limit. Try again shortly. (\(detail))"
    default: return "The service returned error \(status). \(detail)"
    }
  }

  static func jsonString(_ o: [String: Any]) -> String {
    (try? JSONSerialization.data(withJSONObject: o)).flatMap { String(data: $0, encoding: .utf8) } ?? "{}"
  }
}
