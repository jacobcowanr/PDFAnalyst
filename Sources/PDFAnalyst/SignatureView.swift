import AppKit
import PDFKit
import UniformTypeIdentifiers

/// Canvas that captures freehand strokes for a signature. Multiple strokes are kept
/// (so dotted i's and crossed t's survive) until Clear.
@MainActor
final class SignatureCanvas: NSView {
  var strokeColor: NSColor = .black
  var lineWidth: CGFloat = 2.5 { didSet { needsDisplay = true } }
  var onChange: (() -> Void)?
  private var path = NSBezierPath()

  override var acceptsFirstResponder: Bool { true }
  override var isFlipped: Bool { false }

  var bezierPath: NSBezierPath { path }
  var isEmpty: Bool { path.elementCount < 2 }

  func clear() {
    path.removeAllPoints()
    needsDisplay = true
    onChange?()
  }

  override func resetCursorRects() { addCursorRect(bounds, cursor: .crosshair) }

  override func draw(_ dirtyRect: NSRect) {
    // Paper
    NSColor.white.setFill()
    NSBezierPath(roundedRect: bounds, xRadius: 8, yRadius: 8).fill()

    // Signing guide: baseline and an "×" mark, very light.
    let baselineY = bounds.minY + bounds.height * 0.28
    NSColor(white: 0, alpha: 0.12).setStroke()
    let guide = NSBezierPath()
    guide.move(to: NSPoint(x: bounds.minX + 28, y: baselineY))
    guide.line(to: NSPoint(x: bounds.maxX - 28, y: baselineY))
    guide.lineWidth = 1
    guide.stroke()
    let x = NSAttributedString(string: "×", attributes: [
      .font: NSFont.systemFont(ofSize: 16, weight: .light),
      .foregroundColor: NSColor(white: 0, alpha: 0.25),
    ])
    x.draw(at: NSPoint(x: bounds.minX + 28, y: baselineY + 2))

    if isEmpty {
      let hint = NSAttributedString(string: "Sign here with your trackpad or mouse", attributes: [
        .font: NSFont.systemFont(ofSize: 12),
        .foregroundColor: NSColor(white: 0, alpha: 0.30),
      ])
      let size = hint.size()
      hint.draw(at: NSPoint(x: bounds.midX - size.width / 2, y: bounds.midY + 10))
    }

    strokeColor.set()
    path.lineWidth = lineWidth
    path.lineJoinStyle = .round
    path.lineCapStyle = .round
    path.stroke()

    NSColor(white: 0, alpha: 0.15).setStroke()
    let border = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 8, yRadius: 8)
    border.lineWidth = 1
    border.stroke()
  }

  override func mouseDown(with event: NSEvent) {
    path.move(to: convert(event.locationInWindow, from: nil))
    needsDisplay = true
  }

  override func mouseDragged(with event: NSEvent) {
    path.line(to: convert(event.locationInWindow, from: nil))
    needsDisplay = true
  }

  override func mouseUp(with event: NSEvent) {
    path.line(to: convert(event.locationInWindow, from: nil))
    needsDisplay = true
    onChange?()
  }
}

/// Sheet to draw a signature; returns the captured bezier path (canvas coordinates).
@MainActor
final class SignaturePanel: NSWindowController {
  private let canvas = SignatureCanvas()
  private let addButton = NSButton(title: "Add Signature", target: nil, action: nil)
  private var completion: ((NSBezierPath?) -> Void)?
  /// Pen thickness the signature was drawn with.
  var penWidth: CGFloat { canvas.lineWidth }

