import AppKit
import CoreText
import PDFKit
import Vision

// Text-aware operations: OCR, redaction, comparison and text-to-PDF.
// No UI here, so Tests/ops_check.swift exercises the same code.

/// A line of recognized text and where it sits, in page points (origin bottom-left, upright).
struct RecognizedLine {
  let text: String
  let rect: CGRect
}

/// One line that differs between two documents.
struct TextChange {
  enum Kind { case removed, added }
  let kind: Kind
  let text: String
  /// 1-based page in the old document (removed) or the new document (added).
  let page: Int
}

/// Who wrote an annotation, so tools can find their own marks again.
enum AnalystMark {
  static let redaction = "PDF Analyst redaction"
  static let measure = "PDF Analyst measure"
  static let edit = "PDF Analyst edit"
  static let redline = "PDF Analyst redline"
  static let compare = "PDF Analyst compare"
  static let signature = "PDF Analyst signature"
}

extension PDFOps {

  // MARK: - OCR

  /// Runs Vision text recognition on an image. Rects are returned in the image's
  /// coordinate space scaled to `size` (points, origin bottom-left).
  static func recognizeLines(in image: CGImage, size: CGSize) -> [RecognizedLine] {
    let request = VNRecognizeTextRequest()
    request.recognitionLevel = .accurate
    request.usesLanguageCorrection = true
    if #available(macOS 13.0, *) { request.automaticallyDetectsLanguage = true }
    let handler = VNImageRequestHandler(cgImage: image, options: [:])
    guard (try? handler.perform([request])) != nil, let results = request.results else { return [] }
    return results.compactMap { obs in
      guard let text = obs.topCandidates(1).first?.string,
            !text.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
      let b = obs.boundingBox
      return RecognizedLine(text: text, rect: CGRect(x: b.minX * size.width, y: b.minY * size.height,
                                                     width: b.width * size.width, height: b.height * size.height))
    }
  }

  /// Draws `lines` as invisible (but selectable and searchable) text.
  static func drawInvisibleText(_ lines: [RecognizedLine], in ctx: CGContext) {
    ctx.saveGState()
    ctx.setTextDrawingMode(.invisible)
    for line in lines where line.rect.width > 0 && line.rect.height > 0 {
      let fontSize = max(1, line.rect.height * 0.8)
      let font = CTFontCreateWithName("Helvetica" as CFString, fontSize, nil)
      let attr = NSAttributedString(string: line.text, attributes: [
        NSAttributedString.Key(kCTFontAttributeName as String): font,
      ])
      let ctLine = CTLineCreateWithAttributedString(attr)
      let width = CGFloat(CTLineGetTypographicBounds(ctLine, nil, nil, nil))
      ctx.saveGState()
      ctx.textMatrix = .identity
      ctx.translateBy(x: line.rect.minX, y: line.rect.minY + line.rect.height * 0.2)
      if width > 0 { ctx.scaleBy(x: line.rect.width / width, y: 1) }
      ctx.textPosition = .zero
      CTLineDraw(ctLine, ctx)
      ctx.restoreGState()
    }
    ctx.restoreGState()
  }

  /// True when a page has (almost) no extractable text, i.e. it is probably a scan.
  static func needsOCR(_ page: PDFPage) -> Bool {
    (page.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines).count < 12
  }

