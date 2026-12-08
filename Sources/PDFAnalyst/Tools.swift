import AppKit
import PDFKit
import UniformTypeIdentifiers

/// Every tool on the Tools page. `isReady` is false for tools still being built.
enum ToolKind: CaseIterable {
  // Edit PDFs
  case annotate, edit, sign, fillForm, createForm, comment, pageResize
  // Organize and optimize
  case recognizeText, managePages, compress, merge, compare, pageNumbers
  // Toolbox
  case blank, measure, password, redact, redline, draw, assistant
  // Convert to PDF
  case imagesToPDF, wordToPDF, spreadsheetToPDF, otherToPDF
  // Export
  case pdfToWord, pdfToImage, pdfToExcel, pdfToPowerPoint

  enum Group: String, CaseIterable {
    case edit = "Edit PDFs"
    case organize = "Organize and Optimize"
    case toolbox = "Toolbox"
    case convert = "Convert to PDF"
    case export = "Export PDF"
  }

  var group: Group {
    switch self {
    case .annotate, .edit, .sign, .fillForm, .createForm, .comment, .pageResize: return .edit
    case .recognizeText, .managePages, .compress, .merge, .compare, .pageNumbers: return .organize
    case .blank, .measure, .password, .redact, .redline, .draw, .assistant: return .toolbox
    case .imagesToPDF, .wordToPDF, .spreadsheetToPDF, .otherToPDF: return .convert
    case .pdfToWord, .pdfToImage, .pdfToExcel, .pdfToPowerPoint: return .export
    }
  }

  var title: String {
    switch self {
    case .annotate: return "Annotate"
    case .edit: return "Edit Text"
    case .sign: return "Sign PDF"
    case .fillForm: return "Fill Form"
    case .createForm: return "Create Form"
    case .comment: return "Comment"
    case .pageResize: return "Page Resize"
    case .recognizeText: return "Recognize Text"
    case .managePages: return "Manage Pages"
    case .compress: return "Compress PDF"
    case .merge: return "Merge PDFs"
    case .compare: return "Compare PDFs"
    case .pageNumbers: return "Page Numbers"
    case .blank: return "Blank PDF"
    case .measure: return "Measure"
    case .password: return "Set Password"
    case .redact: return "Redact"
    case .redline: return "Redline"
    case .draw: return "Draw"
    case .assistant: return "AI Assistant"
    case .imagesToPDF: return "Images to PDF"
    case .wordToPDF: return "Word to PDF"
    case .spreadsheetToPDF: return "Spreadsheet to PDF"
    case .otherToPDF: return "Other Files to PDF"
    case .pdfToWord: return "PDF to Word"
    case .pdfToImage: return "PDF to Image"
    case .pdfToExcel: return "PDF to Excel"
    case .pdfToPowerPoint: return "PDF to PowerPoint"
    }
  }

  var symbol: String {
    switch self {
    case .annotate: return "pencil.tip.crop.circle"
    case .edit: return "character.cursor.ibeam"
    case .sign: return "signature"
    case .fillForm: return "list.bullet.rectangle"
    case .createForm: return "checklist"
    case .comment: return "text.bubble"
    case .pageResize: return "arrow.up.left.and.arrow.down.right"
    case .recognizeText: return "text.viewfinder"
    case .managePages: return "square.grid.2x2"
    case .compress: return "arrow.down.right.and.arrow.up.left"
    case .merge: return "doc.on.doc"
    case .compare: return "rectangle.split.2x1"
    case .pageNumbers: return "number"
    case .blank: return "doc.badge.plus"
    case .measure: return "ruler"
    case .password: return "lock.doc"
    case .redact: return "rectangle.inset.filled"
    case .redline: return "pencil.line"
    case .draw: return "scribble.variable"
    case .assistant: return "sparkles"
    case .imagesToPDF: return "photo.on.rectangle"
    case .wordToPDF: return "doc.richtext"
    case .spreadsheetToPDF: return "tablecells"
    case .otherToPDF: return "doc.badge.arrow.up"
    case .pdfToWord: return "doc.text"
    case .pdfToImage: return "photo"
    case .pdfToExcel: return "tablecells.badge.ellipsis"
    case .pdfToPowerPoint: return "rectangle.on.rectangle.angled"
    }
  }

  var help: String {
    switch self {
    case .annotate: return "Highlight, shapes, notes and ink"
    case .edit: return "Change text on the page"
    case .sign: return "Draw or import, save up to 5, place"
    case .fillForm: return "Type into form fields"
    case .createForm: return "Turn blank lines and boxes into fields"
    case .comment: return "Add sticky-note comments"
    case .pageResize: return "Put every page on a new paper size"
    case .recognizeText: return "Make scanned pages searchable"
    case .managePages: return "Reorder, rotate, delete, insert, extract"
    case .compress: return "Make the file smaller"
    case .merge: return "Combine PDFs into one"
    case .compare: return "Show what changed between two PDFs"
    case .pageNumbers: return "Number every page"
    case .blank: return "Start a new empty PDF"
    case .measure: return "Measure distances on the page"
    case .password: return "Require a password to open"
    case .redact: return "Permanently black out content"
    case .redline: return "Mark insertions and deletions"
    case .draw: return "Freehand ink"
    case .assistant: return "Ask, summarize, translate (optional)"
    case .imagesToPDF: return "Turn photos and scans into a PDF"
    case .wordToPDF: return "Convert a Word document"
    case .spreadsheetToPDF: return "Convert a spreadsheet"
    case .otherToPDF: return "Convert text, RTF or web pages"
    case .pdfToWord: return "Export as a Word document"
    case .pdfToImage: return "Export pages as PNG or JPEG"
    case .pdfToExcel: return "Export tables to Excel"
    case .pdfToPowerPoint: return "Export pages as slides"
    }
  }

  var isReady: Bool {
    switch self {
    case .annotate, .sign, .fillForm, .createForm, .comment, .draw, .assistant,
         .pageResize, .managePages, .compress, .merge, .pageNumbers,
         .blank, .password, .imagesToPDF, .pdfToImage,
         .edit, .recognizeText, .compare, .measure, .redact, .redline,
         .wordToPDF, .spreadsheetToPDF, .otherToPDF, .pdfToWord, .pdfToExcel, .pdfToPowerPoint:
      return true
    default:
      return false
    }
  }

  static func tools(in group: Group) -> [ToolKind] { allCases.filter { $0.group == group } }
}

