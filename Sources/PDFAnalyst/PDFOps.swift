import AppKit
import PDFKit

// Document-level operations behind the Tools page. No UI here, so the same code is
// exercised by Tests/ops_check.swift.

enum PageSizePreset: String, CaseIterable {
  case letter = "US Letter (8.5 × 11 in)"
  case legal = "US Legal (8.5 × 14 in)"
  case tabloid = "Tabloid (11 × 17 in)"
  case a4 = "A4 (210 × 297 mm)"
  case a5 = "A5 (148 × 210 mm)"
  case a3 = "A3 (297 × 420 mm)"

  /// Portrait size in points.
  var size: CGSize {
    switch self {
    case .letter: return CGSize(width: 612, height: 792)
    case .legal: return CGSize(width: 612, height: 1008)
    case .tabloid: return CGSize(width: 792, height: 1224)
    case .a4: return CGSize(width: 595.28, height: 841.89)
    case .a5: return CGSize(width: 419.53, height: 595.28)
    case .a3: return CGSize(width: 841.89, height: 1190.55)
    }
  }
}

enum PageNumberPosition: String, CaseIterable {
  case bottomCenter = "Bottom center"
  case bottomRight = "Bottom right"
  case bottomLeft = "Bottom left"
  case topCenter = "Top center"
  case topRight = "Top right"
  case topLeft = "Top left"
}

enum PageNumberFormat: String, CaseIterable {
  case plain = "1"
  case page = "Page 1"
  case pageOf = "Page 1 of N"
  case slash = "1 / N"

  func text(_ n: Int, of total: Int) -> String {
    switch self {
    case .plain: return "\(n)"
    case .page: return "Page \(n)"
    case .pageOf: return "Page \(n) of \(total)"
    case .slash: return "\(n) / \(total)"
    }
  }
}

enum CompressionLevel: String, CaseIterable {
  case balanced = "Balanced: recompress images, keep text"
  case smallest = "Smallest: turn pages into images"
}

enum ImageExportFormat: String, CaseIterable {
  case png = "PNG"
  case jpeg = "JPEG"
  var ext: String { self == .png ? "png" : "jpg" }
}

enum PDFOps {

  // MARK: - building blocks

  /// Writes a new PDF with one page per index, letting `draw` paint each page.
  static func makePDF(pageCount: Int, mediaBox: (Int) -> CGRect,
                      draw: (Int, CGContext, CGRect) -> Void) -> PDFDocument? {
    let data = NSMutableData()
    guard let consumer = CGDataConsumer(data: data as CFMutableData) else { return nil }
    var empty = CGRect.zero
    guard let ctx = CGContext(consumer: consumer, mediaBox: &empty, nil) else { return nil }
    for i in 0..<pageCount {
      var box = mediaBox(i)
      let drawBox = box
      ctx.beginPage(mediaBox: &box)
      draw(i, ctx, drawBox)
      ctx.endPage()
    }
    ctx.closePDF()
    return PDFDocument(data: data as Data)
  }

  /// Size of a page as displayed (crop box, rotation applied).
  static func displaySize(of page: PDFPage) -> CGSize {
    let r = page.bounds(for: .cropBox)
    return (page.rotation % 180 == 0) ? r.size : CGSize(width: r.height, height: r.width)
  }

  /// Paints a page (with its annotations) upright into `rect` of `ctx`, scaled to fit.
  static func drawPage(_ page: PDFPage, in rect: CGRect, ctx: CGContext) {
    let size = displaySize(of: page)
    guard size.width > 0, size.height > 0 else { return }
    let scale = min(rect.width / size.width, rect.height / size.height)
    let w = size.width * scale, h = size.height * scale
    ctx.saveGState()
    ctx.translateBy(x: rect.minX + (rect.width - w) / 2, y: rect.minY + (rect.height - h) / 2)
    ctx.scaleBy(x: scale, y: scale)
    // draw(with:to:) already applies the page's rotation and crop-box origin.
    let nsctx = NSGraphicsContext(cgContext: ctx, flipped: false)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = nsctx
    page.draw(with: .cropBox, to: ctx)
    NSGraphicsContext.restoreGraphicsState()
    ctx.restoreGState()
  }

  // MARK: - create

  static func blank(size: CGSize, pages: Int) -> PDFDocument? {
    makePDF(pageCount: max(1, pages), mediaBox: { _ in CGRect(origin: .zero, size: size) }) { _, ctx, box in
      ctx.setFillColor(NSColor.white.cgColor)
      ctx.fill(box)
    }
  }

  static func merge(_ urls: [URL]) -> PDFDocument? {
    let out = PDFDocument()
    for url in urls {
      guard let doc = PDFDocument(url: url), !doc.isLocked else { continue }
      for i in 0..<doc.pageCount {
        if let page = doc.page(at: i)?.copy() as? PDFPage {
          out.insert(page, at: out.pageCount)
        }
      }
    }
    return out.pageCount > 0 ? out : nil
  }

  static func imagesToPDF(_ urls: [URL]) -> PDFDocument? {
    let out = PDFDocument()
    for url in urls {
      guard let image = NSImage(contentsOf: url), let page = PDFPage(image: image) else { continue }
      out.insert(page, at: out.pageCount)
    }
    return out.pageCount > 0 ? out : nil
  }

  // MARK: - transform

