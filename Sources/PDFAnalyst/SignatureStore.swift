import AppKit
import PDFKit

// Saved signatures: up to five PNGs in Application Support, made from a drawing or an
// imported image. No UI here, so Tests/ops_check.swift exercises the same code.

enum SignatureStore {
  static let limit = 5

  static var folder: URL {
    let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
    return base.appendingPathComponent("PDF Analyst/Signatures", isDirectory: true)
  }

  /// Saved signature files, oldest first.
  static func all(in dir: URL = folder) -> [URL] {
    let files = (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? []
    return files.filter { $0.pathExtension.lowercased() == "png" }
      .sorted { $0.lastPathComponent < $1.lastPathComponent }
  }

  /// Saves `png` as a new signature. Fails once `limit` are saved.
  @discardableResult
  static func add(_ png: Data, in dir: URL = folder) throws -> URL {
    guard all(in: dir).count < limit else {
      throw ConversionError(message: "You can save up to \(limit) signatures. Delete one to add another.")
    }
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    let stamp = String(format: "%.0f", Date().timeIntervalSince1970 * 1000)
    let url = dir.appendingPathComponent("signature-\(stamp).png")
    try png.write(to: url)
    return url
  }

  static func delete(_ url: URL) {
    try? FileManager.default.removeItem(at: url)
  }

  // MARK: - making signature images

  /// Renders drawn strokes to a tightly cropped PNG with a transparent background.
  static func png(from path: NSBezierPath, lineWidth: CGFloat, color: NSColor = .black, scale: CGFloat = 3) -> Data? {
    let pad = lineWidth * 2 + 4
    let b = path.bounds.insetBy(dx: -pad, dy: -pad)
    guard b.width > 2, b.height > 2 else { return nil }
    let pw = Int(ceil(b.width * scale)), ph = Int(ceil(b.height * scale))
    guard let ctx = CGContext(data: nil, width: pw, height: ph, bitsPerComponent: 8, bytesPerRow: 0,
                              space: CGColorSpaceCreateDeviceRGB(),
                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
    ctx.scaleBy(x: scale, y: scale)
    ctx.translateBy(x: -b.minX, y: -b.minY)
    let ns = NSGraphicsContext(cgContext: ctx, flipped: false)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = ns
    color.setStroke()
    let p = path.copy() as! NSBezierPath
    p.lineWidth = lineWidth
    p.lineCapStyle = .round
    p.lineJoinStyle = .round
    p.stroke()
    NSGraphicsContext.restoreGraphicsState()
    guard let cg = ctx.makeImage() else { return nil }
    return NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:])
  }

  /// Turns a photo or scan of a signature into a cropped PNG. With `removeBackground`,
  /// light paper becomes transparent and only the ink is kept.
  static func png(fromImageData data: Data, removeBackground: Bool = true, maxSide: Int = 1400) -> Data? {
    guard let src = NSBitmapImageRep(data: data)?.cgImage ?? NSImage(data: data)?.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
    let ratio = min(1, CGFloat(maxSide) / CGFloat(max(src.width, src.height)))
    let w = max(1, Int(CGFloat(src.width) * ratio)), h = max(1, Int(CGFloat(src.height) * ratio))
    let bytesPerRow = w * 4
    var px = [UInt8](repeating: 0, count: bytesPerRow * h)
    let ok: Bool = px.withUnsafeMutableBytes { buf in
      guard let ctx = CGContext(data: buf.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: bytesPerRow,
                                space: CGColorSpaceCreateDeviceRGB(),
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
      ctx.interpolationQuality = .high
      ctx.draw(src, in: CGRect(x: 0, y: 0, width: w, height: h))
      return true
    }
    guard ok else { return nil }

    // Background removal: alpha follows darkness (ink stays, paper fades out).
    // Pixels are premultiplied, so colour channels are rescaled with the new alpha.
    var minX = w, minY = h, maxX = -1, maxY = -1
    for y in 0..<h {
      for x in 0..<w {
        let i = y * bytesPerRow + x * 4
        var a = Double(px[i + 3]) / 255
        if a > 0 {
          let r = Double(px[i]) / 255 / a, g = Double(px[i + 1]) / 255 / a, b = Double(px[i + 2]) / 255 / a
          if removeBackground {
            let lum = 0.299 * r + 0.587 * g + 0.114 * b
            let keep = min(1, max(0, (0.86 - lum) / 0.32))
            a *= keep
            // Ink is pulled a little darker so faded pen still reads well.
            let k = 0.75
            px[i] = UInt8(min(255, r * k * a * 255))
            px[i + 1] = UInt8(min(255, g * k * a * 255))
            px[i + 2] = UInt8(min(255, b * k * a * 255))
            px[i + 3] = UInt8(min(255, a * 255))
          }
        }
        if a > 0.08 {
          minX = min(minX, x); maxX = max(maxX, x)
          minY = min(minY, y); maxY = max(maxY, y)
        }
      }
    }
    guard maxX >= minX, maxY >= minY else { return nil }   // nothing but paper

    let padding = max(4, (maxX - minX) / 40)
    let crop = CGRect(x: max(0, minX - padding), y: max(0, minY - padding),
                      width: min(w, maxX + padding + 1) - max(0, minX - padding),
                      height: min(h, maxY + padding + 1) - max(0, minY - padding))
    let made: CGImage? = px.withUnsafeMutableBytes { buf in
      CGContext(data: buf.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: bytesPerRow,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?.makeImage()
    }
    // CGImage cropping uses a top-left origin; our scan above used memory rows (top first too).
    guard let full = made, let cropped = full.cropping(to: crop) else { return nil }
    return NSBitmapImageRep(cgImage: cropped).representation(using: .png, properties: [:])
  }
}

/// A placed signature: an image stamp. PDFKit writes what `draw` paints into the
/// annotation's appearance, so it survives saving and shows in other PDF apps.
final class ImageStampAnnotation: PDFAnnotation {
  private let cgImage: CGImage?

  init(image: NSImage, bounds: CGRect) {
    cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil)
    super.init(bounds: bounds, forType: .stamp, withProperties: nil)
    userName = AnalystMark.signature
    contents = "Signature"
  }

  required init?(coder: NSCoder) {
    cgImage = nil
    super.init(coder: coder)
  }

  override func draw(with box: PDFDisplayBox, in context: CGContext) {
    guard let cgImage else { super.draw(with: box, in: context); return }
    context.saveGState()
    context.interpolationQuality = .high
    context.draw(cgImage, in: bounds)
    context.restoreGState()
  }
}
