import AppKit
import PDFKit

/// Quick actions offered on the Home screen. Only features the app actually has.
enum HomeTool: CaseIterable {
  case annotate, highlight, fillForm, sign, search

  var title: String {
    switch self {
    case .annotate: return "Annotate"
    case .highlight: return "Highlight"
    case .fillForm: return "Fill Form"
    case .sign: return "Sign"
    case .search: return "Find Text"
    }
  }

  var subtitle: String {
    switch self {
    case .annotate: return "Notes, shapes, ink"
    case .highlight: return "Mark up text"
    case .fillForm: return "Type into fields"
    case .sign: return "Use a saved signature"
    case .search: return "Search every page"
    }
  }

  var symbol: String {
    switch self {
    case .annotate: return "pencil.tip.crop.circle"
    case .highlight: return "highlighter"
    case .fillForm: return "list.bullet.rectangle"
    case .sign: return "signature"
    case .search: return "text.magnifyingglass"
    }
  }
}

enum HomeSection: Int, CaseIterable {
  case home, tools, recents, favorites

  var title: String {
    switch self {
    case .home: return "Home"
    case .tools: return "Tools"
    case .recents: return "Recents"
    case .favorites: return "Favorites"
    }
  }

  var symbol: String {
    switch self {
    case .home: return "house"
    case .tools: return "square.grid.2x2"
    case .recents: return "clock"
    case .favorites: return "star"
    }
  }
}

/// Flipped container so scroll content starts at the top.
@MainActor
final class FlippedView: NSView {
  override var isFlipped: Bool { true }
}

/// The Home screen: cream navigation column on the left, scrolling content on the right.
@MainActor
final class HomeView: NSView {
  var onOpen: (() -> Void)?
  var onOpenURL: ((URL) -> Void)?
  var onTool: ((HomeTool) -> Void)?
  var onRunTool: ((ToolKind) -> Void)?
  var onToggleFavorite: ((URL) -> Void)?
  var onRemoveRecent: ((URL) -> Void)?

  private(set) var section: HomeSection = .home
  private var recents: [URL] = []
  private var favorites: [URL] = []

  private let nav = HomeNavView()
  private let scroll = NSScrollView()
  private let doc = FlippedView()
  private let column = NSStackView()

  override init(frame: NSRect) {
    super.init(frame: frame)
    wantsLayer = true

    nav.translatesAutoresizingMaskIntoConstraints = false
    nav.onSelect = { [weak self] s in self?.show(s) }
    addSubview(nav)

    column.orientation = .vertical
    column.alignment = .leading
    column.spacing = 0
    column.translatesAutoresizingMaskIntoConstraints = false
    doc.addSubview(column)

    scroll.documentView = doc
    scroll.drawsBackground = false
    scroll.hasVerticalScroller = true
    scroll.autohidesScrollers = true
    scroll.translatesAutoresizingMaskIntoConstraints = false
    addSubview(scroll)

    doc.translatesAutoresizingMaskIntoConstraints = false
    NSLayoutConstraint.activate([
      nav.leadingAnchor.constraint(equalTo: leadingAnchor),
      nav.topAnchor.constraint(equalTo: topAnchor),
      nav.bottomAnchor.constraint(equalTo: bottomAnchor),
      nav.widthAnchor.constraint(equalToConstant: 210),

      scroll.leadingAnchor.constraint(equalTo: nav.trailingAnchor),
      scroll.trailingAnchor.constraint(equalTo: trailingAnchor),
      scroll.topAnchor.constraint(equalTo: topAnchor),
      scroll.bottomAnchor.constraint(equalTo: bottomAnchor),

      doc.leadingAnchor.constraint(equalTo: scroll.contentView.leadingAnchor),
      doc.trailingAnchor.constraint(equalTo: scroll.contentView.trailingAnchor),
      doc.topAnchor.constraint(equalTo: scroll.contentView.topAnchor),
      doc.widthAnchor.constraint(equalTo: scroll.contentView.widthAnchor),

      column.leadingAnchor.constraint(equalTo: doc.leadingAnchor, constant: 44),
      column.trailingAnchor.constraint(equalTo: doc.trailingAnchor, constant: -44),
      column.topAnchor.constraint(equalTo: doc.topAnchor, constant: 30),
      column.bottomAnchor.constraint(equalTo: doc.bottomAnchor, constant: -40),
    ])
    rebuild()
  }
  required init?(coder: NSCoder) { fatalError() }

