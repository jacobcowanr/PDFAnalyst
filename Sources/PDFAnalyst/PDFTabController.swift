import AppKit
import PDFKit

enum AnnotationTool: String, CaseIterable {
  case select = "Select"
  case highlight = "Highlight"
  case underline = "Underline"
  case strikeout = "Strikethrough"
  case note = "Note"
  case ink = "Ink"
  case rect = "Rectangle"
  case ellipse = "Ellipse"
  case line = "Line"
  case freeText = "Text Box"
  case signature = "Signature"
  case editText = "Edit Text"
  case insertText = "Insert Text"
  case measure = "Measure"
  case redact = "Redact"
  case textField = "Text Field"
  case checkbox = "Checkbox"
  case editFields = "Edit Fields"

  var symbolName: String {
    switch self {
    case .select: return "cursorarrow"
    case .highlight: return "highlighter"
    case .underline: return "underline"
    case .strikeout: return "strikethrough"
    case .note: return "note.text"
    case .ink: return "scribble"
    case .rect: return "rectangle"
    case .ellipse: return "circle"
    case .line: return "line.diagonal"
    case .freeText: return "character.textbox"
    case .signature: return "signature"
    case .editText: return "character.cursor.ibeam"
    case .insertText: return "text.insert"
    case .measure: return "ruler"
    case .redact: return "rectangle.inset.filled"
    case .textField: return "character.textbox.badge.sparkles"
    case .checkbox: return "checkmark.square"
    case .editFields: return "rectangle.dashed"
    }
  }

  var help: String {
    switch self {
    case .select: return "Select text and objects"
    case .highlight: return "Highlight — select text to highlight it"
    case .underline: return "Underline — select text to underline it"
    case .strikeout: return "Strikethrough — select text to strike it out"
    case .note: return "Note — click on the page to add a note"
    case .ink: return "Draw — freehand ink"
    case .rect: return "Rectangle — drag on the page"
    case .ellipse: return "Ellipse — drag on the page"
    case .line: return "Line — drag on the page"
    case .freeText: return "Text Box — click on the page to add text"
    case .signature: return "Sign — place one of your saved signatures"
    case .editText: return "Edit Text — click a line of text to change it"
    case .insertText: return "Insert — click where new text goes (redline)"
    case .measure: return "Measure — drag between two points"
    case .redact: return "Redact — drag over content to remove"
    case .textField: return "Text Field — drag to add a fillable field"
    case .checkbox: return "Checkbox — click to add a fillable checkbox"
    case .editFields: return "Edit Fields — move, resize, rename (double-click) or delete form fields"
    }
  }

  /// Tools that need the drawing overlay to capture clicks/drags.
  var usesOverlay: Bool {
    switch self {
    case .ink, .rect, .ellipse, .line, .signature, .note, .freeText,
         .editText, .insertText, .measure, .redact, .textField, .checkbox: return true
    default: return false
    }
  }

  var markupSubtype: PDFAnnotationSubtype? {
    switch self {
    case .highlight: return .highlight
    case .underline: return .underline
    case .strikeout: return .strikeOut
    default: return nil
    }
  }
}

/// PDFView that reports mouse-up so text-markup tools can apply to the fresh selection.
@MainActor
final class AnalystPDFView: PDFView {
  var onMouseUp: (() -> Void)?
  /// True while the Select tool is active, so placed signatures can be moved.
  var canEditSignatures: () -> Bool = { true }
  /// True while Edit Fields is active: form fields are moved and resized instead of filled in.
  var isEditingFields: () -> Bool = { false }
  /// Called on a double-click on a form field while editing fields.
  var onRenameField: ((PDFAnnotation) -> Void)?
  /// The signature or form field last clicked; Delete removes it.
  private(set) weak var selectedSignature: PDFAnnotation? {
    didSet { if oldValue !== selectedSignature { onSelectionChange?() } }
  }
  var onSelectionChange: (() -> Void)?
  /// The object being dragged moved.
  var onDragMove: (() -> Void)?
  private var dragging: PDFAnnotation?
  private var dragStart = NSPoint.zero
  private var dragStartBounds = CGRect.zero
  private var resizing = false

  private func signature(at event: NSEvent) -> (PDFAnnotation, PDFPage, NSPoint)? {
    let vp = convert(event.locationInWindow, from: nil)
    let fields = isEditingFields()
    guard fields || canEditSignatures(), let page = page(for: vp, nearest: false) else { return nil }
    let pp = convert(vp, to: page)
    let slop = 6 / max(scaleFactor, 0.1)
    guard let a = page.annotations.last(where: {
      (fields ? PDFOps.isFormField($0) : $0.userName == AnalystMark.signature)
        && $0.bounds.insetBy(dx: -slop, dy: -slop).contains(pp)
    }) else { return nil }
    return (a, page, pp)
  }

  override func mouseDown(with event: NSEvent) {
    if let (a, _, pp) = signature(at: event) {
      if event.clickCount == 2, PDFOps.isFormField(a) {
        selectedSignature = a
        onRenameField?(a)
        return
      }
      selectedSignature = a
      dragging = a
      dragStart = pp
      dragStartBounds = a.bounds
      // Grabbing near the bottom-right corner resizes; anywhere else moves.
      let corner = 14 / max(scaleFactor, 0.1)
      resizing = abs(pp.x - a.bounds.maxX) < corner && abs(pp.y - a.bounds.minY) < corner
      window?.makeFirstResponder(self)
      return
    }
    selectedSignature = nil
    if isEditingFields() { return }   // don't start typing into fields while laying them out
    super.mouseDown(with: event)
  }

  override func mouseDragged(with event: NSEvent) {
    guard let a = dragging, let page = a.page else { super.mouseDragged(with: event); return }
    let pp = convert(convert(event.locationInWindow, from: nil), to: page)
    let dx = pp.x - dragStart.x, dy = pp.y - dragStart.y
    let b = dragStartBounds
    if resizing && PDFOps.isFormField(a) {
      let w = max(8, b.width + dx), h = max(8, b.height - dy)
      a.bounds = CGRect(x: b.minX, y: b.maxY - h, width: w, height: h)
    } else if resizing {
      let aspect = b.height / max(b.width, 1)
      let w = max(30, b.width + dx)
      a.bounds = CGRect(x: b.minX, y: b.maxY - w * aspect, width: w, height: w * aspect)
    } else {
      a.bounds = b.offsetBy(dx: dx, dy: dy)
    }
    setNeedsDisplay(bounds)
    onDragMove?()
  }

  override func mouseUp(with event: NSEvent) {
    if dragging != nil { dragging = nil; return }
    super.mouseUp(with: event)
    onMouseUp?()
  }

  override func keyDown(with event: NSEvent) {
    if let a = selectedSignature, event.keyCode == 51 || event.keyCode == 117 {
      a.page?.removeAnnotation(a)
      selectedSignature = nil
      layoutDocumentView()
      return
    }
    super.keyDown(with: event)
  }

  override func resetCursorRects() {
    super.resetCursorRects()
  }
}

/// One open PDF document inside a tab: annotation bar + PDFView + drawing overlay.
@MainActor
final class PDFTabController: NSViewController {

