// Exercises PDFOps (the Tools page operations). Built together with Sources/PDFAnalyst/PDFOps.swift.
import AppKit
import PDFKit

func check(_ ok: Bool, _ what: String) {
  if ok { print("  ok   \(what)") } else { print("  FAIL \(what)"); exit(1) }
}

let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("pa-ops-\(getpid())")
try? FileManager.default.removeItem(at: tmp)
try! FileManager.default.createDirectory(at: tmp, withIntermediateDirectories: true)

// Blank
let blank = PDFOps.blank(size: PageSizePreset.a4.size, pages: 3)!
check(blank.pageCount == 3, "blank: 3 pages")
check(abs(blank.page(at: 0)!.bounds(for: .mediaBox).width - 595.28) < 0.5, "blank: A4 width")

// Source document with text, from the round-trip fixture if present
let src = PDFDocument(url: URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "/tmp/pa-roundtrip-in.pdf")) ?? blank
let srcURL = tmp.appendingPathComponent("src.pdf"); _ = src.write(to: srcURL)
let blankURL = tmp.appendingPathComponent("blank.pdf"); _ = blank.write(to: blankURL)

// Merge
let merged = PDFOps.merge([srcURL, blankURL])!
check(merged.pageCount == src.pageCount + 3, "merge: \(merged.pageCount) pages")

// Resize (with a rotated page)
let rot = PDFDocument(url: srcURL)!
rot.page(at: 0)!.rotation = 90
let resized = PDFOps.resize(rot, to: PageSizePreset.letter.size)!
check(resized.pageCount == rot.pageCount, "resize: page count kept")
let r0 = resized.page(at: 0)!.bounds(for: .mediaBox).size
check(r0.width > r0.height, "resize: rotated page comes out landscape")
let png0 = PDFOps.renderImageData(resized.page(at: 0)!, dpi: 36, format: .png)!
let rep = NSBitmapImageRep(data: png0)!
var dark = 0
for y in stride(from: 0, to: rep.pixelsHigh, by: 2) { for x in stride(from: 0, to: rep.pixelsWide, by: 2) {
  if let c = rep.colorAt(x: x, y: y), c.brightnessComponent < 0.6 { dark += 1 } } }
check(src === blank || dark > 0, "resize: content is drawn on the page")

// Page numbers
let numbered = PDFDocument(url: srcURL)!
let n = PDFOps.addPageNumbers(numbered, position: .bottomCenter, format: .pageOf)
check(n == numbered.pageCount, "page numbers: \(n) added")
let numURL = tmp.appendingPathComponent("num.pdf"); _ = numbered.write(to: numURL)
let reNum = PDFDocument(url: numURL)!
let hasNum = reNum.page(at: 0)!.annotations.contains { ($0.contents ?? "").hasPrefix("Page 1 of") }
check(hasNum, "page numbers: survive save and reopen")

// Compress
let bal = PDFOps.compressedData(src, level: .balanced)
check(bal != nil && PDFDocument(data: bal!)?.pageCount == src.pageCount, "compress balanced: valid PDF")
let small = PDFOps.compressedData(src, level: .smallest)
check(small != nil && PDFDocument(data: small!)?.pageCount == src.pageCount, "compress smallest: valid PDF")
let sw = PDFDocument(data: small!)!.page(at: 0)!.bounds(for: .mediaBox).width
check(abs(sw - src.page(at: 0)!.bounds(for: .cropBox).width) < 1, "compress smallest: page size kept (\(Int(sw)) pt)")

// Password
let lockedURL = tmp.appendingPathComponent("locked.pdf")
check(PDFOps.write(src, to: lockedURL, userPassword: "s3cret", ownerPassword: nil), "password: write")
let locked = PDFDocument(url: lockedURL)!
check(locked.isLocked, "password: reopened file is locked")
check(!locked.unlock(withPassword: "wrong"), "password: wrong password rejected")
check(locked.unlock(withPassword: "s3cret"), "password: right password unlocks")

