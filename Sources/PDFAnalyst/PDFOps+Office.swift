import AppKit
import PDFKit

// Conversions to and from Office formats. Word text export and Excel tables are built
// natively; layout-faithful conversions use LibreOffice when it is installed.
// No UI here, so Tests/ops_check.swift exercises the same code.

struct ConversionError: Error, LocalizedError, Sendable {
  let message: String
  var errorDescription: String? { message }
}

enum LibreOffice {
  /// The `soffice` binary, if LibreOffice is installed.
  static var executable: URL? {
    let home = FileManager.default.homeDirectoryForCurrentUser.path
    let candidates = ["/Applications/LibreOffice.app/Contents/MacOS/soffice",
                      home + "/Applications/LibreOffice.app/Contents/MacOS/soffice",
                      "/opt/homebrew/bin/soffice", "/usr/local/bin/soffice"]
    return candidates.first { FileManager.default.isExecutableFile(atPath: $0) }.map { URL(fileURLWithPath: $0) }
  }

  static var isInstalled: Bool { executable != nil }

  /// Converts `input` with LibreOffice and returns the new file (in a temporary folder).
  /// `format` is an extension such as "pdf", "docx" or "pptx". Blocks until done.
  static func convert(_ input: URL, to format: String, inputFilter: String? = nil,
                      timeout: TimeInterval = 240) throws -> URL {
    guard let soffice = executable else {
      throw ConversionError(message: "This needs LibreOffice, a free app. Install it from libreoffice.org, then try again.")
    }
    let fm = FileManager.default
    let outDir = fm.temporaryDirectory.appendingPathComponent("pa-convert-\(UUID().uuidString)")
    try fm.createDirectory(at: outDir, withIntermediateDirectories: true)
    // A private profile, so a LibreOffice window the user has open doesn't block us.
    let support = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
      .appendingPathComponent("PDF Analyst/LibreOffice", isDirectory: true)
    try? fm.createDirectory(at: support, withIntermediateDirectories: true)

    let p = Process()
    p.executableURL = soffice
    var args = ["-env:UserInstallation=\(support.absoluteString)", "--headless", "--norestore", "--nolockcheck"]
    if let inputFilter { args.append("--infilter=\(inputFilter)") }
    args += ["--convert-to", format, "--outdir", outDir.path, input.path]
    p.arguments = args
    p.standardOutput = FileHandle.nullDevice
    p.standardError = FileHandle.nullDevice
    try p.run()
    let deadline = Date().addingTimeInterval(timeout)
    while p.isRunning && Date() < deadline { usleep(100_000) }
    if p.isRunning {
      p.terminate()
      throw ConversionError(message: "LibreOffice took too long to convert “\(input.lastPathComponent)”.")
    }
    let made = (try? fm.contentsOfDirectory(at: outDir, includingPropertiesForKeys: nil)) ?? []
    guard let out = made.first(where: { $0.pathExtension.lowercased() == format.lowercased() }) else {
      throw ConversionError(message: "LibreOffice couldn’t convert “\(input.lastPathComponent)”. The file may be damaged or in a format it can’t read.")
    }
    return out
  }
}

enum ConvertSource: CaseIterable {
  case word, spreadsheet, other

  var extensions: [String] {
    switch self {
    case .word: return ["docx", "doc", "dotx", "odt", "rtf", "pages", "wpd"]
    case .spreadsheet: return ["xlsx", "xls", "xlsm", "ods", "csv", "tsv", "numbers"]
    case .other: return ["txt", "md", "rtf", "html", "htm", "pptx", "ppt", "odp", "key", "odg", "svg", "xml"]
    }
  }
}

extension PDFOps {

  // MARK: - to PDF

  /// Formats AppKit can read itself (no layout engine needed).
  static let nativeTextExtensions: Set<String> = ["txt", "md", "rtf", "rtfd", "html", "htm", "docx", "doc", "odt", "xml"]

