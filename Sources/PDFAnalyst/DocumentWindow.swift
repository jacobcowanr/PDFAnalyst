import AppKit
import PDFKit

private extension NSToolbarItem.Identifier {
  static let paZoom = NSToolbarItem.Identifier("PDFAnalyst.zoom")
  static let paRotate = NSToolbarItem.Identifier("PDFAnalyst.rotate")
  static let paAnnotate = NSToolbarItem.Identifier("PDFAnalyst.annotate")
  static let paSearch = NSToolbarItem.Identifier("PDFAnalyst.search")
}

/// The single main window: unified toolbar, native sidebar, document tabs, and an empty state.
@MainActor
final class DocumentWindow: NSWindowController, NSToolbarDelegate {

  let sidebar = SidebarController()
  private let splitVC = NSSplitViewController()
  private var sidebarItem: NSSplitViewItem!
  private let contentVC = NSViewController()
  private let tabView = NSTabView()
  private let tabStrip = TabStripView()
  private let homeView = HomeView()
  private(set) var tabs: [PDFTabController] = []
  /// True while the Home tab is in front.
  private(set) var showingHome = true
  private var sidebarCollapsedBeforeHome = false
  /// Run against the next document that opens (used by Home tool cards).
  var afterNextOpen: ((PDFTabController) -> Void)?

  // toolbar controls we keep in sync
  private let zoomSegments = NSSegmentedControl()
  private let zoomPopup = NSPopUpButton(frame: .zero, pullsDown: true)
  private let rotateSegments = NSSegmentedControl()
  private let annotateButton = NSButton()
  private var searchItem: NSSearchToolbarItem?