// Export images, then images back to PDF
let imgs = PDFOps.exportImages(src, baseName: "p", to: tmp, format: .png, dpi: 72)
check(imgs.count == src.pageCount, "pdf to image: \(imgs.count) files")
let back = PDFOps.imagesToPDF(imgs)!
check(back.pageCount == imgs.count, "images to pdf: \(back.pageCount) pages")

// Text to PDF (also used for reports)
func textDoc(_ lines: [String]) -> PDFDocument {
  let t = NSAttributedString(string: lines.joined(separator: "\n"),
                             attributes: PDFOps.textAttributes(font: .systemFont(ofSize: 14), color: .black))
  return PDFOps.pdf(from: t)!
}
let oldDoc = textDoc(["Alpha line one", "Beta line two", "Gamma line three"])
check((oldDoc.page(at: 0)!.string ?? "").contains("Beta line two"), "text to pdf: text is real, searchable text")
let longDoc = PDFOps.pdf(from: NSAttributedString(string: Array(repeating: "Lorem ipsum dolor sit amet.", count: 400).joined(separator: "\n"),
                                                  attributes: PDFOps.textAttributes(font: .systemFont(ofSize: 12), color: .black)))!
check(longDoc.pageCount > 1, "text to pdf: long text flows onto \(longDoc.pageCount) pages")

// Compare
let newDoc = textDoc(["Alpha line one", "Gamma line three", "Delta line four"])
let changes = PDFOps.compare(old: oldDoc, new: newDoc)
check(changes.contains { $0.kind == .removed && $0.text == "Beta line two" }, "compare: finds removed line")
check(changes.contains { $0.kind == .added && $0.text == "Delta line four" }, "compare: finds added line")
check(changes.count == 2, "compare: no false changes (\(changes.count))")
check(PDFOps.highlightAdditions(changes, in: newDoc) == 1, "compare: added text highlighted")
check(PDFOps.compare(old: oldDoc, new: oldDoc).isEmpty, "compare: identical files have no changes")
let report = PDFOps.pdf(from: PDFOps.comparisonReport(changes, oldName: "a.pdf", newName: "b.pdf"))!
check((report.page(at: 0)!.string ?? "").contains("Delta line four"), "compare: report lists changes")

// OCR: a scanned page (image only) becomes searchable
func scannedPage(_ text: String) -> PDFPage {
  let size = NSSize(width: 612, height: 792)
  let img = NSImage(size: size, flipped: false) { r in
    NSColor.white.setFill(); r.fill()
    (text as NSString).draw(at: NSPoint(x: 72, y: 600),
                            withAttributes: [.font: NSFont.systemFont(ofSize: 28), .foregroundColor: NSColor.black])
    ("Public footer words" as NSString).draw(at: NSPoint(x: 72, y: 200),
                            withAttributes: [.font: NSFont.systemFont(ofSize: 28), .foregroundColor: NSColor.black])
    return true
  }
  return PDFPage(image: img)!
}
let scan = scannedPage("Invoice number 48213")
check(PDFOps.needsOCR(scan), "ocr: scanned page has no text")
let ocrPage = PDFOps.searchablePage(from: scan)
check(ocrPage != nil, "ocr: text recognized")
let ocrText = ocrPage?.string ?? ""
check(ocrText.contains("48213") && ocrText.contains("Invoice"), "ocr: page is searchable (\(ocrText.prefix(40).replacingOccurrences(of: "\n", with: " / ")))")
let ocrDoc = PDFDocument(); ocrDoc.insert(ocrPage!, at: 0)
let ocrURL = tmp.appendingPathComponent("ocr.pdf"); _ = ocrDoc.write(to: ocrURL)
check((PDFDocument(url: ocrURL)!.page(at: 0)!.string ?? "").contains("48213"), "ocr: text survives save and reopen")