// MARK: - Running tools

extension DocumentWindow {

  func runTool(_ tool: ToolKind) {
    guard tool.isReady else { showComingSoon(tool); return }
    switch tool {
    case .annotate: withDocument { [weak self] t in t.activateTool(.select); if !t.isAnnotationBarVisible { t.toggleAnnotationToolbar() }; self?.updateChrome() }
    case .sign: withDocument { t in t.chooseSignature() }
    case .fillForm: withDocument { t in t.openFormSheet() }
    case .assistant: withDocument { [weak self] t in if !t.isAssistantVisible { t.toggleAssistant() }; self?.updateChrome() }
    case .createForm: withDocument { [weak self] t in t.createForm(); self?.updateChrome() }
    case .comment: withDocument { [weak self] t in t.activateTool(.note); t.flash("Click on the page to add a comment"); self?.updateChrome() }
    case .draw: withDocument { [weak self] t in t.activateTool(.ink); t.flash("Draw on the page"); self?.updateChrome() }
    case .pageResize: withDocument { [weak self] t in self?.resizePages(t) }
    case .managePages: withDocument { [weak self] t in self?.managePages(t) }
    case .compress: withDocument { [weak self] t in self?.compress(t) }
    case .pageNumbers: withDocument { [weak self] t in self?.pageNumbers(t) }
    case .password: withDocument { [weak self] t in self?.setPassword(t) }
    case .pdfToImage: withDocument { [weak self] t in self?.exportImages(t) }
    case .merge: mergePDFs()
    case .blank: newBlank()
    case .imagesToPDF: imagesToPDF()
    case .edit: withDocument { [weak self] t in t.activateTool(.editText); t.flash("Click a line of text to change it, or drag over a block"); self?.updateChrome() }
    case .measure: withDocument { [weak self] t in t.activateTool(.measure); t.flash("Drag between two points to measure"); self?.updateChrome() }
    case .redline: withDocument { [weak self] t in
        t.drawColor = PDFTabController.markRed
        t.activateTool(.strikeout)
        t.flash("Select text to mark it deleted. Use the caret tool to insert.")
        self?.updateChrome()
      }
    case .redact: withDocument { [weak self] t in self?.redact(t) }
    case .recognizeText: withDocument { [weak self] t in self?.recognizeText(t) }
    case .compare: comparePDFs()
    case .wordToPDF: convertToPDF(.word)
    case .spreadsheetToPDF: convertToPDF(.spreadsheet)
    case .otherToPDF: convertToPDF(.other)
    case .pdfToWord: withDocument { [weak self] t in self?.exportWord(t) }
    case .pdfToExcel: withDocument { [weak self] t in self?.exportExcel(t) }
    case .pdfToPowerPoint: withDocument { [weak self] t in self?.exportPowerPoint(t) }
    default: showComingSoon(tool)
    }
  }

  private func showComingSoon(_ tool: ToolKind) {
    let a = NSAlert()
    a.messageText = "\(tool.title) is coming soon"
    a.informativeText = "This tool is on the list and isn’t built yet."
    a.addButton(withTitle: "OK")
    present(a) { _ in }
  }

  // MARK: helpers

  func present(_ alert: NSAlert, _ done: @escaping (NSApplication.ModalResponse) -> Void) {
    if let w = window { alert.beginSheetModal(for: w, completionHandler: done) } else { done(alert.runModal()) }
  }

  private func fail(_ title: String, _ detail: String) {
    let a = NSAlert()
    a.alertStyle = .warning
    a.messageText = title
    a.informativeText = detail
    a.addButton(withTitle: "OK")
    present(a) { _ in }
  }

  /// A small label/control grid for alert accessory views.
  private func form(_ rows: [(String, NSView)]) -> NSView {
    let grid = NSGridView(views: rows.map { label, control -> [NSView] in
      let l = NSTextField(labelWithString: label)
      l.alignment = .right
      return [l, control]
    })
    grid.rowSpacing = 8
    grid.columnSpacing = 8
    grid.column(at: 0).xPlacement = .trailing
    grid.rowAlignment = .firstBaseline
    grid.frame.size = grid.fittingSize
    return grid
  }

  private func popup(_ items: [String], selected: Int = 0) -> NSPopUpButton {
    let p = NSPopUpButton(frame: NSRect(x: 0, y: 0, width: 280, height: 26), pullsDown: false)
    p.addItems(withTitles: items)
    p.selectItem(at: selected)
    return p
  }

  private func baseName(_ tab: PDFTabController) -> String {
    tab.sourceURL?.deletingPathExtension().lastPathComponent ?? tab.displayName ?? "Document"
  }

  private func savePanel(name: String, types: [UTType], _ done: @escaping (URL) -> Void) {
    let panel = NSSavePanel()
    panel.allowedContentTypes = types
    panel.nameFieldStringValue = name
    let handler: (NSApplication.ModalResponse) -> Void = { r in if r == .OK, let u = panel.url { done(u) } }
    if let w = window { panel.beginSheetModal(for: w, completionHandler: handler) } else { panel.begin(completionHandler: handler) }
  }

  private func openPanel(types: [UTType], multiple: Bool, prompt: String, _ done: @escaping ([URL]) -> Void) {
    let panel = NSOpenPanel()
    panel.allowedContentTypes = types
    panel.allowsMultipleSelection = multiple
    panel.canChooseDirectories = false
    panel.prompt = prompt
    let handler: (NSApplication.ModalResponse) -> Void = { r in if r == .OK, !panel.urls.isEmpty { done(panel.urls) } }
    if let w = window { panel.beginSheetModal(for: w, completionHandler: handler) } else { panel.begin(completionHandler: handler) }
  }

  // MARK: create

  private func newBlank() {
    let size = popup(PageSizePreset.allCases.map(\.rawValue))
    let orient = popup(["Portrait", "Landscape"])
    let count = NSTextField(string: "1")
    count.frame.size.width = 60
    let a = NSAlert()
    a.messageText = "New Blank PDF"
    a.addButton(withTitle: "Create")
    a.addButton(withTitle: "Cancel")
    a.accessoryView = form([("Paper size:", size), ("Orientation:", orient), ("Pages:", count)])
    present(a) { [weak self] r in
      guard r == .alertFirstButtonReturn else { return }
      var s = PageSizePreset.allCases[size.indexOfSelectedItem].size
      if orient.indexOfSelectedItem == 1 { s = CGSize(width: s.height, height: s.width) }
      let pages = min(500, max(1, Int(count.stringValue) ?? 1))
      guard let doc = PDFOps.blank(size: s, pages: pages) else { self?.fail("Couldn’t create the PDF", "Please try again."); return }
      self?.addTab(for: doc, sourceURL: nil, displayName: "Blank")
    }
  }