  init(delegate: AppDelegate) {
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 1180, height: 780),
      styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
      backing: .buffered,
      defer: false)
    window.title = "PDF Analyst"
    window.minSize = NSSize(width: 720, height: 480)
    window.delegate = delegate
    window.tabbingMode = .disallowed   // documents are tabbed inside the window
    // Cream / red / white house style: pin the light appearance and warm the chrome.
    window.appearance = NSAppearance(named: .aqua)
    window.backgroundColor = Brand.topGlossMid   // shows through the transparent titlebar
    super.init(window: window)
    buildUI()
    window.setFrameAutosaveName("PDFAnalystMainWindow")
    if !window.setFrameUsingName("PDFAnalystMainWindow") { window.center() }
    window.registerForDraggedTypes([.fileURL])

    let nc = NotificationCenter.default
    nc.addObserver(self, selector: #selector(pdfViewChanged(_:)), name: .PDFViewScaleChanged, object: nil)
    nc.addObserver(self, selector: #selector(pdfViewChanged(_:)), name: .PDFViewPageChanged, object: nil)
    updateChrome()
    // `open -a "PDF Analyst" --args -PAStartSection tools` opens straight to a Home section (used for screenshots).
    if let start = UserDefaults.standard.string(forKey: "PAStartSection"),
       let section = HomeSection.allCases.first(where: { $0.title.lowercased() == start.lowercased() }) {
      homeView.show(section)
    }
  }

  required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

  var recentMenu: NSMenu {
    (NSApp.delegate as? AppDelegate)?.recentMenu() ?? NSMenu()
  }

  var tabCount: Int { tabs.count }

  var activeTab: PDFTabController? {
    guard !showingHome, let item = tabView.selectedTabViewItem else { return nil }
    return item.viewController as? PDFTabController
  }

  // MARK: - UI

  private func buildUI() {
    guard let window else { return }

    // Content: tab strip on top, documents below, empty state when nothing is open.
    let content = NSView()
    content.wantsLayer = true
    content.layer?.backgroundColor = Brand.creamDeep.cgColor
    contentVC.view = content

    tabStrip.translatesAutoresizingMaskIntoConstraints = false
    tabStrip.onHome = { [weak self] in self?.showHome() }
    tabStrip.onNew = { [weak self] in self?.openFile() }
    tabStrip.onSelect = { [weak self] i in self?.selectTab(at: i) }
    tabStrip.onClose = { [weak self] i in
      guard let self, i < self.tabs.count else { return }
      self.closeTab(self.tabs[i])
    }
    tabView.translatesAutoresizingMaskIntoConstraints = false
    tabView.tabViewType = .noTabsNoBorder
    tabView.drawsBackground = false
    homeView.translatesAutoresizingMaskIntoConstraints = false
    homeView.onOpen = { [weak self] in self?.openFile() }
    homeView.onOpenURL = { url in (NSApp.delegate as? AppDelegate)?.open(url: url) }
    homeView.onTool = { [weak self] tool in self?.runHomeTool(tool) }
    homeView.onRunTool = { [weak self] tool in self?.runTool(tool) }
    homeView.onToggleFavorite = { url in (NSApp.delegate as? AppDelegate)?.toggleFavorite(url) }
    homeView.onRemoveRecent = { url in (NSApp.delegate as? AppDelegate)?.removeRecent(url) }

    content.addSubview(tabStrip)
    content.addSubview(tabView)
    content.addSubview(homeView)
    NSLayoutConstraint.activate([
      tabStrip.leadingAnchor.constraint(equalTo: content.leadingAnchor),
      tabStrip.trailingAnchor.constraint(equalTo: content.trailingAnchor),
      tabStrip.topAnchor.constraint(equalTo: content.safeAreaLayoutGuide.topAnchor),
      tabStrip.heightAnchor.constraint(equalToConstant: TabStripView.height),

      tabView.leadingAnchor.constraint(equalTo: content.leadingAnchor),
      tabView.trailingAnchor.constraint(equalTo: content.trailingAnchor),
      tabView.topAnchor.constraint(equalTo: tabStrip.bottomAnchor),
      tabView.bottomAnchor.constraint(equalTo: content.bottomAnchor),

      homeView.leadingAnchor.constraint(equalTo: content.leadingAnchor),
      homeView.trailingAnchor.constraint(equalTo: content.trailingAnchor),
      homeView.topAnchor.constraint(equalTo: tabStrip.bottomAnchor),
      homeView.bottomAnchor.constraint(equalTo: content.bottomAnchor),
    ])

    // Native sidebar (translucent material, collapsible, toolbar toggle).
    sidebarItem = NSSplitViewItem(sidebarWithViewController: sidebar)
    sidebarItem.minimumThickness = 200
    sidebarItem.maximumThickness = 360
    sidebarItem.canCollapse = true
    sidebar.onRequestSearchFocus = { [weak self] in self?.focusSearchField() }
    let contentItem = NSSplitViewItem(viewController: contentVC)
    contentItem.minimumThickness = 420
    splitVC.addSplitViewItem(sidebarItem)
    splitVC.addSplitViewItem(contentItem)
    splitVC.splitView.autosaveName = "PDFAnalystSplitView"
    window.contentViewController = splitVC
    window.setContentSize(NSSize(width: 1180, height: 780))

    // Unified toolbar.
    let toolbar = NSToolbar(identifier: "PDFAnalystToolbar")
    toolbar.delegate = self
    toolbar.displayMode = .iconOnly
    toolbar.allowsUserCustomization = false
    window.toolbar = toolbar
    window.toolbarStyle = .unified
    window.titlebarAppearsTransparent = true   // let the cream show through the titlebar
    window.titlebarSeparatorStyle = .none

    configureToolbarControls()
    // Titlebar sits on chrome: render its title and toolbar controls light-on-dark.
    if let titlebarView = window.standardWindowButton(.closeButton)?.superview,
       let titlebarContainer = titlebarView.superview {
      titlebarContainer.appearance = Brand.chromeAppearance
      // The unified toolbar paints its own material; cover it with a flat chrome fill.
      func hideMaterials(_ v: NSView) {
        for sub in v.subviews {
          if let fx = sub as? NSVisualEffectView { fx.isHidden = true }
          hideMaterials(sub)
        }
      }
      hideMaterials(titlebarContainer)
      let fill = GlossView(top: Brand.topGlossTop, bottom: Brand.topGlossMid)
      fill.frame = titlebarView.bounds
      fill.autoresizingMask = [.width, .height]
      titlebarView.addSubview(fill, positioned: .below, relativeTo: nil)
    }

    // Start on Home with the document sidebar tucked away.
    sidebarCollapsedBeforeHome = false
    sidebarItem.isCollapsed = true
  }

  private func configureToolbarControls() {
    // Zoom out / in
    zoomSegments.segmentCount = 2
    zoomSegments.trackingMode = .momentary
    zoomSegments.setImage(Brand.symbol("minus.magnifyingglass", "Zoom Out", pointSize: 13), forSegment: 0)
    zoomSegments.setImage(Brand.symbol("plus.magnifyingglass", "Zoom In", pointSize: 13), forSegment: 1)
    zoomSegments.setToolTip("Zoom Out (⌘−)", forSegment: 0)
    zoomSegments.setToolTip("Zoom In (⌘=)", forSegment: 1)
    zoomSegments.target = self
    zoomSegments.action = #selector(zoomSegmentPressed(_:))
    zoomSegments.setAccessibilityLabel("Zoom")

    // Zoom presets: shows the current %, lists fit modes and 50–200%.
    zoomPopup.bezelStyle = .texturedRounded
    zoomPopup.font = .monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
    zoomPopup.toolTip = "Zoom presets"
    zoomPopup.setAccessibilityLabel("Zoom level")
    let menu = zoomPopup.menu!
    menu.removeAllItems()
    menu.addItem(withTitle: "100%", action: nil, keyEquivalent: "")      // title slot for pull-down
    func add(_ title: String, _ tag: Int) {
      let mi = NSMenuItem(title: title, action: #selector(zoomPresetChosen(_:)), keyEquivalent: "")
      mi.target = self; mi.tag = tag; menu.addItem(mi)
    }
    add("Actual Size", -1); add("Fit Page", -2); add("Fit Width", -3)
    menu.addItem(.separator())
    for pct in [50, 75, 100, 125, 150, 200] { add("\(pct)%", pct) }
    zoomPopup.translatesAutoresizingMaskIntoConstraints = false
    zoomPopup.widthAnchor.constraint(equalToConstant: 84).isActive = true

    // Rotate
    rotateSegments.segmentCount = 2
    rotateSegments.trackingMode = .momentary
    rotateSegments.setImage(Brand.symbol("rotate.left", "Rotate Left", pointSize: 13), forSegment: 0)
    rotateSegments.setImage(Brand.symbol("rotate.right", "Rotate Right", pointSize: 13), forSegment: 1)
    rotateSegments.setToolTip("Rotate Left (⌘L)", forSegment: 0)
    rotateSegments.setToolTip("Rotate Right (⌘R)", forSegment: 1)
    rotateSegments.target = self
    rotateSegments.action = #selector(rotateSegmentPressed(_:))
    rotateSegments.setAccessibilityLabel("Rotate page")

    // Annotate toggle — red tint when the markup bar is showing.
    annotateButton.bezelStyle = .texturedRounded
    annotateButton.setButtonType(.pushOnPushOff)
    annotateButton.image = Brand.symbol("pencil.tip.crop.circle", "Annotate", pointSize: 14)
    annotateButton.alternateImage = Brand.symbol("pencil.tip.crop.circle.fill", "Annotate", pointSize: 14)
    annotateButton.imagePosition = .imageOnly
    annotateButton.title = ""
    annotateButton.target = self
    annotateButton.action = #selector(toggleAnnotate)
    annotateButton.toolTip = "Show or hide the markup toolbar (⇧⌘A)"
    annotateButton.setAccessibilityLabel("Markup toolbar")
  }

  // MARK: NSToolbarDelegate

  func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
    [.toggleSidebar, .sidebarTrackingSeparator, .flexibleSpace, .paZoom, .paRotate, .space, .paAnnotate, .paSearch]
  }

  func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
    toolbarDefaultItemIdentifiers(toolbar)
  }

  func toolbar(_ toolbar: NSToolbar, itemForItemIdentifier id: NSToolbarItem.Identifier, willBeInsertedIntoToolbar flag: Bool) -> NSToolbarItem? {
    switch id {
    case .paZoom:
      let stack = NSStackView(views: [zoomSegments, zoomPopup])
      stack.spacing = 6
      let item = NSToolbarItem(itemIdentifier: id)
      item.view = stack
      item.label = "Zoom"
      item.toolTip = "Zoom"
      return item
    case .paRotate:
      let item = NSToolbarItem(itemIdentifier: id)
      item.view = rotateSegments
      item.label = "Rotate"
      return item
    case .paAnnotate:
      let item = NSToolbarItem(itemIdentifier: id)
      item.view = annotateButton
      item.label = "Markup"
      return item
    case .paSearch:
      let item = NSSearchToolbarItem(itemIdentifier: id)
      item.searchField.placeholderString = "Search"
      item.searchField.sendsWholeSearchString = false
      item.searchField.sendsSearchStringImmediately = false
      item.searchField.target = self
      item.searchField.action = #selector(searchFieldChanged(_:))
      item.searchField.setAccessibilityLabel("Search document")
      item.preferredWidthForSearchField = 200
      item.label = "Search"
      searchItem = item
      return item
    default:
      return nil
    }
  }

  // MARK: - chrome state

  /// Mirrors the active document into the title, subtitle, zoom label and toggles.
  func updateChrome() {
    guard let window else { return }
    let tab = activeTab
    let hasDoc = tab != nil
    homeView.isHidden = !showingHome
    tabView.isHidden = showingHome
    if showingHome { reloadHome() }

    if let tab {
      let name = tab.tabTitle
      window.title = name
      window.representedURL = tab.sourceURL
      if let page = tab.pdfView.currentPage {
        let idx = tab.document.index(for: page) + 1
        window.subtitle = "Page \(idx) of \(tab.document.pageCount)"
      } else {
        window.subtitle = "\(tab.document.pageCount) pages"
      }
      zoomPopup.item(at: 0)?.title = "\(Int((tab.pdfView.scaleFactor * 100).rounded()))%"
      annotateButton.state = tab.isAnnotationBarVisible ? .on : .off
      annotateButton.contentTintColor = tab.isAnnotationBarVisible ? Brand.red : nil
    } else {
      window.title = showingHome ? "Home" : "PDF Analyst"
      window.subtitle = ""
      window.representedURL = nil
      zoomPopup.item(at: 0)?.title = "—"
      annotateButton.state = .off
      annotateButton.contentTintColor = nil
    }
    zoomPopup.synchronizeTitleAndSelectedItem()
    for c in [zoomSegments, zoomPopup, rotateSegments, annotateButton] as [NSControl] { c.isEnabled = hasDoc }

    // Tab bar is always visible: Home tab, one tab per document, and +.
    tabStrip.reload(titles: tabs.map { $0.tabTitle },
                    selected: tab.flatMap { t in tabs.firstIndex { $0 === t } } ?? -1,
                    homeSelected: showingHome)
  }

  func reloadHome() {
    let app = NSApp.delegate as? AppDelegate
    homeView.reload(recents: app?.recentFiles ?? [], favorites: app?.favoriteFiles ?? [])
  }

  // MARK: - home

  func showTools() {
    showHome()
    homeView.show(.tools)
  }

  func showHome() {
    guard !showingHome else { updateChrome(); return }
    showingHome = true
    sidebarCollapsedBeforeHome = sidebarItem.isCollapsed
    sidebarItem.isCollapsed = true
    updateChrome()
  }

  private func leaveHome() {
    guard showingHome else { return }
    showingHome = false
    sidebarItem.isCollapsed = sidebarCollapsedBeforeHome
  }

  /// Home tool cards act on the most recent document, or ask for one first.
  private func runHomeTool(_ tool: HomeTool) {
    let action: (PDFTabController) -> Void = { [weak self] tab in
      switch tool {
      case .annotate: tab.activateTool(.select)
      case .highlight: tab.activateTool(.highlight)
      case .sign: tab.chooseSignature()
      case .fillForm: tab.openFormSheet()
      case .search: self?.showSidebar(.search); self?.focusSearchField()
      }
      self?.updateChrome()
    }
    withDocument(action)
  }

  /// Runs `action` on the document that was last in front, or asks for one first.
  func withDocument(_ action: @escaping (PDFTabController) -> Void) {
    if !tabs.isEmpty {
      // The document tab that was last in front (NSTabView keeps it selected behind Home).
      var index = tabs.count - 1
      if let item = tabView.selectedTabViewItem {
        let i = tabView.indexOfTabViewItem(item)
        if i >= 0 && i < tabs.count { index = i }
      }
      selectTab(at: index)
      action(tabs[index])
    } else {
      afterNextOpen = action
      openFile()
    }
  }

  @objc private func pdfViewChanged(_ note: Notification) {
    guard let view = note.object as? PDFView, view === activeTab?.pdfView else { return }
    updateChrome()
  }

  // MARK: - tabs

  func addTab(for document: PDFDocument, sourceURL: URL?, displayName: String? = nil) {
    // Re-opening a file that is already open just switches to it.
    if let sourceURL, let existing = tabs.firstIndex(where: { $0.sourceURL?.standardizedFileURL == sourceURL.standardizedFileURL }) {
      selectTab(at: existing)
      return
    }
    let tab = PDFTabController(document: document, sourceURL: sourceURL)
    tab.displayName = displayName
    tab.onChromeChange = { [weak self] in self?.updateChrome() }
    let item = NSTabViewItem(viewController: tab)
    item.label = tab.tabTitle
    tabView.addTabViewItem(item)
    tabs.append(tab)
    selectTab(at: tabs.count - 1)
    if let pending = afterNextOpen {
      afterNextOpen = nil
      pending(tab)
    }
  }

  func selectTab(at index: Int) {
    guard index >= 0, index < tabs.count else { return }
    leaveHome()
    tabView.selectTabViewItem(at: index)
    sidebar.attach(to: tabs[index])
    updateChrome()
  }

  func closeTab(_ tab: PDFTabController) {
    guard let idx = tabs.firstIndex(where: { $0 === tab }) else { return }
    tabView.removeTabViewItem(tabView.tabViewItem(at: idx))
    tabs.remove(at: idx)
    if tabs.isEmpty {
      sidebar.attach(to: nil)
      showHome()              // back to Home rather than closing the window
    } else if showingHome {
      updateChrome()
    } else {
      selectTab(at: min(idx, tabs.count - 1))
    }
  }

  @objc func closeActiveTab() {
    if let tab = activeTab { closeTab(tab) } else if !showingHome { showHome() } else { window?.performClose(nil) }
  }

  func selectNextTab(_ delta: Int) {
    // Cycle through Home (-1) and every document.
    let count = tabs.count + 1
    let cur = showingHome ? 0 : ((activeTab.flatMap { t in tabs.firstIndex { $0 === t } } ?? -1) + 1)
    let next = (cur + delta + count) % count
    if next == 0 { showHome() } else { selectTab(at: next - 1) }
  }

  // MARK: - sidebar & search

  func showSidebar(_ mode: SidebarMode) {
    if showingHome {
      guard !tabs.isEmpty else { return }
      selectTab(at: tabs.count - 1)
    }
    if sidebarItem.isCollapsed { sidebarItem.animator().isCollapsed = false }
    sidebar.setMode(mode)
  }

  func focusSearchField() {
    guard let searchItem else { return }
    searchItem.beginSearchInteraction()
  }

  @objc private func searchFieldChanged(_ sender: NSSearchField) {
    sidebar.performSearch(sender.stringValue)
    if !sender.stringValue.isEmpty { showSidebar(.search) }
  }

  // MARK: - toolbar actions

  @objc private func zoomSegmentPressed(_ sender: NSSegmentedControl) {
    if sender.selectedSegment == 0 { zoomOut() } else { zoomIn() }
  }

  @objc private func rotateSegmentPressed(_ sender: NSSegmentedControl) {
    if sender.selectedSegment == 0 { rotateLeft() } else { rotateRight() }
  }

  @objc private func zoomPresetChosen(_ sender: NSMenuItem) {
    switch sender.tag {
    case -1: actualSize()
    case -2: fitPage()
    case -3: fitWidth()
    default: activeTab?.setZoom(CGFloat(sender.tag) / 100)
    }
    updateChrome()
  }

  @objc func openFile() { (NSApp.delegate as? AppDelegate)?.openFile() }
  @objc func saveFile() { activeTab?.save() }
  @objc func saveFileAs() { activeTab?.saveAs() }
  @objc func zoomIn() { activeTab?.zoomIn() }
  @objc func zoomOut() { activeTab?.zoomOut() }
  @objc func actualSize() { activeTab?.actualSize() }
  @objc func fitPage() { activeTab?.fitPage() }
  @objc func fitWidth() { activeTab?.fitWidth() }
  @objc func rotateLeft() { activeTab?.rotateLeft() }
  @objc func rotateRight() { activeTab?.rotateRight() }
  @objc func toggleAnnotate() { activeTab?.toggleAnnotationToolbar(); updateChrome() }
}

