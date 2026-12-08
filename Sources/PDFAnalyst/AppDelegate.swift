import AppKit
import PDFKit
import UniformTypeIdentifiers

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate, NSDraggingDestination, NSMenuDelegate, NSMenuItemValidation {

  @MainActor
  private var window: DocumentWindow?

  @MainActor
  private var recentURLs: [URL] = []
  private let maxRecent = 15
  private let recentKey = "PDFAnalyst.RecentFiles"
  private let recentFilesMenu = NSMenu(title: "Open Recent")
  /// Files opened via Finder before the window existed.
  private var pendingOpenURLs: [URL] = []

  var recentFiles: [URL] { recentURLs }

  private let favoritesKey = "PDFAnalyst.FavoriteFiles"
  private var favoriteURLs: [URL] = []
  var favoriteFiles: [URL] { favoriteURLs }

  func isFavorite(_ url: URL) -> Bool {
    favoriteURLs.contains { $0.standardizedFileURL == url.standardizedFileURL }
  }

  func toggleFavorite(_ url: URL) {
    if isFavorite(url) {
      favoriteURLs.removeAll { $0.standardizedFileURL == url.standardizedFileURL }
    } else {
      favoriteURLs.insert(url, at: 0)
    }
    UserDefaults.standard.set(favoriteURLs.map { $0.absoluteString }, forKey: favoritesKey)
    window?.updateChrome()
  }

  func removeRecent(_ url: URL) {
    recentURLs.removeAll { $0.standardizedFileURL == url.standardizedFileURL }
    saveRecents()
    refreshRecentMenu(recentFilesMenu)
    window?.updateChrome()
  }

  // MARK: - lifecycle

  func applicationDidFinishLaunching(_ notification: Notification) {
    loadRecents()
    buildMenu()
    openWindow()
    // Files handed over by Finder ("Open With", double-click) open straight away;
    // otherwise the window shows its empty state with Open… and recent files.
    let pending = pendingOpenURLs
    pendingOpenURLs = []
    for url in pending { open(url: url) }
  }

  func application(_ application: NSApplication, open urls: [URL]) {
    guard window != nil else { pendingOpenURLs.append(contentsOf: urls); return }
    for url in urls { open(url: url) }
  }

  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
    if !flag { openWindow() }
    return true
  }

  func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    return false
  }

  // MARK: - windows

  func openWindow() {
    if let existing = window {
      existing.window?.makeKeyAndOrderFront(nil)
      return
    }
    let win = DocumentWindow(delegate: self)
    self.window = win
    win.window?.makeKeyAndOrderFront(nil)
  }

  func addTab(for document: PDFDocument, sourceURL: URL?) {
    window?.addTab(for: document, sourceURL: sourceURL)
    if let sourceURL {
      addRecent(sourceURL)
    }
  }

  func closeTab(_ tab: PDFTabController) {
    window?.closeTab(tab)
  }

  // MARK: - menu

  private func buildMenu() {
    let main = NSMenu(title: "PDF Analyst")
    main.addItem(createAppMenu())
    main.addItem(createFileMenu())
    main.addItem(createEditMenu())
    main.addItem(createViewMenu())
    main.addItem(createToolsMenu())
    main.addItem(createWindowMenu())
    main.addItem(createHelpMenu())
    NSApplication.shared.mainMenu = main
  }

  private func title(_ s: String) -> String { s }

  /// The application menu (first menu, shown under the app's name).
  private func createAppMenu() -> NSMenuItem {
    let menu = NSMenu(title: "PDF Analyst")
    menu.addItem(item(title: "About PDF Analyst", keyEquivalent: "", action: #selector(showAbout)))
    menu.addItem(.separator())
    menu.addItem(item(title: "Settings…", keyEquivalent: ",", modifiers: [.command], action: #selector(showSettings)))
    menu.addItem(.separator())
    let services = NSMenuItem(title: "Services", action: nil, keyEquivalent: "")
    let servicesMenu = NSMenu(title: "Services")
    services.submenu = servicesMenu
    NSApp.servicesMenu = servicesMenu
    menu.addItem(services)
    menu.addItem(.separator())
    menu.addItem(item(title: "Hide PDF Analyst", keyEquivalent: "h", modifiers: [.command], action: #selector(NSApplication.hide(_:))))
    menu.addItem(item(title: "Hide Others", keyEquivalent: "h", modifiers: [.command, .option], action: #selector(NSApplication.hideOtherApplications(_:))))
    menu.addItem(item(title: "Show All", keyEquivalent: "", action: #selector(NSApplication.unhideAllApplications(_:))))
    menu.addItem(.separator())
    menu.addItem(item(title: "Quit PDF Analyst", keyEquivalent: "q", modifiers: [.command], action: #selector(quit)))
    let mi = NSMenuItem(title: "PDF Analyst", action: nil, keyEquivalent: "")
    mi.submenu = menu
    return mi
  }

  private func createFileMenu() -> NSMenuItem {
    let menu = NSMenu(title: "File")
    menu.addItem(item(title: "New", keyEquivalent: "n", modifiers: [.command], action: #selector(newFile)))
    menu.addItem(item(title: "Open…", keyEquivalent: "o", modifiers: [.command], action: #selector(openFile)))
    let recent = NSMenuItem(title: "Open Recent", action: nil, keyEquivalent: "")
    recentFilesMenu.delegate = self
    recent.submenu = recentFilesMenu
    refreshRecentMenu(recentFilesMenu)
    menu.addItem(recent)
    menu.addItem(.separator())
    menu.addItem(item(title: "Close Tab", keyEquivalent: "w", modifiers: [.command], action: #selector(closeActiveTabMenu(_:))))
    menu.addItem(item(title: "Save", keyEquivalent: "s", modifiers: [.command], action: #selector(saveFile)))
    menu.addItem(item(title: "Save As…", keyEquivalent: "s", modifiers: [.command, .shift], action: #selector(saveFileAs)))
    let mi = NSMenuItem(title: "File", action: nil, keyEquivalent: "")
    mi.submenu = menu
    return mi
  }

  private func createEditMenu() -> NSMenuItem {
    let menu = NSMenu(title: "Edit")
    menu.addItem(item(title: "Undo", keyEquivalent: "z", modifiers: [.command], action: Selector(("undo:"))))
    menu.addItem(item(title: "Redo", keyEquivalent: "z", modifiers: [.command, .shift], action: Selector(("redo:"))))
    menu.addItem(.separator())
    menu.addItem(item(title: "Cut", keyEquivalent: "x", modifiers: [.command], action: Selector(("cut:"))))
    menu.addItem(item(title: "Copy", keyEquivalent: "c", modifiers: [.command], action: Selector(("copy:"))))
    menu.addItem(item(title: "Paste", keyEquivalent: "v", modifiers: [.command], action: Selector(("paste:"))))
    menu.addItem(item(title: "Select All", keyEquivalent: "a", modifiers: [.command], action: Selector(("selectAll:"))))
    menu.addItem(.separator())
    menu.addItem(item(title: "Find…", keyEquivalent: "f", modifiers: [.command], action: #selector(findInDocument)))
    let mi = NSMenuItem(title: "Edit", action: nil, keyEquivalent: "")
    mi.submenu = menu
    return mi
  }

  private func createViewMenu() -> NSMenuItem {
    let menu = NSMenu(title: "View")
    menu.addItem(item(title: "Zoom In", keyEquivalent: "=", modifiers: [.command], action: #selector(zoomIn)))
    menu.addItem(item(title: "Zoom Out", keyEquivalent: "-", modifiers: [.command], action: #selector(zoomOut)))
    menu.addItem(item(title: "Actual Size", keyEquivalent: "0", modifiers: [.command], action: #selector(actualSize)))
    menu.addItem(item(title: "Fit Page", keyEquivalent: "1", modifiers: [.command], action: #selector(fitPage)))
    menu.addItem(item(title: "Fit Width", keyEquivalent: "2", modifiers: [.command], action: #selector(fitWidth)))
    menu.addItem(.separator())
    menu.addItem(item(title: "Rotate Left", keyEquivalent: "l", modifiers: [.command], action: #selector(rotateLeft)))
    menu.addItem(item(title: "Rotate Right", keyEquivalent: "r", modifiers: [.command], action: #selector(rotateRight)))
    menu.addItem(.separator())
    menu.addItem(item(title: "Show Sidebar", keyEquivalent: "s", modifiers: [.command, .control], action: #selector(NSSplitViewController.toggleSidebar(_:))))
    menu.addItem(item(title: "Sidebar: Thumbnails", keyEquivalent: "t", modifiers: [.command, .control], action: #selector(showThumbnails)))
    menu.addItem(item(title: "Sidebar: Outline", keyEquivalent: "o", modifiers: [.command, .option], action: #selector(showOutline)))
    menu.addItem(item(title: "Sidebar: Search", keyEquivalent: "f", modifiers: [.command, .option, .control], action: #selector(showSearch)))
    menu.addItem(.separator())
    menu.addItem(item(title: "Show Markup Toolbar", keyEquivalent: "a", modifiers: [.command, .shift], action: #selector(toggleAnnotationToolbar)))
    menu.addItem(item(title: "Show AI Assistant", keyEquivalent: "i", modifiers: [.command, .option], action: #selector(toggleAssistant)))
    let mi = NSMenuItem(title: "View", action: nil, keyEquivalent: "")
    mi.submenu = menu
    return mi
  }

  private func createToolsMenu() -> NSMenuItem {
    let menu = NSMenu(title: "Tools")
    menu.addItem(item(title: "All Tools", keyEquivalent: "t", modifiers: [.command, .shift], action: #selector(showAllTools)))
    for group in ToolKind.Group.allCases {
      let ready = ToolKind.tools(in: group).filter(\.isReady)
      guard !ready.isEmpty else { continue }
      menu.addItem(.separator())
      let header = NSMenuItem(title: group.rawValue, action: nil, keyEquivalent: "")
      header.isEnabled = false
      menu.addItem(header)
      for tool in ready {
        let mi = item(title: tool.title + ([.annotate, .sign, .comment, .draw, .edit, .measure, .redline, .createForm, .assistant].contains(tool) ? "" : "…"),
                      keyEquivalent: "", modifiers: [], action: #selector(runToolMenu(_:)))
        mi.tag = ToolKind.allCases.firstIndex(of: tool) ?? 0
        mi.image = NSImage(systemSymbolName: tool.symbol, accessibilityDescription: nil)
        menu.addItem(mi)
      }
    }
    let mi = NSMenuItem(title: "Tools", action: nil, keyEquivalent: "")
    mi.submenu = menu
    return mi
  }

  @objc private func showAllTools() { openWindow(); window?.showTools() }
  @objc private func runToolMenu(_ sender: NSMenuItem) {
    guard sender.tag >= 0, sender.tag < ToolKind.allCases.count else { return }
    openWindow()
    window?.runTool(ToolKind.allCases[sender.tag])
  }

  private func createWindowMenu() -> NSMenuItem {
    let menu = NSMenu(title: "Window")
    menu.addItem(item(title: "Minimize", keyEquivalent: "m", modifiers: [.command], action: Selector(("performMiniaturize:"))))
    menu.addItem(item(title: "Zoom", keyEquivalent: "", modifiers: [], action: Selector(("performZoom:"))))
    menu.addItem(.separator())
    menu.addItem(item(title: "Home", keyEquivalent: "h", modifiers: [.command, .shift], action: #selector(goHome)))
    menu.addItem(item(title: "Show Previous Tab", keyEquivalent: "\t", modifiers: [.control, .shift], action: #selector(previousTab)))
    menu.addItem(item(title: "Show Next Tab", keyEquivalent: "\t", modifiers: [.control], action: #selector(nextTab)))
    menu.addItem(.separator())
    menu.addItem(item(title: "Bring All to Front", keyEquivalent: "", modifiers: [], action: Selector(("arrangeInFront:"))))
    NSApp.windowsMenu = menu
    let mi = NSMenuItem(title: "Window", action: nil, keyEquivalent: "")
    mi.submenu = menu
    return mi
  }

  private func createHelpMenu() -> NSMenuItem {
    let menu = NSMenu(title: "Help")
    menu.addItem(item(title: "About PDF Analyst", keyEquivalent: "", modifiers: [], action: #selector(showAbout)))
    NSApp.helpMenu = menu
    let mi = NSMenuItem(title: "Help", action: nil, keyEquivalent: "")
    mi.submenu = menu
    return mi
  }

  @objc private func newFile() { presentOpenPanel() }
  @objc func openFile() { presentOpenPanel() }
  @objc private func saveFile() { window?.activeTab?.save() }
  @objc private func toggleAssistant() { window?.activeTab?.toggleAssistant() }
  @objc private func showSettings() { AISettingsWindowController.show() }
  @objc private func saveFileAs() { window?.activeTab?.saveAs() }
  @objc private func quit() { NSApplication.shared.terminate(nil) }
  @objc private func zoomIn() { window?.activeTab?.zoomIn() }
  @objc private func zoomOut() { window?.activeTab?.zoomOut() }
  @objc private func actualSize() { window?.activeTab?.actualSize() }
  @objc private func fitPage() { window?.activeTab?.fitPage() }
  @objc private func fitWidth() { window?.activeTab?.fitWidth() }
  @objc private func rotateLeft() { window?.activeTab?.rotateLeft() }
  @objc private func rotateRight() { window?.activeTab?.rotateRight() }
  @objc private func showThumbnails() { window?.showSidebar(.thumbnails) }
  @objc private func showOutline() { window?.showSidebar(.outline) }
  @objc private func showSearch() { window?.showSidebar(.search); window?.focusSearchField() }
  @objc private func findInDocument() { window?.showSidebar(.search); window?.focusSearchField() }
  @objc private func toggleAnnotationToolbar() { window?.toggleAnnotate() }
  @objc private func closeActiveTabMenu(_ sender: Any?) { window?.closeActiveTab() }
  @objc private func goHome() { openWindow(); window?.showHome() }
  @objc private func nextTab() { window?.selectNextTab(1) }
  @objc private func previousTab() { window?.selectNextTab(-1) }
  @objc private func showAbout() {
    NSApp.orderFrontStandardAboutPanel(options: [
      .applicationName: "PDF Analyst",
      .credits: NSAttributedString(
        string: "A clean-room Swift and PDFKit PDF viewer and annotator.",
        attributes: [.font: NSFont.systemFont(ofSize: 11), .foregroundColor: NSColor.secondaryLabelColor]),
    ])
  }

  // MARK: - menu validation

  private static let documentActions: Set<Selector> = [
    #selector(saveFile), #selector(saveFileAs), #selector(zoomIn), #selector(zoomOut),
    #selector(actualSize), #selector(fitPage), #selector(fitWidth), #selector(rotateLeft),
    #selector(rotateRight), #selector(toggleAnnotationToolbar), #selector(toggleAssistant),
  ]

  func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
    guard let action = menuItem.action else { return true }
    let hasDoc = window?.activeTab != nil
    if action == #selector(toggleAnnotationToolbar) {
      menuItem.title = (window?.activeTab?.isAnnotationBarVisible ?? false) ? "Hide Markup Toolbar" : "Show Markup Toolbar"
    }
    if action == #selector(toggleAssistant) {
      menuItem.title = (window?.activeTab?.isAssistantVisible ?? false) ? "Hide AI Assistant" : "Show AI Assistant"
    }
    if Self.documentActions.contains(action) { return hasDoc }
    if action == #selector(nextTab) || action == #selector(previousTab) { return (window?.tabCount ?? 0) >= 1 }
    return true
  }

  // MARK: - open panel

  private func presentOpenPanel() {
    openWindow()
    let panel = NSOpenPanel()
    panel.allowedContentTypes = [.pdf, .png, .jpeg, .tiff]
    panel.allowsMultipleSelection = true
    panel.canChooseDirectories = false
    panel.begin { [weak self] response in
      guard response == .OK else { return }
      for url in panel.urls {
        self?.open(url: url)
      }
    }
  }

  func open(url: URL) {
    guard url.isFileURL else { return }
    openWindow()
    guard let doc = PDFDocument(url: url) else {
      let alert = NSAlert().withMessage("Couldn’t open “\(url.lastPathComponent)”")
      alert.alertStyle = .warning
      alert.informativeText = "The file may be damaged, or it isn’t a PDF."
      if let w = window?.window { alert.beginSheetModal(for: w, completionHandler: nil) } else { alert.runModal() }
      return
    }
    if doc.isLocked {
      askPassword(for: doc, name: url.lastPathComponent) { [weak self] in
        self?.window?.addTab(for: doc, sourceURL: url)
        self?.addRecent(url)
      }
      return
    }
    window?.addTab(for: doc, sourceURL: url)
    addRecent(url)
  }

  /// Prompts until the document unlocks or the user cancels.
  private func askPassword(for doc: PDFDocument, name: String, wrong: Bool = false, then: @escaping () -> Void) {
    let a = NSAlert()
    a.messageText = "“\(name)” is password-protected"
    a.informativeText = wrong ? "That password didn’t work. Try again." : "Enter the password to open it."
    a.addButton(withTitle: "Open")
    a.addButton(withTitle: "Cancel")
    let field = NSSecureTextField(frame: NSRect(x: 0, y: 0, width: 240, height: 24))
    a.accessoryView = field
    a.window.initialFirstResponder = field
    let handle: (NSApplication.ModalResponse) -> Void = { [weak self] r in
      guard r == .alertFirstButtonReturn else { return }
      if doc.unlock(withPassword: field.stringValue) { then() }
      else { self?.askPassword(for: doc, name: name, wrong: true, then: then) }
    }
    if let w = window?.window { a.beginSheetModal(for: w, completionHandler: handle) } else { handle(a.runModal()) }
  }

  // MARK: - recents

  private func loadRecents() {
    let favs = UserDefaults.standard.array(forKey: favoritesKey) as? [String] ?? []
    favoriteURLs = favs.compactMap { URL(string: $0) }.filter { FileManager.default.fileExists(atPath: $0.path) }
    let arr = UserDefaults.standard.array(forKey: recentKey) as? [String] ?? []
    recentURLs = arr.compactMap { URL(string: $0) }.filter { FileManager.default.fileExists(atPath: $0.path) }
  }

  private func saveRecents() {
    let arr = recentURLs.map { $0.absoluteString }
    UserDefaults.standard.set(arr, forKey: recentKey)
  }

  func addRecent(_ url: URL) {
    recentURLs.removeAll { $0 == url }
    recentURLs.insert(url, at: 0)
    if recentURLs.count > maxRecent { recentURLs.removeLast() }
    saveRecents()
    refreshRecentMenu(recentFilesMenu)
    window?.updateChrome()
  }

  func recentMenu() -> NSMenu {
    let menu = NSMenu(title: "Recent Files")
    refreshRecentMenu(menu)
    return menu
  }

  private func refreshRecentMenu(_ menu: NSMenu) {
    menu.removeAllItems()
    if recentURLs.isEmpty {
      let none = item(title: "No Recent Files", keyEquivalent: "", action: nil)
      none.isEnabled = false
      menu.addItem(none)
      return
    }
    for url in recentURLs {
      let mi = NSMenuItem(title: url.lastPathComponent, action: #selector(openRecentItem), keyEquivalent: "")
      mi.target = self
      mi.representedObject = url
      mi.toolTip = url.path
      let icon = NSWorkspace.shared.icon(forFile: url.path)
      icon.size = NSSize(width: 16, height: 16)
      mi.image = icon
      menu.addItem(mi)
    }
    menu.addItem(.separator())
    let clear = NSMenuItem(title: "Clear Menu", action: #selector(clearRecents), keyEquivalent: "")
    clear.target = self
    menu.addItem(clear)
  }

  func menuNeedsUpdate(_ menu: NSMenu) {
    if menu === recentFilesMenu { refreshRecentMenu(menu) }
  }

  @objc private func clearRecents() {
    recentURLs = []
    saveRecents()
    refreshRecentMenu(recentFilesMenu)
    window?.updateChrome()
  }

  @objc private func openRecentItem(_ sender: NSMenuItem) {
    guard let url = sender.representedObject as? URL else { return }
    open(url: url)
  }

  // MARK: - dragging

  func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
    if sender.draggingPasteboard.canReadObject(forClasses: [NSURL.self], options: nil) {
      return .copy
    }
    return []
  }

  func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
    guard let urls = sender.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: nil) as? [URL] else {
      return false
    }
    for url in urls { open(url: url) }
    return true
  }

  // small helper
  private func item(title: String, keyEquivalent: String, modifiers: NSEvent.ModifierFlags = [], action: Selector?) -> NSMenuItem {
    let mi = NSMenuItem(title: title, action: action, keyEquivalent: keyEquivalent)
    if !modifiers.isEmpty { mi.keyEquivalentModifierMask = modifiers }
    return mi
  }
}

private extension NSAlert {
  func withMessage(_ text: String) -> NSAlert {
    messageText = text; addButton(withTitle: "OK"); return self
  }
}