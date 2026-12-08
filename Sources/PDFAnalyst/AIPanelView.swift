import AppKit
import PDFKit

/// The AI Assistant side panel for one document: ask questions, summarize, translate,
/// and review any changes the assistant proposes before they're applied.
@MainActor
final class AIPanelView: NSView {
  weak var tab: PDFTabController?

  private let titleLabel = NSTextField(labelWithString: "AI Assistant")
  private let modelLabel = NSTextField(labelWithString: "")
  private let closeButton = NSButton()
  private let transcript = NSTextView()
  private let scroll = NSScrollView()
  private let input = NSTextField()
  private let sendButton = NSButton(title: "Ask", target: nil, action: nil)
  private let summarizeButton = NSButton(title: "Summarize", target: nil, action: nil)
  private let keyPointsButton = NSButton(title: "Key Points", target: nil, action: nil)
  private let translatePopup = NSPopUpButton(frame: .zero, pullsDown: true)
  private let allowChanges = NSButton(checkboxWithTitle: "Let it propose changes (you approve each one)", target: nil, action: nil)
  private let spinner = NSProgressIndicator()
  private let offView = NSStackView()
  private let onView = NSStackView()

  private var messages: [AIMessage] = []
  private var busy = false { didSet { refreshControls() } }
  private var task: Task<Void, Never>?

  static let languages = ["English", "Spanish", "French", "German", "Italian", "Portuguese", "Chinese (Simplified)",
                          "Japanese", "Korean", "Arabic", "Hindi", "Russian", "Dutch", "Polish", "Turkish", "Vietnamese"]

  override init(frame: NSRect) {
    super.init(frame: frame)
    build()
    NotificationCenter.default.addObserver(forName: AISettings.changed, object: nil, queue: .main) { [weak self] _ in
      MainActor.assumeIsolated { self?.refreshState() }
    }
    refreshState()
  }
  required init?(coder: NSCoder) { fatalError() }

  override func draw(_ dirtyRect: NSRect) {
    NSColor.windowBackgroundColor.setFill()
    bounds.fill()
    NSColor.separatorColor.setFill()
    NSRect(x: 0, y: 0, width: 1, height: bounds.height).fill()
  }