// MARK: - Tab strip

/// Always-visible tab bar: a Home tab, one tab per document, then +.
/// Selected tab is white on cream with a thin red underline.
@MainActor
final class TabStripView: NSView {
  static let height: CGFloat = 36
  var onSelect: ((Int) -> Void)?
  var onClose: ((Int) -> Void)?
  var onHome: (() -> Void)?
  var onNew: (() -> Void)?
  private let stack = NSStackView()
  private var lastTitles: [String] = []
  private var lastSelected = -2
  private var lastHome = false
  private var built = false

  override init(frame: NSRect) {
    super.init(frame: frame)
    stack.orientation = .horizontal
    stack.alignment = .centerY
    stack.spacing = 4
    stack.translatesAutoresizingMaskIntoConstraints = false
    addSubview(stack)
    NSLayoutConstraint.activate([
      stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
      stack.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -8),
      stack.topAnchor.constraint(equalTo: topAnchor, constant: 4),
      stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -4),
    ])
    setAccessibilityRole(.tabGroup)
    setAccessibilityLabel("Open documents")
  }
  required init?(coder: NSCoder) { fatalError() }

  override func draw(_ dirtyRect: NSRect) {
    drawGloss(in: bounds, top: Brand.topGlossMid, bottom: Brand.topGlossBottom, sheenHeight: 0, highlight: false)
    Brand.chromeDivider.setFill()
    NSRect(x: 0, y: 0, width: bounds.width, height: 1).fill()
  }

  func reload(titles: [String], selected: Int, homeSelected: Bool) {
    guard !built || titles != lastTitles || selected != lastSelected || homeSelected != lastHome else { return }
    built = true
    lastTitles = titles
    lastSelected = selected
    lastHome = homeSelected
    stack.arrangedSubviews.forEach { $0.removeFromSuperview() }

    let home = TabChip(title: "Home", index: -1, selected: homeSelected, isHome: true)
    home.onSelect = { [weak self] _ in self?.onHome?() }
    stack.addArrangedSubview(home)

    for (i, t) in titles.enumerated() {
      let chip = TabChip(title: t, index: i, selected: !homeSelected && i == selected, isHome: false)
      chip.onSelect = { [weak self] idx in self?.onSelect?(idx) }
      chip.onClose = { [weak self] idx in self?.onClose?(idx) }
      stack.addArrangedSubview(chip)
    }

    let plus = NSButton(image: Brand.symbol("plus", "Open a file", pointSize: 12, weight: .medium) ?? NSImage(),
                        target: self, action: #selector(newPressed))
    plus.isBordered = false
    plus.contentTintColor = Brand.chromeTextSecondary
    plus.toolTip = "Open a file (⌘O)"
    plus.setAccessibilityLabel("Open a file")
    plus.translatesAutoresizingMaskIntoConstraints = false
    plus.widthAnchor.constraint(equalToConstant: 28).isActive = true
    stack.addArrangedSubview(plus)
  }

  @objc private func newPressed() { onNew?() }
}