  let document: PDFDocument
  var sourceURL: URL?
  /// Name shown for a document that has never been saved (e.g. "Merged").
  var displayName: String?
  /// Tab / window title.
  var tabTitle: String { sourceURL?.lastPathComponent ?? displayName.map { "\($0).pdf" } ?? "Untitled" }
  let pdfView = AnalystPDFView()
  private let overlay = DrawingOverlayView()
  private let fieldOutlines = FieldOutlineView()
  private let aiPanel = AIPanelView()
  private var aiPanelWidth: NSLayoutConstraint!
  var isAssistantVisible: Bool { !aiPanel.isHidden }
  var tool: AnnotationTool = .select {
    didSet {
      overlay.tool = tool
      refreshToolButtons()
      // Field outlines show only while editing fields.
      fieldOutlines.isHidden = tool != .editFields
      fieldOutlines.needsDisplay = true
    }
  }
  var drawColor: NSColor = .systemYellow {
    didSet { overlay.strokeColor = drawColor; refreshSwatches() }
  }
  var lineWidth: CGFloat = 3 {
    didSet { overlay.lineWidth = lineWidth; widthLabel.stringValue = "\(Int(lineWidth)) pt" }
  }

  /// Called when anything the window chrome mirrors changes (toolbar toggle state, file URL).
  var onChromeChange: (() -> Void)?

  private let annotationBar = BarBackgroundView()
  private var barVisibleConstraint: NSLayoutConstraint!
  private var barHiddenConstraint: NSLayoutConstraint!
  private var toolButtons: [ToolButton] = []
  private var swatchButtons: [SwatchButton] = []
  private let colorWell = NSColorWell(style: .minimal)
  private let widthLabel = NSTextField(labelWithString: "3 pt")
  private var formSheet: FormSheet?
  private var signaturesSheet: SignaturesSheet?
  /// The saved signature waiting to be placed with the Signature tool.
  var pendingSignature: NSImage?

  var isAnnotationBarVisible: Bool { !annotationBar.isHidden }

  init(document: PDFDocument, sourceURL: URL?) {
    self.document = document
    self.sourceURL = sourceURL
    super.init(nibName: nil, bundle: nil)
  }

  required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

  override func loadView() {
    let container = NSView(frame: NSRect(x: 0, y: 0, width: 900, height: 700))

    pdfView.translatesAutoresizingMaskIntoConstraints = false
    pdfView.document = document
    pdfView.displayMode = .singlePageContinuous
    pdfView.autoScales = true
    pdfView.backgroundColor = Brand.canvas
    pdfView.pageShadowsEnabled = true
    pdfView.displaysPageBreaks = true
    pdfView.minScaleFactor = 0.25
    pdfView.maxScaleFactor = 6.0
    pdfView.onMouseUp = { [weak self] in self?.applyMarkupToSelectionIfNeeded() }
    pdfView.canEditSignatures = { [weak self] in self?.tool == .select }
    pdfView.isEditingFields = { [weak self] in self?.tool == .editFields }
    pdfView.onRenameField = { [weak self] field in self?.renameField(field) }
    container.addSubview(pdfView)

    fieldOutlines.translatesAutoresizingMaskIntoConstraints = false
    fieldOutlines.pdfView = pdfView
    fieldOutlines.isHidden = true
    container.addSubview(fieldOutlines)
    pdfView.onSelectionChange = { [weak self] in self?.fieldOutlines.needsDisplay = true }
    pdfView.onDragMove = { [weak self] in self?.fieldOutlines.needsDisplay = true }
    for name in [Notification.Name.PDFViewScaleChanged, .PDFViewPageChanged, .PDFViewVisiblePagesChanged] {
      NotificationCenter.default.addObserver(forName: name, object: pdfView, queue: .main) { [weak self] _ in
        MainActor.assumeIsolated { self?.fieldOutlines.needsDisplay = true }
      }
    }

    overlay.translatesAutoresizingMaskIntoConstraints = false
    overlay.tab = self
    overlay.isHidden = true
    overlay.strokeColor = drawColor
    overlay.lineWidth = lineWidth
    container.addSubview(overlay)

    annotationBar.translatesAutoresizingMaskIntoConstraints = false
    container.addSubview(annotationBar)

    aiPanel.translatesAutoresizingMaskIntoConstraints = false
    aiPanel.tab = self
    aiPanel.isHidden = true
    container.addSubview(aiPanel)
    aiPanelWidth = aiPanel.widthAnchor.constraint(equalToConstant: 0)

    barVisibleConstraint = pdfView.topAnchor.constraint(equalTo: annotationBar.bottomAnchor)
    barHiddenConstraint = pdfView.topAnchor.constraint(equalTo: container.topAnchor)

    NSLayoutConstraint.activate([
      annotationBar.leadingAnchor.constraint(equalTo: container.leadingAnchor),
      annotationBar.trailingAnchor.constraint(equalTo: container.trailingAnchor),
      annotationBar.topAnchor.constraint(equalTo: container.topAnchor),
      annotationBar.heightAnchor.constraint(equalToConstant: 40),

      barVisibleConstraint,
      pdfView.leadingAnchor.constraint(equalTo: container.leadingAnchor),
      pdfView.trailingAnchor.constraint(equalTo: aiPanel.leadingAnchor),
      pdfView.bottomAnchor.constraint(equalTo: container.bottomAnchor),
      aiPanel.topAnchor.constraint(equalTo: pdfView.topAnchor),
      aiPanel.bottomAnchor.constraint(equalTo: container.bottomAnchor),
      aiPanel.trailingAnchor.constraint(equalTo: container.trailingAnchor),
      aiPanelWidth,

      fieldOutlines.leadingAnchor.constraint(equalTo: pdfView.leadingAnchor),
      fieldOutlines.trailingAnchor.constraint(equalTo: pdfView.trailingAnchor),
      fieldOutlines.topAnchor.constraint(equalTo: pdfView.topAnchor),
      fieldOutlines.bottomAnchor.constraint(equalTo: pdfView.bottomAnchor),
      overlay.leadingAnchor.constraint(equalTo: pdfView.leadingAnchor),
      overlay.trailingAnchor.constraint(equalTo: pdfView.trailingAnchor),
      overlay.topAnchor.constraint(equalTo: pdfView.topAnchor),
      overlay.bottomAnchor.constraint(equalTo: pdfView.bottomAnchor),
    ])

    view = container
    buildAnnotationToolbar()
    updateOverlayVisibility()
  }

  /// PDFView picks its auto scale while it is still zero-sized, which leaves new tabs at the
  /// 25% minimum. Re-fit once the tab has its real size.
  private var didInitialFit = false
  override func viewDidLayout() {
    super.viewDidLayout()
    guard !didInitialFit, pdfView.bounds.width > 200, pdfView.bounds.height > 200 else { return }
    didInitialFit = true
    pdfView.autoScales = false
    pdfView.autoScales = true
    // Re-fitting keeps the old centre point, which lands mid-document; start at the top.
    if let first = document.page(at: 0) {
      pdfView.go(to: CGRect(x: 0, y: first.bounds(for: .cropBox).maxY, width: 1, height: 1), on: first)
    }
    onChromeChange?()
  }

  // MARK: - annotation toolbar

  private func fixedGap(_ w: CGFloat) -> NSView {
    let v = NSView()
    v.translatesAutoresizingMaskIntoConstraints = false
    v.widthAnchor.constraint(equalToConstant: w).isActive = true
    return v
  }