  init() {
    let w = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 480, height: 300),
      styleMask: [.titled, .resizable],
      backing: .buffered, defer: false)
    w.title = "Draw Signature"
    w.minSize = NSSize(width: 380, height: 260)
    super.init(window: w)
    w.contentView = buildContent()
  }

  required init?(coder: NSCoder) { fatalError() }

  private func buildContent() -> NSView {
    let root = NSView(frame: NSRect(x: 0, y: 0, width: 480, height: 300))

    let title = NSTextField(labelWithString: "Draw your signature")
    title.font = .systemFont(ofSize: 15, weight: .semibold)

    canvas.translatesAutoresizingMaskIntoConstraints = false
    canvas.setAccessibilityLabel("Signature drawing area")
    canvas.onChange = { [weak self] in self?.updateButtons() }

    let penLabel = NSTextField(labelWithString: "Pen")
    penLabel.textColor = .secondaryLabelColor
    penLabel.font = .systemFont(ofSize: 12)
    let thick = NSSlider(value: 2.5, minValue: 1, maxValue: 6, target: self, action: #selector(thickChanged))
    thick.controlSize = .small
    thick.setAccessibilityLabel("Pen thickness")
    thick.translatesAutoresizingMaskIntoConstraints = false
    thick.widthAnchor.constraint(equalToConstant: 110).isActive = true

    let clear = NSButton(title: "Clear", target: self, action: #selector(clearCanvas))
    clear.bezelStyle = .rounded
    let cancel = NSButton(title: "Cancel", target: self, action: #selector(cancelSig))
    cancel.bezelStyle = .rounded
    cancel.keyEquivalent = "\u{1b}"
    addButton.target = self
    addButton.action = #selector(doneSig)
    addButton.bezelStyle = .rounded
    addButton.keyEquivalent = "\r"

    let spacer = NSView()
    spacer.setContentHuggingPriority(.init(1), for: .horizontal)
    let bottom = NSStackView(views: [penLabel, thick, clear, spacer, cancel, addButton])
    bottom.orientation = .horizontal
    bottom.spacing = 8
    bottom.setCustomSpacing(16, after: thick)

    for v in [title, canvas, bottom] as [NSView] {
      v.translatesAutoresizingMaskIntoConstraints = false
      root.addSubview(v)
    }
    NSLayoutConstraint.activate([
      title.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 20),
      title.topAnchor.constraint(equalTo: root.topAnchor, constant: 18),
      canvas.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 20),
      canvas.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -20),
      canvas.topAnchor.constraint(equalTo: title.bottomAnchor, constant: 12),
      canvas.bottomAnchor.constraint(equalTo: bottom.topAnchor, constant: -16),
      bottom.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 20),
      bottom.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -20),
      bottom.bottomAnchor.constraint(equalTo: root.bottomAnchor, constant: -18),
    ])
    updateButtons()
    return root
  }

  private func updateButtons() { addButton.isEnabled = !canvas.isEmpty }

  @objc private func clearCanvas() { canvas.clear() }
  @objc private func thickChanged(_ s: NSSlider) { canvas.lineWidth = CGFloat(s.doubleValue) }
  @objc private func doneSig() { finish(canvas.isEmpty ? nil : (canvas.bezierPath.copy() as? NSBezierPath)) }
  @objc private func cancelSig() { finish(nil) }

  private func finish(_ result: NSBezierPath?) {
    if let w = window {
      if let parent = w.sheetParent { parent.endSheet(w) } else { w.orderOut(nil) }
    }
    let c = completion
    completion = nil
    c?(result)
  }

  /// Presents as a sheet on `window` and calls `completion` with the path, or nil if cancelled.
  func runSheet(on window: NSWindow, completion: @escaping (NSBezierPath?) -> Void) {
    self.completion = completion
    guard let w = self.window else { completion(nil); return }
    window.beginSheet(w, completionHandler: nil)
  }

  /// Back-compat entry point used by earlier code paths.
  func run(on window: NSWindow?, completion: @escaping (NSBezierPath?) -> Void) {
    guard let window else { completion(nil); return }
    runSheet(on: window, completion: completion)
  }
}


// MARK: - Saved signatures

/// One saved signature shown as a selectable card.
@MainActor
final class SignatureCard: NSButton {
  let fileURL: URL
  let signatureImage: NSImage
  var isChosen = false { didSet { needsDisplay = true } }
  var onDoubleClick: (() -> Void)?

  init(url: URL, image: NSImage) {
    fileURL = url
    signatureImage = image
    super.init(frame: NSRect(x: 0, y: 0, width: 176, height: 92))
    isBordered = false
    title = ""
    setButtonType(.momentaryChange)
    setAccessibilityLabel("Saved signature")
    translatesAutoresizingMaskIntoConstraints = false
    widthAnchor.constraint(equalToConstant: 176).isActive = true
    heightAnchor.constraint(equalToConstant: 92).isActive = true
  }

  required init?(coder: NSCoder) { fatalError() }

  override func mouseDown(with event: NSEvent) {
    if event.clickCount == 2 { onDoubleClick?(); return }
    super.mouseDown(with: event)
  }

  override func draw(_ dirtyRect: NSRect) {
    let r = bounds.insetBy(dx: 1.5, dy: 1.5)
    NSColor.white.setFill()
    let card = NSBezierPath(roundedRect: r, xRadius: 10, yRadius: 10)
    card.fill()
    (isChosen ? Brand.red : NSColor(white: 0, alpha: 0.14)).setStroke()
    card.lineWidth = isChosen ? 2.5 : 1
    card.stroke()
    let box = r.insetBy(dx: 14, dy: 12)
    let s = signatureImage.size
    guard s.width > 0, s.height > 0 else { return }
    let k = min(box.width / s.width, box.height / s.height)
    let w = s.width * k, h = s.height * k
    signatureImage.draw(in: NSRect(x: box.midX - w / 2, y: box.midY - h / 2, width: w, height: h))
  }

