import AppKit
import PDFKit

// Create Form: turns a flat PDF into a fillable one. Blank underlines and boxes become
// text fields and small squares become checkboxes, saved as standard AcroForm widgets.
// No UI here, so Tests/ops_check.swift exercises the same code.

enum FormFieldKind: Equatable {
  case text, multilineText, checkbox
}

struct DetectedField {
  var kind: FormFieldKind
  /// Field rectangle in page space.
  var rect: CGRect
  var name: String
}

extension PDFOps {

  // MARK: - making fields

  static func isFormField(_ a: PDFAnnotation) -> Bool { a.type == "Widget" }

  static func formFields(in doc: PDFDocument) -> [PDFAnnotation] {
    (0..<doc.pageCount).flatMap { doc.page(at: $0)?.annotations.filter(isFormField) ?? [] }
  }

  /// `base`, or `base 2`, `base 3`… so no two fields in `doc` share a name.
  static func uniqueFieldName(_ base: String, in doc: PDFDocument?, excluding: PDFAnnotation? = nil) -> String {
    let clean = base.trimmingCharacters(in: .whitespacesAndNewlines)
    let root = clean.isEmpty ? "Field" : clean
    let taken = Set((doc.map(formFields) ?? []).filter { $0 !== excluding }.compactMap(\.fieldName))
    if !taken.contains(root) { return root }
    var n = 2
    while taken.contains("\(root) \(n)") { n += 1 }
    return "\(root) \(n)"
  }

  /// A new, empty form field widget. Add it to a page with `page.addAnnotation`.
  static func makeFormField(_ kind: FormFieldKind, name: String, rect: CGRect) -> PDFAnnotation {
    let w = PDFAnnotation(bounds: rect.integral, forType: .widget, withProperties: nil)
    w.backgroundColor = NSColor(srgbRed: 0.86, green: 0.91, blue: 1, alpha: 0.55)
    let border = PDFBorder()
    border.lineWidth = 0
    w.border = border
    switch kind {
    case .checkbox:
      w.widgetFieldType = .button
      w.widgetControlType = .checkBoxControl
      w.buttonWidgetStateString = "Yes"
      w.buttonWidgetState = .offState
      w.fontColor = .black
    case .text, .multilineText:
      w.widgetFieldType = .text
      w.isMultiline = kind == .multilineText
      let size = kind == .multilineText ? 11 : min(12, max(7, rect.height * 0.62))
      w.font = NSFont.systemFont(ofSize: size)
      w.fontColor = .black
      w.widgetStringValue = ""
    }
    // Set last: changing the field type resets the name.
    w.fieldName = name
    return w
  }

  static func kind(of field: PDFAnnotation) -> FormFieldKind {
    if field.widgetFieldType == .button { return .checkbox }
    return field.isMultiline ? .multilineText : .text
  }

  // MARK: - detection