  override func draw(_ dirtyRect: NSRect) {
    Brand.cream.setFill()
    bounds.fill()
  }

  func reload(recents: [URL], favorites: [URL]) {
    self.recents = recents
    self.favorites = favorites
    rebuild()
  }

  func show(_ s: HomeSection) {
    section = s
    nav.selected = s
    rebuild()
    scroll.contentView.scroll(to: .zero)
  }

  // MARK: - content

  private func heading(_ text: String, size: CGFloat) -> NSTextField {
    let t = NSTextField(labelWithString: text)
    t.font = .systemFont(ofSize: size, weight: .bold)
    t.textColor = Brand.ink
    return t
  }

  private func sectionHeader(_ title: String, actionTitle: String?, action: Selector?) -> NSView {
    let row = NSStackView()
    row.orientation = .horizontal
    row.alignment = .firstBaseline
    row.addArrangedSubview(heading(title, size: 19))
    let spacer = NSView()
    spacer.setContentHuggingPriority(.init(1), for: .horizontal)
    row.addArrangedSubview(spacer)
    if let actionTitle, let action {
      let b = NSButton(title: actionTitle, target: self, action: action)
      b.isBordered = false
      b.contentTintColor = Brand.red
      b.font = .systemFont(ofSize: 13, weight: .medium)
      row.addArrangedSubview(b)
    }
    return row
  }

  private func addFullWidth(_ v: NSView, spacingAfter: CGFloat) {
    column.addArrangedSubview(v)
    v.translatesAutoresizingMaskIntoConstraints = false
    v.widthAnchor.constraint(equalTo: column.widthAnchor).isActive = true
    column.setCustomSpacing(spacingAfter, after: v)
  }