  override func drawFocusRingMask() { NSBezierPath(roundedRect: bounds.insetBy(dx: 1.5, dy: 1.5), xRadius: 10, yRadius: 10).fill() }
  override var focusRingMaskBounds: NSRect { bounds }
}

/// Pick, add (draw or import) and delete saved signatures. Up to `SignatureStore.limit`.
@MainActor
final class SignaturesSheet: NSWindowController {
  private var completion: ((NSImage?) -> Void)?
  private let grid = NSStackView()
  private let emptyLabel = NSTextField(wrappingLabelWithString: "No saved signatures yet. Draw one or import a picture of your signature.")
  private let countLabel = NSTextField(labelWithString: "")
  private let drawButton = NSButton(title: "Draw New…", target: nil, action: nil)
  private let importButton = NSButton(title: "Import Image…", target: nil, action: nil)
  private let deleteButton = NSButton(title: "Delete", target: nil, action: nil)
  private let useButton = NSButton(title: "Place Signature", target: nil, action: nil)
  private var cards: [SignatureCard] = []
  private var chosen: URL?
  private var drawPanel: SignaturePanel?

  init() {
    let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 640, height: 360), styleMask: [.titled], backing: .buffered, defer: false)
    w.title = "Signatures"
    super.init(window: w)
    w.contentView = buildContent()
    reload(select: SignatureStore.all().last)
  }

  required init?(coder: NSCoder) { fatalError() }

  private func buildContent() -> NSView {
    let root = NSView(frame: NSRect(x: 0, y: 0, width: 640, height: 360))
    let title = NSTextField(labelWithString: "Your Signatures")
    title.font = .systemFont(ofSize: 16, weight: .semibold)
    let sub = NSTextField(labelWithString: "Save up to \(SignatureStore.limit). Pick one, then click on the page to place it.")
    sub.font = .systemFont(ofSize: 12)
    sub.textColor = .secondaryLabelColor

    grid.orientation = .vertical
    grid.alignment = .leading
    grid.spacing = 12
    emptyLabel.textColor = .secondaryLabelColor
    emptyLabel.alignment = .center

    countLabel.font = .systemFont(ofSize: 11)
    countLabel.textColor = .secondaryLabelColor

    drawButton.target = self; drawButton.action = #selector(drawNew)
    importButton.target = self; importButton.action = #selector(importImage)
    deleteButton.target = self; deleteButton.action = #selector(deleteChosen)
    let cancel = NSButton(title: "Cancel", target: self, action: #selector(cancel))
    cancel.keyEquivalent = "\u{1b}"
    useButton.target = self; useButton.action = #selector(useChosen)
    useButton.keyEquivalent = "\r"
    for b in [drawButton, importButton, deleteButton, cancel, useButton] { b.bezelStyle = .rounded }
    drawButton.image = Brand.symbol("signature", "Draw", pointSize: 12)
    drawButton.imagePosition = .imageLeading
    importButton.image = Brand.symbol("photo", "Import", pointSize: 12)
    importButton.imagePosition = .imageLeading

    let spacer = NSView()
    spacer.setContentHuggingPriority(.init(1), for: .horizontal)
    let bottom = NSStackView(views: [drawButton, importButton, deleteButton, spacer, cancel, useButton])
    bottom.orientation = .horizontal
    bottom.spacing = 8

    for v in [title, sub, grid, emptyLabel, countLabel, bottom] as [NSView] {
      v.translatesAutoresizingMaskIntoConstraints = false
      root.addSubview(v)
    }
    NSLayoutConstraint.activate([
      title.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 24),
      title.topAnchor.constraint(equalTo: root.topAnchor, constant: 20),
      sub.leadingAnchor.constraint(equalTo: title.leadingAnchor),
      sub.topAnchor.constraint(equalTo: title.bottomAnchor, constant: 4),
      grid.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 24),
      grid.topAnchor.constraint(equalTo: sub.bottomAnchor, constant: 18),
      emptyLabel.centerXAnchor.constraint(equalTo: root.centerXAnchor),
      emptyLabel.centerYAnchor.constraint(equalTo: root.centerYAnchor),
      emptyLabel.widthAnchor.constraint(equalToConstant: 360),
      countLabel.leadingAnchor.constraint(equalTo: title.leadingAnchor),
      countLabel.bottomAnchor.constraint(equalTo: bottom.topAnchor, constant: -12),
      bottom.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 24),
      bottom.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -24),
      bottom.bottomAnchor.constraint(equalTo: root.bottomAnchor, constant: -20),
    ])
    return root
  }

  private func reload(select: URL? = nil) {
    for v in grid.arrangedSubviews { grid.removeArrangedSubview(v); v.removeFromSuperview() }
    cards = []
    let urls = SignatureStore.all()
    var row: NSStackView?
    for (i, url) in urls.enumerated() {
      guard let img = NSImage(contentsOf: url) else { continue }
      let card = SignatureCard(url: url, image: img)
      card.target = self
      card.action = #selector(cardPressed(_:))
      card.onDoubleClick = { [weak self] in self?.chosen = url; self?.useChosen() }
      cards.append(card)
      if i % 3 == 0 {
        row = NSStackView()
        row!.orientation = .horizontal
        row!.spacing = 12
        grid.addArrangedSubview(row!)
      }
      row?.addArrangedSubview(card)
    }
    if let select, urls.contains(select) { chosen = select }
    else if let c = chosen, !urls.contains(c) { chosen = urls.last }
    else if chosen == nil { chosen = urls.last }
    emptyLabel.isHidden = !urls.isEmpty
    let full = urls.count >= SignatureStore.limit
    drawButton.isEnabled = !full
    importButton.isEnabled = !full
    countLabel.stringValue = full ? "\(urls.count) of \(SignatureStore.limit) saved. Delete one to add another."
                                  : "\(urls.count) of \(SignatureStore.limit) saved"
    refreshChoice()
  }

  private func refreshChoice() {
    for c in cards { c.isChosen = (c.fileURL == chosen) }
    deleteButton.isEnabled = chosen != nil
    useButton.isEnabled = chosen != nil
  }

  @objc private func cardPressed(_ sender: SignatureCard) {
    chosen = sender.fileURL
    refreshChoice()
  }

  private func save(_ png: Data?) {
    guard let png else {
      showError("Couldn’t find a signature", "Use a clear picture of dark ink on light paper, cropped close to the signature.")
      return
    }
    do { reload(select: try SignatureStore.add(png)) }
    catch { showError("Couldn’t save the signature", error.localizedDescription) }
  }

  private func showError(_ title: String, _ detail: String) {
    let a = NSAlert()
    a.alertStyle = .warning
    a.messageText = title
    a.informativeText = detail
    a.addButton(withTitle: "OK")
    if let w = window { a.beginSheetModal(for: w, completionHandler: nil) } else { a.runModal() }
  }

  @objc private func drawNew() {
    guard let w = window else { return }
    let panel = SignaturePanel()
    drawPanel = panel
    panel.runSheet(on: w) { [weak self] path in
      guard let self else { return }
      let width = panel.penWidth
      self.drawPanel = nil
      guard let path else { return }
      self.save(SignatureStore.png(from: path, lineWidth: width))
    }
  }

  @objc private func importImage() {
    guard let w = window else { return }
    let panel = NSOpenPanel()
    panel.allowedContentTypes = [.image]
    panel.allowsMultipleSelection = false
    panel.prompt = "Import"
    panel.message = "Choose a photo or scan of your signature"
    let clean = NSButton(checkboxWithTitle: "Remove the paper background", target: nil, action: nil)
    clean.state = .on
    clean.frame.size = clean.fittingSize
    let holder = NSView(frame: NSRect(x: 0, y: 0, width: clean.frame.width + 20, height: clean.frame.height + 16))
    clean.frame.origin = NSPoint(x: 10, y: 8)
    holder.addSubview(clean)
    panel.accessoryView = holder
    panel.isAccessoryViewDisclosed = true
    panel.beginSheetModal(for: w) { [weak self] r in
      guard r == .OK, let url = panel.url else { return }
      guard let data = try? Data(contentsOf: url) else {
        self?.showError("Couldn’t open the image", "Try a PNG, JPEG or HEIC file.")
        return
      }
      self?.save(SignatureStore.png(fromImageData: data, removeBackground: clean.state == .on))
    }
  }

  @objc private func deleteChosen() {
    guard let url = chosen, let w = window else { return }
    let a = NSAlert()
    a.messageText = "Delete this signature?"
    a.informativeText = "Signatures already placed in documents aren’t affected."
    a.addButton(withTitle: "Delete")
    a.addButton(withTitle: "Cancel")
    a.buttons.first?.hasDestructiveAction = true
    a.beginSheetModal(for: w) { [weak self] r in
      guard r == .alertFirstButtonReturn else { return }
      SignatureStore.delete(url)
      self?.chosen = nil
      self?.reload()
    }
  }

  @objc private func useChosen() {
    guard let url = chosen, let img = NSImage(contentsOf: url) else { return }
    finish(img)
  }

  @objc private func cancel() { finish(nil) }

  private func finish(_ image: NSImage?) {
    if let w = window {
      if let parent = w.sheetParent { parent.endSheet(w) } else { w.orderOut(nil) }
    }
    let c = completion
    completion = nil
    c?(image)
  }

  /// Shows the sheet on `window`; `completion` gets the chosen signature, or nil if cancelled.
  func run(on window: NSWindow, completion: @escaping (NSImage?) -> Void) {
    self.completion = completion
    guard let w = self.window else { completion(nil); return }
    window.beginSheet(w, completionHandler: nil)
  }
}