  /// Finds blank underlines, boxes and checkbox squares on `page` that could become fields.
  /// Places that already have a field are skipped. Names come from the nearby label text.
  static func detectFormFields(on page: PDFPage, in doc: PDFDocument? = nil) -> [DetectedField] {
    let s: CGFloat = 3   // pixels per point
    let disp = displaySize(of: page)
    let W = Int(ceil(disp.width * s)), H = Int(ceil(disp.height * s))
    guard W > 10, H > 10, W * H < 60_000_000 else { return [] }

    // Render the page content (annotations hidden) to grayscale.
    var px = [UInt8](repeating: 255, count: W * H)
    let hidden = page.annotations.filter { $0.shouldDisplay }
    hidden.forEach { $0.shouldDisplay = false }
    let rendered: Bool = px.withUnsafeMutableBytes { buf in
      guard let ctx = CGContext(data: buf.baseAddress, width: W, height: H, bitsPerComponent: 8, bytesPerRow: W,
                                space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }
      ctx.setFillColor(gray: 1, alpha: 1)
      ctx.fill(CGRect(x: 0, y: 0, width: W, height: H))
      ctx.scaleBy(x: s, y: s)
      let ns = NSGraphicsContext(cgContext: ctx, flipped: false)
      NSGraphicsContext.saveGraphicsState()
      NSGraphicsContext.current = ns
      page.draw(with: .cropBox, to: ctx)
      NSGraphicsContext.restoreGraphicsState()
      return true
    }
    hidden.forEach { $0.shouldDisplay = true }
    guard rendered else { return [] }

    // Row 0 of the buffer is the top of the page.
    @inline(__always) func dark(_ x: Int, _ r: Int) -> Bool { px[r * W + x] < 215 }

    struct Seg { var a: Int; var b: Int; var c0: Int; var c1: Int }   // run a...b across lines c0...c1
    let minRun = Int(6.5 * s)
    let maxThick = Int(3.5 * s)

    // Horizontal lines: runs along rows, stacked across consecutive rows.
    func lines(horizontal: Bool) -> [Seg] {
      let outer = horizontal ? H : W, inner = horizontal ? W : H
      var done: [Seg] = []
      var open: [Seg] = []
      for o in 0..<outer {
        var runs: [(Int, Int)] = []
        var i = 0
        while i < inner {
          if horizontal ? dark(i, o) : dark(o, i) {
            var j = i
            while j + 1 < inner && (horizontal ? dark(j + 1, o) : dark(o, j + 1)) { j += 1 }
            if j - i + 1 >= minRun { runs.append((i, j)) }
            i = j + 1
          } else { i += 1 }
        }
        var next: [Seg] = []
        for (a, b) in runs {
          if let k = open.firstIndex(where: { abs($0.a - a) <= 2 && abs($0.b - b) <= 2 }) {
            var seg = open.remove(at: k)
            seg.c1 = o; seg.a = min(seg.a, a); seg.b = max(seg.b, b)
            next.append(seg)
          } else {
            next.append(Seg(a: a, b: b, c0: o, c1: o))
          }
        }
        done += open
        open = next
      }
      done += open
      // Keep thin strokes with clear space on both sides (not a filled area or text).
      return done.filter { seg in
        guard seg.c1 - seg.c0 + 1 <= maxThick else { return false }
        let len = seg.b - seg.a
        let a = seg.a + len / 10, b = seg.b - len / 10
        func clear(_ o: Int) -> Bool {
          guard o >= 0 && o < outer else { return true }
          var light = 0
          for i in a...b where !(horizontal ? dark(i, o) : dark(o, i)) { light += 1 }
          return Double(light) >= Double(b - a + 1) * 0.75
        }
        return clear(seg.c0 - 3) && clear(seg.c1 + 3)
      }
    }
    let hLines = lines(horizontal: true)    // a,b = x range; c0,c1 = rows
    let vLines = lines(horizontal: false)   // a,b = row range; c0,c1 = columns

    let inv = page.transform(for: .cropBox).inverted()
    // Pixel box (x0...x1, rowTop...rowBottom) to display-space points.
    func dispRect(_ x0: Int, _ x1: Int, _ rTop: Int, _ rBot: Int) -> CGRect {
      CGRect(x: CGFloat(x0) / s, y: CGFloat(H - 1 - rBot) / s,
             width: CGFloat(x1 - x0 + 1) / s, height: CGFloat(rBot - rTop + 1) / s)
    }
    func text(inDisplay r: CGRect) -> String {
      page.selection(for: r.applying(inv))?.string?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    }
    func label(_ raw: String, last: Bool) -> String {
      let lines = raw.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
      var t = (last ? lines.last : lines.first) ?? ""
      t = t.replacingOccurrences(of: "_", with: " ")
      t = t.trimmingCharacters(in: CharacterSet(charactersIn: " :*\t."))
      t = t.components(separatedBy: .whitespaces).filter { !$0.isEmpty }.joined(separator: " ")
      if t.count > 40 {
        // Cut long labels at a word boundary.
        let cut = String(t.prefix(40))
        t = cut.range(of: " ", options: .backwards).map { String(cut[..<$0.lowerBound]) } ?? cut
      }
      return t
    }

    var found: [(DetectedField, CGRect)] = []   // with display rect
    var usedH = Set<Int>()

    // Boxes: a top and bottom line of the same width joined by vertical lines at both ends.
    for (ti, t) in hLines.enumerated() where !usedH.contains(ti) {
      var best: (Int, Seg)?
      for (bi, b) in hLines.enumerated() where bi != ti && !usedH.contains(bi) {
        guard b.c0 > t.c1 + Int(5 * s), abs(b.a - t.a) <= 4, abs(b.b - t.b) <= 4 else { continue }
        if best == nil || b.c0 < best!.1.c0 { best = (bi, b) }
      }
      guard let (bi, b) = best else { continue }
      func side(_ x: Int) -> Bool {
        vLines.contains { abs(($0.c0 + $0.c1) / 2 - x) <= 4 && $0.a <= t.c1 + 4 && $0.b >= b.c0 - 4 }
      }
      guard side(t.a), side(t.b) else { continue }
      let r = dispRect(t.a, t.b, t.c0, b.c1)
      let kind: FormFieldKind
      if r.width >= 6, r.width <= 24, abs(r.width - r.height) <= 3 {
        kind = .checkbox
      } else if r.width >= 30, r.height >= 12, r.height <= 40 {
        kind = .text
      } else if r.width >= 60, r.height > 40, r.height <= 360 {
        kind = .multilineText
      } else { continue }
      let inner = r.insetBy(dx: 2, dy: 2)
      guard text(inDisplay: inner.insetBy(dx: 1, dy: 1)).isEmpty else { continue }   // a box around words is not a field
      usedH.insert(ti); usedH.insert(bi)
      var name = ""
      switch kind {
      case .checkbox:
        // The label runs to the right until a wide gap (the next option starts after it).
        let rTop = t.c0 - Int(3 * s), rBot = b.c1 + Int(3 * s)
        var x = t.b + Int(2 * s), lastInk = -1, end = min(W - 1, t.b + Int(260 * s))
        while x <= end {
          var ink = false
          for row in max(0, rTop)...min(H - 1, rBot) where dark(x, row) { ink = true; break }
          if ink { lastInk = x } else if lastInk >= 0 && x - lastInk > Int(9 * s) { break }
          x += 1
        }
        let labelW = lastInk >= 0 ? CGFloat(lastInk - t.b) / s + 2 : 0
        if labelW > 0 {
          name = label(text(inDisplay: CGRect(x: r.maxX + 1, y: r.minY - 3, width: labelW, height: r.height + 6)), last: false)
        }
        if name.isEmpty { name = label(text(inDisplay: CGRect(x: r.minX - 220, y: r.minY - 3, width: 218, height: r.height + 6)), last: true) }
      default:
        name = label(text(inDisplay: CGRect(x: r.minX, y: r.maxY + 1, width: r.width, height: 22)), last: true)
        if name.isEmpty { name = label(text(inDisplay: CGRect(x: r.minX - 220, y: r.maxY - 18, width: 218, height: 20)), last: true) }
      }
      let field = kind == .checkbox ? r.insetBy(dx: 1, dy: 1) : inner
      found.append((DetectedField(kind: kind, rect: field.applying(inv), name: name.isEmpty ? (kind == .checkbox ? "Checkbox" : "Field") : name), field))
    }

    // Underlines: a long blank line with room above it to write on.
    for (i, l) in hLines.enumerated() where !usedH.contains(i) {
      let len = CGFloat(l.b - l.a + 1) / s
      guard len >= 36, l.c1 - l.c0 + 1 <= Int(3 * s) else { continue }
      // Skip lines that are the edge of a box or touch a vertical line (tables, frames).
      let touchesFrame = vLines.contains { v in
        let x = (v.c0 + v.c1) / 2
        return (abs(x - l.a) <= 4 || abs(x - l.b) <= 4) && v.a <= l.c1 + 4 && v.b >= l.c0 - 4
      }
      if touchesFrame { continue }
      // Clear space above the line, up to the first ink.
      var gap = 0
      let limit = Int(30 * s)
      scan: while gap < limit {
        let r = l.c0 - 1 - gap
        if r < 0 { break }
        for x in stride(from: l.a + 2, through: l.b - 2, by: 1) where dark(x, r) { break scan }
        gap += 1
      }
      let room = CGFloat(gap) / s
      guard room >= 11 else { continue }   // text sits right on the line: it's underlined text
      let height = min(22, room - 2)
      let base = dispRect(l.a, l.b, l.c0, l.c1)
      let r = CGRect(x: base.minX, y: base.maxY + 0.5, width: base.width, height: height)
      var name = label(text(inDisplay: CGRect(x: r.minX - 240, y: base.minY - 2, width: 238, height: height + 4)), last: true)
      if name.isEmpty { name = label(text(inDisplay: CGRect(x: r.minX, y: base.maxY + room - 1, width: r.width, height: 20)), last: true) }
      found.append((DetectedField(kind: .text, rect: r.applying(inv), name: name.isEmpty ? "Field" : name), r))
    }

    // Leave places that already have a field alone.
    let existing = page.annotations.filter(isFormField).map(\.bounds)
    found.removeAll { f in existing.contains { $0.intersects(f.0.rect.insetBy(dx: 2, dy: 2)) } }

    // Reading order: top to bottom, then left to right.
    found.sort { a, b in
      abs(a.1.maxY - b.1.maxY) > 4 ? a.1.maxY > b.1.maxY : a.1.minX < b.1.minX
    }
    return found.map(\.0)
  }