  private func rebuild() {
    column.arrangedSubviews.forEach { $0.removeFromSuperview() }
    addFullWidth(heading(section.title, size: 30), spacingAfter: 22)

    switch section {
    case .home:
      let drop = DropZoneView()
      drop.onOpen = { [weak self] in self?.onOpen?() }
      drop.onDrop = { [weak self] urls in urls.forEach { self?.onOpenURL?($0) } }
      addFullWidth(drop, spacingAfter: 34)
      drop.heightAnchor.constraint(equalToConstant: 230).isActive = true

      addFullWidth(sectionHeader("Quick Tools", actionTitle: "All Tools", action: #selector(showAllTools)), spacingAfter: 14)
      let tools = NSStackView()
      tools.orientation = .horizontal
      tools.distribution = .fillEqually
      tools.spacing = 12
      for t in HomeTool.allCases {
        let card = ToolCard(tool: t)
        card.onPress = { [weak self] tool in self?.onTool?(tool) }
        tools.addArrangedSubview(card)
      }
      addFullWidth(tools, spacingAfter: 36)
      tools.heightAnchor.constraint(equalToConstant: 128).isActive = true

      addFullWidth(sectionHeader("Recents", actionTitle: recents.count > 8 ? "View All" : nil,
                                 action: #selector(showAllRecents)), spacingAfter: 14)
      addFiles(Array(recents.prefix(8)), empty: "Files you open will appear here")

    case .tools:
      for group in ToolKind.Group.allCases {
        addFullWidth(sectionHeader(group.rawValue, actionTitle: nil, action: nil), spacingAfter: 12)
        let flow = FlowView(itemSize: NSSize(width: 168, height: 118), spacing: 14)
        for tool in ToolKind.tools(in: group) {
          let card = CompactToolCard(tool: tool)
          card.onPress = { [weak self] t in self?.onRunTool?(t) }
          flow.addSubview(card)
        }
        addFullWidth(flow, spacingAfter: 32)
      }

    case .recents:
      addFiles(recents, empty: "Files you open will appear here")

    case .favorites:
      addFiles(favorites, empty: "Right-click a recent file and choose Add to Favorites")
    }
  }

  @objc private func showAllRecents() { show(.recents) }
  @objc private func showAllTools() { show(.tools) }

  private func addFiles(_ urls: [URL], empty: String) {
    guard !urls.isEmpty else {
      let box = NSStackView()
      box.orientation = .vertical
      box.alignment = .centerX
      box.spacing = 10
      let icon = NSImageView(image: Brand.symbol("folder", "Empty", pointSize: 40, weight: .ultraLight) ?? NSImage())
      icon.contentTintColor = Brand.cardBorder.blended(withFraction: 0.3, of: Brand.inkSecondary)
      let label = NSTextField(labelWithString: empty)
      label.textColor = Brand.inkSecondary
      label.font = .systemFont(ofSize: 13)
      box.addArrangedSubview(icon)
      box.addArrangedSubview(label)
      box.edgeInsets = NSEdgeInsets(top: 30, left: 0, bottom: 30, right: 0)
      addFullWidth(box, spacingAfter: 0)
      return
    }
    let flow = FlowView(itemSize: NSSize(width: 150, height: 214), spacing: 18)
    let favSet = Set(favorites.map { $0.standardizedFileURL })
    for url in urls {
      let card = FileCard(url: url, isFavorite: favSet.contains(url.standardizedFileURL))
      card.onOpen = { [weak self] u in self?.onOpenURL?(u) }
      card.onToggleFavorite = { [weak self] u in self?.onToggleFavorite?(u) }
      card.onRemove = { [weak self] u in self?.onRemoveRecent?(u) }
      flow.addSubview(card)
    }
    addFullWidth(flow, spacingAfter: 0)
  }
}

// MARK: - Navigation column

@MainActor
final class HomeNavView: NSView {
  var onSelect: ((HomeSection) -> Void)?
  var selected: HomeSection = .home { didSet { rows.forEach { $0.isSelected = $0.section == selected } } }
  private var rows: [NavRow] = []

  override init(frame: NSRect) {
    super.init(frame: frame)
    let stack = NSStackView()
    stack.orientation = .vertical
    stack.alignment = .leading
    stack.spacing = 4
    stack.translatesAutoresizingMaskIntoConstraints = false
    for s in HomeSection.allCases {
      let r = NavRow(section: s)
      r.onPress = { [weak self] sec in
        self?.selected = sec
        self?.onSelect?(sec)
      }
      rows.append(r)
      stack.addArrangedSubview(r)
      r.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
    }
    addSubview(stack)
    NSLayoutConstraint.activate([
      stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
      stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12),
      stack.topAnchor.constraint(equalTo: topAnchor, constant: 18),
    ])
    selected = .home
    setAccessibilityRole(.list)
    setAccessibilityLabel("Home navigation")
  }
  required init?(coder: NSCoder) { fatalError() }

  override func draw(_ dirtyRect: NSRect) {
    drawNavGloss(in: bounds)
    Brand.chromeDivider.setFill()
    NSRect(x: bounds.maxX - 1, y: 0, width: 1, height: bounds.height).fill()
  }
}

@MainActor
final class NavRow: NSView {
  let section: HomeSection
  var onPress: ((HomeSection) -> Void)?
  var isSelected = false { didSet { restyle() } }
  private var hovering = false { didSet { needsDisplay = true } }
  private let icon = NSImageView()
  private let label = NSTextField(labelWithString: "")

  init(section: HomeSection) {
    self.section = section
    super.init(frame: .zero)
    translatesAutoresizingMaskIntoConstraints = false
    heightAnchor.constraint(equalToConstant: 36).isActive = true
    label.stringValue = section.title
    label.font = .systemFont(ofSize: 14, weight: .medium)
    for v in [icon, label] as [NSView] {
      v.translatesAutoresizingMaskIntoConstraints = false
      addSubview(v)
    }
    NSLayoutConstraint.activate([
      icon.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
      icon.centerYAnchor.constraint(equalTo: centerYAnchor),
      icon.widthAnchor.constraint(equalToConstant: 20),
      label.leadingAnchor.constraint(equalTo: icon.trailingAnchor, constant: 10),
      label.centerYAnchor.constraint(equalTo: centerYAnchor),
    ])
    setAccessibilityElement(true)
    setAccessibilityRole(.button)
    setAccessibilityLabel(section.title)
    restyle()
  }
  required init?(coder: NSCoder) { fatalError() }

  private func restyle() {
    let name = isSelected ? section.symbol + ".fill" : section.symbol
    icon.image = Brand.symbol(name, section.title, pointSize: 15)
    icon.contentTintColor = isSelected ? Brand.red : Brand.chromeTextSecondary
    label.textColor = isSelected ? Brand.ink : Brand.chromeText
    setAccessibilityValue(isSelected ? "selected" : "")
    needsDisplay = true
  }

  override func draw(_ dirtyRect: NSRect) {
    let p = NSBezierPath(roundedRect: bounds, xRadius: 8, yRadius: 8)
    if isSelected {
      Brand.card.setFill(); p.fill()
      Brand.cardBorder.setStroke(); p.lineWidth = 1; p.stroke()
    } else if hovering {
      Brand.chromeHover.setFill(); p.fill()
    }
  }

  override func updateTrackingAreas() {
    super.updateTrackingAreas()
    for a in trackingAreas { removeTrackingArea(a) }
    addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect],
                                   owner: self, userInfo: nil))
  }
  override func mouseEntered(with event: NSEvent) { hovering = true }
  override func mouseExited(with event: NSEvent) { hovering = false }
  override func mouseDown(with event: NSEvent) { onPress?(section) }
  override func accessibilityPerformPress() -> Bool { onPress?(section); return true }
}

