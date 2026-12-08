import AppKit
import PDFKit

enum SidebarMode: Int { case thumbnails = 0, outline = 1, search = 2 }

/// One search hit: the exact match plus a short line of context for the list.
struct SearchHit {
  let selection: PDFSelection
  let pageIndex: Int
  let context: NSAttributedString
}

/// Left sidebar: page thumbnails, document outline, and search results.
/// The search *field* lives in the window toolbar; this shows the results.
@MainActor
final class SidebarController: NSViewController, NSOutlineViewDataSource, NSOutlineViewDelegate, NSTableViewDataSource, NSTableViewDelegate {

  private let segmented = NSSegmentedControl()
  private let thumbnailsView = PDFThumbnailView(frame: .zero)
  private let outlineScroll = NSScrollView()
  private let outlineView = NSOutlineView()
  private let resultsScroll = NSScrollView()
  private let resultsView = NSTableView()
  private let searchHeader = NSTextField(labelWithString: "")
  private let placeholder = NSTextField(wrappingLabelWithString: "")
  private let searchPane = NSView()

  private weak var activeTab: PDFTabController?
  private(set) var mode: SidebarMode = .thumbnails
  private(set) var searchTerm = ""
  private var hits: [SearchHit] = []
  private let maxHits = 300

  /// Asked to focus the toolbar search field (set by the window).
  var onRequestSearchFocus: (() -> Void)?

  override func loadView() {
    view = NSView(frame: NSRect(x: 0, y: 0, width: 240, height: 700))
    view.wantsLayer = true
    let gloss = NavGlossView(frame: view.bounds)
    gloss.autoresizingMask = [.width, .height]
    view.addSubview(gloss)
    view.appearance = Brand.chromeAppearance   // light text and controls on the dark chrome

    // Mode switcher: icon segments, full width.
    segmented.segmentCount = 3
    segmented.trackingMode = .selectOne
    segmented.segmentStyle = .automatic
    segmented.segmentDistribution = .fillEqually
    let segs: [(String, String)] = [("square.grid.2x2", "Thumbnails"), ("list.bullet.indent", "Outline"), ("magnifyingglass", "Search Results")]
    for (i, (sym, label)) in segs.enumerated() {
      segmented.setImage(Brand.symbol(sym, label, pointSize: 13), forSegment: i)
      segmented.setToolTip(label, forSegment: i)
      segmented.setWidth(0, forSegment: i)
    }
    segmented.selectedSegment = 0
    segmented.target = self
    segmented.action = #selector(modeChanged)
    segmented.setAccessibilityLabel("Sidebar view")
    segmented.translatesAutoresizingMaskIntoConstraints = false

    // Thumbnails
    thumbnailsView.translatesAutoresizingMaskIntoConstraints = false
    thumbnailsView.backgroundColor = .clear
    thumbnailsView.thumbnailSize = NSSize(width: 132, height: 170)
    thumbnailsView.labelFont = .systemFont(ofSize: 10)
    thumbnailsView.setAccessibilityLabel("Page thumbnails")

    // Outline (view-based, one column)
    let oc = NSTableColumn(identifier: .init("outline"))
    oc.resizingMask = .autoresizingMask
    outlineView.addTableColumn(oc)
    outlineView.outlineTableColumn = oc
    outlineView.headerView = nil
    outlineView.style = .sourceList
    outlineView.rowSizeStyle = .default
    outlineView.columnAutoresizingStyle = .firstColumnOnlyAutoresizingStyle
    outlineView.dataSource = self
    outlineView.delegate = self
    outlineView.setAccessibilityLabel("Document outline")
    outlineScroll.documentView = outlineView
    outlineScroll.drawsBackground = false
    outlineScroll.hasVerticalScroller = true
    outlineScroll.autohidesScrollers = true
    outlineScroll.translatesAutoresizingMaskIntoConstraints = false

    // Search results (view-based, two-line rows)
    let rc = NSTableColumn(identifier: .init("result"))
    rc.resizingMask = .autoresizingMask
    resultsView.addTableColumn(rc)
    resultsView.headerView = nil
    resultsView.style = .sourceList
    resultsView.columnAutoresizingStyle = .firstColumnOnlyAutoresizingStyle
    resultsView.dataSource = self
    resultsView.delegate = self
    resultsView.setAccessibilityLabel("Search results")
    resultsScroll.documentView = resultsView
    resultsScroll.drawsBackground = false
    resultsScroll.hasVerticalScroller = true
    resultsScroll.autohidesScrollers = true
    resultsScroll.translatesAutoresizingMaskIntoConstraints = false

    searchHeader.font = .systemFont(ofSize: 11, weight: .semibold)
    searchHeader.textColor = .secondaryLabelColor
    searchHeader.translatesAutoresizingMaskIntoConstraints = false

    searchPane.translatesAutoresizingMaskIntoConstraints = false
    searchPane.addSubview(searchHeader)
    searchPane.addSubview(resultsScroll)
    NSLayoutConstraint.activate([
      searchHeader.leadingAnchor.constraint(equalTo: searchPane.leadingAnchor, constant: 14),
      searchHeader.trailingAnchor.constraint(equalTo: searchPane.trailingAnchor, constant: -14),
      searchHeader.topAnchor.constraint(equalTo: searchPane.topAnchor, constant: 2),
      resultsScroll.leadingAnchor.constraint(equalTo: searchPane.leadingAnchor),
      resultsScroll.trailingAnchor.constraint(equalTo: searchPane.trailingAnchor),
      resultsScroll.topAnchor.constraint(equalTo: searchHeader.bottomAnchor, constant: 4),
      resultsScroll.bottomAnchor.constraint(equalTo: searchPane.bottomAnchor),
    ])

    // Centered placeholder for empty states ("No outline", "Type to search").
    placeholder.font = .systemFont(ofSize: 12)
    placeholder.textColor = .tertiaryLabelColor
    placeholder.alignment = .center
    placeholder.translatesAutoresizingMaskIntoConstraints = false

    view.addSubview(segmented)
    for v in [thumbnailsView, outlineScroll, searchPane] as [NSView] { view.addSubview(v) }
    view.addSubview(placeholder)

    NSLayoutConstraint.activate([
      segmented.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 12),
      segmented.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -12),
      segmented.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 8),