// Invisible layer really is invisible
let ghost = PDFOps.makePDF(pageCount: 1, mediaBox: { _ in CGRect(x: 0, y: 0, width: 300, height: 200) }) { _, ctx, box in
  ctx.setFillColor(NSColor.white.cgColor); ctx.fill(box)
  PDFOps.drawInvisibleText([RecognizedLine(text: "Hidden words here", rect: CGRect(x: 20, y: 80, width: 200, height: 30))], in: ctx)
}!
check((ghost.page(at: 0)!.string ?? "").contains("Hidden"), "ocr: invisible layer is selectable")
let ghostPNG = NSBitmapImageRep(data: PDFOps.renderImageData(ghost.page(at: 0)!, dpi: 72, format: .png)!)!
var ghostDark = 0
for y in 0..<ghostPNG.pixelsHigh { for x in 0..<ghostPNG.pixelsWide {
  if let c = ghostPNG.colorAt(x: x, y: y), c.brightnessComponent < 0.9 { ghostDark += 1 } } }
check(ghostDark == 0, "ocr: invisible layer draws nothing")

// Redaction: text under the box is gone, other text stays searchable
let secretDoc = PDFDocument()
let secretSrc = textDoc(["TOPSECRET codeword", "", "", "", "Visible paragraph stays"])
let sp = secretSrc.page(at: 0)!
let secretSel = secretSrc.findString("TOPSECRET codeword", withOptions: []).first!
let secretRect = secretSel.bounds(for: sp).insetBy(dx: -2, dy: -2)
let mark = PDFAnnotation(bounds: secretRect, forType: .square, withProperties: nil)
mark.userName = AnalystMark.redaction
sp.addAnnotation(mark)
let keepNote = PDFAnnotation(bounds: CGRect(x: 400, y: 100, width: 24, height: 24), forType: .text, withProperties: nil)
keepNote.contents = "keep me"
sp.addAnnotation(keepNote)
check(PDFOps.redactionCount(secretSrc) == 1, "redact: mark counted")
let redacted = PDFOps.applyRedactions(secretSrc)!
let rp = redacted.page(at: 0)!
let rText = rp.string ?? ""
check(!rText.contains("TOPSECRET") && !rText.contains("codeword"), "redact: covered text removed")
check(rText.contains("Visible"), "redact: other text still searchable")
check(PDFOps.redactionMarks(on: rp).isEmpty, "redact: marks gone after applying")
check(rp.annotations.contains { $0.contents == "keep me" }, "redact: unrelated note kept")
let rImg = NSBitmapImageRep(data: PDFOps.renderImageData(rp, dpi: 72, format: .png)!)!
let disp = secretRect.applying(rp.transform(for: .cropBox))
let cx = Int(secretRect.midX), cy = rImg.pixelsHigh - Int(secretRect.midY)
check((rImg.colorAt(x: cx, y: cy)?.brightnessComponent ?? 1) < 0.1, "redact: area is black")
_ = disp; _ = secretDoc
check(PDFOps.redactionCount(secretSrc) == 1, "redact: original document untouched")

// Measure labels
check(PDFOps.lengthLabel(points: 144, metric: false) == "2.00 in", "measure: 144 pt = 2.00 in")
check(PDFOps.lengthLabel(points: 72, metric: true) == "25.4 mm", "measure: 72 pt = 25.4 mm")

// PDF to Word (native .docx)
let docxURL = tmp.appendingPathComponent("out.docx")
try! PDFOps.docxData(oldDoc).write(to: docxURL)
let docxBack = try? NSAttributedString(url: docxURL, options: [:], documentAttributes: nil)
check(docxBack?.string.contains("Beta line two") == true, "pdf to word: .docx opens with the text")