// MARK: - Drop zone

@MainActor
final class DropZoneView: NSView {
  var onOpen: (() -> Void)?
  var onDrop: (([URL]) -> Void)?
  private var dragActive = false { didSet { needsDisplay = true } }

  override init(frame: NSRect) {
    super.init(frame: frame)
    let art = NSImageView(image: Brand.redSymbol("doc.richtext", "PDF", pointSize: 46) ?? NSImage())
    art.setAccessibilityElement(false)

    let open = NSButton(title: "Open Files…", target: self, action: #selector(openPressed))
    open.bezelStyle = .rounded
    open.controlSize = .large
    open.bezelColor = Brand.red
    open.keyEquivalent = "\r"
    open.font = .systemFont(ofSize: 14, weight: .semibold)

    let hint = NSTextField(labelWithString: "or drop PDFs here  ·  ⌘O")
    hint.font = .systemFont(ofSize: 13)
    hint.textColor = Brand.inkSecondary

    let stack = NSStackView(views: [art, open, hint])
    stack.orientation = .vertical
    stack.alignment = .centerX
    stack.spacing = 12
    stack.setCustomSpacing(18, after: art)
    stack.translatesAutoresizingMaskIntoConstraints = false
    addSubview(stack)
    NSLayoutConstraint.activate([
      stack.centerXAnchor.constraint(equalTo: centerXAnchor),
      stack.centerYAnchor.constraint(equalTo: centerYAnchor),
    ])
    registerForDraggedTypes([.fileURL])
    setAccessibilityLabel("Drop zone. Drop PDF files here to open them.")
  }
  required init?(coder: NSCoder) { fatalError() }

  override func draw(_ dirtyRect: NSRect) {
    let r = bounds.insetBy(dx: 1, dy: 1)
    let fill = NSBezierPath(roundedRect: r, xRadius: 16, yRadius: 16)
    (dragActive ? Brand.redWash : Brand.card).setFill()
    fill.fill()
    let dash = NSBezierPath(roundedRect: r.insetBy(dx: 8, dy: 8), xRadius: 11, yRadius: 11)
    dash.lineWidth = 1.5
    dash.setLineDash([7, 5], count: 2, phase: 0)
    (dragActive ? Brand.red : Brand.cardBorder.blended(withFraction: 0.25, of: Brand.inkSecondary) ?? Brand.cardBorder).setStroke()
    dash.stroke()
    Brand.cardBorder.setStroke()
    fill.lineWidth = 1
    fill.stroke()
  }

  @objc private func openPressed() { onOpen?() }

  private func fileURLs(_ info: NSDraggingInfo) -> [URL] {
    (info.draggingPasteboard.readObjects(forClasses: [NSURL.self],
                                         options: [.urlReadingFileURLsOnly: true]) as? [URL]) ?? []
  }
  override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
    dragActive = !fileURLs(sender).isEmpty
    return dragActive ? .copy : []
  }
  override func draggingExited(_ sender: NSDraggingInfo?) { dragActive = false }
  override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
    dragActive = false
    let urls = fileURLs(sender)
    onDrop?(urls)
    return !urls.isEmpty
  }
}