@MainActor
final class TabChip: NSView {
  let index: Int
  let isSelectedTab: Bool
  let isHome: Bool
  var onSelect: ((Int) -> Void)?
  var onClose: ((Int) -> Void)?
  private let label = NSTextField(labelWithString: "")
  private let closeButton = NSButton()
  private var hovering = false { didSet { needsDisplay = true; updateClose() } }

  init(title: String, index: Int, selected: Bool, isHome: Bool) {
    self.index = index
    self.isSelectedTab = selected
    self.isHome = isHome
    super.init(frame: .zero)
    translatesAutoresizingMaskIntoConstraints = false

    let icon = NSImageView(image: Brand.symbol(isHome ? (selected ? "house.fill" : "house") : "doc.text",
                                               isHome ? "Home" : "Document", pointSize: 12) ?? NSImage())
    icon.contentTintColor = selected ? Brand.red : Brand.chromeTextSecondary
    icon.translatesAutoresizingMaskIntoConstraints = false
    addSubview(icon)

    label.stringValue = title
    label.font = .systemFont(ofSize: 12, weight: selected ? .semibold : .regular)
    label.textColor = selected ? Brand.ink : Brand.chromeTextSecondary
    label.lineBreakMode = .byTruncatingMiddle
    label.translatesAutoresizingMaskIntoConstraints = false
    label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
    addSubview(label)

    NSLayoutConstraint.activate([
      icon.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10),
      icon.centerYAnchor.constraint(equalTo: centerYAnchor),
      label.leadingAnchor.constraint(equalTo: icon.trailingAnchor, constant: 6),
      label.centerYAnchor.constraint(equalTo: centerYAnchor),
      heightAnchor.constraint(equalToConstant: 28),
    ])

