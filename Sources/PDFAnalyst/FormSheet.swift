import AppKit
import PDFKit

/// Sheet to fill AcroForm text fields and add a drawn signature.
@MainActor
final class FormSheet: NSWindowController, NSTableViewDataSource, NSTableViewDelegate, NSTextFieldDelegate {

  private let pdfDocument: PDFDocument
  private weak var tab: PDFTabController?
  private let table = NSTableView()
  private var widgets: [PDFAnnotation] = []
  private let valueField = NSTextField()
  private let setButton = NSButton(title: "Set Value", target: nil, action: nil)
  private let emptyLabel = NSTextField(wrappingLabelWithString: "This document has no form fields.\nYou can still add one of your saved signatures to the current page.")
  private weak var parentWindow: NSWindow?
  private var onFinish: (() -> Void)?
  private var signaturesSheet: SignaturesSheet?

  init(document: PDFDocument, tab: PDFTabController) {
    self.pdfDocument = document
    self.tab = tab
    let w = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 640, height: 440),
      styleMask: [.titled, .resizable],
      backing: .buffered, defer: false)
    w.title = "Fill Form"
    w.minSize = NSSize(width: 520, height: 340)
    super.init(window: w)
    collectWidgets()
    buildUI()
  }

  required init?(coder: NSCoder) { fatalError() }

  // MARK: - widgets

  private func isWidget(_ ann: PDFAnnotation) -> Bool {
    // Modern PDFKit vends plain PDFAnnotation objects for widgets; older paths may
    // still produce the legacy subclasses, so accept both.
    ann.type == "Widget" || ann is PDFAnnotationTextWidget || ann is PDFAnnotationButtonWidget
  }

  private func isTextField(_ ann: PDFAnnotation) -> Bool {
    ann is PDFAnnotationTextWidget || ann.widgetFieldType == .text
  }

  private func collectWidgets() {
    widgets = []
    for i in 0..<pdfDocument.pageCount {
      guard let page = pdfDocument.page(at: i) else { continue }
      for ann in page.annotations where isWidget(ann) { widgets.append(ann) }
    }
  }

  private func kind(of ann: PDFAnnotation) -> String {
    if isTextField(ann) { return "Text" }
    if ann.widgetFieldType == .button {
      switch ann.widgetControlType {
      case .checkBoxControl: return "Checkbox"
      case .radioButtonControl: return "Radio"
      default: return "Button"
      }
    }
    if ann.widgetFieldType == .choice { return "Choice" }
    return ann is PDFAnnotationButtonWidget ? "Button" : "Widget"
  }

  private func value(of ann: PDFAnnotation) -> String {
    if isTextField(ann) { return ann.widgetStringValue ?? "" }
    if ann.widgetFieldType == .button, ann.widgetControlType != .pushButtonControl {
      return ann.buttonWidgetState == .onState ? "On" : "Off"
    }
    return ann.widgetStringValue ?? ""
  }

  private func pageNumber(of ann: PDFAnnotation) -> Int {
    guard let page = ann.page else { return 0 }
    return pdfDocument.index(for: page) + 1
  }

  // MARK: - UI

  private func buildUI() {
    guard let content = window?.contentView else { return }

    let title = NSTextField(labelWithString: "Fill Form")
    title.font = .systemFont(ofSize: 15, weight: .semibold)
    let subtitle = NSTextField(wrappingLabelWithString:
      "Select a text field, type its value, then choose Set Value. Changes stay editable when you save. Checkboxes and radio buttons are listed for reference.")
    subtitle.font = .systemFont(ofSize: 12)
    subtitle.textColor = .secondaryLabelColor

    // Table: Page · Field · Type · Value
    let cols: [(String, String, CGFloat)] = [("page", "Page", 48), ("field", "Field", 200), ("kind", "Type", 80), ("value", "Value", 200)]
    for (id, label, width) in cols {
      let c = NSTableColumn(identifier: .init(id))
      c.title = label
      c.width = width
      c.minWidth = id == "page" ? 40 : 60
      c.resizingMask = id == "page" ? [] : .userResizingMask
      table.addTableColumn(c)
    }
    table.style = .inset
    table.usesAlternatingRowBackgroundColors = true
    table.rowHeight = 24
    table.columnAutoresizingStyle = .lastColumnOnlyAutoresizingStyle
    table.dataSource = self
    table.delegate = self
    table.target = self
    table.doubleAction = #selector(focusValue)
    table.setAccessibilityLabel("Form fields")

    let scroll = NSScrollView()
    scroll.documentView = table
    scroll.hasVerticalScroller = true
    scroll.autohidesScrollers = true
    scroll.borderType = .noBorder
    scroll.translatesAutoresizingMaskIntoConstraints = false

    emptyLabel.alignment = .center
    emptyLabel.textColor = .secondaryLabelColor
    emptyLabel.font = .systemFont(ofSize: 13)
    emptyLabel.translatesAutoresizingMaskIntoConstraints = false
    emptyLabel.isHidden = !widgets.isEmpty

    let valueLabel = NSTextField(labelWithString: "Value:")
    valueLabel.alignment = .right
    valueField.placeholderString = widgets.isEmpty ? "No fields" : "Select a text field"
    valueField.delegate = self
    valueField.setAccessibilityLabel("Value for selected field")
    valueField.target = self
    valueField.action = #selector(setSelected)
    setButton.target = self
    setButton.action = #selector(setSelected)
    setButton.bezelStyle = .rounded
    let valueRow = NSStackView(views: [valueLabel, valueField, setButton])
    valueRow.orientation = .horizontal
    valueRow.spacing = 8
    valueField.setContentHuggingPriority(.defaultLow, for: .horizontal)

    let sigBtn = NSButton(title: "Add Signature…",
                          image: Brand.symbol("signature", "Signature", pointSize: 12) ?? NSImage(),
                          target: self, action: #selector(addSignature))
    sigBtn.imagePosition = .imageLeading
    sigBtn.bezelStyle = .rounded
    sigBtn.toolTip = "Place a saved signature on the current page"
    let done = NSButton(title: "Done", target: self, action: #selector(closeSheet))
    done.bezelStyle = .rounded
    done.keyEquivalent = "\u{1b}"   // Esc closes; Return sets a value
    let spacer = NSView()
    spacer.setContentHuggingPriority(.init(1), for: .horizontal)
    let buttons = NSStackView(views: [sigBtn, spacer, done])
    buttons.orientation = .horizontal
    buttons.spacing = 8

    let header = NSStackView(views: [title, subtitle])
    header.orientation = .vertical
    header.alignment = .leading
    header.spacing = 4

    for v in [header, scroll, emptyLabel, valueRow, buttons] as [NSView] {
      v.translatesAutoresizingMaskIntoConstraints = false
      content.addSubview(v)
    }
    let m: CGFloat = 20
    NSLayoutConstraint.activate([
      header.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: m),
      header.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -m),
      header.topAnchor.constraint(equalTo: content.topAnchor, constant: m),
      subtitle.widthAnchor.constraint(equalTo: header.widthAnchor),

      scroll.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: m - 8),
      scroll.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -(m - 8)),
      scroll.topAnchor.constraint(equalTo: header.bottomAnchor, constant: 12),
      scroll.bottomAnchor.constraint(equalTo: valueRow.topAnchor, constant: -12),

      emptyLabel.centerXAnchor.constraint(equalTo: scroll.centerXAnchor),
      emptyLabel.centerYAnchor.constraint(equalTo: scroll.centerYAnchor),
      emptyLabel.widthAnchor.constraint(lessThanOrEqualTo: scroll.widthAnchor, constant: -40),

      valueRow.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: m),
      valueRow.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -m),
      valueRow.bottomAnchor.constraint(equalTo: buttons.topAnchor, constant: -16),

      buttons.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: m),
      buttons.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -m),
      buttons.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -m),
    ])
    updateValueControls()
  }

  /// Presents the form as a sheet on `window` (falls back to a standalone window).
  @discardableResult
  static func present(on window: NSWindow?, document: PDFDocument, tab: PDFTabController,
                      completion: (() -> Void)? = nil) -> FormSheet {
    let sheet = FormSheet(document: document, tab: tab)
    sheet.parentWindow = window
    sheet.onFinish = completion
    guard let w = sheet.window else { return sheet }
    if let window {
      window.beginSheet(w, completionHandler: nil)
    } else {
      w.center()
      sheet.showWindow(nil)
    }
    return sheet
  }

  // MARK: - actions

  private var selectedWidget: PDFAnnotation? {
    let r = table.selectedRow
    return (r >= 0 && r < widgets.count) ? widgets[r] : nil
  }

  private func updateValueControls() {
    let editable = selectedWidget.map { isTextField($0) } ?? false
    valueField.isEnabled = editable
    setButton.isEnabled = editable && valueField.stringValue != (selectedWidget.map { value(of: $0) } ?? "")
    if let w = selectedWidget, !editable {
      valueField.stringValue = ""
      valueField.placeholderString = "\(kind(of: w)) fields can’t be set here"
    } else if selectedWidget == nil {
      valueField.placeholderString = widgets.isEmpty ? "No fields" : "Select a text field"
    }
  }

  @objc private func focusValue() {
    guard let w = selectedWidget, isTextField(w) else { return }
    window?.makeFirstResponder(valueField)
  }

  func controlTextDidChange(_ obj: Notification) { updateValueControls() }

  @objc private func setSelected() {
    guard let ann = selectedWidget, isTextField(ann) else { return }
    let v = valueField.stringValue
    if let tw = ann as? PDFAnnotationTextWidget {
      tw.setStringValue(v)
    } else {
      ann.widgetStringValue = v
    }
    tab?.pdfView.layoutDocumentView()
    let row = table.selectedRow
    table.reloadData(forRowIndexes: IndexSet(integer: row), columnIndexes: IndexSet(integersIn: 0..<table.numberOfColumns))
    updateValueControls()
  }

  @objc private func addSignature() {
    guard let sheetWindow = window else { return }
    let sheet = SignaturesSheet()
    signaturesSheet = sheet
    sheet.run(on: sheetWindow) { [weak self] image in
      self?.signaturesSheet = nil
      guard let image, let self, let tab = self.tab, let page = tab.pdfView.currentPage else { return }
      tab.placeSignature(image, in: nil, on: page)
    }
  }

  @objc private func closeSheet() {
    guard let w = window else { return }
    if let parent = w.sheetParent { parent.endSheet(w) } else { w.orderOut(nil) }
    onFinish?()
    onFinish = nil
  }

  // MARK: - table

  func numberOfRows(in tableView: NSTableView) -> Int { widgets.count }

  func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
    guard row < widgets.count, let id = tableColumn?.identifier.rawValue else { return nil }
    let ann = widgets[row]
    let editable = isTextField(ann)
    let secondary: NSColor = editable ? .labelColor : .secondaryLabelColor
    switch id {
    case "page":
      return makeTextCell(in: tableView, id: "FormPage", text: "\(pageNumber(of: ann))",
                          font: .monospacedDigitSystemFont(ofSize: 12, weight: .regular), color: .secondaryLabelColor)
    case "field":
      let name = (ann.fieldName?.isEmpty == false) ? ann.fieldName! : "Field \(row + 1)"
      return makeTextCell(in: tableView, id: "FormField", text: name, color: secondary)
    case "kind":
      return makeTextCell(in: tableView, id: "FormKind", text: kind(of: ann), color: .secondaryLabelColor)
    default:
      return makeTextCell(in: tableView, id: "FormValue", text: value(of: ann), color: secondary)
    }
  }

  func tableViewSelectionDidChange(_ notification: Notification) {
    if let ann = selectedWidget {
      valueField.stringValue = isTextField(ann) ? value(of: ann) : ""
      // Show the field on the page behind the sheet.
      if let page = ann.page { tab?.pdfView.go(to: ann.bounds, on: page) }
    }
    updateValueControls()
  }
}
