import AppKit

/// Settings ▸ AI Assistant: turn the assistant on, pick a provider, paste a key, choose a model.
@MainActor
final class AISettingsWindowController: NSWindowController, NSWindowDelegate {
  static var shared: AISettingsWindowController?

  static func show() {
    if shared == nil { shared = AISettingsWindowController() }
    shared?.load()
    shared?.showWindow(nil)
    shared?.window?.makeKeyAndOrderFront(nil)
    NSApp.activate(ignoringOtherApps: true)
  }

  private let enabledBox = NSButton(checkboxWithTitle: "Turn on the AI Assistant", target: nil, action: nil)
  private let providerPopup = NSPopUpButton()
  private let keyField = NSSecureTextField()
  private let keyLink = NSButton(title: "Get a key…", target: nil, action: nil)
  private let baseField = NSTextField()
  private let modelBox = NSComboBox()
  private let loadButton = NSButton(title: "Load Models", target: nil, action: nil)
  private let testButton = NSButton(title: "Test Connection", target: nil, action: nil)
  private let status = NSTextField(wrappingLabelWithString: "")
  private let spinner = NSProgressIndicator()
  private var detailViews: [NSView] = []
  private var current: AIProvider = AISettings.provider

  init() {
    let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 560, height: 450),
                     styleMask: [.titled, .closable], backing: .buffered, defer: false)
    w.title = "Settings"
    w.isReleasedWhenClosed = false
    super.init(window: w)
    w.delegate = self
    build()
    w.center()
  }
  required init?(coder: NSCoder) { fatalError() }

  private func label(_ s: String) -> NSTextField {
    let l = NSTextField(labelWithString: s)
    l.alignment = .right
    l.font = .systemFont(ofSize: 13)
    return l
  }

  private func note(_ s: String) -> NSTextField {
    let l = NSTextField(wrappingLabelWithString: s)
    l.font = .systemFont(ofSize: 11)
    l.textColor = .secondaryLabelColor
    l.preferredMaxLayoutWidth = 500
    return l
  }

  private func build() {
    guard let content = window?.contentView else { return }
    let title = NSTextField(labelWithString: "AI Assistant")
    title.font = .systemFont(ofSize: 17, weight: .semibold)

    enabledBox.target = self
    enabledBox.action = #selector(toggleEnabled)
    let privacy = note("Off by default. When it's on, the text of the PDF you ask about and your question are sent to the provider you choose below, and only when you ask something. Nothing is sent in the background. Keys are kept in your Mac's Keychain.")

    providerPopup.addItems(withTitles: AIProvider.allCases.map(\.title))
    providerPopup.target = self
    providerPopup.action = #selector(providerChanged)

    keyField.placeholderString = "Paste your API key"
    keyField.target = self
    keyField.action = #selector(saveFields)
    keyLink.bezelStyle = .inline
    keyLink.target = self
    keyLink.action = #selector(openKeyPage)

    baseField.placeholderString = "https://…/v1"
    baseField.target = self
    baseField.action = #selector(saveFields)

    modelBox.placeholderString = "Model name, or click Load Models"
    modelBox.completes = true
    modelBox.numberOfVisibleItems = 14
    modelBox.target = self
    modelBox.action = #selector(saveFields)
    loadButton.bezelStyle = .rounded
    loadButton.target = self
    loadButton.action = #selector(loadModels)
    testButton.bezelStyle = .rounded
    testButton.target = self
    testButton.action = #selector(testConnection)
    spinner.style = .spinning
    spinner.controlSize = .small
    spinner.isDisplayedWhenStopped = false
    status.font = .systemFont(ofSize: 12)
    status.preferredMaxLayoutWidth = 500

    let grid = NSGridView(views: [
      [label("Provider:"), providerPopup],
      [label("API key:"), row(keyField, keyLink)],
      [label("Address:"), baseField],
      [label("Model:"), row(modelBox, loadButton)],
    ])
    grid.rowSpacing = 10
    grid.columnSpacing = 8
    grid.column(at: 0).xPlacement = .trailing
    grid.rowAlignment = .firstBaseline
    keyField.widthAnchor.constraint(equalToConstant: 300).isActive = true
    baseField.widthAnchor.constraint(equalToConstant: 400).isActive = true
    modelBox.widthAnchor.constraint(equalToConstant: 290).isActive = true

    let plans = note("""
    Paid plans: OpenRouter and Nous Portal accounts, and pay-as-you-go OpenAI and Anthropic API accounts, all work by pasting a key. \
    Signing in with a ChatGPT Plus or Pro plan, or a Claude Pro or Max plan, isn't supported. Anthropic's terms don't allow \
    Claude plan sign-ins in other apps, and OpenAI only offers plan sign-in to apps it has approved. Ollama runs models on your Mac for free.
    """)

    let actions = row(testButton, spinner)
    let stack = NSStackView(views: [title, enabledBox, privacy, grid, actions, status, plans])
    stack.orientation = .vertical
    stack.alignment = .leading
    stack.spacing = 12
    stack.setCustomSpacing(6, after: enabledBox)
    stack.setCustomSpacing(18, after: privacy)
    stack.translatesAutoresizingMaskIntoConstraints = false
    content.addSubview(stack)
    NSLayoutConstraint.activate([
      stack.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 24),
      stack.trailingAnchor.constraint(lessThanOrEqualTo: content.trailingAnchor, constant: -24),
      stack.topAnchor.constraint(equalTo: content.topAnchor, constant: 20),
      stack.bottomAnchor.constraint(lessThanOrEqualTo: content.bottomAnchor, constant: -20),
      privacy.widthAnchor.constraint(equalToConstant: 510),
      plans.widthAnchor.constraint(equalToConstant: 510),
      status.widthAnchor.constraint(equalToConstant: 510),
    ])
    detailViews = [grid, actions, status, plans]
  }

  private func row(_ views: NSView...) -> NSStackView {
    let s = NSStackView(views: views)
    s.orientation = .horizontal
    s.spacing = 8
    s.alignment = .firstBaseline
    return s
  }

  func load() {
    enabledBox.state = AISettings.isEnabled ? .on : .off
    current = AISettings.provider
    providerPopup.selectItem(at: AIProvider.allCases.firstIndex(of: current) ?? 0)
    fill(for: current)
    status.stringValue = ""
  }

  private func fill(for p: AIProvider) {
    keyField.stringValue = Keychain.get(account: p.rawValue) ?? ""
    keyField.placeholderString = p.keyIsOptional ? "Optional for this provider" : "Paste your API key"
    keyField.isEnabled = p.needsKey
    keyLink.isHidden = p.keyPage == nil
    keyLink.title = p == .ollama ? "Get Ollama…" : "Get a key…"
    baseField.stringValue = AISettings.baseURL(for: p)
    baseField.isEditable = p.baseURLEditable
    baseField.textColor = p.baseURLEditable ? .labelColor : .secondaryLabelColor
    modelBox.stringValue = AISettings.model(for: p)
    modelBox.removeAllItems()
    let on = AISettings.isEnabled
    for v in [providerPopup, keyField, baseField, modelBox, loadButton, testButton] as [NSControl] { v.isEnabled = on }
    keyField.isEnabled = on && p.needsKey
  }

  @objc private func toggleEnabled() {
    AISettings.isEnabled = enabledBox.state == .on
    fill(for: current)
  }

  @objc private func providerChanged() {
    saveFields()
    current = AIProvider.allCases[max(0, providerPopup.indexOfSelectedItem)]
    AISettings.provider = current
    fill(for: current)
    status.stringValue = ""
    NotificationCenter.default.post(name: AISettings.changed, object: nil)
  }

  @objc private func saveFields() {
    let p = current
    if p.needsKey { Keychain.set(keyField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines), account: p.rawValue) }
    if p.baseURLEditable { AISettings.setBaseURL(baseField.stringValue.trimmingCharacters(in: .whitespaces), for: p) }
    AISettings.setModel(modelBox.stringValue.trimmingCharacters(in: .whitespaces), for: p)
    NotificationCenter.default.post(name: AISettings.changed, object: nil)
  }

  @objc private func openKeyPage() {
    if let u = current.keyPage { NSWorkspace.shared.open(u) }
  }

  private func show(_ text: String, ok: Bool) {
    status.stringValue = text
    status.textColor = ok ? .systemGreen : .systemRed
  }

  @objc private func loadModels() {
    saveFields()
    let config = AISettings.config(for: current)
    spinner.startAnimation(nil)
    Task { @MainActor in
      defer { spinner.stopAnimation(nil) }
      do {
        let models = try await AIClient.listModels(config)
        modelBox.removeAllItems()
        modelBox.addItems(withObjectValues: models)
        if modelBox.stringValue.isEmpty, let first = models.first { modelBox.stringValue = first; saveFields() }
        show("Found \(models.count) model\(models.count == 1 ? "" : "s"). Pick one from the list.", ok: true)
      } catch {
        show(error.localizedDescription, ok: false)
      }
    }
  }

  @objc private func testConnection() {
    saveFields()
    let config = AISettings.config(for: current)
    spinner.startAnimation(nil)
    status.stringValue = ""
    Task { @MainActor in
      defer { spinner.stopAnimation(nil) }
      do {
        let reply = try await AIClient.send(config, system: "Reply with the single word: ready",
                                            messages: [AIMessage(role: .user, text: "Are you there?")])
        show("Connected to \(config.model). It replied: \(reply.text.prefix(60))", ok: true)
      } catch {
        show(error.localizedDescription, ok: false)
      }
    }
  }

  func windowWillClose(_ notification: Notification) { saveFields() }
}