  /// Renders a page to a CGImage at `dpi` (upright, white background).
  /// Annotations are left out when `annotations` is false.
  static func renderCGImage(_ page: PDFPage, dpi: CGFloat, annotations: Bool = true) -> CGImage? {
    let s = displaySize(of: page)
    let scale = dpi / 72
    let pw = max(1, Int((s.width * scale).rounded())), ph = max(1, Int((s.height * scale).rounded()))
    guard let ctx = CGContext(data: nil, width: pw, height: ph, bitsPerComponent: 8, bytesPerRow: 0,
                              space: CGColorSpaceCreateDeviceRGB(),
                              bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
    ctx.setFillColor(NSColor.white.cgColor)
    ctx.fill(CGRect(x: 0, y: 0, width: pw, height: ph))
    let shown = page.displaysAnnotations
    page.displaysAnnotations = annotations
    drawPage(page, in: CGRect(x: 0, y: 0, width: pw, height: ph), ctx: ctx)
    page.displaysAnnotations = shown
    return ctx.makeImage()
  }

  /// Annotations can move to a rebuilt (upright, origin-zero) page by a simple offset
  /// only when the page isn't rotated; otherwise they are drawn into the content.
  private static func annotationsCanMove(_ page: PDFPage) -> Bool { page.rotation % 360 == 0 }

  private static func moveAnnotations(_ annots: [PDFAnnotation], from page: PDFPage, to newPage: PDFPage) {
    let origin = page.bounds(for: .cropBox).origin
    for a in annots {
      guard let copy = a.copy() as? PDFAnnotation else { continue }
      copy.bounds = a.bounds.offsetBy(dx: -origin.x, dy: -origin.y)
      newPage.addAnnotation(copy)
    }
  }

  /// A copy of `page` with an invisible text layer from OCR. The original content is kept
  /// as vectors. Returns nil if nothing was recognized.
  static func searchablePage(from page: PDFPage, dpi: CGFloat = 220) -> PDFPage? {
    guard let image = renderCGImage(page, dpi: dpi, annotations: false) else { return nil }
    let size = displaySize(of: page)
    let lines = recognizeLines(in: image, size: size)
    guard !lines.isEmpty else { return nil }
    let keep = annotationsCanMove(page)
    let shown = page.displaysAnnotations
    page.displaysAnnotations = !keep
    let doc = makePDF(pageCount: 1, mediaBox: { _ in CGRect(origin: .zero, size: size) }) { _, ctx, box in
      ctx.setFillColor(NSColor.white.cgColor)
      ctx.fill(box)
      drawPage(page, in: box, ctx: ctx)
      drawInvisibleText(lines, in: ctx)
    }
    page.displaysAnnotations = shown
    guard let newPage = doc?.page(at: 0)?.copy() as? PDFPage else { return nil }
    if keep { moveAnnotations(page.annotations, from: page, to: newPage) }
    return newPage
  }

  // MARK: - Redaction

  static func redactionMarks(on page: PDFPage) -> [PDFAnnotation] {
    page.annotations.filter { $0.userName == AnalystMark.redaction }
  }

  static func redactionCount(_ doc: PDFDocument) -> Int {
    (0..<doc.pageCount).reduce(0) { $0 + (doc.page(at: $1).map { redactionMarks(on: $0).count } ?? 0) }
  }

  /// Rebuilds `page` as an image with `rects` (page space) painted solid black, so the
  /// content under them is gone. Remaining text is recognized again so it stays searchable.
  /// Annotations that touch a redacted area are dropped; the rest stay editable when possible.
  static func redactedPage(from page: PDFPage, rects: [CGRect], dpi: CGFloat = 220) -> PDFPage? {
    let size = displaySize(of: page)
    let toDisplay = page.transform(for: .cropBox)
    let displayRects = rects.map { $0.applying(toDisplay).standardized }
    let others = page.annotations.filter { a in
      a.userName != AnalystMark.redaction && !rects.contains(where: { $0.intersects(a.bounds) })
    }
    // Hide marks and anything they touch while rendering.
    let removed = page.annotations.filter { a in !others.contains(where: { $0 === a }) }
    for a in removed { page.removeAnnotation(a) }
    defer { for a in removed { page.addAnnotation(a) } }

    let keep = annotationsCanMove(page)
    guard let raw = renderCGImage(page, dpi: dpi, annotations: !keep) else { return nil }
    let scale = CGFloat(raw.width) / size.width
    guard let ctx = CGContext(data: nil, width: raw.width, height: raw.height, bitsPerComponent: 8, bytesPerRow: 0,
                              space: CGColorSpaceCreateDeviceRGB(),
                              bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
    ctx.draw(raw, in: CGRect(x: 0, y: 0, width: raw.width, height: raw.height))
    ctx.setFillColor(NSColor.black.cgColor)
    for r in displayRects {
      ctx.fill(CGRect(x: r.minX * scale, y: r.minY * scale, width: r.width * scale, height: r.height * scale))
    }
    guard let burned = ctx.makeImage() else { return nil }
    let lines = recognizeLines(in: burned, size: size).filter { line in
      !displayRects.contains(where: { $0.intersects(line.rect) })
    }
    let doc = makePDF(pageCount: 1, mediaBox: { _ in CGRect(origin: .zero, size: size) }) { _, ctx, box in
      ctx.interpolationQuality = .high
      ctx.draw(burned, in: box)
      drawInvisibleText(lines, in: ctx)
    }
    guard let newPage = doc?.page(at: 0)?.copy() as? PDFPage else { return nil }
    if keep { moveAnnotations(others, from: page, to: newPage) }
    return newPage
  }

  /// A new document with every redaction mark applied. Pages without marks are copied as-is.
  static func applyRedactions(_ doc: PDFDocument, progress: ((Int, Int) -> Void)? = nil) -> PDFDocument? {
    guard let data = doc.dataRepresentation(), let copy = PDFDocument(data: data) else { return nil }
    for i in 0..<copy.pageCount {
      progress?(i, copy.pageCount)
      guard let page = copy.page(at: i) else { continue }
      let marks = redactionMarks(on: page)
      guard !marks.isEmpty else { continue }
      guard let newPage = redactedPage(from: page, rects: marks.map(\.bounds)) else { return nil }
      copy.removePage(at: i)
      copy.insert(newPage, at: i)
    }
    return copy
  }

  // MARK: - Compare

  /// Non-empty, whitespace-normalized lines of a document, with their 1-based page.
  static func textLines(_ doc: PDFDocument) -> [(text: String, page: Int)] {
    var out: [(String, Int)] = []
    for i in 0..<doc.pageCount {
      let s = doc.page(at: i)?.string ?? ""
      for raw in s.components(separatedBy: .newlines) {
        let t = raw.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
        if !t.isEmpty { out.append((t, i + 1)) }
      }
    }
    return out
  }

  /// Line-level differences from `old` to `new`, in reading order.
  static func compare(old: PDFDocument, new: PDFDocument) -> [TextChange] {
    let a = textLines(old), b = textLines(new)
    let diff = b.map(\.text).difference(from: a.map(\.text))
    var removed: [(Int, TextChange)] = [], added: [(Int, TextChange)] = []
    for change in diff {
      switch change {
      case let .remove(offset, element, _):
        removed.append((offset, TextChange(kind: .removed, text: element, page: a[offset].page)))
      case let .insert(offset, element, _):
        added.append((offset, TextChange(kind: .added, text: element, page: b[offset].page)))
      }
    }
    removed.sort { $0.0 < $1.0 }
    added.sort { $0.0 < $1.0 }
    // Interleave by page so a reader sees each page's removals next to its additions.
    var out: [TextChange] = []
    var i = 0, j = 0
    while i < removed.count || j < added.count {
      if j >= added.count || (i < removed.count && removed[i].1.page <= added[j].1.page) {
        out.append(removed[i].1); i += 1
      } else {
        out.append(added[j].1); j += 1
      }
    }
    return out
  }

  /// Highlights added lines in `doc` (green) and returns how many were marked.
  @discardableResult
  static func highlightAdditions(_ changes: [TextChange], in doc: PDFDocument, limit: Int = 400) -> Int {
    var marked = 0
    var used = Set<ObjectIdentifier>()
    for change in changes where change.kind == .added {
      guard marked < limit, let page = doc.page(at: change.page - 1) else { continue }
      let hits = doc.findString(change.text, withOptions: [])
      guard let hit = hits.first(where: { $0.pages.contains(page) && !used.contains(ObjectIdentifier($0)) }) else { continue }
      used.insert(ObjectIdentifier(hit))
      for line in hit.selectionsByLine() {
        let r = line.bounds(for: page)
        guard r.width > 0, r.height > 0 else { continue }
        let a = PDFAnnotation(bounds: r, forType: .highlight, withProperties: nil)
        a.color = NSColor.systemGreen.withAlphaComponent(0.45)
        a.userName = AnalystMark.compare
        a.contents = "Added"
        page.addAnnotation(a)
      }
      marked += 1
    }
    return marked
  }

  /// A readable report of `changes`.
  static func comparisonReport(_ changes: [TextChange], oldName: String, newName: String) -> NSAttributedString {
    let out = NSMutableAttributedString()
    func add(_ s: String, _ font: NSFont, _ color: NSColor = .black) {
      out.append(NSAttributedString(string: s, attributes: textAttributes(font: font, color: color)))
    }
    let removed = changes.filter { $0.kind == .removed }.count
    let added = changes.count - removed
    add("Comparison\n", .boldSystemFont(ofSize: 20))
    add("Old: \(oldName)\nNew: \(newName)\n", .systemFont(ofSize: 11), .darkGray)
    add(changes.isEmpty ? "\nNo text differences found.\n"
                        : "\n\(removed) line\(removed == 1 ? "" : "s") removed, \(added) line\(added == 1 ? "" : "s") added.\n\n",
        .systemFont(ofSize: 12))
    let red = NSColor(srgbRed: 0.72, green: 0.1, blue: 0.12, alpha: 1)
    let green = NSColor(srgbRed: 0.1, green: 0.5, blue: 0.2, alpha: 1)
    let mono = NSFont.monospacedSystemFont(ofSize: 10, weight: .regular)
    for c in changes {
      let tag = c.kind == .removed ? "− old p.\(c.page)  " : "+ new p.\(c.page)  "
      add(tag, .monospacedSystemFont(ofSize: 10, weight: .semibold), c.kind == .removed ? red : green)
      add(c.text + "\n", mono, c.kind == .removed ? red : green)
    }
    return out
  }

  // MARK: - Text to PDF

  /// Attributes CoreText and AppKit both honour.
  static func textAttributes(font: NSFont, color: NSColor) -> [NSAttributedString.Key: Any] {
    [.font: font, .foregroundColor: color,
     NSAttributedString.Key(kCTForegroundColorAttributeName as String): color.cgColor]
  }

  /// Lays `text` out over as many pages as it needs.
  static func pdf(from text: NSAttributedString, pageSize: CGSize = PageSizePreset.letter.size,
                  margin: CGFloat = 54) -> PDFDocument? {
    // CoreText needs CGColor foreground colours; copy NSColor ones across.
    let t = NSMutableAttributedString(attributedString: text)
    t.enumerateAttribute(.foregroundColor, in: NSRange(location: 0, length: t.length)) { value, range, _ in
      if let c = value as? NSColor {
        t.addAttribute(NSAttributedString.Key(kCTForegroundColorAttributeName as String), value: c.cgColor, range: range)
      }
    }
    let framesetter = CTFramesetterCreateWithAttributedString(t)
    let frameRect = CGRect(origin: .zero, size: pageSize).insetBy(dx: margin, dy: margin)
    let path = CGPath(rect: frameRect, transform: nil)
    var ranges: [CFRange] = []
    var loc = 0
    while loc < t.length {
      let frame = CTFramesetterCreateFrame(framesetter, CFRange(location: loc, length: 0), path, nil)
      let visible = CTFrameGetVisibleStringRange(frame)
      if visible.length == 0 { break }
      ranges.append(CFRange(location: loc, length: visible.length))
      loc += visible.length
    }
    return makePDF(pageCount: max(1, ranges.count), mediaBox: { _ in CGRect(origin: .zero, size: pageSize) }) { i, ctx, box in
      ctx.setFillColor(NSColor.white.cgColor)
      ctx.fill(box)
      guard i < ranges.count else { return }
      ctx.textMatrix = .identity
      let frame = CTFramesetterCreateFrame(framesetter, ranges[i], path, nil)
      CTFrameDraw(frame, ctx)
    }
  }

  // MARK: - Measure

  /// "2.35 in" or "59.7 mm", following the system's measurement preference.
  static func lengthLabel(points: CGFloat, metric: Bool = Locale.current.measurementSystem == .metric) -> String {
    if metric {
      let mm = points / 72 * 25.4
      return mm >= 100 ? String(format: "%.1f cm", mm / 10) : String(format: "%.1f mm", mm)
    }
    return String(format: "%.2f in", points / 72)
  }
}