// MARK: - Cards

/// Shared hover/press behaviour for white cards on cream.
@MainActor
class CardView: NSView {
  var hovering = false { didSet { needsDisplay = true } }
  var cornerRadius: CGFloat = 14

  override func draw(_ dirtyRect: NSRect) {
    let p = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: cornerRadius, yRadius: cornerRadius)
    Brand.card.setFill(); p.fill()
    (hovering ? Brand.red.withAlphaComponent(0.55) : Brand.cardBorder).setStroke()
    p.lineWidth = hovering ? 1.5 : 1
    p.stroke()
  }

  override func updateTrackingAreas() {
    super.updateTrackingAreas()
    for a in trackingAreas { removeTrackingArea(a) }
    addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect],
                                   owner: self, userInfo: nil))
  }
  override func mouseEntered(with event: NSEvent) { hovering = true }
  override func mouseExited(with event: NSEvent) { hovering = false }
  override func resetCursorRects() { addCursorRect(bounds, cursor: .pointingHand) }
}

@MainActor
final class ToolCard: CardView {
  let tool: HomeTool
  var onPress: ((HomeTool) -> Void)?

  init(tool: HomeTool) {
    self.tool = tool
    super.init(frame: .zero)
    let icon = NSImageView(image: Brand.redSymbol(tool.symbol, tool.title, pointSize: 26) ?? NSImage())
    let title = NSTextField(labelWithString: tool.title)
    title.font = .systemFont(ofSize: 14, weight: .semibold)
    title.textColor = Brand.ink
    let sub = NSTextField(labelWithString: tool.subtitle)
    sub.font = .systemFont(ofSize: 11)
    sub.textColor = Brand.inkSecondary
    sub.lineBreakMode = .byTruncatingTail
    let stack = NSStackView(views: [icon, title, sub])
    stack.orientation = .vertical
    stack.alignment = .centerX
    stack.spacing = 4
    stack.setCustomSpacing(12, after: icon)
    stack.translatesAutoresizingMaskIntoConstraints = false
    addSubview(stack)
    NSLayoutConstraint.activate([
      stack.centerXAnchor.constraint(equalTo: centerXAnchor),
      stack.centerYAnchor.constraint(equalTo: centerYAnchor),
      stack.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: 8),
    ])
    toolTip = "\(tool.title): \(tool.subtitle)"
    setAccessibilityElement(true)
    setAccessibilityRole(.button)
    setAccessibilityLabel(tool.title)
    setAccessibilityHelp(tool.subtitle)
  }
  required init?(coder: NSCoder) { fatalError() }

  override func mouseDown(with event: NSEvent) { onPress?(tool) }
  override func accessibilityPerformPress() -> Bool { onPress?(tool); return true }
}

/// Smaller card for the Tools page grid.
@MainActor
final class CompactToolCard: CardView {
  let tool: ToolKind
  var onPress: ((ToolKind) -> Void)?