      placeholder.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
      placeholder.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
      placeholder.centerYAnchor.constraint(equalTo: view.centerYAnchor, constant: -20),
    ])
    for v in [thumbnailsView, outlineScroll, searchPane] as [NSView] {
      NSLayoutConstraint.activate([
        v.leadingAnchor.constraint(equalTo: view.leadingAnchor),
        v.trailingAnchor.constraint(equalTo: view.trailingAnchor),
        v.topAnchor.constraint(equalTo: segmented.bottomAnchor, constant: 10),
        v.bottomAnchor.constraint(equalTo: view.bottomAnchor),
      ])
    }
    setMode(.thumbnails)
  }

  func attach(to tab: PDFTabController?) {
    _ = view // make sure the view is loaded
    activeTab?.pdfView.highlightedSelections = nil
    activeTab = tab
    thumbnailsView.pdfView = tab?.pdfView
    reloadOutline()
    performSearch(searchTerm)   // re-run the current search against the new document
    setMode(mode)               // keep whichever mode the user was in
  }

  func setMode(_ mode: SidebarMode) {
    _ = view
    self.mode = mode
    segmented.selectedSegment = mode.rawValue
    thumbnailsView.isHidden = mode != .thumbnails
    outlineScroll.isHidden = mode != .outline
    searchPane.isHidden = mode != .search
    updatePlaceholder()
    if mode == .search && searchTerm.isEmpty { onRequestSearchFocus?() }
  }

  @objc private func modeChanged() { setMode(SidebarMode(rawValue: segmented.selectedSegment) ?? .thumbnails) }

  private func updatePlaceholder() {
    var text: String?
    if activeTab == nil {
      text = mode == .thumbnails ? nil : "No document open"
    } else if mode == .outline, (activeTab?.document.outlineRoot?.numberOfChildren ?? 0) == 0 {
      text = "This document has no outline"
    } else if mode == .search {
      if searchTerm.isEmpty { text = "Search the document with the field in the toolbar  (⌘F)" }
      else if hits.isEmpty { text = "No results for “\(searchTerm)”" }
    }
    placeholder.stringValue = text ?? ""
    placeholder.isHidden = text == nil
    searchHeader.isHidden = hits.isEmpty
  }

  private func reloadOutline() {
    outlineView.reloadData()
    outlineView.expandItem(nil, expandChildren: true)
  }

  // MARK: - search

  /// Finds every match of `term` in the active document and highlights them on the page.
  func performSearch(_ term: String) {
    _ = view
    searchTerm = term.trimmingCharacters(in: .whitespacesAndNewlines)
    hits = []
    if let doc = activeTab?.document, !searchTerm.isEmpty {
      let matches = doc.findString(searchTerm, withOptions: [.caseInsensitive, .diacriticInsensitive])
      for sel in matches.prefix(maxHits) {
        guard let page = sel.pages.first else { continue }
        hits.append(SearchHit(selection: sel, pageIndex: doc.index(for: page),
                              context: contextLine(for: sel, term: searchTerm)))
      }
      let more = matches.count > maxHits ? " (showing first \(maxHits))" : ""
      searchHeader.stringValue = matches.count == 1 ? "1 result" : "\(matches.count) results\(more)"
      var marks: [PDFSelection] = []
      for h in hits {
        let c = (h.selection.copy() as? PDFSelection) ?? h.selection
        c.color = NSColor.systemYellow.withAlphaComponent(0.55)
        marks.append(c)
      }
      activeTab?.pdfView.highlightedSelections = marks
    } else {
      activeTab?.pdfView.highlightedSelections = nil
    }
    resultsView.reloadData()
    updatePlaceholder()
  }

  private func contextLine(for sel: PDFSelection, term: String) -> NSAttributedString {
    let ctx = (sel.copy() as? PDFSelection) ?? sel
    ctx.extendForLineBoundaries()
    var line = (ctx.string ?? sel.string ?? "")
      .replacingOccurrences(of: "\n", with: " ")
      .trimmingCharacters(in: .whitespaces)
    // Keep the match visible in long lines.
    let ns = line as NSString
    let r = ns.range(of: term, options: [.caseInsensitive, .diacriticInsensitive])
    if r.location != NSNotFound && ns.length > 90 {
      let start = max(0, r.location - 35)
      let len = min(ns.length - start, 90)
      line = (start > 0 ? "…" : "") + ns.substring(with: NSRange(location: start, length: len)) + (start + len < ns.length ? "…" : "")
    }
    let base: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 12), .foregroundColor: NSColor.secondaryLabelColor]
    let out = NSMutableAttributedString(string: line, attributes: base)
    var search = NSRange(location: 0, length: (line as NSString).length)
    while true {
      let m = (line as NSString).range(of: term, options: [.caseInsensitive, .diacriticInsensitive], range: search)
      if m.location == NSNotFound { break }
      out.addAttributes([.font: NSFont.systemFont(ofSize: 12, weight: .semibold), .foregroundColor: NSColor.labelColor], range: m)
      let next = m.location + max(m.length, 1)
      search = NSRange(location: next, length: (line as NSString).length - next)
    }
    return out
  }

  // MARK: - outline view

  func outlineView(_ outlineView: NSOutlineView, numberOfChildrenOfItem item: Any?) -> Int {
    guard let doc = activeTab?.document else { return 0 }
    if item == nil { return doc.outlineRoot?.numberOfChildren ?? 0 }
    if let o = item as? PDFOutline { return Int(o.numberOfChildren) }
    return 0
  }

  func outlineView(_ outlineView: NSOutlineView, child index: Int, ofItem item: Any?) -> Any {
    if item == nil { return activeTab?.document.outlineRoot?.child(at: index) ?? PDFOutline() }
    return (item as? PDFOutline)?.child(at: index) ?? PDFOutline()
  }

  func outlineView(_ outlineView: NSOutlineView, isItemExpandable item: Any) -> Bool {
    (item as? PDFOutline)?.numberOfChildren ?? 0 > 0
  }

  func outlineView(_ outlineView: NSOutlineView, viewFor tableColumn: NSTableColumn?, item: Any) -> NSView? {
    let outline = item as? PDFOutline
    let isTopLevel = outline?.parent === activeTab?.document.outlineRoot
    let cell = makeTextCell(in: outlineView, id: "OutlineCell", text: outline?.label ?? "",
                            font: .systemFont(ofSize: 12, weight: isTopLevel ? .medium : .regular))
    cell.toolTip = outline?.label
    return cell
  }

  func outlineViewSelectionDidChange(_ notification: Notification) {
    let item = outlineView.item(atRow: outlineView.selectedRow)
    guard let outline = item as? PDFOutline else { return }
    if let dest = outline.destination {
      activeTab?.pdfView.go(to: dest)
    } else if let action = outline.action as? PDFActionGoTo {
      activeTab?.pdfView.go(to: action.destination)
    }
  }

  // MARK: - search table

  func numberOfRows(in tableView: NSTableView) -> Int {
    tableView === resultsView ? hits.count : 0
  }

  func tableView(_ tableView: NSTableView, heightOfRow row: Int) -> CGFloat { 50 }

  func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
    guard tableView === resultsView, row < hits.count else { return nil }
    let id = NSUserInterfaceItemIdentifier("ResultCell")
    let cell = (tableView.makeView(withIdentifier: id, owner: nil) as? SearchResultCell) ?? {
      let c = SearchResultCell(); c.identifier = id; return c
    }()
    let hit = hits[row]
    cell.configure(page: hit.pageIndex + 1, context: hit.context)
    return cell
  }

  func tableViewSelectionDidChange(_ notification: Notification) {
    let row = resultsView.selectedRow
    guard row >= 0, row < hits.count, let pdfView = activeTab?.pdfView else { return }
    let sel = hits[row].selection
    pdfView.go(to: sel)
    pdfView.setCurrentSelection(sel, animate: true)
  }
}