// PDF to Excel: table rows rebuilt from positions
let tabStyle = NSMutableParagraphStyle()
tabStyle.tabStops = [NSTextTab(textAlignment: .left, location: 160), NSTextTab(textAlignment: .left, location: 280)]
var tableAttrs = PDFOps.textAttributes(font: .systemFont(ofSize: 12), color: .black)
tableAttrs[.paragraphStyle] = tabStyle
let tableDoc = PDFOps.pdf(from: NSAttributedString(string: "Item\tQty\tPrice\nApples\t3\t1.25\nPears\t10\t0.80", attributes: tableAttrs))!
let rows = PDFOps.tableRows(on: tableDoc.page(at: 0)!)
check(rows.count == 3, "pdf to excel: 3 rows found (\(rows))")
check(rows.count == 3 && rows[1] == ["Apples", "3", "1.25"], "pdf to excel: cells split into columns")
let xlsxURL = tmp.appendingPathComponent("out.xlsx")
try! PDFOps.writeXLSX(sheets: PDFOps.excelSheets(tableDoc), to: xlsxURL)
let unzip = Process(); unzip.executableURL = URL(fileURLWithPath: "/usr/bin/unzip")
unzip.arguments = ["-p", xlsxURL.path, "xl/worksheets/sheet1.xml"]
let pipe = Pipe(); unzip.standardOutput = pipe
try! unzip.run(); unzip.waitUntilExit()
let sheetXML = String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
check(sheetXML.contains(">Apples<") && sheetXML.contains("<v>1.25</v>"), "pdf to excel: .xlsx holds text and numbers")

// CSV parsing (native spreadsheet fallback)
let csv = PDFOps.parseDelimited("name,note\n\"Smith, J\",\"said \"\"hi\"\"\"\nLee,ok\n", separator: ",")
check(csv.count == 3 && csv[1] == ["Smith, J", "said \"hi\""], "csv: quoted fields parsed")
check(PDFOps.tableTextPDF(csv) != nil, "csv: table to PDF")

// Text file to PDF
let txtURL = tmp.appendingPathComponent("notes.txt")
try! "Plain text notes\nSecond line".write(to: txtURL, atomically: true, encoding: .utf8)
let txtPDF = PDFDocument(data: try! PDFOps.convertToPDFData(txtURL))
check((txtPDF?.page(at: 0)?.string ?? "").contains("Second line"), "text file to pdf")