  /// Converts any supported file to PDF data: LibreOffice first when it is installed
  /// (keeps layout and images), AppKit's text readers otherwise. Safe off the main thread.
  static func convertToPDFData(_ url: URL) throws -> Data {
    let ext = url.pathExtension.lowercased()
    var loError: Error?
    if LibreOffice.isInstalled {
      do {
        let out = try LibreOffice.convert(url, to: "pdf")
        defer { try? FileManager.default.removeItem(at: out.deletingLastPathComponent()) }
        return try Data(contentsOf: out)
      } catch { loError = error }
    }
    if ext == "csv" || ext == "tsv" {
      let text = try String(contentsOf: url, encoding: .utf8)
      if let data = tableTextPDF(parseDelimited(text, separator: ext == "tsv" ? "\t" : ","))?.dataRepresentation() { return data }
    }
    if nativeTextExtensions.contains(ext) {
      var opts: [NSAttributedString.DocumentReadingOptionKey: Any] = [:]
      if ext == "txt" || ext == "md" || ext == "xml" { opts[.documentType] = NSAttributedString.DocumentType.plain }
      let text = try NSAttributedString(url: url, options: opts, documentAttributes: nil)
      let styled = NSMutableAttributedString(attributedString: text)
      if opts[.documentType] != nil {
        styled.addAttributes(textAttributes(font: .monospacedSystemFont(ofSize: 10, weight: .regular), color: .black),
                             range: NSRange(location: 0, length: styled.length))
      }
      if let data = pdf(from: styled)?.dataRepresentation() { return data }
    }
    throw loError ?? ConversionError(message: "“\(url.lastPathComponent)” needs LibreOffice to convert. It’s free from libreoffice.org.")
  }

  /// Splits CSV/TSV text into rows (handles quoted fields).
  static func parseDelimited(_ text: String, separator: Character) -> [[String]] {
    var rows: [[String]] = [], row: [String] = [], field = ""
    var quoted = false
    var it = Array(text).makeIterator()
    var pending: Character? = nil
    func next() -> Character? { if let p = pending { pending = nil; return p }; return it.next() }
    while let c = next() {
      if quoted {
        if c == "\"" {
          if let n = next() { if n == "\"" { field.append("\"") } else { quoted = false; pending = n } } else { quoted = false }
        } else { field.append(c) }
      } else if c == "\"" { quoted = true }
      else if c == separator { row.append(field); field = "" }
      else if c == "\n" || c == "\r\n" || c == "\r" { row.append(field); field = ""; rows.append(row); row = [] }
      else { field.append(c) }
    }
    if !field.isEmpty || !row.isEmpty { row.append(field); rows.append(row) }
    return rows
  }

  /// A plain table as monospaced text pages (fallback when LibreOffice isn't installed).
  static func tableTextPDF(_ rows: [[String]]) -> PDFDocument? {
    let cols = rows.map(\.count).max() ?? 0
    var widths = Array(repeating: 0, count: cols)
    for r in rows { for (i, c) in r.enumerated() { widths[i] = min(30, max(widths[i], c.count)) } }
    let lines = rows.map { r in
      r.enumerated().map { i, c in
        let cut = c.count > 30 ? String(c.prefix(29)) + "…" : c
        return cut.padding(toLength: widths[i], withPad: " ", startingAt: 0)
      }.joined(separator: "  ")
    }
    let landscape = CGSize(width: PageSizePreset.letter.size.height, height: PageSizePreset.letter.size.width)
    return pdf(from: NSAttributedString(string: lines.joined(separator: "\n"),
                                        attributes: textAttributes(font: .monospacedSystemFont(ofSize: 8, weight: .regular), color: .black)),
               pageSize: landscape, margin: 36)
  }

  // MARK: - PDF to Word

  /// The document's text with its fonts, one page after another (page breaks between).
  static func attributedText(of doc: PDFDocument) -> NSAttributedString {
    let out = NSMutableAttributedString()
    for i in 0..<doc.pageCount {
      if let a = doc.page(at: i)?.attributedString { out.append(a) }
      if i < doc.pageCount - 1 { out.append(NSAttributedString(string: "\u{0C}")) }
    }
    return out
  }

  /// An editable .docx with the document's text (layout is not kept).
  static func docxData(_ doc: PDFDocument) throws -> Data {
    let text = attributedText(of: doc)
    return try text.data(from: NSRange(location: 0, length: text.length),
                         documentAttributes: [.documentType: NSAttributedString.DocumentType.officeOpenXML])
  }

  // MARK: - PDF to Excel