  private func buildAnnotationToolbar() {
    let bar = NSStackView()
    bar.orientation = .horizontal
    bar.spacing = 2
    bar.alignment = .centerY
    bar.translatesAutoresizingMaskIntoConstraints = false

    // Grouped tools: select | text markup | notes & text | drawing | sign
    let groups: [[AnnotationTool]] = [
      [.select],
      [.highlight, .underline, .strikeout],
      [.note, .freeText, .editText, .insertText],
      [.ink, .rect, .ellipse, .line],
      [.measure, .redact],
      [.signature],
      [.textField, .checkbox, .editFields],
    ]
    for (gi, group) in groups.enumerated() {
      if gi > 0 {
        bar.addArrangedSubview(fixedGap(6))
        bar.addArrangedSubview(makeToolbarDivider())
        bar.addArrangedSubview(fixedGap(6))
      }
      for t in group {
        let b = ToolButton(tool: t)
        b.target = self
        b.action = #selector(toolButtonPressed(_:))
        toolButtons.append(b)
        bar.addArrangedSubview(b)
      }
    }

    let spacer = NSView()
    spacer.setContentHuggingPriority(.init(1), for: .horizontal)
    spacer.setContentCompressionResistancePriority(.init(1), for: .horizontal)
    bar.addArrangedSubview(spacer)

    // Color: muted preset swatches + a custom well.
    for (name, color) in Brand.swatches {
      let s = SwatchButton(color: color, name: name)
      s.target = self
      s.action = #selector(swatchPressed(_:))
      swatchButtons.append(s)
      bar.addArrangedSubview(s)
    }
    colorWell.color = drawColor
    colorWell.target = self
    colorWell.action = #selector(colorChanged(_:))
    colorWell.toolTip = "Custom color"
    colorWell.setAccessibilityLabel("Custom annotation color")
    colorWell.translatesAutoresizingMaskIntoConstraints = false
    colorWell.widthAnchor.constraint(equalToConstant: 34).isActive = true
    colorWell.heightAnchor.constraint(equalToConstant: 22).isActive = true
    bar.addArrangedSubview(colorWell)
    bar.setCustomSpacing(10, after: colorWell)

    bar.addArrangedSubview(makeToolbarDivider())
    bar.addArrangedSubview(fixedGap(6))

    let widthIcon = NSImageView(image: Brand.symbol("lineweight", "Line width", pointSize: 12) ?? NSImage())
    widthIcon.contentTintColor = .secondaryLabelColor
    bar.addArrangedSubview(widthIcon)
    widthLabel.font = .monospacedDigitSystemFont(ofSize: 11, weight: .regular)
    widthLabel.textColor = .secondaryLabelColor
    widthLabel.alignment = .right
    widthLabel.translatesAutoresizingMaskIntoConstraints = false
    widthLabel.widthAnchor.constraint(equalToConstant: 34).isActive = true
    widthLabel.setAccessibilityElement(false)
    bar.addArrangedSubview(widthLabel)
    let stepper = NSStepper()
    stepper.minValue = 1
    stepper.maxValue = 12
    stepper.increment = 1
    stepper.doubleValue = Double(lineWidth)
    stepper.controlSize = .small
    stepper.target = self
    stepper.action = #selector(widthChanged(_:))
    stepper.toolTip = "Line width"
    stepper.setAccessibilityLabel("Line width")
    bar.addArrangedSubview(stepper)
    bar.setCustomSpacing(12, after: stepper)

    bar.addArrangedSubview(makeToolbarDivider())
    bar.addArrangedSubview(fixedGap(8))

    let formBtn = NSButton(title: "Fill Form…",
                           image: Brand.symbol("list.bullet.rectangle", "Fill Form", pointSize: 12) ?? NSImage(),
                           target: self, action: #selector(fillForm))
    formBtn.imagePosition = .imageLeading
    formBtn.bezelStyle = .rounded
    formBtn.controlSize = .small
    formBtn.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
    formBtn.toolTip = "Fill form fields and add a drawn signature"
    bar.addArrangedSubview(formBtn)

    annotationBar.addSubview(bar)
    NSLayoutConstraint.activate([
      bar.leadingAnchor.constraint(equalTo: annotationBar.leadingAnchor, constant: 10),
      bar.trailingAnchor.constraint(equalTo: annotationBar.trailingAnchor, constant: -10),
      bar.centerYAnchor.constraint(equalTo: annotationBar.centerYAnchor),
    ])
    refreshToolButtons()
    refreshSwatches()
  }

  private func refreshToolButtons() {
    for b in toolButtons { b.isActive = (b.tool == tool) }
  }

  private func refreshSwatches() {
    for s in swatchButtons { s.isChosen = s.swatchColor.isClose(to: drawColor) }
    if !colorWell.color.isClose(to: drawColor) { colorWell.color = drawColor }
  }

  @objc private func toolButtonPressed(_ sender: ToolButton) {
    if sender.tool == .signature && tool != .signature { chooseSignature(); return }
    // Clicking the active tool again returns to Select, like most editors.
    tool = (sender.tool == tool && tool != .select) ? .select : sender.tool
    updateOverlayVisibility()
  }

  @objc private func swatchPressed(_ sender: SwatchButton) { drawColor = sender.swatchColor }
  @objc private func colorChanged(_ sender: NSColorWell) { drawColor = sender.color }
  @objc private func widthChanged(_ sender: NSStepper) { lineWidth = CGFloat(sender.doubleValue) }

  private func updateOverlayVisibility() {
    overlay.isHidden = !tool.usesOverlay
    overlay.window?.invalidateCursorRects(for: overlay)
    if tool.markupSubtype != nil {
      // If text is already selected, a markup tool applies to it straight away.
      applyMarkupToSelectionIfNeeded()
    } else if tool != .select {
      pdfView.currentSelection = nil
    }
  }

  private func applyMarkupToSelectionIfNeeded() {
    guard let subtype = tool.markupSubtype,
          let sel = pdfView.currentSelection,
          !(sel.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
    addMarkup(subtype)
    pdfView.clearSelection()
  }

  /// Shows the markup bar (if hidden) and switches to `t`. Used by Home tool cards.
  func activateTool(_ t: AnnotationTool) {
    if annotationBar.isHidden { toggleAnnotationToolbar() }
    tool = t
    updateOverlayVisibility()
    onChromeChange?()
  }

  func openFormSheet() { fillForm() }

  /// Opens the saved-signatures sheet; picking one arms the Signature tool to place it.
  func chooseSignature() {
    // One sheet at a time: menu items stay enabled while a sheet is up.
    guard let w = view.window, signaturesSheet == nil, w.attachedSheet == nil else { return }
    let sheet = SignaturesSheet()
    signaturesSheet = sheet
    sheet.run(on: w) { [weak self] image in
      guard let self else { return }
      self.signaturesSheet = nil
      guard let image else { return }
      self.pendingSignature = image
      self.activateTool(.signature)
      self.flash("Click where the signature goes, or drag to size it")
    }
  }

  /// Places `image` as a signature stamp. `rect` nil = centred in the visible part of `page`.
  func placeSignature(_ image: NSImage, in rect: CGRect?, on page: PDFPage) {
    let aspect = image.size.height / max(image.size.width, 1)
    var r: CGRect
    if let rect { r = rect } else {
      let c = pdfView.convert(NSPoint(x: pdfView.bounds.midX, y: pdfView.bounds.midY), to: page)
      let w: CGFloat = 180
      r = CGRect(x: c.x - w / 2, y: c.y - w * aspect / 2, width: w, height: w * aspect)
    }
    // Keep it on the page.
    let pb = page.bounds(for: .cropBox)
    if r.width > pb.width * 0.9 { r.size = CGSize(width: pb.width * 0.9, height: pb.width * 0.9 * aspect) }
    r.origin.x = min(max(r.minX, pb.minX), pb.maxX - r.width)
    r.origin.y = min(max(r.minY, pb.minY), pb.maxY - r.height)
    let stamp = ImageStampAnnotation(image: image, bounds: r)
    page.addAnnotation(stamp)
    pdfView.layoutDocumentView()
    tool = .select
    updateOverlayVisibility()
    onChromeChange?()
    flash("Signature placed. Drag to move, drag its corner to resize, Delete to remove.")
  }

  // MARK: - creating forms

  /// Create Form: finds blank lines, boxes and checkbox squares and turns them into fields,
  /// then switches to Edit Fields so they can be adjusted.
  func createForm() {
    let added = PDFOps.addDetectedFormFields(to: document)
    activateTool(.editFields)
    pdfView.layoutDocumentView()
    pdfView.documentView?.needsDisplay = true
    fieldOutlines.needsDisplay = true
    if added > 0 {
      flash("Added \(added) field\(added == 1 ? "" : "s"). Drag to move, drag a corner to resize, double-click to rename, Delete to remove.")
    } else {
      flash("No blank lines or boxes found. Use Text Field or Checkbox to add fields by hand.")
    }
  }

  /// Adds a field the user placed, asking for its name, then selects Edit Fields.
  func addFormField(_ kind: FormFieldKind, in rect: CGRect, on page: PDFPage) {
    let pb = page.bounds(for: .cropBox)
    var r = rect
    r.origin.x = min(max(r.minX, pb.minX), pb.maxX - r.width)
    r.origin.y = min(max(r.minY, pb.minY), pb.maxY - r.height)
    let suggested = PDFOps.uniqueFieldName(kind == .checkbox ? "Checkbox" : "Field", in: document)
    promptForText(title: kind == .checkbox ? "Add Checkbox" : "Add Text Field",
                  message: "Name the field. Other apps show this name when the form is filled in.",
                  confirm: "Add Field", initial: suggested) { [weak self] text in
      guard let self else { return }
      let name = PDFOps.uniqueFieldName(text, in: self.document)
      let field = PDFOps.makeFormField(kind, name: name, rect: r)
      page.addAnnotation(field)
      self.tool = .editFields
      self.updateOverlayVisibility()
      self.onChromeChange?()
      self.pdfView.layoutDocumentView()
      self.pdfView.documentView?.needsDisplay = true
      self.fieldOutlines.needsDisplay = true
    }
  }

  func renameField(_ field: PDFAnnotation) {
    promptForText(title: "Rename Field", message: "Field names must be unique in the document.",
                  confirm: "Rename", initial: field.fieldName ?? "") { [weak self] text in
      guard let self else { return }
      field.fieldName = PDFOps.uniqueFieldName(text, in: self.document, excluding: field)
      self.pdfView.documentView?.needsDisplay = true
      self.fieldOutlines.needsDisplay = true
      self.pdfView.setNeedsDisplay(self.pdfView.bounds)
    }
  }

  /// Shows or hides the AI Assistant panel beside the page.
  func toggleAssistant() {
    let show = aiPanel.isHidden
    aiPanel.isHidden = !show
    aiPanelWidth.constant = show ? 340 : 0
    aiPanel.refreshState()
    if show { aiPanel.focusInput() }
    onChromeChange?()
  }

  /// The assistant changed the document: redraw it.
  func documentChangedByAssistant() {
    pdfView.layoutDocumentView()
    pdfView.setNeedsDisplay(pdfView.bounds)
    fieldOutlines.needsDisplay = true
    onChromeChange?()
  }

  func toggleAnnotationToolbar() {
    let hide = !annotationBar.isHidden
    annotationBar.isHidden = hide
    barVisibleConstraint.isActive = !hide
    barHiddenConstraint.isActive = hide
    if hide { tool = .select; updateOverlayVisibility() }
    onChromeChange?()
  }

  // MARK: - zoom / rotate

  func zoomIn()  { pdfView.autoScales = false; pdfView.scaleFactor = min(pdfView.scaleFactor * 1.2, pdfView.maxScaleFactor) }
  func zoomOut() { pdfView.autoScales = false; pdfView.scaleFactor = max(pdfView.scaleFactor / 1.2, pdfView.minScaleFactor) }
  func actualSize() { pdfView.autoScales = false; pdfView.scaleFactor = 1.0 }
  func setZoom(_ scale: CGFloat) {
    pdfView.autoScales = false
    pdfView.scaleFactor = max(pdfView.minScaleFactor, min(scale, pdfView.maxScaleFactor))
  }

  func fitWidth() {
    pdfView.autoScales = false
    pdfView.scaleFactor = pdfView.scaleFactorForSizeToFit
  }

  func fitPage() {
    guard let page = pdfView.currentPage else { return }
    let pageRect = page.bounds(for: pdfView.displayBox)
    let visible = pdfView.bounds.size
    guard pageRect.width > 0, pageRect.height > 0 else { return }
    // Account for rotation: a 90/270° page is displayed sideways.
    let rotated = page.rotation % 180 != 0
    let pw = rotated ? pageRect.height : pageRect.width
    let ph = rotated ? pageRect.width : pageRect.height
    let sx = visible.width / pw
    let sy = visible.height / ph
    pdfView.autoScales = false
    pdfView.scaleFactor = max(pdfView.minScaleFactor, min(sx, sy))
  }

  // PDFPage.rotation is in degrees (0/90/180/270).
  func rotateLeft()  { if let p = pdfView.currentPage { p.rotation = (p.rotation + 270) % 360; pdfView.layoutDocumentView() } }
  func rotateRight() { if let p = pdfView.currentPage { p.rotation = (p.rotation + 90) % 360; pdfView.layoutDocumentView() } }

  // MARK: - save

  func save() {
    guard let url = sourceURL else { saveAs(); return }
    write(to: url)
  }

  func saveAs() {
    let panel = NSSavePanel()
    panel.allowedContentTypes = [.pdf]
    panel.nameFieldStringValue = sourceURL.map { $0.deletingPathExtension().lastPathComponent + "-analyst.pdf" } ?? (displayName ?? "Document") + ".pdf"
    if let w = view.window {
      panel.beginSheetModal(for: w) { [weak self] response in
        guard response == .OK, let url = panel.url else { return }
        self?.write(to: url)
      }
    } else {
      panel.begin { [weak self] response in
        guard response == .OK, let url = panel.url else { return }
        self?.write(to: url)
      }
    }
  }

  private func write(to url: URL) {
    // Preserve annotations as editable annotations on every save; flattening is
    // only appropriate for form widgets and is intentionally left off here.
    if PDFOps.writeDocument(document, to: url) {
      sourceURL = url
      (NSApp.delegate as? AppDelegate)?.addRecent(url)
      onChromeChange?()
      flash("Saved")
    } else {
      let a = NSAlert()
      a.alertStyle = .warning
      a.messageText = "Couldn’t save “\(url.lastPathComponent)”"
      a.informativeText = "Check that you can write to this location, then try again."
      a.addButton(withTitle: "OK")
      if let w = view.window { a.beginSheetModal(for: w, completionHandler: nil) } else { a.runModal() }
    }
  }

  // MARK: - annotations

  func addMarkup(_ subtype: PDFAnnotationSubtype) {
    guard let selection = pdfView.currentSelection, !selection.pages.isEmpty else {
      flash("Select some text first")
      return
    }
    var added = 0
    for line in selection.selectionsByLine() {
      for page in line.pages {
        let rect = line.bounds(for: page)
        guard rect.width > 0, rect.height > 0 else { continue }
        let ann = PDFAnnotation(bounds: rect, forType: subtype, withProperties: nil)
        ann.color = drawColor
        ann.page = page
        page.addAnnotation(ann)
        added += 1
      }
    }
    pdfView.layoutDocumentView()
    if added == 0 { flash("Select some text first") }
  }

  func addNote() {
    guard let page = pdfView.currentPage else { return }
    let center = pdfView.convert(NSPoint(x: pdfView.bounds.midX, y: pdfView.bounds.midY), to: page)
    addNote(text: "Note", at: center, on: page)
  }

  func addNote(text: String, at point: NSPoint, on page: PDFPage) {
    let rect = CGRect(x: point.x - 12, y: point.y - 12, width: 24, height: 24)
    let ann = PDFAnnotation(bounds: rect, forType: .text, withProperties: ["Contents": text])
    ann.contents = text
    ann.color = drawColor
    ann.page = page
    page.addAnnotation(ann)
    pdfView.layoutDocumentView()
  }

  func addFreeText(_ text: String, at point: NSPoint, on page: PDFPage) {
    // Typed text sits straight on the page (clear box, dark text), like filling in a paper form.
    let font = NSFont.systemFont(ofSize: 13)
    let size = (text as NSString).size(withAttributes: [.font: font])
    let rect = CGRect(x: point.x, y: point.y - 10,
                      width: max(60, ceil(size.width) + 12), height: ceil(size.height) + 8)
    let ann = PDFAnnotation(bounds: rect, forType: .freeText, withProperties: ["Contents": text])
    ann.contents = text
    ann.font = font
    ann.fontColor = .black
    ann.color = .clear
    let border = PDFBorder()
    border.lineWidth = 0
    ann.border = border
    ann.page = page
    page.addAnnotation(ann)
    pdfView.layoutDocumentView()
  }

  /// Adds an ink annotation. `color`/`width` default to the current tool settings.
  @discardableResult
  func addInk(path: NSBezierPath, on page: PDFPage, color: NSColor? = nil, width: CGFloat? = nil) -> PDFAnnotation {
    let w = width ?? lineWidth
    var b = path.bounds.insetBy(dx: -w, dy: -w)
    if b.width < 1 { b.size.width = 1 }
    if b.height < 1 { b.size.height = 1 }
    let ink = PDFAnnotationInk(bounds: b)
    ink.color = color ?? drawColor
    let border = PDFBorder()
    border.lineWidth = w
    ink.border = border
    ink.page = page
    // Ink paths are stored relative to the annotation's origin.
    let offset = b.origin
    ink.add(path.mapped { NSPoint(x: $0.x - offset.x, y: $0.y - offset.y) })
    page.addAnnotation(ink)
    pdfView.layoutDocumentView()
    return ink
  }

  func addShape(_ kind: PDFAnnotationSubtype, rect: CGRect, on page: PDFPage) {
    guard rect.width > 2, rect.height > 2 else { return }
    let ann = PDFAnnotation(bounds: rect, forType: kind, withProperties: nil)
    ann.color = drawColor
    let border = PDFBorder()
    border.lineWidth = lineWidth
    ann.border = border
    ann.page = page
    page.addAnnotation(ann)
    pdfView.layoutDocumentView()
  }

  @discardableResult
  func addLine(start: NSPoint, end: NSPoint, on page: PDFPage, color: NSColor? = nil, width: CGFloat? = nil) -> PDFAnnotation? {
    guard hypot(end.x - start.x, end.y - start.y) > 2 else { return nil }
    let lw = width ?? lineWidth
    let pad = lw + 4
    let minX = min(start.x, end.x) - pad, minY = min(start.y, end.y) - pad
    let rect = CGRect(x: minX, y: minY,
                      width: abs(end.x - start.x) + pad * 2, height: abs(end.y - start.y) + pad * 2)
    let line = PDFAnnotation(bounds: rect, forType: .line, withProperties: nil)
    line.startPoint = NSPoint(x: start.x - minX, y: start.y - minY)
    line.endPoint = NSPoint(x: end.x - minX, y: end.y - minY)
    line.color = color ?? drawColor
    let border = PDFBorder()
    border.lineWidth = lw
    line.border = border
    line.page = page
    page.addAnnotation(line)
    pdfView.layoutDocumentView()
    return line
  }

  // MARK: - measure, redact, edit, redline

  static let markRed = NSColor(srgbRed: 0.80, green: 0.10, blue: 0.13, alpha: 1)

  /// A small borderless text label (used by measure and redline).
  @discardableResult
  private func addLabel(_ text: String, at point: NSPoint, on page: PDFPage, color: NSColor,
                        background: NSColor = .clear, size: CGFloat = 10, centered: Bool = true,
                        author: String) -> PDFAnnotation {
    let font = NSFont.systemFont(ofSize: size, weight: .medium)
    let w = ceil((text as NSString).size(withAttributes: [.font: font]).width) + 10
    let h = ceil(size * 1.7)
    let rect = CGRect(x: centered ? point.x - w / 2 : point.x, y: point.y, width: w, height: h)
    let a = PDFAnnotation(bounds: rect, forType: .freeText, withProperties: nil)
    a.contents = text
    a.font = font
    a.fontColor = color
    a.color = background
    a.alignment = centered ? .center : .left
    let border = PDFBorder()
    border.lineWidth = 0
    a.border = border
    a.userName = author
    page.addAnnotation(a)
    return a
  }

  func addMeasurement(from s: NSPoint, to e: NSPoint, on page: PDFPage) {
    let len = hypot(e.x - s.x, e.y - s.y)
    guard len > 3 else { flash("Drag between two points to measure"); return }
    let label = PDFOps.lengthLabel(points: len)
    if let line = addLine(start: s, end: e, on: page, color: Self.markRed, width: 1) {
      line.startLineStyle = .openArrow
      line.endLineStyle = .openArrow
      line.contents = label
      line.userName = AnalystMark.measure
    }
    let mid = NSPoint(x: (s.x + e.x) / 2, y: (s.y + e.y) / 2 + 3)
    addLabel(label, at: mid, on: page, color: Self.markRed, background: NSColor.white.withAlphaComponent(0.85),
             author: AnalystMark.measure)
    pdfView.layoutDocumentView()
    flash(label)
  }

  func addRedactionMark(_ rect: CGRect, on page: PDFPage) {
    guard rect.width > 2, rect.height > 2 else { flash("Drag over the content you want to remove"); return }
    let a = PDFAnnotation(bounds: rect, forType: .square, withProperties: nil)
    a.color = Self.markRed
    a.interiorColor = NSColor.black.withAlphaComponent(0.35)
    let border = PDFBorder()
    border.lineWidth = 1.5
    a.border = border
    a.userName = AnalystMark.redaction
    a.contents = "Marked for redaction"
    page.addAnnotation(a)
    pdfView.layoutDocumentView()
    let n = PDFOps.redactionCount(document)
    flash("\(n) area\(n == 1 ? "" : "s") marked. Choose Redact again to apply.")
    onChromeChange?()
  }

  func editText(from s: NSPoint, to e: NSPoint, on page: PDFPage) {
    let sel: PDFSelection?
    if hypot(e.x - s.x, e.y - s.y) < 3 {
      sel = page.selectionForLine(at: s)
    } else {
      sel = page.selection(for: CGRect(x: min(s.x, e.x), y: min(s.y, e.y), width: abs(e.x - s.x), height: abs(e.y - s.y)))
    }
    guard let sel, let original = sel.string?.trimmingCharacters(in: .whitespacesAndNewlines), !original.isEmpty else {
      flash("Click on a line of text to edit it")
      return
    }
    let bounds = sel.bounds(for: page)
    var font = NSFont.systemFont(ofSize: max(6, bounds.height * 0.72))
    var color = NSColor.black
    if let attr = sel.attributedString, attr.length > 0 {
      if let f = attr.attribute(.font, at: 0, effectiveRange: nil) as? NSFont { font = f }
      if let c = attr.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? NSColor { color = c }
    }
    promptForText(title: "Edit Text",
                  message: "Your new text is placed over the original and stays editable. The original is still in the file underneath. To remove it for good, use Redact.",
                  confirm: "Replace", initial: original.replacingOccurrences(of: "\n", with: " ")) { [weak self] text in
      guard let self else { return }
      let newText = text.trimmingCharacters(in: .whitespacesAndNewlines)
      let textW = ceil((newText as NSString).size(withAttributes: [.font: font]).width) + 6
      var rect = bounds.insetBy(dx: -2, dy: -1.5)
      rect.size.width = max(rect.width, textW)
      let a = PDFAnnotation(bounds: rect, forType: .freeText, withProperties: nil)
      a.contents = newText
      a.font = font
      a.fontColor = color
      a.color = .white
      a.alignment = .left
      let border = PDFBorder()
      border.lineWidth = 0
      a.border = border
      a.userName = AnalystMark.edit
      page.addAnnotation(a)
      self.pdfView.layoutDocumentView()
    }
  }

  func addInsertion(_ text: String, at p: NSPoint, on page: PDFPage) {
    let caret = NSBezierPath()
    caret.move(to: NSPoint(x: p.x - 4, y: p.y - 7))
    caret.line(to: NSPoint(x: p.x, y: p.y))
    caret.line(to: NSPoint(x: p.x + 4, y: p.y - 7))
    let ink = addInk(path: caret, on: page, color: Self.markRed, width: 1.5)
    ink.userName = AnalystMark.redline
    ink.contents = "Insert: \(text)"
    addLabel(text, at: NSPoint(x: p.x - 4, y: p.y + 1), on: page, color: Self.markRed, size: 11,
             centered: false, author: AnalystMark.redline)
    pdfView.layoutDocumentView()
  }

  // MARK: - transient HUD

  private var hud: HUDLabel?

  func flash(_ message: String) {
    NSObject.cancelPreviousPerformRequests(withTarget: self, selector: #selector(fadeHUD), object: nil)
    hud?.removeFromSuperview()
    let label = HUDLabel(text: message)
    label.translatesAutoresizingMaskIntoConstraints = false
    view.addSubview(label)
    NSLayoutConstraint.activate([
      label.centerXAnchor.constraint(equalTo: pdfView.centerXAnchor),
      label.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -24),
    ])
    hud = label
    NSAccessibility.post(element: label, notification: .announcementRequested,
                         userInfo: [.announcement: message,
                                    .priority: NSAccessibilityPriorityLevel.medium.rawValue])
    perform(#selector(fadeHUD), with: nil, afterDelay: max(1.2, Double(message.count) / 18))
  }

  @objc private func fadeHUD() {
    guard let label = hud else { return }
    hud = nil
    NSAnimationContext.beginGrouping()
    NSAnimationContext.current.duration = 0.25
    label.animator().alphaValue = 0
    NSAnimationContext.endGrouping()
    label.perform(#selector(NSView.removeFromSuperview), with: nil, afterDelay: 0.3)
  }

  // MARK: - prompts

  private func promptForText(title: String, message: String, confirm: String, initial: String = "",
                             completion: @escaping (String) -> Void) {
    let alert = NSAlert()
    alert.messageText = title
    alert.informativeText = message
    alert.addButton(withTitle: confirm)
    alert.addButton(withTitle: "Cancel")
    let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 280, height: 24))
    field.placeholderString = "Type here"
    field.stringValue = initial
    alert.accessoryView = field
    alert.window.initialFirstResponder = field
    guard let w = view.window else {
      if alert.runModal() == .alertFirstButtonReturn { completion(field.stringValue) }
      return
    }
    alert.beginSheetModal(for: w) { response in
      if response == .alertFirstButtonReturn { completion(field.stringValue) }
    }
  }

  // MARK: - forms

  @objc private func fillForm() {
    formSheet = FormSheet.present(on: view.window, document: document, tab: self) { [weak self] in
      self?.pdfView.layoutDocumentView()
      self?.formSheet = nil
    }
  }

  // called by overlay
  func handleOverlayFinish(points: [NSPoint], start: NSPoint?, end: NSPoint?, page: PDFPage?) {
    guard let page else { return }
    switch tool {
    case .signature:
      guard let image = pendingSignature, let s = start else { chooseSignature(); return }
      let e = end ?? s
      let aspect = image.size.height / max(image.size.width, 1)
      if hypot(e.x - s.x, e.y - s.y) < 6 {
        let w: CGFloat = 180
        placeSignature(image, in: CGRect(x: s.x - w / 2, y: s.y - w * aspect / 2, width: w, height: w * aspect), on: page)
      } else {
        let w = max(40, abs(e.x - s.x))
        placeSignature(image, in: CGRect(x: min(s.x, e.x), y: max(s.y, e.y) - w * aspect, width: w, height: w * aspect), on: page)
      }
    case .ink:
      guard points.count > 1 else { return }
      let path = NSBezierPath()
      path.move(to: points[0])
      for p in points.dropFirst() { path.line(to: p) }
      if tool == .signature {
        // Signatures are always dark ink, regardless of the markup color.
        addInk(path: path, on: page, color: .black, width: max(1.5, min(lineWidth, 3)))
      } else {
        addInk(path: path, on: page)
      }
    case .rect:
      guard let s = start, let e = end else { return }
      addShape(.square, rect: CGRect(x: min(s.x, e.x), y: min(s.y, e.y), width: abs(e.x - s.x), height: abs(e.y - s.y)), on: page)
    case .ellipse:
      guard let s = start, let e = end else { return }
      addShape(.circle, rect: CGRect(x: min(s.x, e.x), y: min(s.y, e.y), width: abs(e.x - s.x), height: abs(e.y - s.y)), on: page)
    case .line:
      guard let s = start, let e = end else { return }
      addLine(start: s, end: e, on: page)
    case .note:
      guard let s = start else { return }
      promptForText(title: "Add Note", message: "The note is saved with the PDF and stays editable.",
                    confirm: "Add Note") { [weak self] text in
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        self?.addNote(text: t.isEmpty ? "Note" : t, at: s, on: page)
      }
    case .freeText:
      guard let s = start else { return }
      promptForText(title: "Add Text Box", message: "The text box is saved with the PDF and stays editable.",
                    confirm: "Add Text") { [weak self] text in
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        self?.addFreeText(t, at: s, on: page)
      }
    case .measure:
      guard let s = start, let e = end else { return }
      addMeasurement(from: s, to: e, on: page)
    case .redact:
      guard let s = start, let e = end else { return }
      addRedactionMark(CGRect(x: min(s.x, e.x), y: min(s.y, e.y), width: abs(e.x - s.x), height: abs(e.y - s.y)), on: page)
    case .editText:
      guard let s = start else { return }
      editText(from: s, to: end ?? s, on: page)
    case .textField, .checkbox:
      guard let s = start else { return }
      let e = end ?? s
      let dragged = hypot(e.x - s.x, e.y - s.y) >= 6
      let kind: FormFieldKind
      var r: CGRect
      if tool == .checkbox {
        kind = .checkbox
        let side = dragged ? max(8, min(abs(e.x - s.x), abs(e.y - s.y))) : 12
        r = CGRect(x: s.x - (dragged ? 0 : side / 2), y: s.y - (dragged ? 0 : side / 2), width: side, height: side)
        if dragged { r.origin = CGPoint(x: min(s.x, e.x), y: min(s.y, e.y)) }
      } else {
        r = dragged ? CGRect(x: min(s.x, e.x), y: min(s.y, e.y), width: max(20, abs(e.x - s.x)), height: max(10, abs(e.y - s.y)))
                    : CGRect(x: s.x, y: s.y - 10, width: 180, height: 20)
        kind = r.height > 40 ? .multilineText : .text
      }
      addFormField(kind, in: r, on: page)
    case .insertText:
      guard let s = start else { return }
      promptForText(title: "Insert Text", message: "Marks an insertion here in red, with a caret.",
                    confirm: "Insert") { [weak self] text in
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        self?.addInsertion(t, at: s, on: page)
      }
    default:
      break
    }
  }
}

// MARK: - Controls

/// Icon-only tool button with a calm hover wash and a brand-red active state.
@MainActor
final class ToolButton: NSButton {
  let tool: AnnotationTool
  var isActive = false {
    didSet {
      contentTintColor = isActive ? Brand.red : .secondaryLabelColor
      setAccessibilityValue(isActive ? "selected" : "")
      needsDisplay = true
    }
  }
  private var hovering = false { didSet { needsDisplay = true } }

  init(tool: AnnotationTool) {
    self.tool = tool
    super.init(frame: NSRect(x: 0, y: 0, width: 30, height: 26))
    title = ""
    image = Brand.symbol(tool.symbolName, tool.rawValue, pointSize: 14)
    imagePosition = .imageOnly
    isBordered = false
    focusRingType = .exterior
    contentTintColor = .secondaryLabelColor
    toolTip = tool.help
    setAccessibilityLabel(tool.rawValue)
    setAccessibilityHelp(tool.help)
    translatesAutoresizingMaskIntoConstraints = false
    widthAnchor.constraint(equalToConstant: 30).isActive = true
    heightAnchor.constraint(equalToConstant: 26).isActive = true
  }
  required init?(coder: NSCoder) { fatalError() }

  override func updateTrackingAreas() {
    super.updateTrackingAreas()
    for area in trackingAreas { removeTrackingArea(area) }
    addTrackingArea(NSTrackingArea(rect: bounds,
                                   options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect],
                                   owner: self, userInfo: nil))
  }
  override func mouseEntered(with event: NSEvent) { hovering = true }
  override func mouseExited(with event: NSEvent) { hovering = false }

  override func draw(_ dirtyRect: NSRect) {
    let path = NSBezierPath(roundedRect: bounds.insetBy(dx: 1, dy: 1), xRadius: 6, yRadius: 6)
    if isActive {
      Brand.selectedFill.setFill(); path.fill()
    } else if isHighlighted || hovering {
      Brand.hoverFill.setFill(); path.fill()
    }
    super.draw(dirtyRect)
  }

  override func drawFocusRingMask() {
    NSBezierPath(roundedRect: bounds.insetBy(dx: 1, dy: 1), xRadius: 6, yRadius: 6).fill()
  }
  override var focusRingMaskBounds: NSRect { bounds }
}

/// Small round color swatch.
@MainActor
final class SwatchButton: NSButton {
  let swatchColor: NSColor
  var isChosen = false {
    didSet { needsDisplay = true; setAccessibilityValue(isChosen ? "selected" : "") }
  }