// LibreOffice conversions (only when it's installed)
if LibreOffice.isInstalled {
  let wordPDF = PDFDocument(data: try! PDFOps.convertToPDFData(docxURL))
  check((wordPDF?.string ?? "").contains("Beta line two"), "word to pdf (LibreOffice)")
  let srcPDFURL = tmp.appendingPathComponent("deck.pdf"); _ = oldDoc.write(to: srcPDFURL)
  let pptx = try? LibreOffice.convert(srcPDFURL, to: "pptx", inputFilter: "impress_pdf_import")
  check(pptx != nil && ((try? pptx!.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0) > 1000, "pdf to powerpoint (LibreOffice)")
  let lodocx = try? LibreOffice.convert(srcPDFURL, to: "docx", inputFilter: "writer_pdf_import")
  check(lodocx != nil, "pdf to word, keep layout (LibreOffice)")
} else {
  print("  skip LibreOffice conversions (not installed)")
}

// Signatures: drawn and imported, saved (max 5), placed as an image stamp
let sigDir = tmp.appendingPathComponent("sigs")
let stroke = NSBezierPath(); stroke.move(to: NSPoint(x: 10, y: 10)); stroke.curve(to: NSPoint(x: 200, y: 40), controlPoint1: NSPoint(x: 60, y: 90), controlPoint2: NSPoint(x: 120, y: -20))
let drawnPNG = SignatureStore.png(from: stroke, lineWidth: 2.5)
check(drawnPNG != nil, "signature: drawing becomes an image")
// A "photo": dark ink on off-white paper
let photo = NSImage(size: NSSize(width: 600, height: 300), flipped: false) { r in
  NSColor(white: 0.93, alpha: 1).setFill(); r.fill()
  NSColor(srgbRed: 0.1, green: 0.1, blue: 0.35, alpha: 1).setStroke()
  let p = NSBezierPath(); p.lineWidth = 8; p.move(to: NSPoint(x: 150, y: 120)); p.line(to: NSPoint(x: 450, y: 180)); p.stroke()
  return true
}
let photoData = NSBitmapImageRep(data: photo.tiffRepresentation!)!.representation(using: .png, properties: [:])!
let cleaned = SignatureStore.png(fromImageData: photoData)
check(cleaned != nil, "signature: imported image processed")
let cleanedRep = NSBitmapImageRep(data: cleaned!)!
check(cleanedRep.pixelsWide < 600 && cleanedRep.pixelsHigh < 300, "signature: cropped to the ink (\(cleanedRep.pixelsWide)×\(cleanedRep.pixelsHigh))")
check((cleanedRep.colorAt(x: 0, y: 0)?.alphaComponent ?? 1) < 0.05, "signature: paper made transparent")
check(SignatureStore.png(fromImageData: NSBitmapImageRep(data: NSImage(size: NSSize(width: 50, height: 50), flipped: false) { r in NSColor.white.setFill(); r.fill(); return true }.tiffRepresentation!)!.representation(using: .png, properties: [:])!) == nil, "signature: blank paper rejected")
for _ in 0..<5 { _ = try! SignatureStore.add(drawnPNG!, in: sigDir); usleep(2000) }
check(SignatureStore.all(in: sigDir).count == 5, "signature: 5 saved")
check((try? SignatureStore.add(drawnPNG!, in: sigDir)) == nil, "signature: 6th refused")
SignatureStore.delete(SignatureStore.all(in: sigDir)[0])
check(SignatureStore.all(in: sigDir).count == 4, "signature: delete works")
check((try? SignatureStore.add(cleaned!, in: sigDir)) != nil, "signature: can add again after delete")
let sigDoc = PDFOps.blank(size: PageSizePreset.letter.size, pages: 1)!
let stampRect = CGRect(x: 100, y: 100, width: 240, height: 120)
sigDoc.page(at: 0)!.addAnnotation(ImageStampAnnotation(image: NSImage(data: cleaned!)!, bounds: stampRect))
let sigURL = tmp.appendingPathComponent("signed.pdf"); _ = sigDoc.write(to: sigURL)
let sigBack = PDFDocument(url: sigURL)!.page(at: 0)!
check(sigBack.annotations.contains { $0.userName == AnalystMark.signature }, "signature: stamp survives save and reopen")
let sigImg = NSBitmapImageRep(data: PDFOps.renderImageData(sigBack, dpi: 72, format: .png)!)!
var sigInk = 0
for y in 100..<220 { for x in 100..<340 { if let c = sigImg.colorAt(x: x, y: sigImg.pixelsHigh - y), c.brightnessComponent < 0.6 { sigInk += 1 } } }
check(sigInk > 50, "signature: stamp image shows after reopening (\(sigInk) ink px)")

// Create Form: a flat form with underlines, a box, checkboxes, a filled header and underlined text
let flatForm = PDFOps.makePDF(pageCount: 1, mediaBox: { _ in CGRect(x: 0, y: 0, width: 612, height: 792) }) { _, ctx, box in
  ctx.setFillColor(NSColor.white.cgColor); ctx.fill(box)
  NSGraphicsContext.saveGraphicsState()
  NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
  func say(_ t: String, _ x: CGFloat, _ y: CGFloat, size: CGFloat = 11, color: NSColor = .black) {
    (t as NSString).draw(at: NSPoint(x: x, y: y), withAttributes: [.font: NSFont.systemFont(ofSize: size), .foregroundColor: color])
  }
  ctx.setFillColor(NSColor(srgbRed: 0.66, green: 0.16, blue: 0.16, alpha: 1).cgColor)
  ctx.fill(CGRect(x: 0, y: 732, width: 612, height: 60))
  say("Membership Application", 54, 750, size: 22, color: .white)
  ctx.setStrokeColor(NSColor(white: 0.55, alpha: 1).cgColor); ctx.setLineWidth(0.8)
  // "Label: ______" on one line
  say("Full name:", 54, 682); ctx.stroke(CGRect(x: 120, y: 680, width: 300, height: 0))
  // label above the line
  say("Email address", 54, 640); ctx.strokeLineSegments(between: [CGPoint(x: 54, y: 618), CGPoint(x: 400, y: 618)])
  // underlined text is not a field
  say("Read the rules first", 54, 590); ctx.strokeLineSegments(between: [CGPoint(x: 54, y: 588), CGPoint(x: 160, y: 588)])
  // checkboxes with labels to the right
  ctx.stroke(CGRect(x: 54, y: 540, width: 11, height: 11)); say("Weekends", 72, 540)
  ctx.stroke(CGRect(x: 180, y: 540, width: 11, height: 11)); say("Evenings", 198, 540)
  // a large comments box with its label above
  say("Comments", 54, 500); ctx.stroke(CGRect(x: 54, y: 400, width: 400, height: 92))
  // a box that already holds words is not a field
  ctx.stroke(CGRect(x: 54, y: 340, width: 200, height: 30)); say("Office use only", 60, 350)
  NSGraphicsContext.restoreGraphicsState()
}!
let ffPage = flatForm.page(at: 0)!
let detected = PDFOps.detectFormFields(on: ffPage)
for f in detected { print("       found \(f.kind) “\(f.name)” \(f.rect.integral)") }
check(detected.filter { $0.kind == .text }.count == 2, "create form: 2 underline text fields found")
check(detected.filter { $0.kind == .checkbox }.count == 2, "create form: 2 checkboxes found")
check(detected.filter { $0.kind == .multilineText }.count == 1, "create form: comments box becomes a multi-line field")
check(detected.count == 5, "create form: header, underlined text and labelled box ignored")
check(detected.contains { $0.name == "Full name" }, "create form: name from label left of the line")
check(detected.contains { $0.name == "Email address" }, "create form: name from label above the line")
check(detected.contains { $0.name == "Weekends" && $0.kind == .checkbox }, "create form: checkbox named from label on its right")
check(detected.contains { $0.name == "Comments" }, "create form: box named from label above")
check(PDFOps.addDetectedFormFields(to: flatForm) == 5, "create form: fields added")
check(PDFOps.addDetectedFormFields(to: flatForm) == 0, "create form: running again adds no duplicates")
let manual = PDFOps.makeFormField(.text, name: PDFOps.uniqueFieldName("Full name", in: flatForm), rect: CGRect(x: 300, y: 200, width: 150, height: 20))
check(manual.fieldName == "Full name 2", "create form: duplicate names get a number")
ffPage.addAnnotation(manual)
ffPage.removeAnnotation(manual)
check(PDFOps.formFields(in: flatForm).count == 5, "create form: field deleted")
let ffURL = tmp.appendingPathComponent("fillable.pdf"); check(PDFOps.writeDocument(flatForm, to: ffURL), "create form: saved")
let ffBytes = (try? Data(contentsOf: ffURL)) ?? Data()
check(ffBytes.range(of: Data("/AcroForm".utf8)) != nil, "create form: saved file has an AcroForm")
let ffBack = PDFDocument(url: ffURL)!
let backFields = PDFOps.formFields(in: ffBack)
check(backFields.count == 5, "create form: fields survive save and reopen")
check(Set(backFields.compactMap(\.fieldName)) == Set(detected.map(\.name)), "create form: names survive save and reopen")
check(backFields.contains { $0.widgetFieldType == .button && $0.widgetControlType == .checkBoxControl }, "create form: checkboxes are real checkboxes")
// fill it in and save again
backFields.first { $0.fieldName == "Full name" }!.widgetStringValue = "Sam Lee"
backFields.first { $0.fieldName == "Weekends" }!.buttonWidgetState = .onState
let filledURL = tmp.appendingPathComponent("filled.pdf"); check(PDFOps.writeDocument(ffBack, to: filledURL), "create form: filled copy saved")
let filledBytes = String(data: (try? Data(contentsOf: filledURL)) ?? Data(), encoding: .isoLatin1) ?? ""
check(filledBytes.components(separatedBy: "/AcroForm").count - 1 >= 1 && filledBytes.hasSuffix("%%EOF\n"), "create form: re-saved file keeps an AcroForm")
let filled = PDFOps.formFields(in: PDFDocument(url: filledURL)!)
check(filled.first { $0.fieldName == "Full name" }?.widgetStringValue == "Sam Lee", "create form: typed value saved")
check(filled.first { $0.fieldName == "Weekends" }?.buttonWidgetState == .onState, "create form: ticked checkbox saved")

// AI assistant: off by default, request building, reply parsing, proposals and Keychain
check(AISettings.isEnabled == false, "ai: off by default")
let aiDoc = PDFDocument(url: ffURL)!
let oaConfig = AIConfig(provider: .openRouter, baseURL: AIProvider.openRouter.defaultBaseURL, model: "nousresearch/hermes-4-405b", apiKey: "sk-test")
let convo = [AIMessage(role: .user, text: "Fill my name"),
             AIMessage(role: .assistant, text: "", toolCalls: [AIToolCall(id: "c1", name: "fill_field", arguments: ["field": "Full name", "value": "Sam"])]),
             AIMessage(role: .user, text: "", toolResults: [("c1", "Filled Full name.")])]
let oaReq = try! AIClient.request(oaConfig, system: "sys", messages: convo, tools: AIAssistant.tools)
let oaBody = try! JSONSerialization.jsonObject(with: oaReq.httpBody!) as! [String: Any]
let oaMsgs = oaBody["messages"] as! [[String: Any]]
check(oaReq.url?.absoluteString == "https://openrouter.ai/api/v1/chat/completions", "ai: OpenAI-compatible endpoint")
check(oaReq.value(forHTTPHeaderField: "Authorization") == "Bearer sk-test", "ai: bearer key header")
check(oaMsgs.map { $0["role"] as! String } == ["system", "user", "assistant", "tool"], "ai: OpenAI message roles incl. tool result")
check((oaBody["tools"] as! [[String: Any]]).count == AIAssistant.tools.count, "ai: tools sent")
let anConfig = AIConfig(provider: .anthropic, baseURL: AIProvider.anthropic.defaultBaseURL, model: "claude-sonnet-5-5", apiKey: "sk-ant-test")
let anReq = try! AIClient.request(anConfig, system: "sys", messages: convo, tools: AIAssistant.tools)
let anBody = try! JSONSerialization.jsonObject(with: anReq.httpBody!) as! [String: Any]
check(anReq.url?.absoluteString == "https://api.anthropic.com/v1/messages", "ai: Anthropic endpoint")
check(anReq.value(forHTTPHeaderField: "x-api-key") == "sk-ant-test" && anReq.value(forHTTPHeaderField: "anthropic-version") != nil, "ai: Anthropic headers")
check(anBody["system"] as? String == "sys" && (anBody["messages"] as! [[String: Any]]).count == 3, "ai: Anthropic system and messages")
let anLast = ((anBody["messages"] as! [[String: Any]])[2]["content"] as! [[String: Any]])[0]
check(anLast["type"] as? String == "tool_result" && anLast["tool_use_id"] as? String == "c1", "ai: Anthropic tool result block")
check((try? AIClient.request(AIConfig(provider: .custom, baseURL: "http://example.com/v1", model: "m", apiKey: "k"), system: "", messages: [], tools: [])) == nil, "ai: plain http refused for remote servers")
check((try? AIClient.request(AIConfig(provider: .ollama, baseURL: "http://localhost:11434/v1", model: "m", apiKey: nil), system: "", messages: [], tools: [])) != nil, "ai: http allowed for this Mac")
check((try? AIClient.request(AIConfig(provider: .openAI, baseURL: AIProvider.openAI.defaultBaseURL, model: "m", apiKey: nil), system: "", messages: [], tools: [])) == nil, "ai: missing key reported")
let oaReply = try! AIClient.parse(Data(#"{"choices":[{"message":{"content":"<think>hmm</think>Sure.","tool_calls":[{"id":"t1","type":"function","function":{"name":"fill_field","arguments":"{\"field\":\"full name\",\"value\":\"Sam Lee\"}"}},{"id":"t2","type":"function","function":{"name":"fill_field","arguments":"{\"field\":\"Weekends\",\"value\":\"checked\"}"}},{"id":"t3","type":"function","function":{"name":"highlight_text","arguments":"{\"text\":\"Comments\"}"}},{"id":"t4","type":"function","function":{"name":"fill_field","arguments":"{\"field\":\"Nope\",\"value\":\"x\"}"}}]}}]}"#.utf8), provider: .openAI)
check(oaReply.text == "Sure." && oaReply.toolCalls.count == 4, "ai: OpenAI reply parsed (thinking removed)")
let anReply = try! AIClient.parse(Data(#"{"content":[{"type":"text","text":"Done"},{"type":"tool_use","id":"u1","name":"add_note","input":{"page":1,"note":"Check this","near_text":"Comments"}}]}"#.utf8), provider: .anthropic)
check(anReply.text == "Done" && anReply.toolCalls.first?.name == "add_note", "ai: Anthropic reply parsed")
check((try? AIClient.parse(Data(#"{"error":{"message":"bad key"}}"#.utf8), provider: .openAI)) == nil, "ai: error body reported")
let props = (oaReply.toolCalls + anReply.toolCalls).map { AIAssistant.propose($0, in: aiDoc) }
check(props[0].action != nil && props[0].summary.contains("Full name"), "ai: field matched without case")
check(props[3].action == nil, "ai: unknown field skipped, not applied")
let annBefore = aiDoc.page(at: 0)!.annotations.count
check(aiDoc.page(at: 0)!.annotations.first { $0.fieldName == "Full name" }?.widgetStringValue != "Sam Lee", "ai: nothing changes before approval")
for p in props { if let a = p.action { AIAssistant.apply(a) } }
let aiFields = PDFOps.formFields(in: aiDoc)
check(aiFields.first { $0.fieldName == "Full name" }?.widgetStringValue == "Sam Lee", "ai: approved fill applied")
check(aiFields.first { $0.fieldName == "Weekends" }?.buttonWidgetState == .onState, "ai: approved checkbox ticked")
check(aiDoc.page(at: 0)!.annotations.count >= annBefore + 2, "ai: highlight and note added")
let ctx = AIAssistant.systemPrompt(for: aiDoc, title: "t.pdf", budget: 50_000, allowActions: true)
check(ctx.contains("[Page 1]") && ctx.contains("\"Full name\"") && ctx.contains("Sam Lee"), "ai: context has text, fields and values")
check(AIAssistant.documentText(aiDoc, budget: 20).truncated, "ai: long text cut to budget")
let kcService = "PDF Analyst checks \(getpid())"
check(Keychain.set("secret-123", account: "t", service: kcService) && Keychain.get(account: "t", service: kcService) == "secret-123", "ai: key saved in Keychain")
Keychain.delete(account: "t", service: kcService)
check(Keychain.get(account: "t", service: kcService) == nil, "ai: key removed from Keychain")

try? FileManager.default.removeItem(at: tmp)
print("OPS_OK")