  init(tool: ToolKind) {
    self.tool = tool
    super.init(frame: NSRect(x: 0, y: 0, width: 168, height: 118))
    cornerRadius = 12
    let icon = NSImageView(image: Brand.redSymbol(tool.symbol, tool.title, pointSize: 24) ?? NSImage())
    if !tool.isReady { icon.alphaValue = 0.4 }
    let title = NSTextField(labelWithString: tool.title)
    title.font = .systemFont(ofSize: 13, weight: .semibold)
    title.textColor = tool.isReady ? Brand.ink : Brand.inkSecondary
    title.alignment = .center
    let views: [NSView]
    if tool.isReady {
      views = [icon, title]
    } else {
      let soon = NSTextField(labelWithString: "Coming soon")
      soon.font = .systemFont(ofSize: 10, weight: .medium)
      soon.textColor = Brand.inkSecondary
      views = [icon, title, soon]
    }
    let stack = NSStackView(views: views)
    stack.orientation = .vertical
    stack.alignment = .centerX
    stack.spacing = 3
    stack.setCustomSpacing(10, after: icon)
    stack.translatesAutoresizingMaskIntoConstraints = false
    addSubview(stack)
    NSLayoutConstraint.activate([
      stack.centerXAnchor.constraint(equalTo: centerXAnchor),
      stack.centerYAnchor.constraint(equalTo: centerYAnchor),
      stack.widthAnchor.constraint(lessThanOrEqualTo: widthAnchor, constant: -12),
    ])
    toolTip = tool.isReady ? tool.help : "\(tool.help) (coming soon)"
    setAccessibilityElement(true)
    setAccessibilityRole(.button)
    setAccessibilityLabel(tool.title)
    setAccessibilityHelp(toolTip)
  }
  required init?(coder: NSCoder) { fatalError() }

  override func mouseDown(with event: NSEvent) { onPress?(tool) }
  override func accessibilityPerformPress() -> Bool { onPress?(tool); return true }
}

@MainActor
final class FileCard: CardView {
  let url: URL
  var onOpen: ((URL) -> Void)?
  var onToggleFavorite: ((URL) -> Void)?
  var onRemove: ((URL) -> Void)?
  private let isFavorite: Bool
  private let thumb = NSImageView()

  private static var cache: [URL: NSImage] = [:]