  private func build() {
    titleLabel.font = .systemFont(ofSize: 14, weight: .semibold)
    modelLabel.font = .systemFont(ofSize: 11)
    modelLabel.textColor = .secondaryLabelColor
    modelLabel.lineBreakMode = .byTruncatingMiddle
    closeButton.image = NSImage(systemSymbolName: "xmark", accessibilityDescription: "Close the assistant")
    closeButton.isBordered = false
    closeButton.target = self
    closeButton.action = #selector(close)
    let header = NSStackView(views: [NSImageView(image: NSImage(systemSymbolName: "sparkles", accessibilityDescription: nil)!),
                                     titleLabel, NSView(), closeButton])
    header.orientation = .horizontal
    header.spacing = 6

    // Shown while the assistant is turned off.
    let offText = NSTextField(wrappingLabelWithString: "The AI Assistant is off. Turn it on in Settings and choose a provider. Your PDF is only sent when you ask something.")
    offText.font = .systemFont(ofSize: 12)
    offText.textColor = .secondaryLabelColor
    let openSettings = NSButton(title: "Open Settings…", target: self, action: #selector(showSettings))
    openSettings.bezelStyle = .rounded
    offView.setViews([offText, openSettings], in: .top)
    offView.orientation = .vertical
    offView.alignment = .leading
    offView.spacing = 10

    // Transcript
    transcript.isEditable = false
    transcript.isSelectable = true
    transcript.drawsBackground = false
    transcript.textContainerInset = NSSize(width: 4, height: 6)
    transcript.isVerticallyResizable = true
    transcript.autoresizingMask = [.width]
    transcript.textContainer?.widthTracksTextView = true
    scroll.documentView = transcript
    scroll.hasVerticalScroller = true
    scroll.drawsBackground = false
    scroll.borderType = .noBorder

    for b in [summarizeButton, keyPointsButton] {
      b.bezelStyle = .rounded
      b.controlSize = .small
      b.target = self
    }
    summarizeButton.action = #selector(summarize)
    keyPointsButton.action = #selector(keyPoints)
    translatePopup.controlSize = .small
    translatePopup.addItem(withTitle: "Translate")
    for l in Self.languages { translatePopup.addItem(withTitle: l) }
    for item in translatePopup.itemArray.dropFirst() { item.target = self; item.action = #selector(translate(_:)) }
    let quick = NSStackView(views: [summarizeButton, keyPointsButton, translatePopup])
    quick.orientation = .horizontal
    quick.spacing = 6

    input.placeholderString = "Ask about this PDF, or ask for changes…"
    input.target = self
    input.action = #selector(send)
    input.lineBreakMode = .byWordWrapping
    input.cell?.wraps = true
    input.cell?.isScrollable = false
    sendButton.bezelStyle = .rounded
    sendButton.keyEquivalent = ""
    sendButton.target = self
    sendButton.action = #selector(send)
    spinner.style = .spinning
    spinner.controlSize = .small
    spinner.isDisplayedWhenStopped = false
    let inputRow = NSStackView(views: [input, spinner, sendButton])
    inputRow.orientation = .horizontal
    inputRow.spacing = 6
    allowChanges.state = .on
    allowChanges.controlSize = .small
    allowChanges.font = .systemFont(ofSize: 11)

    onView.setViews([quick, scroll, inputRow, allowChanges], in: .top)
    onView.orientation = .vertical
    onView.alignment = .leading
    onView.spacing = 8

    let root = NSStackView(views: [header, modelLabel, offView, onView])
    root.orientation = .vertical
    root.alignment = .leading
    root.spacing = 6
    root.setCustomSpacing(12, after: modelLabel)
    root.translatesAutoresizingMaskIntoConstraints = false
    addSubview(root)
    NSLayoutConstraint.activate([
      root.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 14),
      root.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12),
      root.topAnchor.constraint(equalTo: topAnchor, constant: 12),
      root.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -12),
      header.widthAnchor.constraint(equalTo: root.widthAnchor),
      modelLabel.widthAnchor.constraint(equalTo: root.widthAnchor),
      offView.widthAnchor.constraint(equalTo: root.widthAnchor),
      offText.widthAnchor.constraint(equalTo: offView.widthAnchor),
      onView.widthAnchor.constraint(equalTo: root.widthAnchor),
      scroll.widthAnchor.constraint(equalTo: onView.widthAnchor),
      inputRow.widthAnchor.constraint(equalTo: onView.widthAnchor),
      input.heightAnchor.constraint(greaterThanOrEqualToConstant: 44),
    ])
    scroll.setContentHuggingPriority(.defaultLow, for: .vertical)
    scroll.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
    onView.setHuggingPriority(.defaultLow, for: .vertical)
  }

  func refreshState() {
    let on = AISettings.isEnabled
    offView.isHidden = on
    onView.isHidden = !on
    let c = AISettings.config()
    modelLabel.stringValue = on ? "\(c.provider.title.components(separatedBy: " (").first ?? "") · \(c.model.isEmpty ? "no model chosen" : c.model)" : ""
    if on && messages.isEmpty && transcript.string.isEmpty {
      append(role: "Assistant", "Ask anything about this PDF. I can summarize it, translate it, explain parts of it, or fill in its form, highlight text, add notes and mark redactions after you approve each change.")
    }
    refreshControls()
  }

  private func refreshControls() {
    for c in [input, sendButton, summarizeButton, keyPointsButton, translatePopup, allowChanges] as [NSControl] { c.isEnabled = !busy }
    sendButton.title = "Ask"
    busy ? spinner.startAnimation(nil) : spinner.stopAnimation(nil)
  }

  func focusInput() { window?.makeFirstResponder(input) }

  @objc private func close() { tab?.toggleAssistant() }
  @objc private func showSettings() { AISettingsWindowController.show() }

  // MARK: transcript

  private func append(role: String, _ text: String, color: NSColor = .labelColor) {
    let s = NSMutableAttributedString()
    if transcript.textStorage?.length ?? 0 > 0 { s.append(NSAttributedString(string: "\n")) }
    s.append(NSAttributedString(string: role + "\n", attributes: [.font: NSFont.systemFont(ofSize: 11, weight: .semibold),
                                                                  .foregroundColor: NSColor.secondaryLabelColor]))
    s.append(NSAttributedString(string: text + "\n", attributes: [.font: NSFont.systemFont(ofSize: 13), .foregroundColor: color]))
    transcript.textStorage?.append(s)
    transcript.scrollToEndOfDocument(nil)
  }

  // MARK: asking

  @objc private func summarize() { ask("Summarize this document in a short paragraph, then list the most important points with page numbers.", shown: "Summarize this PDF") }
  @objc private func keyPoints() { ask("List the key points, dates, amounts, names and deadlines in this document, with page numbers.", shown: "List the key points") }
  @objc private func translate(_ sender: NSMenuItem) {
    ask("Translate the document's text into \(sender.title). Keep headings and lists, and mark where each page starts.",
        shown: "Translate into \(sender.title)")
  }

  @objc private func send() {
    let q = input.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !q.isEmpty else { return }
    input.stringValue = ""
    ask(q, shown: q)
  }

  private func ask(_ prompt: String, shown: String) {
    guard !busy, let tab else { return }
    guard AISettings.isEnabled else { refreshState(); return }
    append(role: "You", shown)
    messages.append(AIMessage(role: .user, text: prompt))
    busy = true
    let doc = tab.document
    let config = AISettings.config()
    let actions = allowChanges.state == .on
    task = Task { @MainActor [weak self] in
      guard let self else { return }
      defer { self.busy = false }
      do {
        // A few rounds: the model may propose changes, then report on them.
        for _ in 0..<3 {
          let system = AIAssistant.systemPrompt(for: doc, title: tab.tabTitle,
                                                budget: config.provider.documentCharacterBudget, allowActions: actions)
          let reply = try await AIClient.send(config, system: system, messages: self.messages,
                                              tools: actions ? AIAssistant.tools : [])
          self.messages.append(AIMessage(role: .assistant, text: reply.text, toolCalls: reply.toolCalls))
          if !reply.text.isEmpty { self.append(role: "Assistant", reply.text) }
          guard !reply.toolCalls.isEmpty else { return }
          let results = await self.review(reply.toolCalls, in: doc)
          self.messages.append(AIMessage(role: .user, text: "", toolResults: results))
        }
      } catch {
        // Drop the unanswered question so the conversation stays valid.
        if self.messages.last?.role == .user { self.messages.removeLast() }
        self.append(role: "Error", error.localizedDescription, color: .systemRed)
      }
    }
  }

  /// Shows the proposed changes; applies only the ones the user keeps ticked.
  private func review(_ calls: [AIToolCall], in doc: PDFDocument) async -> [(String, String)] {
    let proposals = calls.map { AIAssistant.propose($0, in: doc) }
    let doable = proposals.filter { $0.action != nil }
    var results: [String: String] = [:]
    for p in proposals where p.action == nil { results[p.callID] = p.summary }
    if !doable.isEmpty, let window {
      let alert = NSAlert()
      alert.messageText = doable.count == 1 ? "Apply this change?" : "Apply these \(doable.count) changes?"
      alert.informativeText = "The assistant proposed the following. Untick anything you don't want. You can undo changes by editing or deleting them afterwards."
      alert.addButton(withTitle: "Apply")
      alert.addButton(withTitle: "Don't Apply")
      let list = NSStackView()
      list.orientation = .vertical
      list.alignment = .leading
      list.spacing = 6
      var boxes: [NSButton] = []
      for p in doable {
        let b = NSButton(checkboxWithTitle: p.summary, target: nil, action: nil)
        b.state = .on
        b.lineBreakMode = .byTruncatingTail
        boxes.append(b)
        list.addArrangedSubview(b)
      }
      list.frame = NSRect(x: 0, y: 0, width: 380, height: CGFloat(doable.count) * 24)
      alert.accessoryView = list
      let response = await alert.beginSheetModal(for: window)
      var applied: [String] = []
      for (p, box) in zip(doable, boxes) {
        if response == .alertFirstButtonReturn && box.state == .on, let action = p.action {
          results[p.callID] = AIAssistant.apply(action, color: tab?.drawColor ?? .systemYellow)
          applied.append(p.summary)
        } else {
          results[p.callID] = "The user chose not to apply: \(p.summary)"
        }
      }
      if !applied.isEmpty {
        tab?.documentChangedByAssistant()
        append(role: "Applied", applied.map { "✓ " + $0 }.joined(separator: "\n"), color: .systemGreen)
      }
    }
    let skipped = proposals.filter { $0.action == nil }.map(\.summary)
    if !skipped.isEmpty { append(role: "Skipped", skipped.joined(separator: "\n"), color: .secondaryLabelColor) }
    return calls.map { ($0.id, results[$0.id] ?? "Not applied.") }
  }
}