  init(color: NSColor, name: String) {
    self.swatchColor = color
    super.init(frame: NSRect(x: 0, y: 0, width: 22, height: 22))
    title = ""
    isBordered = false
    focusRingType = .exterior
    toolTip = name
    setAccessibilityLabel("\(name) color")
    translatesAutoresizingMaskIntoConstraints = false
    widthAnchor.constraint(equalToConstant: 22).isActive = true
    heightAnchor.constraint(equalToConstant: 22).isActive = true
  }
  required init?(coder: NSCoder) { fatalError() }

  override func draw(_ dirtyRect: NSRect) {
    let dot = NSBezierPath(ovalIn: bounds.insetBy(dx: 5, dy: 5))
    swatchColor.setFill(); dot.fill()
    NSColor.separatorColor.setStroke(); dot.lineWidth = 0.5; dot.stroke()
    if isChosen {
      let ring = NSBezierPath(ovalIn: bounds.insetBy(dx: 1.5, dy: 1.5))
      ring.lineWidth = 1.5
      NSColor.labelColor.withAlphaComponent(0.75).setStroke()
      ring.stroke()
    }
  }
  override func drawFocusRingMask() { NSBezierPath(ovalIn: bounds.insetBy(dx: 1, dy: 1)).fill() }
  override var focusRingMaskBounds: NSRect { bounds }
}

/// Rounded, translucent status pill shown briefly at the bottom of the page area.
@MainActor
final class HUDLabel: NSView {
  private let label: NSTextField
  init(text: String) {
    label = NSTextField(labelWithString: text)
    super.init(frame: .zero)
    label.font = .systemFont(ofSize: 12, weight: .medium)
    label.textColor = .white
    label.translatesAutoresizingMaskIntoConstraints = false
    addSubview(label)
    NSLayoutConstraint.activate([
      label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 14),
      label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -14),
      label.topAnchor.constraint(equalTo: topAnchor, constant: 7),
      label.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -7),
    ])
  }
  required init?(coder: NSCoder) { fatalError() }
  override func draw(_ dirtyRect: NSRect) {
    NSColor(white: 0.08, alpha: 0.82).setFill()
    NSBezierPath(roundedRect: bounds, xRadius: bounds.height / 2, yRadius: bounds.height / 2).fill()
  }
}