  init(url: URL, isFavorite: Bool) {
    self.url = url
    self.isFavorite = isFavorite
    super.init(frame: NSRect(x: 0, y: 0, width: 150, height: 214))
    cornerRadius = 12

    thumb.imageScaling = .scaleProportionallyUpOrDown
    thumb.wantsLayer = true
    thumb.layer?.backgroundColor = Brand.cream.cgColor
    thumb.layer?.cornerRadius = 6
    thumb.setAccessibilityElement(false)

    let name = NSTextField(labelWithString: url.deletingPathExtension().lastPathComponent)
    name.font = .systemFont(ofSize: 12, weight: .semibold)
    name.textColor = Brand.ink
    name.lineBreakMode = .byTruncatingMiddle
    name.alignment = .center

    let detail = NSTextField(labelWithString: FileCard.detail(for: url))
    detail.font = .systemFont(ofSize: 11)
    detail.textColor = Brand.inkSecondary
    detail.alignment = .center
    detail.lineBreakMode = .byTruncatingTail

    for v in [thumb, name, detail] as [NSView] {
      v.translatesAutoresizingMaskIntoConstraints = false
      addSubview(v)
    }
    NSLayoutConstraint.activate([
      thumb.topAnchor.constraint(equalTo: topAnchor, constant: 12),
      thumb.centerXAnchor.constraint(equalTo: centerXAnchor),
      thumb.widthAnchor.constraint(equalToConstant: 114),
      thumb.heightAnchor.constraint(equalToConstant: 140),
      name.topAnchor.constraint(equalTo: thumb.bottomAnchor, constant: 10),
      name.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
      name.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
      detail.topAnchor.constraint(equalTo: name.bottomAnchor, constant: 2),
      detail.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
      detail.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
    ])

    if isFavorite {
      let star = NSImageView(image: Brand.symbol("star.fill", "Favorite", pointSize: 11) ?? NSImage())
      star.contentTintColor = Brand.red
      star.translatesAutoresizingMaskIntoConstraints = false
      addSubview(star)
      NSLayoutConstraint.activate([
        star.topAnchor.constraint(equalTo: topAnchor, constant: 8),
        star.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
      ])
    }

    toolTip = url.path
    setAccessibilityElement(true)
    setAccessibilityRole(.button)
    setAccessibilityLabel("Open \(url.lastPathComponent)")

    if let cached = FileCard.cache[url] {
      thumb.image = cached
    } else {
      let icon = NSWorkspace.shared.icon(forFile: url.path)
      icon.size = NSSize(width: 64, height: 64)
      thumb.image = icon
      // Render the first page after the screen has drawn, so Home appears instantly.
      perform(#selector(loadThumbnail), with: nil, afterDelay: 0.05)
    }
  }
  required init?(coder: NSCoder) { fatalError() }

  private static func detail(for url: URL) -> String {
    let values = try? url.resourceValues(forKeys: [.contentModificationDateKey])
    guard let date = values?.contentModificationDate else { return url.deletingLastPathComponent().lastPathComponent }
    let f = RelativeDateTimeFormatter()
    f.unitsStyle = .short
    return "Edited " + f.localizedString(for: date, relativeTo: Date())
  }

  @objc private func loadThumbnail() {
    var image: NSImage?
    if url.pathExtension.lowercased() == "pdf" {
      if let page = PDFDocument(url: url)?.page(at: 0) {
        image = page.thumbnail(of: NSSize(width: 228, height: 280), for: .cropBox)
      }
    } else {
      image = NSImage(contentsOf: url)
    }
    if let image {
      FileCard.cache[url] = image
      thumb.image = image
    }
  }

  override func mouseDown(with event: NSEvent) {
    if event.clickCount >= 1 && !event.modifierFlags.contains(.control) { onOpen?(url) }
    else { super.mouseDown(with: event) }
  }
  override func accessibilityPerformPress() -> Bool { onOpen?(url); return true }

  override func menu(for event: NSEvent) -> NSMenu? {
    let m = NSMenu()
    func add(_ t: String, _ sel: Selector) { let i = NSMenuItem(title: t, action: sel, keyEquivalent: ""); i.target = self; m.addItem(i) }
    add("Open", #selector(menuOpen))
    add(isFavorite ? "Remove from Favorites" : "Add to Favorites", #selector(menuFavorite))
    add("Show in Finder", #selector(menuReveal))
    m.addItem(.separator())
    add("Remove from Recents", #selector(menuRemove))
    return m
  }
  @objc private func menuOpen() { onOpen?(url) }
  @objc private func menuFavorite() { onToggleFavorite?(url) }
  @objc private func menuReveal() { NSWorkspace.shared.activateFileViewerSelecting([url]) }
  @objc private func menuRemove() { onRemove?(url) }
}

// MARK: - Flow layout

/// Lays out equal-size children left-to-right, wrapping to new rows.
@MainActor
final class FlowView: NSView {
  private let itemSize: NSSize
  private let spacing: CGFloat
  private var heightConstraint: NSLayoutConstraint!
  override var isFlipped: Bool { true }

  init(itemSize: NSSize, spacing: CGFloat) {
    self.itemSize = itemSize
    self.spacing = spacing
    super.init(frame: .zero)
    heightConstraint = heightAnchor.constraint(equalToConstant: itemSize.height)
    heightConstraint.isActive = true
  }
  required init?(coder: NSCoder) { fatalError() }

  override func layout() {
    super.layout()
    let perRow = max(1, Int((bounds.width + spacing) / (itemSize.width + spacing)))
    for (i, v) in subviews.enumerated() {
      let row = i / perRow, col = i % perRow
      v.frame = NSRect(x: CGFloat(col) * (itemSize.width + spacing),
                       y: CGFloat(row) * (itemSize.height + spacing),
                       width: itemSize.width, height: itemSize.height)
    }
    let rows = (subviews.count + perRow - 1) / perRow
    let h = CGFloat(rows) * itemSize.height + CGFloat(max(0, rows - 1)) * spacing
    if abs(heightConstraint.constant - h) > 0.5 { heightConstraint.constant = h }
  }
}
