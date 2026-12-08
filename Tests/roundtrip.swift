import AppKit
import Foundation
import PDFKit

// Headless round-trip test: add one of each annotation type to a real PDF,
// save (burn-in), reopen, and confirm every annotation persists.
func fail(_ msg: String) -> Never { print("FAIL: \(msg)"); exit(1) }

let src = CommandLine.arguments[1]
let out = CommandLine.arguments[2]

guard let doc = PDFDocument(url: URL(fileURLWithPath: src)) else { fail("cannot open source") }
guard let page = doc.page(at: 0) else { fail("no page 0") }
print("opened \(src) pages=\(doc.pageCount)")

// clear existing annotations on page 0 for a clean count
for a in page.annotations { page.removeAnnotation(a) }

let color = NSColor.systemYellow

// 1 highlight
let hl = PDFAnnotation(bounds: CGRect(x: 50, y: 50, width: 200, height: 20), forType: .highlight, withProperties: nil)
hl.color = color; hl.page = page; page.addAnnotation(hl)
// 2 underline
let ul = PDFAnnotation(bounds: CGRect(x: 50, y: 90, width: 200, height: 20), forType: .underline, withProperties: nil)
ul.color = color; ul.page = page; page.addAnnotation(ul)
// 3 strikethrough
let st = PDFAnnotation(bounds: CGRect(x: 50, y: 130, width: 200, height: 20), forType: .strikeOut, withProperties: nil)
st.color = color; st.page = page; page.addAnnotation(st)
// 4 sticky note
let note = PDFAnnotation(bounds: CGRect(x: 300, y: 50, width: 24, height: 24), forType: .text, withProperties: ["Contents": "Note"])
note.color = color; note.page = page; page.addAnnotation(note)
// 5 freehand ink
let inkPath = NSBezierPath()
inkPath.move(to: NSPoint(x: 0, y: 0)); inkPath.line(to: NSPoint(x: 30, y: 20)); inkPath.line(to: NSPoint(x: 60, y: 5))
let ink = PDFAnnotationInk(bounds: CGRect(x: 400, y: 50, width: 60, height: 20))
ink.color = color; ink.page = page
let rel = NSBezierPath(); rel.move(to: .zero); rel.line(to: NSPoint(x: 30, y: 20)); rel.line(to: NSPoint(x: 60, y: 5))
ink.add(rel)
page.addAnnotation(ink)
// 6 rectangle
let sq = PDFAnnotation(bounds: CGRect(x: 50, y: 200, width: 100, height: 60), forType: .square, withProperties: nil)
sq.color = color; sq.page = page; page.addAnnotation(sq)
// 7 ellipse
let ci = PDFAnnotation(bounds: CGRect(x: 200, y: 200, width: 80, height: 60), forType: .circle, withProperties: nil)
ci.color = color; ci.page = page; page.addAnnotation(ci)
// 8 line
let ln = PDFAnnotation(bounds: CGRect(x: 50, y: 300, width: 150, height: 40), forType: .line, withProperties: nil)
ln.startPoint = NSPoint(x: 0, y: 0); ln.endPoint = NSPoint(x: 150, y: 40)
ln.color = color; ln.page = page; page.addAnnotation(ln)
// 9 free text
let ft = PDFAnnotation(bounds: CGRect(x: 250, y: 300, width: 160, height: 28), forType: .freeText, withProperties: ["Contents": "Hello PDF Analyst"])
ft.color = color; ft.page = page; page.addAnnotation(ft)

print("added annotations; page0 count=\(page.annotations.count)")

// save with burn-in (flatten)
guard doc.write(to: URL(fileURLWithPath: out)) else { fail("write failed") }
print("saved \(out)")

// reopen
guard let doc2 = PDFDocument(url: URL(fileURLWithPath: out)) else { fail("reopen failed") }
guard let page2 = doc2.page(at: 0) else { fail("no page0 after reopen") }
let anns = page2.annotations
print("reopened page0 count=\(anns.count)")

var counts: [String: Int] = [:]
for a in anns {
  let t = a.type ?? "?"
  counts[t, default: 0] += 1
}
print("types: \(counts)")

var ok = true
func need(_ t: String, _ label: String) {
  let c = counts[t] ?? 0
  print("  \(label): \(c)")
  if c < 1 { ok = false }
}
need("Highlight", "highlight")
need("Underline", "underline")
need("StrikeOut", "strikethrough")
need("Text", "sticky note")
need("Ink", "ink")
need("Square", "rectangle")
need("Circle", "ellipse")
need("Line", "line")
need("FreeText", "text box")

if ok { print("ROUNDTRIP_OK"); exit(0) } else { print("ROUNDTRIP_FAIL"); exit(1) }