extension NSColor {
  func isClose(to other: NSColor) -> Bool {
    guard let a = usingColorSpace(.sRGB), let b = other.usingColorSpace(.sRGB) else { return false }
    return abs(a.redComponent - b.redComponent) < 0.02
      && abs(a.greenComponent - b.greenComponent) < 0.02
      && abs(a.blueComponent - b.blueComponent) < 0.02
  }
}

// MARK: - Drawing overlay

/// Transparent overlay that captures clicks and drags for ink, shapes, notes and text boxes.
@MainActor
final class DrawingOverlayView: NSView {
  weak var tab: PDFTabController?
  var tool: AnnotationTool = .select { didSet { needsDisplay = true } }
  var strokeColor: NSColor = .systemYellow
  var lineWidth: CGFloat = 3
  // page-space points (what gets saved)
  private var points: [NSPoint] = []
  private var startPoint: NSPoint?
  private var currentPoint: NSPoint?
  private var startPage: PDFPage?
  // view-space points (live preview)
  private var viewPoints: [NSPoint] = []

  override var acceptsFirstResponder: Bool { true }

  override func resetCursorRects() {
    switch tool {
    case .note, .freeText: addCursorRect(bounds, cursor: .pointingHand)
    case .editText, .insertText: addCursorRect(bounds, cursor: .iBeam)
    case .select, .highlight, .underline, .strikeout: break
    default: addCursorRect(bounds, cursor: .crosshair)
    }
  }