  /// Detects fields on every page and adds them. Returns how many were added.
  @discardableResult
  static func addDetectedFormFields(to doc: PDFDocument) -> Int {
    var added = 0
    for i in 0..<doc.pageCount {
      guard let page = doc.page(at: i) else { continue }
      for f in detectFormFields(on: page, in: doc) {
        let w = makeFormField(f.kind, name: uniqueFieldName(f.name, in: doc), rect: f.rect)
        page.addAnnotation(w)
        added += 1
      }
    }
    return added
  }
}

// MARK: - saving forms other apps can fill

extension PDFOps {

  /// Saves `doc`. When it has form fields, the file also gets an AcroForm dictionary
  /// listing them, which PDFKit leaves out but Acrobat and other readers need.
  @discardableResult
  static func writeDocument(_ doc: PDFDocument, to url: URL) -> Bool {
    guard !formFields(in: doc).isEmpty, let data = doc.dataRepresentation() else { return doc.write(to: url) }
    let out = addingAcroForm(to: data) ?? data
    return (try? out.write(to: url, options: .atomic)) != nil
  }

  /// Appends an incremental update whose catalog has an AcroForm listing every top-level
  /// field widget. Returns nil if the file's structure isn't one this can safely update
  /// (for example cross-reference streams or encryption); the original is then kept as is.
  static func addingAcroForm(to data: Data) -> Data? {
    guard let text = String(data: data, encoding: .isoLatin1) else { return nil }
    guard let tRange = text.range(of: "trailer", options: .backwards),
          let sxRange = text.range(of: "startxref", options: .backwards), tRange.lowerBound < sxRange.lowerBound else { return nil }
    let trailer = String(text[tRange.upperBound..<sxRange.lowerBound])
    guard !trailer.contains("/Encrypt") else { return nil }
    func firstMatch(_ pattern: String, in s: String) -> [String]? {
      guard let re = try? NSRegularExpression(pattern: pattern, options: [.dotMatchesLineSeparators]),
            let m = re.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)) else { return nil }
      return (0..<m.numberOfRanges).map { i in Range(m.range(at: i), in: s).map { String(s[$0]) } ?? "" }
    }
    guard let root = firstMatch(#"/Root\s+(\d+)\s+(\d+)\s+R"#, in: trailer),
          let size = firstMatch(#"/Size\s+(\d+)"#, in: trailer).flatMap({ Int($0[1]) }),
          let prev = firstMatch(#"startxref\s+(\d+)"#, in: String(text[sxRange.lowerBound...])).flatMap({ Int($0[1]) })
    else { return nil }
    let rootNum = root[1], rootGen = root[2]

    // Every object, latest definition wins (later incremental updates override earlier ones).
    guard let objRE = try? NSRegularExpression(pattern: #"(?<![0-9])(\d+)\s+(\d+)\s+obj\b(.*?)endobj"#, options: [.dotMatchesLineSeparators]) else { return nil }
    var bodies: [String: String] = [:]
    var order: [String] = []
    for m in objRE.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
      guard let n = Range(m.range(at: 1), in: text), let g = Range(m.range(at: 2), in: text),
            let b = Range(m.range(at: 3), in: text) else { continue }
      let key = "\(text[n]) \(text[g])"
      if bodies[key] == nil { order.append(key) }
      bodies[key] = String(text[b])
    }
    guard let catalog = bodies["\(rootNum) \(rootGen)"]?.trimmingCharacters(in: .whitespacesAndNewlines),
          catalog.hasPrefix("<<"), catalog.hasSuffix(">>") else { return nil }

    // Top-level fields: widgets with a name and no parent field.
    let fields = order.filter { key in
      guard let b = bodies[key] else { return false }
      return b.contains("/Subtype /Widget") && b.contains("/FT") && b.contains("/T ") && !b.contains("/Parent")
    }
    guard !fields.isEmpty else { return nil }

    var dict = String(catalog.dropFirst(2).dropLast(2))
    dict = removingKey("/AcroForm", from: dict)
    let acro = "/AcroForm << /Fields [\(fields.map { "\($0) R" }.joined(separator: " "))] /NeedAppearances true"
      + " /DA (/Helv 0 Tf 0 g) /DR << /Font << /Helv << /Type /Font /Subtype /Type1 /BaseFont /Helvetica"
      + " /Encoding /WinAnsiEncoding >> >> >> >>"
    var out = data
    if out.last != 0x0A { out.append(0x0A) }
    let objOffset = out.count
    out.append(Data("\(rootNum) \(rootGen) obj\n<<\(dict) \(acro) >>\nendobj\n".utf8))
    let xrefOffset = out.count
    var extra = ""
    if let info = firstMatch(#"/Info\s+\d+\s+\d+\s+R"#, in: trailer) { extra += " " + info[0] }
    if let id = firstMatch(#"/ID\s*\[[^\]]*\]"#, in: trailer) { extra += " " + id[0] }
    let gen = String(format: "%05d", Int(rootGen) ?? 0)
    out.append(Data(("xref\n0 1\n0000000000 65535 f \n\(rootNum) 1\n" + String(format: "%010d", objOffset) + " \(gen) n \n"
                     + "trailer\n<< /Size \(size) /Root \(rootNum) \(rootGen) R\(extra) /Prev \(prev) >>\n"
                     + "startxref\n\(xrefOffset)\n%%EOF\n").utf8))
    return out
  }

  /// Removes `key` and its value (a reference, a name, or a nested << >> dictionary) from dictionary text.
  private static func removingKey(_ key: String, from dict: String) -> String {
    guard let r = dict.range(of: key) else { return dict }
    var i = r.upperBound
    let chars = dict
    while i < chars.endIndex, chars[i].isWhitespace { i = chars.index(after: i) }
    var end = i
    if chars[i...].hasPrefix("<<") {
      var depth = 0
      var j = i
      while j < chars.endIndex {
        if chars[j...].hasPrefix("<<") { depth += 1; j = chars.index(j, offsetBy: 2); continue }
        if chars[j...].hasPrefix(">>") { depth -= 1; j = chars.index(j, offsetBy: 2); if depth == 0 { break }; continue }
        j = chars.index(after: j)
      }
      end = j
    } else if let m = chars[i...].range(of: #"^\d+\s+\d+\s+R"#, options: .regularExpression) {
      end = m.upperBound
    } else if let m = chars[i...].range(of: #"^\S+"#, options: .regularExpression) {
      end = m.upperBound
    }
    return String(dict[..<r.lowerBound]) + String(dict[end...])
  }
}
