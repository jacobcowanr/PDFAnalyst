import AppKit
import PDFKit

// Writes a small multi-page text PDF for the round-trip check.
let out = CommandLine.arguments[1]
let data = NSMutableData()
var box = CGRect(x: 0, y: 0, width: 612, height: 792)
guard let consumer = CGDataConsumer(data: data as CFMutableData),
      let ctx = CGContext(consumer: consumer, mediaBox: &box, nil) else { print("FAIL: context"); exit(1) }
for i in 1...3 {
  ctx.beginPDFPage(nil)
  NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
  let text = "PDF Analyst round-trip test page \(i)\n\nThe quick brown fox jumps over the lazy dog."
  (text as NSString).draw(in: NSRect(x: 72, y: 500, width: 468, height: 220),
                          withAttributes: [.font: NSFont.systemFont(ofSize: 18)])
  NSGraphicsContext.current = nil
  ctx.endPDFPage()
}
ctx.closePDF()
guard data.write(toFile: out, atomically: true) else { print("FAIL: write"); exit(1) }
print("wrote \(out)")