  override func draw(_ dirtyRect: NSRect) {
    guard let first = viewPoints.first, let last = viewPoints.last else { return }
    let scale = tab?.pdfView.scaleFactor ?? 1
    let color = tool == .signature ? NSColor.black : strokeColor
    color.setStroke()
    let p = NSBezierPath()
    p.lineWidth = max(1, lineWidth * scale)
    p.lineCapStyle = .round
    p.lineJoinStyle = .round
    let box = NSRect(x: min(first.x, last.x), y: min(first.y, last.y),
                     width: abs(last.x - first.x), height: abs(last.y - first.y))
    switch tool {
    case .signature:
      guard let img = tab?.pendingSignature, box.width > 6 else { return }
      let h = box.width * img.size.height / max(img.size.width, 1)
      let r = NSRect(x: box.minX, y: max(first.y, last.y) - h, width: box.width, height: h)
      img.draw(in: r, from: .zero, operation: .sourceOver, fraction: 0.7)
      NSColor.controlAccentColor.setStroke()
      p.lineWidth = 1
      p.setLineDash([4, 3], count: 2, phase: 0)
      p.appendRect(r)
    case .ink:
      guard viewPoints.count > 1 else { return }
      p.move(to: first)
      for pt in viewPoints.dropFirst() { p.line(to: pt) }
    case .rect:
      p.appendRect(box)
    case .ellipse:
      p.appendOval(in: box)
    case .line:
      p.move(to: first); p.line(to: last)
    case .measure:
      PDFTabController.markRed.setStroke()
      p.lineWidth = 1.5
      p.move(to: first); p.line(to: last)
      p.stroke()
      if let s = startPoint, let e = currentPoint {
        let label = PDFOps.lengthLabel(points: hypot(e.x - s.x, e.y - s.y)) as NSString
        let attrs: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 12, weight: .semibold),
                                                    .foregroundColor: NSColor.white]
        let size = label.size(withAttributes: attrs)
        let bg = NSRect(x: last.x + 10, y: last.y + 8, width: size.width + 12, height: size.height + 6)
        PDFTabController.markRed.setFill()
        NSBezierPath(roundedRect: bg, xRadius: 5, yRadius: 5).fill()
        label.draw(at: NSPoint(x: bg.minX + 6, y: bg.minY + 3), withAttributes: attrs)
      }
      return
    case .redact:
      NSColor.black.withAlphaComponent(0.35).setFill()
      NSBezierPath(rect: box).fill()
      PDFTabController.markRed.setStroke()
      p.lineWidth = 1.5
      p.appendRect(box)
    case .textField, .checkbox:
      guard box.width > 3 || box.height > 3 else { return }
      NSColor.controlAccentColor.withAlphaComponent(0.12).setFill()
      NSBezierPath(rect: box).fill()
      NSColor.controlAccentColor.setStroke()
      p.lineWidth = 1
      p.setLineDash([4, 3], count: 2, phase: 0)
      p.appendRect(box)
    case .editText:
      guard box.width > 3 || box.height > 3 else { return }
      NSColor.controlAccentColor.setStroke()
      p.lineWidth = 1
      p.setLineDash([4, 3], count: 2, phase: 0)
      p.appendRect(box)
    default:
      return
    }
    p.stroke()
  }

  private func pagePoint(_ event: NSEvent) -> (NSPoint, PDFPage)? {
    guard let pdfView = tab?.pdfView else { return nil }
    let viewPoint = pdfView.convert(event.locationInWindow, from: nil)
    guard let page = pdfView.page(for: viewPoint, nearest: true) else { return nil }
    return (pdfView.convert(viewPoint, to: page), page)
  }

  override func mouseDown(with event: NSEvent) {
    guard let (pt, page) = pagePoint(event) else { return }
    startPage = page
    points = [pt]
    startPoint = pt
    currentPoint = pt
    viewPoints = [convert(event.locationInWindow, from: nil)]
    needsDisplay = true
  }

  override func mouseDragged(with event: NSEvent) {
    guard let pdfView = tab?.pdfView, let page = startPage else { return }
    // Keep every point in the coordinate space of the page the gesture started on.
    let pt = pdfView.convert(pdfView.convert(event.locationInWindow, from: nil), to: page)
    points.append(pt)
    currentPoint = pt
    viewPoints.append(convert(event.locationInWindow, from: nil))
    needsDisplay = true
  }

  override func mouseUp(with event: NSEvent) {
    let page = startPage ?? pagePoint(event)?.1
    let pts = points, s = startPoint, e = currentPoint
    points = []; startPoint = nil; currentPoint = nil; viewPoints = []; startPage = nil
    needsDisplay = true
    tab?.handleOverlayFinish(points: pts, start: s, end: e, page: page)
  }

  // Let scrolling and pinch-zoom reach the PDF while a drawing tool is active.
  override func scrollWheel(with event: NSEvent) { tab?.pdfView.scrollWheel(with: event) }
  override func magnify(with event: NSEvent) { tab?.pdfView.magnify(with: event) }
}