  /// Rebuilds table rows from character positions: characters on the same baseline form a
  /// row, and wide horizontal gaps split cells.
  static func tableRows(on page: PDFPage) -> [[String]] {
    // Index through selections, not `page.string`: PDFKit's character indices skip the
    // line breaks that `string` contains, so the two drift apart line by line.
    struct Ch { let c: String; let r: CGRect }
    var chars: [Ch] = []
    var last: Ch?
    for i in 0..<page.numberOfCharacters {
      guard let sel = page.selection(for: NSRange(location: i, length: 1)), let c = sel.string else { continue }
      let r = sel.bounds(for: page)
      if let l = last, l.c == c, l.r == r { continue }   // line ends repeat the previous character
      last = Ch(c: c, r: r)
      if c.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { continue }
      guard r.width > 0, r.height > 0 else { continue }
      chars.append(Ch(c: c, r: r))
    }
    guard !chars.isEmpty else { return [] }
    let widths = chars.map(\.r.width).sorted()
    let charW = widths[widths.count / 2]

    var rows: [[Ch]] = []
    for ch in chars.sorted(by: { $0.r.midY > $1.r.midY }) {
      if let last = rows.last?.first, abs(last.r.midY - ch.r.midY) < max(2, min(last.r.height, ch.r.height) * 0.5) {
        rows[rows.count - 1].append(ch)
      } else {
        rows.append([ch])
      }
    }
    return rows.map { row in
      var cells: [String] = []
      var cell = ""
      var prev: Ch?
      for ch in row.sorted(by: { $0.r.minX < $1.r.minX }) {
        if let p = prev {
          let gap = ch.r.minX - p.r.maxX
          if gap > max(charW * 1.8, 6) { cells.append(cell); cell = "" }
          else if gap > charW * 0.25 { cell += " " }
        }
        cell += ch.c
        prev = ch
      }
      cells.append(cell)
      return cells
    }
  }