    if isHome {
      label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12).isActive = true
    } else {
      closeButton.image = Brand.symbol("xmark", "Close tab", pointSize: 9, weight: .semibold)
      closeButton.imagePosition = .imageOnly
      closeButton.isBordered = false
      closeButton.contentTintColor = selected ? Brand.inkSecondary : Brand.chromeTextSecondary
      closeButton.target = self
      closeButton.action = #selector(closePressed)
      closeButton.toolTip = "Close Tab (⌘W)"
      closeButton.setAccessibilityLabel("Close \(title)")
      closeButton.translatesAutoresizingMaskIntoConstraints = false
      addSubview(closeButton)
      NSLayoutConstraint.activate([
        closeButton.leadingAnchor.constraint(equalTo: label.trailingAnchor, constant: 6),
        closeButton.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
        closeButton.centerYAnchor.constraint(equalTo: centerYAnchor),
        closeButton.widthAnchor.constraint(equalToConstant: 16),
        closeButton.heightAnchor.constraint(equalToConstant: 16),
        widthAnchor.constraint(lessThanOrEqualToConstant: 230),
        widthAnchor.constraint(greaterThanOrEqualToConstant: 90),
      ])
      let preferred = widthAnchor.constraint(equalToConstant: 200)
      preferred.priority = .defaultLow
      preferred.isActive = true
    }
    toolTip = title
    setAccessibilityElement(true)
    setAccessibilityRole(.radioButton)
    setAccessibilityLabel(title)
    setAccessibilityValue(selected ? 1 : 0)
    updateClose()
  }
  required init?(coder: NSCoder) { fatalError() }

  private func updateClose() { closeButton.alphaValue = (hovering || isSelectedTab) ? 1 : 0 }

  override func updateTrackingAreas() {
    super.updateTrackingAreas()
    for area in trackingAreas { removeTrackingArea(area) }
    addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect],
                                   owner: self, userInfo: nil))
  }
  override func mouseEntered(with event: NSEvent) { hovering = true }
  override func mouseExited(with event: NSEvent) { hovering = false }
  override func mouseDown(with event: NSEvent) { onSelect?(index) }
  override func otherMouseDown(with event: NSEvent) { if event.buttonNumber == 2, !isHome { onClose?(index) } } // middle-click
  override func accessibilityPerformPress() -> Bool { onSelect?(index); return true }
  @objc private func closePressed() { onClose?(index) }

  override func draw(_ dirtyRect: NSRect) {
    let path = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 7, yRadius: 7)
    if isSelectedTab {
      Brand.card.setFill(); path.fill()
      Brand.cardBorder.setStroke(); path.lineWidth = 1; path.stroke()
      Brand.red.setFill()
      NSBezierPath(roundedRect: NSRect(x: bounds.midX - 12, y: bounds.minY + 1.5, width: 24, height: 2), xRadius: 1, yRadius: 1).fill()
    } else if hovering {
      Brand.chromeHover.setFill(); path.fill()
    }
  }
}