/// Two-line search result: "Page N" over a context line with the match emphasized.
@MainActor
final class SearchResultCell: NSTableCellView {
  private let pageLabel = NSTextField(labelWithString: "")
  private let contextLabel = NSTextField(labelWithString: "")

  init() {
    super.init(frame: .zero)
    pageLabel.font = .systemFont(ofSize: 11, weight: .semibold)
    pageLabel.textColor = .labelColor
    contextLabel.lineBreakMode = .byTruncatingTail
    contextLabel.maximumNumberOfLines = 2
    contextLabel.cell?.wraps = true
    contextLabel.cell?.truncatesLastVisibleLine = true
    for v in [pageLabel, contextLabel] {
      v.translatesAutoresizingMaskIntoConstraints = false
      addSubview(v)
    }
    contextLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
    NSLayoutConstraint.activate([
      pageLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 4),
      pageLabel.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -4),
      pageLabel.topAnchor.constraint(equalTo: topAnchor, constant: 5),
      contextLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 4),
      contextLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -4),
      contextLabel.topAnchor.constraint(equalTo: pageLabel.bottomAnchor, constant: 1),
    ])
  }
  required init?(coder: NSCoder) { fatalError() }

  func configure(page: Int, context: NSAttributedString) {
    pageLabel.stringValue = "Page \(page)"
    contextLabel.attributedStringValue = context
    setAccessibilityLabel("Page \(page): \(context.string)")
  }
}

/// Glossy dark grey backdrop for the document sidebar.
@MainActor
final class NavGlossView: NSView {
  override func draw(_ dirtyRect: NSRect) { drawNavGloss(in: bounds) }
}