  private func imagesToPDF() {
    openPanel(types: [.image], multiple: true, prompt: "Convert") { [weak self] urls in
      let sorted = urls.sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
      guard let doc = PDFOps.imagesToPDF(sorted) else {
        self?.fail("Couldn’t read those images", "Choose PNG, JPEG, HEIC, TIFF or other image files.")
        return
      }
      self?.addTab(for: doc, sourceURL: nil, displayName: sorted.count == 1 ? sorted[0].deletingPathExtension().lastPathComponent : "Images")
    }
  }

  private func mergePDFs() {
    var start: [URL] = []
    if let active = activeTab?.sourceURL { start = [active] }
    MergeSheet.present(on: window, initial: start) { [weak self] urls in
      guard let doc = PDFOps.merge(urls) else {
        self?.fail("Couldn’t merge those files", "Make sure they are PDFs and aren’t password-protected.")
        return
      }
      self?.addTab(for: doc, sourceURL: nil, displayName: "Merged")
    }
  }

  // MARK: transform

  private func resizePages(_ tab: PDFTabController) {
    let size = popup(PageSizePreset.allCases.map(\.rawValue))
    let margin = popup(["None", "Small (0.25 in)", "Medium (0.5 in)"])
    let a = NSAlert()
    a.messageText = "Page Resize"
    a.informativeText = "Each page is scaled to fit the new paper size. The result opens in a new tab, with markup drawn into the pages."
    a.addButton(withTitle: "Resize")
    a.addButton(withTitle: "Cancel")
    a.accessoryView = form([("New size:", size), ("Margin:", margin)])
    present(a) { [weak self] r in
      guard r == .alertFirstButtonReturn else { return }
      let m: CGFloat = [0, 18, 36][margin.indexOfSelectedItem]
      guard let doc = PDFOps.resize(tab.document, to: PageSizePreset.allCases[size.indexOfSelectedItem].size, margin: m) else {
        self?.fail("Couldn’t resize the pages", "Please try again.")
        return
      }
      self?.addTab(for: doc, sourceURL: nil, displayName: (self?.baseName(tab) ?? "Document") + " (resized)")
    }
  }

  private func pageNumbers(_ tab: PDFTabController) {
    let pos = popup(PageNumberPosition.allCases.map(\.rawValue))
    let fmt = popup(PageNumberFormat.allCases.map(\.rawValue))
    let startField = NSTextField(string: "1")
    startField.frame.size.width = 60
    let sizeField = NSTextField(string: "10")
    sizeField.frame.size.width = 60
    let a = NSAlert()
    a.messageText = "Add Page Numbers"
    a.informativeText = "Numbers are added as text boxes, so you can still move or delete them."
    a.addButton(withTitle: "Add Numbers")
    a.addButton(withTitle: "Cancel")
    a.accessoryView = form([("Position:", pos), ("Format:", fmt), ("Start at:", startField), ("Font size:", sizeField)])
    present(a) { r in
      guard r == .alertFirstButtonReturn else { return }
      let n = PDFOps.addPageNumbers(tab.document,
                                    position: PageNumberPosition.allCases[pos.indexOfSelectedItem],
                                    format: PageNumberFormat.allCases[fmt.indexOfSelectedItem],
                                    startAt: Int(startField.stringValue) ?? 1,
                                    fontSize: CGFloat(min(48, max(6, Double(sizeField.stringValue) ?? 10))))
      tab.pdfView.layoutDocumentView()
      tab.pdfView.needsDisplay = true
      tab.flash("Numbered \(n) page\(n == 1 ? "" : "s"). Save to keep them.")
    }
  }

  private func managePages(_ tab: PDFTabController) {
    ManagePagesSheet.present(on: window, tab: tab) { [weak self] extracted in
      if let extracted { self?.addTab(for: extracted, sourceURL: nil, displayName: (self?.baseName(tab) ?? "Document") + " (pages)") }
      self?.updateChrome()
    }
  }

  // MARK: write

  private func compress(_ tab: PDFTabController) {
    let level = popup(CompressionLevel.allCases.map(\.rawValue))
    let a = NSAlert()
    a.messageText = "Compress PDF"
    a.informativeText = "“Smallest” turns every page into a picture, so text can no longer be selected or searched."
    a.addButton(withTitle: "Compress…")
    a.addButton(withTitle: "Cancel")
    a.accessoryView = form([("Method:", level)])
    present(a) { [weak self] r in
      guard r == .alertFirstButtonReturn, let self else { return }
      let lvl = CompressionLevel.allCases[level.indexOfSelectedItem]
      self.savePanel(name: self.baseName(tab) + "-compressed.pdf", types: [.pdf]) { url in
        let before = tab.document.dataRepresentation()?.count ?? 0
        guard let data = PDFOps.compressedData(tab.document, level: lvl), (try? data.write(to: url)) != nil else {
          self.fail("Couldn’t compress the PDF", "Check that you can write to that folder.")
          return
        }
        let f = ByteCountFormatter()
        tab.flash("Saved \(f.string(fromByteCount: Int64(data.count))) (was \(f.string(fromByteCount: Int64(before))))")
        (NSApp.delegate as? AppDelegate)?.addRecent(url)
      }
    }
  }

  private func setPassword(_ tab: PDFTabController) {
    let pw = NSSecureTextField(frame: NSRect(x: 0, y: 0, width: 220, height: 24))
    let confirm = NSSecureTextField(frame: NSRect(x: 0, y: 0, width: 220, height: 24))
    let a = NSAlert()
    a.messageText = "Set Password"
    a.informativeText = "Saves a copy that asks for this password when opened. Keep the password safe. It can’t be recovered."
    a.addButton(withTitle: "Save Copy…")
    a.addButton(withTitle: "Cancel")
    a.accessoryView = form([("Password:", pw), ("Confirm:", confirm)])
    a.window.initialFirstResponder = pw
    present(a) { [weak self] r in
      guard r == .alertFirstButtonReturn, let self else { return }
      guard !pw.stringValue.isEmpty else { self.fail("Enter a password", "The password can’t be empty."); return }
      guard pw.stringValue == confirm.stringValue else { self.fail("Passwords don’t match", "Type the same password in both fields."); return }
      let password = pw.stringValue
      self.savePanel(name: self.baseName(tab) + "-protected.pdf", types: [.pdf]) { url in
        if PDFOps.write(tab.document, to: url, userPassword: password, ownerPassword: nil) {
          tab.flash("Saved a password-protected copy")
          (NSApp.delegate as? AppDelegate)?.addRecent(url)
        } else {
          self.fail("Couldn’t save the protected copy", "Check that you can write to that folder.")
        }
      }
    }
  }