  /// Writes a minimal Office Open XML workbook, one sheet per entry.
  static func writeXLSX(sheets: [(name: String, rows: [[String]])], to url: URL) throws {
    let fm = FileManager.default
    let dir = fm.temporaryDirectory.appendingPathComponent("pa-xlsx-\(UUID().uuidString)")
    defer { try? fm.removeItem(at: dir) }
    for sub in ["_rels", "xl/_rels", "xl/worksheets"] {
      try fm.createDirectory(at: dir.appendingPathComponent(sub), withIntermediateDirectories: true)
    }
    func esc(_ s: String) -> String {
      var out = ""
      for u in s.unicodeScalars {
        switch u {
        case "&": out += "&amp;"
        case "<": out += "&lt;"
        case ">": out += "&gt;"
        case "\"": out += "&quot;"
        default:
          if u.value < 0x20 && u != "\t" && u != "\n" { continue }
          out.unicodeScalars.append(u)
        }
      }
      return out
    }
    func col(_ i: Int) -> String {
      var n = i + 1, s = ""
      while n > 0 { let r = (n - 1) % 26; s = String(UnicodeScalar(65 + r)!) + s; n = (n - 1) / 26 }
      return s
    }
    func isNumber(_ s: String) -> Bool {
      let t = s.replacingOccurrences(of: ",", with: "")
      guard !t.isEmpty, Double(t) != nil, !t.hasPrefix("+") else { return false }
      if t.count > 1 && t.hasPrefix("0") && !t.hasPrefix("0.") { return false }   // codes like 007
      return t.count < 16
    }
    let head = "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>\n"
    let main = "http://schemas.openxmlformats.org/spreadsheetml/2006/main"
    let rel = "http://schemas.openxmlformats.org/officeDocument/2006/relationships"
    let sheetList = sheets.isEmpty ? [(name: "Sheet1", rows: [[String]]())] : sheets

    var used = Set<String>()
    var names: [String] = []
    for (i, s) in sheetList.enumerated() {
      var n = String(s.name.filter { !"[]:*?/\\".contains($0) }.prefix(28))
      if n.isEmpty || used.contains(n.lowercased()) { n = "Sheet\(i + 1)" }
      used.insert(n.lowercased())
      names.append(n)
    }

    var types = head + "<Types xmlns=\"http://schemas.openxmlformats.org/package/2006/content-types\">"
    types += "<Default Extension=\"rels\" ContentType=\"application/vnd.openxmlformats-package.relationships+xml\"/>"
    types += "<Default Extension=\"xml\" ContentType=\"application/xml\"/>"
    types += "<Override PartName=\"/xl/workbook.xml\" ContentType=\"application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml\"/>"
    var wb = head + "<workbook xmlns=\"\(main)\" xmlns:r=\"\(rel)\"><sheets>"
    var wbRels = head + "<Relationships xmlns=\"http://schemas.openxmlformats.org/package/2006/relationships\">"
    for (i, sheet) in sheetList.enumerated() {
      let n = i + 1
      types += "<Override PartName=\"/xl/worksheets/sheet\(n).xml\" ContentType=\"application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml\"/>"
      wb += "<sheet name=\"\(esc(names[i]))\" sheetId=\"\(n)\" r:id=\"rId\(n)\"/>"
      wbRels += "<Relationship Id=\"rId\(n)\" Type=\"\(rel)/worksheet\" Target=\"worksheets/sheet\(n).xml\"/>"
      var xml = head + "<worksheet xmlns=\"\(main)\"><sheetData>"
      for (ri, row) in sheet.rows.enumerated() {
        xml += "<row r=\"\(ri + 1)\">"
        for (ci, value) in row.enumerated() where !value.isEmpty {
          let ref = "\(col(ci))\(ri + 1)"
          if isNumber(value) {
            xml += "<c r=\"\(ref)\"><v>\(value.replacingOccurrences(of: ",", with: ""))</v></c>"
          } else {
            xml += "<c r=\"\(ref)\" t=\"inlineStr\"><is><t xml:space=\"preserve\">\(esc(value))</t></is></c>"
          }
        }
        xml += "</row>"
      }
      xml += "</sheetData></worksheet>"
      try xml.write(to: dir.appendingPathComponent("xl/worksheets/sheet\(n).xml"), atomically: true, encoding: .utf8)
    }
    types += "</Types>"
    wb += "</sheets></workbook>"
    wbRels += "</Relationships>"
    let rootRels = head + "<Relationships xmlns=\"http://schemas.openxmlformats.org/package/2006/relationships\">"
      + "<Relationship Id=\"rId1\" Type=\"\(rel)/officeDocument\" Target=\"xl/workbook.xml\"/></Relationships>"
    try types.write(to: dir.appendingPathComponent("[Content_Types].xml"), atomically: true, encoding: .utf8)
    try rootRels.write(to: dir.appendingPathComponent("_rels/.rels"), atomically: true, encoding: .utf8)
    try wb.write(to: dir.appendingPathComponent("xl/workbook.xml"), atomically: true, encoding: .utf8)
    try wbRels.write(to: dir.appendingPathComponent("xl/_rels/workbook.xml.rels"), atomically: true, encoding: .utf8)
    try zip(folder: dir, to: url)
  }

  /// Zips the contents of `folder` into `out` (replacing it).
  static func zip(folder: URL, to out: URL) throws {
    let tmpOut = folder.deletingLastPathComponent().appendingPathComponent("pa-zip-\(UUID().uuidString).zip")
    let p = Process()
    p.executableURL = URL(fileURLWithPath: "/usr/bin/zip")
    p.arguments = ["-X", "-r", "-q", tmpOut.path, "."]
    p.currentDirectoryURL = folder
    p.standardOutput = FileHandle.nullDevice
    p.standardError = FileHandle.nullDevice
    try p.run()
    p.waitUntilExit()
    guard p.terminationStatus == 0 else { throw ConversionError(message: "Couldn’t package the file.") }
    let fm = FileManager.default
    if fm.fileExists(atPath: out.path) { try fm.removeItem(at: out) }
    try fm.moveItem(at: tmpOut, to: out)
  }

  /// One sheet per page that has text.
  static func excelSheets(_ doc: PDFDocument) -> [(name: String, rows: [[String]])] {
    (0..<doc.pageCount).compactMap { i in
      guard let page = doc.page(at: i) else { return nil }
      let rows = tableRows(on: page)
      return rows.isEmpty ? nil : ("Page \(i + 1)", rows)
    }
  }
}