  /// New document with every page placed on `size` (orientation follows each page).
  /// Annotations are drawn into the page content.
  static func resize(_ doc: PDFDocument, to size: CGSize, margin: CGFloat = 0) -> PDFDocument? {
    makePDF(pageCount: doc.pageCount, mediaBox: { i in
      guard let page = doc.page(at: i) else { return CGRect(origin: .zero, size: size) }
      let s = displaySize(of: page)
      let landscape = s.width > s.height
      return CGRect(x: 0, y: 0,
                    width: landscape ? max(size.width, size.height) : min(size.width, size.height),
                    height: landscape ? min(size.width, size.height) : max(size.width, size.height))
    }) { i, ctx, box in
      ctx.setFillColor(NSColor.white.cgColor)
      ctx.fill(box)
      if let page = doc.page(at: i) { drawPage(page, in: box.insetBy(dx: margin, dy: margin), ctx: ctx) }
    }
  }

  /// Adds page numbers as borderless text-box annotations, so they stay editable.
  @discardableResult
  static func addPageNumbers(_ doc: PDFDocument, position: PageNumberPosition, format: PageNumberFormat,
                             startAt: Int = 1, fontSize: CGFloat = 10, margin: CGFloat = 24) -> Int {
    let total = doc.pageCount + startAt - 1
    var added = 0
    for i in 0..<doc.pageCount {
      guard let page = doc.page(at: i) else { continue }
      let text = format.text(i + startAt, of: total)
      let font = NSFont.systemFont(ofSize: fontSize)
      let textW = ceil((text as NSString).size(withAttributes: [.font: font]).width) + 8
      let h = ceil(fontSize * 1.6)
      let disp = displaySize(of: page)
      let x: CGFloat
      switch position {
      case .bottomLeft, .topLeft: x = margin
      case .bottomRight, .topRight: x = disp.width - margin - textW
      case .bottomCenter, .topCenter: x = (disp.width - textW) / 2
      }
      let top = position == .topLeft || position == .topCenter || position == .topRight
      let y = top ? disp.height - margin - h : margin
      // Map the upright display rect back into page space.
      let inv = page.transform(for: .cropBox).inverted()
      let rect = CGRect(x: x, y: y, width: textW, height: h).applying(inv)
      let a = PDFAnnotation(bounds: rect, forType: .freeText, withProperties: nil)
      a.contents = text
      a.font = font
      a.fontColor = .black
      a.color = .clear
      a.alignment = .center
      let border = PDFBorder()
      border.lineWidth = 0
      a.border = border
      a.userName = "PDF Analyst page number"
      page.addAnnotation(a)
      added += 1
    }
    return added
  }

  // MARK: - write

  /// Re-saves with images recompressed (keeps text), or rasterises every page for the smallest file.
  static func compressedData(_ doc: PDFDocument, level: CompressionLevel) -> Data? {
    switch level {
    case .balanced:
      let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("pa-compress-\(UUID().uuidString).pdf")
      defer { try? FileManager.default.removeItem(at: tmp) }
      var opts: [PDFDocumentWriteOption: Any] = [:]
      if #available(macOS 13.4, *) { opts = [.saveImagesAsJPEGOption: true, .optimizeImagesForScreenOption: true] }
      guard doc.write(to: tmp, withOptions: opts) else { return nil }
      return try? Data(contentsOf: tmp)
    case .smallest:
      let out = PDFDocument()
      for i in 0..<doc.pageCount {
        guard let page = doc.page(at: i),
              let jpeg = renderImageData(page, dpi: 110, format: .jpeg, quality: 0.6),
              let image = NSImage(data: jpeg) else { continue }
        // PDFPage(image:) sizes the page from the image's point size; keep the original page size.
        image.size = displaySize(of: page)
        guard let newPage = PDFPage(image: image) else { continue }
        out.insert(newPage, at: out.pageCount)
      }
      return out.pageCount > 0 ? out.dataRepresentation() : nil
    }
  }

  static func write(_ doc: PDFDocument, to url: URL, userPassword: String, ownerPassword: String?) -> Bool {
    var opts: [PDFDocumentWriteOption: Any] = [.userPasswordOption: userPassword]
    opts[.ownerPasswordOption] = (ownerPassword?.isEmpty == false) ? ownerPassword! : userPassword
    return doc.write(to: url, withOptions: opts)
  }

  // MARK: - export images

  static func renderImageData(_ page: PDFPage, dpi: CGFloat, format: ImageExportFormat, quality: CGFloat = 0.85) -> Data? {
    let s = displaySize(of: page)
    let scale = dpi / 72
    let pw = max(1, Int((s.width * scale).rounded())), ph = max(1, Int((s.height * scale).rounded()))
    guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pw, pixelsHigh: ph, bitsPerSample: 8,
                                     samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                     colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
          let gc = NSGraphicsContext(bitmapImageRep: rep) else { return nil }
    let ctx = gc.cgContext
    ctx.setFillColor(NSColor.white.cgColor)
    ctx.fill(CGRect(x: 0, y: 0, width: pw, height: ph))
    drawPage(page, in: CGRect(x: 0, y: 0, width: pw, height: ph), ctx: ctx)
    gc.flushGraphics()
    switch format {
    case .png: return rep.representation(using: .png, properties: [:])
    case .jpeg: return rep.representation(using: .jpeg, properties: [.compressionFactor: quality])
    }
  }

  /// Writes one image per page into `folder`; returns the files written.
  static func exportImages(_ doc: PDFDocument, baseName: String, to folder: URL,
                           format: ImageExportFormat, dpi: CGFloat) -> [URL] {
    var out: [URL] = []
    let digits = String(doc.pageCount).count
    for i in 0..<doc.pageCount {
      guard let page = doc.page(at: i), let data = renderImageData(page, dpi: dpi, format: format) else { continue }
      let num = String(format: "%0\(digits)d", i + 1)
      let url = folder.appendingPathComponent("\(baseName)-\(num).\(format.ext)")
      if (try? data.write(to: url)) != nil { out.append(url) }
    }
    return out
  }
}