  // MARK: scan, redact, compare

  /// Runs `step` once per item with a progress sheet, letting the window redraw between items.
  /// `step` returns true when it did something; `done` gets that count.
  private func runSteps(_ title: String, count: Int, step: @escaping (Int) -> Bool, done: @escaping (Int) -> Void) {
    let sheet = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 360, height: 92), styleMask: [.titled], backing: .buffered, defer: false)
    let label = NSTextField(labelWithString: title)
    label.font = .systemFont(ofSize: 13, weight: .semibold)
    label.frame = NSRect(x: 20, y: 54, width: 320, height: 20)
    let bar = NSProgressIndicator(frame: NSRect(x: 20, y: 24, width: 320, height: 20))
    bar.isIndeterminate = false
    bar.minValue = 0
    bar.maxValue = Double(max(1, count))
    sheet.contentView?.addSubview(label)
    sheet.contentView?.addSubview(bar)
    window?.beginSheet(sheet)
    Task { @MainActor [weak self] in
      var did = 0
      for i in 0..<count {
        label.stringValue = "\(title) \(i + 1) of \(count)"
        bar.doubleValue = Double(i)
        try? await Task.sleep(nanoseconds: 30_000_000)
        if step(i) { did += 1 }
      }
      bar.doubleValue = Double(count)
      self?.window?.endSheet(sheet)
      sheet.orderOut(nil)
      done(did)
    }
  }

  private func recognizeText(_ tab: PDFTabController) {
    let doc = tab.document
    let todo = (0..<doc.pageCount).filter { doc.page(at: $0).map(PDFOps.needsOCR) ?? false }
    guard !todo.isEmpty else { tab.flash("Every page already has text"); return }
    let a = NSAlert()
    a.messageText = "Recognize Text"
    a.informativeText = "\(todo.count) of \(doc.pageCount) page\(doc.pageCount == 1 ? "" : "s") have no text. Recognizing them adds an invisible text layer so you can search, select and copy. The pages look the same. The result opens in a new tab."
    a.addButton(withTitle: "Recognize")
    a.addButton(withTitle: "Cancel")
    present(a) { [weak self] r in
      guard r == .alertFirstButtonReturn, let self,
            let data = doc.dataRepresentation(), let copy = PDFDocument(data: data) else { return }
      self.runSteps("Recognizing page", count: todo.count, step: { k in
        let i = todo[k]
        guard let page = copy.page(at: i), let newPage = PDFOps.searchablePage(from: page) else { return false }
        copy.removePage(at: i)
        copy.insert(newPage, at: i)
        return true
      }) { found in
        guard found > 0 else {
          self.fail("No text found", "The pages may be blank, or the scan too faint or small to read.")
          return
        }
        self.addTab(for: copy, sourceURL: nil, displayName: self.baseName(tab) + " (searchable)")
        self.activeTab?.flash("Text recognized on \(found) page\(found == 1 ? "" : "s"). Save to keep it.")
      }
    }
  }

  private func redact(_ tab: PDFTabController) {
    let marks = PDFOps.redactionCount(tab.document)
    guard marks > 0 else {
      tab.activateTool(.redact)
      tab.flash("Drag over anything you want to remove. Then choose Redact again to apply.")
      updateChrome()
      return
    }
    let a = NSAlert()
    a.messageText = "Apply \(marks) Redaction\(marks == 1 ? "" : "s")?"
    a.informativeText = "Marked areas are blacked out and the text and images under them are removed for good. Pages with redactions become images, and their remaining text is recognized again so it stays searchable. The result opens in a new tab and your original isn’t changed."
    a.addButton(withTitle: "Apply Redactions")
    a.addButton(withTitle: "Mark More")
    a.addButton(withTitle: "Cancel")
    present(a) { [weak self] r in
      guard let self else { return }
      if r == .alertSecondButtonReturn { tab.activateTool(.redact); self.updateChrome(); return }
      guard r == .alertFirstButtonReturn,
            let data = tab.document.dataRepresentation(), let copy = PDFDocument(data: data) else { return }
      let pages = (0..<copy.pageCount).filter { copy.page(at: $0).map { !PDFOps.redactionMarks(on: $0).isEmpty } ?? false }
      var failed = false
      self.runSteps("Redacting page", count: pages.count, step: { k in
        let i = pages[k]
        guard let page = copy.page(at: i),
              let newPage = PDFOps.redactedPage(from: page, rects: PDFOps.redactionMarks(on: page).map(\.bounds)) else {
          failed = true
          return false
        }
        copy.removePage(at: i)
        copy.insert(newPage, at: i)
        return true
      }) { done in
        guard !failed, done == pages.count else {
          self.fail("Couldn’t apply the redactions", "Nothing was changed. Please try again.")
          return
        }
        tab.activateTool(.select)
        self.addTab(for: copy, sourceURL: nil, displayName: self.baseName(tab) + " (redacted)")
        self.activeTab?.flash("Redacted \(marks) area\(marks == 1 ? "" : "s"). Save to keep this copy.")
      }
    }
  }

  private func comparePDFs() {
    let current = activeTab
    openPanel(types: [.pdf], multiple: current == nil,
              prompt: "Compare") { [weak self] urls in
      guard let self else { return }
      var docs: [(name: String, doc: PDFDocument)] = []
      if let current { docs.append((current.tabTitle, current.document)) }
      for u in urls {
        guard let d = PDFDocument(url: u), !d.isLocked else {
          self.fail("Couldn’t open “\(u.lastPathComponent)”", "It may be damaged or password-protected.")
          return
        }
        docs.append((u.lastPathComponent, d))
      }
      guard docs.count >= 2 else { self.fail("Choose two PDFs", "Select two files to compare (hold ⌘ to pick both)."); return }
      let a = docs[0], b = docs[1]
      let newer = self.popup([b.name, a.name])
      let alert = NSAlert()
      alert.messageText = "Compare PDFs"
      alert.informativeText = "Which file is the newer version? You get a report of every changed line, and a copy of the newer file with added text highlighted."
      alert.addButton(withTitle: "Compare")
      alert.addButton(withTitle: "Cancel")
      alert.accessoryView = self.form([("Newer version:", newer)])
      self.present(alert) { r in
        guard r == .alertFirstButtonReturn else { return }
        let (old, new) = newer.indexOfSelectedItem == 0 ? (a, b) : (b, a)
        let changes = PDFOps.compare(old: old.doc, new: new.doc)
        if changes.isEmpty {
          let same = NSAlert()
          same.messageText = "No text differences"
          same.informativeText = "“\(old.name)” and “\(new.name)” contain the same text. Images and layout aren’t compared."
          same.addButton(withTitle: "OK")
          self.present(same) { _ in }
          return
        }
        if let data = new.doc.dataRepresentation(), let marked = PDFDocument(data: data) {
          PDFOps.highlightAdditions(changes, in: marked)
          self.addTab(for: marked, sourceURL: nil,
                      displayName: (new.name as NSString).deletingPathExtension + " (changes)")
        }
        if let report = PDFOps.pdf(from: PDFOps.comparisonReport(changes, oldName: old.name, newName: new.name)) {
          self.addTab(for: report, sourceURL: nil, displayName: "Comparison")
        }
      }
    }
  }

  // MARK: office conversion

  /// Runs `work` off the main thread behind a spinner sheet, then calls `done` on the main thread.
  private func busy<T: Sendable>(_ title: String, _ work: @escaping @Sendable () -> T, done: @escaping (T) -> Void) {
    let sheet = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 340, height: 70), styleMask: [.titled], backing: .buffered, defer: false)
    let spinner = NSProgressIndicator(frame: NSRect(x: 20, y: 23, width: 24, height: 24))
    spinner.style = .spinning
    spinner.startAnimation(nil)
    let label = NSTextField(labelWithString: title)
    label.font = .systemFont(ofSize: 13, weight: .semibold)
    label.frame = NSRect(x: 56, y: 25, width: 270, height: 20)
    sheet.contentView?.addSubview(spinner)
    sheet.contentView?.addSubview(label)
    window?.beginSheet(sheet)
    Task { @MainActor [weak self] in
      let result = await Task.detached(priority: .userInitiated) { work() }.value
      self?.window?.endSheet(sheet)
      sheet.orderOut(nil)
      done(result)
    }
  }

  private func convertToPDF(_ source: ConvertSource) {
    let types = source.extensions.compactMap { UTType(filenameExtension: $0) }
    openPanel(types: types, multiple: true, prompt: "Convert") { [weak self] urls in
      guard let self else { return }
      let needsLO = urls.contains { !PDFOps.nativeTextExtensions.contains($0.pathExtension.lowercased())
                                    && !["csv", "tsv"].contains($0.pathExtension.lowercased()) }
      if needsLO && !LibreOffice.isInstalled {
        self.fail("LibreOffice is needed", "Converting these files needs LibreOffice, a free app from libreoffice.org. Install it, then try again.")
        return
      }
      let title = urls.count == 1 ? "Converting “\(urls[0].lastPathComponent)”…" : "Converting \(urls.count) files…"
      self.busy(title, {
        urls.map { url -> (URL, Result<Data, ConversionError>) in
          do { return (url, .success(try PDFOps.convertToPDFData(url))) }
          catch { return (url, .failure(error as? ConversionError ?? ConversionError(message: error.localizedDescription))) }
        }
      }) { results in
        var problems: [String] = []
        for (url, result) in results {
          switch result {
          case .success(let data):
            if let doc = PDFDocument(data: data) {
              self.addTab(for: doc, sourceURL: nil, displayName: url.deletingPathExtension().lastPathComponent)
            } else { problems.append("“\(url.lastPathComponent)”: the converted file couldn’t be read.") }
          case .failure(let e): problems.append(e.message)
          }
        }
        if !problems.isEmpty { self.fail("Some files weren’t converted", problems.joined(separator: "\n\n")) }
        else { self.activeTab?.flash("Converted. Save to keep the PDF.") }
      }
    }
  }

  /// Writes the tab's document (with markup) to a temporary PDF for LibreOffice to read.
  private func tempPDF(_ tab: PDFTabController) -> URL? {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("pa-export-\(UUID().uuidString)")
      .appendingPathComponent(baseName(tab) + ".pdf")
    try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    return tab.document.write(to: url) ? url : nil
  }

  private func finishExport(_ tab: PDFTabController, _ result: Result<URL, ConversionError>, to dest: URL) {
    switch result {
    case .success(let made):
      do {
        if FileManager.default.fileExists(atPath: dest.path) { try FileManager.default.removeItem(at: dest) }
        try FileManager.default.moveItem(at: made, to: dest)
        tab.flash("Saved “\(dest.lastPathComponent)”")
        NSWorkspace.shared.activateFileViewerSelecting([dest])
      } catch {
        fail("Couldn’t save “\(dest.lastPathComponent)”", "Check that you can write to that folder.")
      }
    case .failure(let e):
      fail("Couldn’t convert the PDF", e.message)
    }
  }

  private func exportWord(_ tab: PDFTabController) {
    let hasLO = LibreOffice.isInstalled
    let mode = popup(["Editable text that flows like a normal document",
                      hasLO ? "Keep the page layout (uses LibreOffice)" : "Keep the page layout (needs LibreOffice)"])
    if !hasLO { mode.item(at: 1)?.isEnabled = false; mode.autoenablesItems = false }
    let a = NSAlert()
    a.messageText = "PDF to Word"
    a.informativeText = "Editable text keeps fonts and paragraphs but not exact positions. Keep layout places text boxes where they are on each page."
    a.addButton(withTitle: "Save…")
    a.addButton(withTitle: "Cancel")
    a.accessoryView = form([("Style:", mode)])
    present(a) { [weak self] r in
      guard r == .alertFirstButtonReturn, let self else { return }
      let layout = mode.indexOfSelectedItem == 1
      self.savePanel(name: self.baseName(tab) + ".docx", types: [UTType(filenameExtension: "docx") ?? .data]) { dest in
        if !layout {
          do {
            try PDFOps.docxData(tab.document).write(to: dest)
            tab.flash("Saved “\(dest.lastPathComponent)”")
            NSWorkspace.shared.activateFileViewerSelecting([dest])
          } catch {
            self.fail("Couldn’t save the Word file", error.localizedDescription)
          }
          return
        }
        guard let src = self.tempPDF(tab) else { self.fail("Couldn’t prepare the PDF", "Please try again."); return }
        self.busy("Converting to Word…", {
          do { return .success(try LibreOffice.convert(src, to: "docx", inputFilter: "writer_pdf_import")) }
          catch { return .failure(error as? ConversionError ?? ConversionError(message: error.localizedDescription)) }
        }) { (result: Result<URL, ConversionError>) in self.finishExport(tab, result, to: dest) }
      }
    }
  }

  private func exportExcel(_ tab: PDFTabController) {
    let sheets = PDFOps.excelSheets(tab.document)
    guard !sheets.isEmpty else {
      fail("No text to export", "This PDF has no text. If it’s a scan, run Recognize Text first.")
      return
    }
    savePanel(name: baseName(tab) + ".xlsx", types: [UTType(filenameExtension: "xlsx") ?? .data]) { [weak self] dest in
      do {
        try PDFOps.writeXLSX(sheets: sheets, to: dest)
        tab.flash("Saved \(sheets.count) sheet\(sheets.count == 1 ? "" : "s") to “\(dest.lastPathComponent)”")
        NSWorkspace.shared.activateFileViewerSelecting([dest])
      } catch {
        self?.fail("Couldn’t save the Excel file", error.localizedDescription)
      }
    }
  }

  private func exportPowerPoint(_ tab: PDFTabController) {
    guard LibreOffice.isInstalled else {
      fail("LibreOffice is needed", "PDF to PowerPoint uses LibreOffice, a free app from libreoffice.org. Install it, then try again.")
      return
    }
    savePanel(name: baseName(tab) + ".pptx", types: [UTType(filenameExtension: "pptx") ?? .data]) { [weak self] dest in
      guard let self else { return }
      guard let src = self.tempPDF(tab) else { self.fail("Couldn’t prepare the PDF", "Please try again."); return }
      self.busy("Converting to PowerPoint…", {
        do { return .success(try LibreOffice.convert(src, to: "pptx", inputFilter: "impress_pdf_import")) }
        catch { return .failure(error as? ConversionError ?? ConversionError(message: error.localizedDescription)) }
      }) { (result: Result<URL, ConversionError>) in self.finishExport(tab, result, to: dest) }
    }
  }

  private func exportImages(_ tab: PDFTabController) {
    let fmt = popup(ImageExportFormat.allCases.map(\.rawValue))
    let res = popup(["72 dpi (screen)", "150 dpi", "300 dpi (print)"], selected: 1)
    let a = NSAlert()
    a.messageText = "PDF to Image"
    a.informativeText = "Saves one image per page into a folder you choose."
    a.addButton(withTitle: "Choose Folder…")
    a.addButton(withTitle: "Cancel")
    a.accessoryView = form([("Format:", fmt), ("Resolution:", res)])
    present(a) { [weak self] r in
      guard r == .alertFirstButtonReturn, let self else { return }
      let panel = NSOpenPanel()
      panel.canChooseDirectories = true
      panel.canChooseFiles = false
      panel.canCreateDirectories = true
      panel.prompt = "Export Here"
      let format = ImageExportFormat.allCases[fmt.indexOfSelectedItem]
      let dpi: CGFloat = [72, 150, 300][res.indexOfSelectedItem]
      let name = self.baseName(tab)
      let handler: (NSApplication.ModalResponse) -> Void = { r in
        guard r == .OK, let folder = panel.url else { return }
        let files = PDFOps.exportImages(tab.document, baseName: name, to: folder, format: format, dpi: dpi)
        if files.isEmpty {
          self.fail("Couldn’t export images", "Check that you can write to that folder.")
        } else {
          tab.flash("Exported \(files.count) image\(files.count == 1 ? "" : "s")")
          NSWorkspace.shared.activateFileViewerSelecting(files)
        }
      }
      if let w = self.window { panel.beginSheetModal(for: w, completionHandler: handler) } else { panel.begin(completionHandler: handler) }
    }
  }
}

