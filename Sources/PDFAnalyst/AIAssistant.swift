import AppKit
import PDFKit

// What the AI assistant knows about the open PDF, and the changes it may propose.
// Every proposed change is shown to the user first and applied only if they agree.
// No UI here, so Tests/ops_check.swift exercises the same code.

enum AIAssistant {

  // MARK: - document context

  /// The PDF's text with page markers, cut to `budget` characters.
  static func documentText(_ doc: PDFDocument, budget: Int) -> (text: String, truncated: Bool) {
    var out = ""
    for i in 0..<doc.pageCount {
      guard let s = doc.page(at: i)?.string?.trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty else { continue }
      let chunk = "\n[Page \(i + 1)]\n\(s)\n"
      if out.count + chunk.count > budget {
        out += String(chunk.prefix(max(0, budget - out.count)))
        return (out, true)
      }
      out += chunk
    }
    return (out, false)
  }

  static func fieldSummary(_ doc: PDFDocument) -> String {
    let fields = PDFOps.formFields(in: doc)
    guard !fields.isEmpty else { return "The document has no fillable form fields." }
    let lines = fields.compactMap { f -> String? in
      guard let name = f.fieldName else { return nil }
      let page = f.page.flatMap { doc.index(for: $0) }.map { $0 + 1 } ?? 0
      if f.widgetFieldType == .button {
        return "- \"\(name)\" (checkbox, page \(page), \(f.buttonWidgetState == .onState ? "checked" : "unchecked"))"
      }
      let v = f.widgetStringValue ?? ""
      return "- \"\(name)\" (text, page \(page)\(v.isEmpty ? ", empty" : ", value: \"\(v)\""))"
    }
    return "Form fields:\n" + lines.joined(separator: "\n")
  }

  static func systemPrompt(for doc: PDFDocument, title: String, budget: Int, allowActions: Bool) -> String {
    let (text, truncated) = documentText(doc, budget: budget)
    var s = """
    You are the assistant inside PDF Analyst, a PDF app for macOS. The user has the PDF "\(title)" open \
    (\(doc.pageCount) page\(doc.pageCount == 1 ? "" : "s")). Answer from the document. When you quote or point to \
    something, give the page number. If the document doesn't say, say so. Keep answers clear and concise, and use \
    plain text with simple dashes for lists.
    """
    if allowActions {
      s += """
      \n\nYou can propose changes to the document with the tools: fill form fields, tick checkboxes, highlight text, \
      add sticky notes, and mark text for redaction. Only use tools when the user asks you to change the document. \
      The user reviews every change before it's applied. Use exact field names and exact text from the document.
      """
    }
    s += "\n\n" + fieldSummary(doc)
    s += "\n\nDocument text\(truncated ? " (cut short, the document is long)" : ""):\n" + (text.isEmpty
      ? "(No text found. The pages may be scans; the user can run Tools ▸ Recognize Text first.)" : text)
    return s
  }

  // MARK: - actions the assistant can propose

  nonisolated(unsafe) static let tools: [AITool] = [
    AITool(name: "fill_field", description: "Fill a form field. For a checkbox, value is \"checked\" or \"unchecked\".",
           parameters: ["type": "object", "properties": [
             "field": ["type": "string", "description": "Exact field name"],
             "value": ["type": "string", "description": "Text to enter, or checked/unchecked"]],
             "required": ["field", "value"]]),
    AITool(name: "highlight_text", description: "Highlight every occurrence of a short passage of text.",
           parameters: ["type": "object", "properties": [
             "text": ["type": "string", "description": "Exact text from the document"],
             "page": ["type": "integer", "description": "Optional page number to limit to"]],
             "required": ["text"]]),
    AITool(name: "add_note", description: "Add a sticky note on a page, next to some text if given.",
           parameters: ["type": "object", "properties": [
             "page": ["type": "integer", "description": "Page number, starting at 1"],
             "note": ["type": "string", "description": "The note's text"],
             "near_text": ["type": "string", "description": "Optional exact text to put the note beside"]],
             "required": ["page", "note"]]),
    AITool(name: "mark_redaction", description: "Mark every occurrence of text for redaction. The user applies redactions later.",
           parameters: ["type": "object", "properties": [
             "text": ["type": "string", "description": "Exact text to remove"]],
             "required": ["text"]]),
  ]

  enum Action {
    case fill(field: PDFAnnotation, value: String)
    case check(field: PDFAnnotation, on: Bool)
    case highlight(selections: [PDFSelection], text: String)
    case note(page: PDFPage, point: CGPoint, text: String)
    case redact(selections: [PDFSelection], text: String)
  }

  struct Proposal {
    var callID: String
    var action: Action?
    /// Plain-language summary for the review sheet, or why it can't be done.
    var summary: String
  }

  private static func string(_ v: Any?) -> String {
    if let s = v as? String { return s }
    if let n = v as? NSNumber { return n.stringValue }
    return ""
  }

  private static func matches(_ text: String, in doc: PDFDocument, page: Int?) -> [PDFSelection] {
    let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
    guard t.count >= 2 else { return [] }
    var found = doc.findString(t, withOptions: [.caseInsensitive])
    if let page, let p = doc.page(at: page - 1) { found = found.filter { $0.pages.contains(p) } }
    return Array(found.prefix(50))
  }

  /// Turns a tool call into a change the user can review. Nothing is changed yet.
  static func propose(_ call: AIToolCall, in doc: PDFDocument) -> Proposal {
    let a = call.arguments
    switch call.name {
    case "fill_field":
      let name = string(a["field"]), value = string(a["value"])
      let fields = PDFOps.formFields(in: doc)
      guard let f = fields.first(where: { $0.fieldName == name })
              ?? fields.first(where: { $0.fieldName?.caseInsensitiveCompare(name) == .orderedSame }) else {
        return Proposal(callID: call.id, action: nil, summary: "Skipped: there's no field called “\(name)”.")
      }
      if f.widgetFieldType == .button {
        let on = ["checked", "check", "yes", "true", "on", "x", "1"].contains(value.lowercased())
        return Proposal(callID: call.id, action: .check(field: f, on: on),
                        summary: "\(on ? "Tick" : "Untick") “\(f.fieldName ?? name)”")
      }
      return Proposal(callID: call.id, action: .fill(field: f, value: value), summary: "Fill “\(f.fieldName ?? name)” with “\(value)”")
    case "highlight_text", "mark_redaction":
      let text = string(a["text"])
      let page = (a["page"] as? NSNumber)?.intValue ?? Int(string(a["page"]))
      let sels = matches(text, in: doc, page: page)
      guard !sels.isEmpty else { return Proposal(callID: call.id, action: nil, summary: "Skipped: couldn't find “\(text)”.") }
      let n = sels.count == 1 ? "" : " (\(sels.count) places)"
      if call.name == "highlight_text" {
        return Proposal(callID: call.id, action: .highlight(selections: sels, text: text), summary: "Highlight “\(text)”\(n)")
      }
      return Proposal(callID: call.id, action: .redact(selections: sels, text: text), summary: "Mark “\(text)” for redaction\(n)")
    case "add_note":
      let pageNum = (a["page"] as? NSNumber)?.intValue ?? Int(string(a["page"])) ?? 1
      let note = string(a["note"]), near = string(a["near_text"])
      guard let page = doc.page(at: max(0, min(doc.pageCount - 1, pageNum - 1))), !note.isEmpty else {
        return Proposal(callID: call.id, action: nil, summary: "Skipped: the note was empty.")
      }
      var point = CGPoint(x: page.bounds(for: .cropBox).minX + 24, y: page.bounds(for: .cropBox).maxY - 36)
      if !near.isEmpty, let sel = matches(near, in: doc, page: pageNum).first {
        let b = sel.bounds(for: page)
        point = CGPoint(x: min(b.maxX + 16, page.bounds(for: .cropBox).maxX - 16), y: b.midY)
      }
      return Proposal(callID: call.id, action: .note(page: page, point: point, text: note),
                      summary: "Add a note on page \(doc.index(for: page) + 1): “\(note)”")
    default:
      return Proposal(callID: call.id, action: nil, summary: "Skipped an unknown action (\(call.name)).")
    }
  }

  /// Applies one approved change. Returns a short result for the model.
  @discardableResult
  static func apply(_ action: Action, color: NSColor = .systemYellow) -> String {
    switch action {
    case let .fill(field, value):
      field.widgetStringValue = value
      return "Filled \(field.fieldName ?? "field")."
    case let .check(field, on):
      field.buttonWidgetState = on ? .onState : .offState
      return "\(on ? "Ticked" : "Unticked") \(field.fieldName ?? "checkbox")."
    case let .highlight(sels, _):
      for sel in sels { addMarkup(.highlight, over: sel, color: color) }
      return "Highlighted \(sels.count) place\(sels.count == 1 ? "" : "s")."
    case let .note(page, point, text):
      let ann = PDFAnnotation(bounds: CGRect(x: point.x - 12, y: point.y - 12, width: 24, height: 24),
                              forType: .text, withProperties: ["Contents": text])
      ann.contents = text
      ann.color = .systemYellow
      page.addAnnotation(ann)
      return "Added the note."
    case let .redact(sels, _):
      for sel in sels {
        for line in sel.selectionsByLine() {
          for page in line.pages {
            let a = PDFAnnotation(bounds: line.bounds(for: page).insetBy(dx: -1, dy: -1), forType: .square, withProperties: nil)
            a.color = NSColor(srgbRed: 0.80, green: 0.10, blue: 0.13, alpha: 1)
            a.interiorColor = NSColor.black.withAlphaComponent(0.35)
            let border = PDFBorder(); border.lineWidth = 1.5; a.border = border
            a.userName = AnalystMark.redaction
            a.contents = "Marked for redaction"
            page.addAnnotation(a)
          }
        }
      }
      return "Marked \(sels.count) place\(sels.count == 1 ? "" : "s") for redaction. The user applies it with Tools ▸ Redact."
    }
  }

  private static func addMarkup(_ type: PDFAnnotationSubtype, over sel: PDFSelection, color: NSColor) {
    for line in sel.selectionsByLine() {
      for page in line.pages {
        let b = line.bounds(for: page)
        guard b.width > 0, b.height > 0 else { continue }
        let a = PDFAnnotation(bounds: b, forType: type, withProperties: nil)
        a.color = color
        page.addAnnotation(a)
      }
    }
  }
}