/// Outlines form fields (with their names) while Edit Fields is active. Draws over the
/// PDF view and lets every click through.
@MainActor
final class FieldOutlineView: NSView {
  weak var pdfView: AnalystPDFView?
  private var observing = false

  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    guard !observing, let clip = pdfView?.documentView?.enclosingScrollView?.contentView else { return }
    observing = true
    clip.postsBoundsChangedNotifications = true
    NotificationCenter.default.addObserver(forName: NSView.boundsDidChangeNotification, object: clip, queue: .main) { [weak self] _ in
      MainActor.assumeIsolated { self?.needsDisplay = true }
    }
  }

  override func draw(_ dirtyRect: NSRect) {
    guard let pdfView, let doc = pdfView.document else { return }
    if !observing { viewDidMoveToWindow() }
    let accent = NSColor.controlAccentColor
    let attrs: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 10, weight: .semibold),
                                                .foregroundColor: NSColor.white]
    for page in pdfView.visiblePages where doc.index(for: page) != NSNotFound {
      for f in page.annotations where PDFOps.isFormField(f) {
        let r = convert(pdfView.convert(f.bounds, from: page), from: pdfView)
        guard r.intersects(bounds) else { continue }
        let chosen = f === pdfView.selectedSignature
        let path = NSBezierPath(rect: r.insetBy(dx: -1, dy: -1))
        path.lineWidth = chosen ? 2 : 1
        if !chosen { path.setLineDash([4, 3], count: 2, phase: 0) }
        accent.setStroke()
        path.stroke()
        if chosen {
          accent.setFill()
          NSBezierPath(rect: NSRect(x: r.maxX - 4, y: r.minY - 4, width: 8, height: 8)).fill()
        }
        // Name tag above the field.
        let name = (f.fieldName ?? "") as NSString
        let size = name.size(withAttributes: attrs)
        let tag = NSRect(x: r.minX - 1, y: r.maxY + 1, width: size.width + 8, height: size.height + 2)
        accent.withAlphaComponent(chosen ? 1 : 0.8).setFill()
        NSBezierPath(roundedRect: tag, xRadius: 3, yRadius: 3).fill()
        NSGraphicsContext.saveGraphicsState()
        NSBezierPath(rect: tag).addClip()
        name.draw(at: NSPoint(x: tag.minX + 4, y: tag.minY + 1), withAttributes: attrs)
        NSGraphicsContext.restoreGraphicsState()
      }
    }
  }
}