// MARK: - Merge sheet

/// Lists the PDFs to combine; order can be changed before merging.
@MainActor
final class MergeSheet: NSWindowController, NSTableViewDataSource, NSTableViewDelegate {
  private var urls: [URL]
  private let table = NSTableView()
  private let mergeButton = NSButton(title: "Merge", target: nil, action: nil)
  private var onMerge: (([URL]) -> Void)?
  private static var current: MergeSheet?

  static func present(on parent: NSWindow?, initial: [URL], onMerge: @escaping ([URL]) -> Void) {
    let s = MergeSheet(urls: initial)
    s.onMerge = onMerge
    current = s
    if let parent, let w = s.window { parent.beginSheet(w) } else { s.showWindow(nil) }
    if initial.isEmpty { s.addFiles() }
  }

  init(urls: [URL]) {
    self.urls = urls
    let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 520, height: 380), styleMask: [.titled, .resizable],
                     backing: .buffered, defer: false)
    w.title = "Merge PDFs"
    w.minSize = NSSize(width: 420, height: 300)
    super.init(window: w)
    build()
  }
  required init?(coder: NSCoder) { fatalError() }

  private func build() {
    guard let content = window?.contentView else { return }
    let title = NSTextField(labelWithString: "Merge PDFs")
    title.font = .systemFont(ofSize: 15, weight: .semibold)
    let hint = NSTextField(wrappingLabelWithString: "Files are combined top to bottom. Drag rows or use the arrows to change the order.")
    hint.textColor = .secondaryLabelColor

    let col = NSTableColumn(identifier: .init("file"))
    col.title = "File"
    table.addTableColumn(col)
    table.headerView = nil
    table.dataSource = self
    table.delegate = self
    table.rowHeight = 26
    table.allowsMultipleSelection = false
    table.registerForDraggedTypes([.string])
    table.setDraggingSourceOperationMask(.move, forLocal: true)
    let scroll = NSScrollView()
    scroll.documentView = table
    scroll.hasVerticalScroller = true
    scroll.borderType = .bezelBorder

    func btn(_ t: String, _ symbol: String?, _ sel: Selector) -> NSButton {
      let b = NSButton(title: t, target: self, action: sel)
      if let symbol, let img = NSImage(systemSymbolName: symbol, accessibilityDescription: t) { b.image = img; b.imagePosition = .imageOnly; b.toolTip = t }
      b.bezelStyle = .rounded
      return b
    }
    let add = btn("Add Files…", nil, #selector(addFiles))
    let remove = btn("Remove", "minus", #selector(removeFile))
    let up = btn("Move Up", "arrow.up", #selector(moveRowUp))
    let down = btn("Move Down", "arrow.down", #selector(moveRowDown))
    let cancel = btn("Cancel", nil, #selector(cancel))
    cancel.keyEquivalent = "\u{1b}"
    mergeButton.target = self
    mergeButton.action = #selector(merge)
    mergeButton.bezelStyle = .rounded
    mergeButton.keyEquivalent = "\r"
    let spacer = NSView()
    spacer.setContentHuggingPriority(.init(1), for: .horizontal)
    let buttons = NSStackView(views: [add, remove, up, down, spacer, cancel, mergeButton])

    let stack = NSStackView(views: [title, hint, scroll, buttons])
    stack.orientation = .vertical
    stack.alignment = .leading
    stack.spacing = 10
    stack.edgeInsets = NSEdgeInsets(top: 18, left: 20, bottom: 18, right: 20)
    stack.translatesAutoresizingMaskIntoConstraints = false
    content.addSubview(stack)
    NSLayoutConstraint.activate([
      stack.leadingAnchor.constraint(equalTo: content.leadingAnchor),
      stack.trailingAnchor.constraint(equalTo: content.trailingAnchor),
      stack.topAnchor.constraint(equalTo: content.topAnchor),
      stack.bottomAnchor.constraint(equalTo: content.bottomAnchor),
      scroll.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -40),
      buttons.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -40),
      hint.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -40),
      scroll.heightAnchor.constraint(greaterThanOrEqualToConstant: 160),
    ])
    refresh()
  }

  private func refresh() {
    table.reloadData()
    mergeButton.isEnabled = urls.count >= 2
  }

  func numberOfRows(in tableView: NSTableView) -> Int { urls.count }
  func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
    let pages = PDFDocument(url: urls[row])?.pageCount
    let text = "\(row + 1).  \(urls[row].lastPathComponent)" + (pages.map { "  ·  \($0) page\($0 == 1 ? "" : "s")" } ?? "")
    return makeTextCell(in: tableView, id: "mergeCell", text: text)
  }
  func tableView(_ tableView: NSTableView, pasteboardWriterForRow row: Int) -> NSPasteboardWriting? {
    String(row) as NSString
  }
  func tableView(_ tableView: NSTableView, validateDrop info: NSDraggingInfo, proposedRow row: Int,
                 proposedDropOperation op: NSTableView.DropOperation) -> NSDragOperation {
    op == .above ? .move : []
  }
  func tableView(_ tableView: NSTableView, acceptDrop info: NSDraggingInfo, row: Int,
                 dropOperation: NSTableView.DropOperation) -> Bool {
    guard let s = info.draggingPasteboard.string(forType: .string), let from = Int(s), from < urls.count else { return false }
    let u = urls.remove(at: from)
    urls.insert(u, at: from < row ? row - 1 : row)
    refresh()
    return true
  }

  @objc func addFiles() {
    guard let w = window else { return }
    let panel = NSOpenPanel()
    panel.allowedContentTypes = [.pdf]
    panel.allowsMultipleSelection = true
    panel.prompt = "Add"
    panel.beginSheetModal(for: w) { [weak self] r in
      guard r == .OK, let self else { return }
      let sorted = panel.urls.sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
      self.urls.append(contentsOf: sorted)
      self.refresh()
    }
  }
  @objc private func removeFile() {
    let r = table.selectedRow
    guard r >= 0, r < urls.count else { return }
    urls.remove(at: r); refresh()
  }
  @objc private func moveRowUp() {
    let r = table.selectedRow
    guard r > 0 else { return }
    urls.swapAt(r, r - 1); refresh(); table.selectRowIndexes([r - 1], byExtendingSelection: false)
  }
  @objc private func moveRowDown() {
    let r = table.selectedRow
    guard r >= 0, r < urls.count - 1 else { return }
    urls.swapAt(r, r + 1); refresh(); table.selectRowIndexes([r + 1], byExtendingSelection: false)
  }
  @objc private func cancel() { close(merging: false) }
  @objc private func merge() { close(merging: true) }

  private func close(merging: Bool) {
    if let w = window { w.sheetParent?.endSheet(w); w.orderOut(nil) }
    let list = urls
    let cb = onMerge
    MergeSheet.current = nil
    if merging { cb?(list) }
  }
}

// MARK: - Manage pages sheet

/// Large page thumbnails with reorder (drag), rotate, delete, insert, duplicate and extract.
@MainActor
final class ManagePagesSheet: NSWindowController {
  private weak var tab: PDFTabController?
  private let thumbs = PDFThumbnailView()
  private let countLabel = NSTextField(labelWithString: "")
  private var onDone: ((PDFDocument?) -> Void)?
  private static var current: ManagePagesSheet?

  static func present(on parent: NSWindow?, tab: PDFTabController, onDone: @escaping (PDFDocument?) -> Void) {
    let s = ManagePagesSheet(tab: tab)
    s.onDone = onDone
    current = s
    if let parent, let w = s.window { parent.beginSheet(w) } else { s.showWindow(nil) }
  }

  init(tab: PDFTabController) {
    self.tab = tab
    let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 820, height: 600), styleMask: [.titled, .resizable],
                     backing: .buffered, defer: false)
    w.title = "Manage Pages"
    w.minSize = NSSize(width: 600, height: 420)
    super.init(window: w)
    build()
  }
  required init?(coder: NSCoder) { fatalError() }

  private var pdfDoc: PDFDocument? { tab?.document }
  private var selectedIndexes: [Int] {
    guard let doc = pdfDoc else { return [] }
    let sel = (thumbs.selectedPages ?? []).map { doc.index(for: $0) }.filter { $0 >= 0 && $0 != NSNotFound }
    if !sel.isEmpty { return sel.sorted() }
    if let p = tab?.pdfView.currentPage { return [doc.index(for: p)] }
    return []
  }

  private func build() {
    guard let content = window?.contentView, let tab else { return }
    let title = NSTextField(labelWithString: "Manage Pages")
    title.font = .systemFont(ofSize: 15, weight: .semibold)
    let hint = NSTextField(labelWithString: "Drag pages to reorder. ⌘-click or ⇧-click to select several.")
    hint.textColor = .secondaryLabelColor

    thumbs.pdfView = tab.pdfView
    thumbs.thumbnailSize = NSSize(width: 150, height: 196)
    thumbs.allowsDragging = true
    thumbs.allowsMultipleSelection = true
    thumbs.backgroundColor = Brand.canvas
    thumbs.labelFont = .systemFont(ofSize: 11)
    thumbs.setAccessibilityLabel("Pages")

    func btn(_ t: String, _ symbol: String, _ sel: Selector) -> NSButton {
      let b = NSButton(title: t, target: self, action: sel)
      b.image = NSImage(systemSymbolName: symbol, accessibilityDescription: t)
      b.imagePosition = .imageLeading
      b.bezelStyle = .rounded
      b.toolTip = t
      return b
    }
    let row1 = NSStackView(views: [
      btn("Rotate Left", "rotate.left", #selector(rotateLeft)),
      btn("Rotate Right", "rotate.right", #selector(rotateRight)),
      btn("Delete", "trash", #selector(deletePages)),
      btn("Duplicate", "plus.square.on.square", #selector(duplicate)),
      btn("Insert Blank", "doc.badge.plus", #selector(insertBlank)),
      btn("Insert from File…", "doc.on.doc", #selector(insertFromFile)),
      btn("Extract", "square.and.arrow.up", #selector(extract)),
    ])
    row1.spacing = 6
    let done = NSButton(title: "Done", target: self, action: #selector(donePressed))
    done.bezelStyle = .rounded
    done.keyEquivalent = "\r"
    countLabel.textColor = .secondaryLabelColor
    let spacer = NSView()
    spacer.setContentHuggingPriority(.init(1), for: .horizontal)
    let bottom = NSStackView(views: [countLabel, spacer, done])

    let stack = NSStackView(views: [title, hint, row1, thumbs, bottom])
    stack.orientation = .vertical
    stack.alignment = .leading
    stack.spacing = 10
    stack.edgeInsets = NSEdgeInsets(top: 18, left: 20, bottom: 18, right: 20)
    stack.translatesAutoresizingMaskIntoConstraints = false
    content.addSubview(stack)
    NSLayoutConstraint.activate([
      stack.leadingAnchor.constraint(equalTo: content.leadingAnchor),
      stack.trailingAnchor.constraint(equalTo: content.trailingAnchor),
      stack.topAnchor.constraint(equalTo: content.topAnchor),
      stack.bottomAnchor.constraint(equalTo: content.bottomAnchor),
      thumbs.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -40),
      bottom.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -40),
      thumbs.heightAnchor.constraint(greaterThanOrEqualToConstant: 280),
    ])
    updateCount()
  }

  private func changed(select pages: [PDFPage] = []) {
    tab?.pdfView.layoutDocumentView()
    if let first = pages.first { tab?.pdfView.go(to: first) }
    updateCount()
  }

  private func updateCount() {
    let n = pdfDoc?.pageCount ?? 0
    countLabel.stringValue = "\(n) page\(n == 1 ? "" : "s") · changes apply to the open document. Save to keep them."
  }

  @objc private func rotateLeft() { rotate(-90) }
  @objc private func rotateRight() { rotate(90) }
  private func rotate(_ deg: Int) {
    guard let doc = pdfDoc else { return }
    for i in selectedIndexes { if let p = doc.page(at: i) { p.rotation = (p.rotation + deg + 360) % 360 } }
    changed()
  }

  @objc private func deletePages() {
    guard let doc = pdfDoc else { return }
    let idx = selectedIndexes
    guard !idx.isEmpty else { return }
    guard idx.count < doc.pageCount else { NSSound.beep(); tab?.flash("A PDF needs at least one page"); return }
    for i in idx.reversed() { doc.removePage(at: i) }
    changed()
  }

  @objc private func duplicate() {
    guard let doc = pdfDoc, let last = selectedIndexes.last else { return }
    var at = last + 1
    var inserted: [PDFPage] = []
    for i in selectedIndexes {
      if let copy = doc.page(at: i)?.copy() as? PDFPage { doc.insert(copy, at: at); inserted.append(copy); at += 1 }
    }
    changed(select: inserted)
  }

  @objc private func insertBlank() {
    guard let doc = pdfDoc else { return }
    let ref = selectedIndexes.last.flatMap { doc.page(at: $0) } ?? doc.page(at: doc.pageCount - 1)
    let size = ref.map { PDFOps.displaySize(of: $0) } ?? PageSizePreset.letter.size
    guard let blank = PDFOps.blank(size: size, pages: 1)?.page(at: 0) else { return }
    let at = (selectedIndexes.last ?? (doc.pageCount - 1)) + 1
    doc.insert(blank, at: min(at, doc.pageCount))
    changed(select: [blank])
  }

  @objc private func insertFromFile() {
    guard let w = window, let doc = pdfDoc else { return }
    let panel = NSOpenPanel()
    panel.allowedContentTypes = [.pdf]
    panel.allowsMultipleSelection = false
    panel.prompt = "Insert"
    panel.beginSheetModal(for: w) { [weak self] r in
      guard r == .OK, let url = panel.url, let src = PDFDocument(url: url), let self else { return }
      var at = (self.selectedIndexes.last ?? (doc.pageCount - 1)) + 1
      var inserted: [PDFPage] = []
      for i in 0..<src.pageCount {
        if let p = src.page(at: i)?.copy() as? PDFPage { doc.insert(p, at: min(at, doc.pageCount)); inserted.append(p); at += 1 }
      }
      self.changed(select: inserted)
    }
  }

  @objc private func extract() {
    guard let doc = pdfDoc else { return }
    let out = PDFDocument()
    for i in selectedIndexes { if let p = doc.page(at: i)?.copy() as? PDFPage { out.insert(p, at: out.pageCount) } }
    guard out.pageCount > 0 else { return }
    finish(extracted: out)
  }

  @objc private func donePressed() { finish(extracted: nil) }

  private func finish(extracted: PDFDocument?) {
    if let w = window { w.sheetParent?.endSheet(w); w.orderOut(nil) }
    thumbs.pdfView = nil
    let cb = onDone
    ManagePagesSheet.current = nil
    cb?(extracted)
  }
}
