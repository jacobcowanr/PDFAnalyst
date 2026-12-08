# Changelog

All notable changes to this project are documented here. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and the project uses [Semantic Versioning](https://semver.org/).

## [1.2.0] - 2026-12-07

### Added
- **AI Assistant** (optional, off by default): a side panel that answers questions about the open PDF with page references, summarizes it, lists key points, and translates it into 16 languages.
- The assistant can propose changes: filling form fields, ticking checkboxes, highlighting text, adding notes and marking redactions. Every change is listed for review and only applied after you approve it.
- **Settings** (⌘,): choose OpenRouter (Hermes 4 and more), OpenAI, Anthropic, Nous Portal or Hermes Agent, Ollama, or any OpenAI-compatible service. Load the model list and test the connection. API keys are stored in the macOS Keychain.
- Automated checks for request building, reply parsing, proposals, approval and Keychain storage.

## [1.1.0] - 2026-12-07

### Added
- **Create Form** (Tools page and Tools menu) finds blank underlines, boxes and checkbox squares on a flat PDF. It turns them into fillable text fields, multi-line fields and checkboxes, each named from its label.
- Markup toolbar: **Text Field** and **Checkbox** tools for placing fields by hand, and **Edit Fields** for moving, resizing, renaming (double-click) and deleting them.
- Saving a PDF that has form fields adds the AcroForm dictionary, so the form can be filled in other PDF apps.
- Automated checks for field detection, naming, saving and filling.
- CI on a macOS runner.

### Changed
- Hint messages stay on screen longer when they're long.

## [1.0.0] - 2026-12-07

First public release.

### Added
- Viewer: tabs, thumbnails, outline, search, zoom, rotation, recent files, favorites, drag and drop.
- Markup tools: highlight, underline, strikethrough, notes, text boxes, ink, rectangles, ellipses, lines, edit text, insert text (redline), measure, redact. All of them reopen as editable annotations.
- AcroForm filling.
- Saved signatures: up to 5, drawn or imported from an image with automatic background removal. They can be placed, moved, resized and deleted.
- Tools page: page resize, OCR (Recognize Text), manage pages, compress, merge, compare, page numbers, blank PDF, set password, redaction.
- Conversions: images, Word, spreadsheet and other files to PDF. PDF to Word, Excel, image and PowerPoint. LibreOffice is optional and only used for some formats.
- Automated round-trip and tools checks.

[1.2.0]: https://github.com/jacobcowanr/PDFAnalyst/releases/tag/v1.2.0
[1.1.0]: https://github.com/jacobcowanr/PDFAnalyst/releases/tag/v1.1.0
[1.0.0]: https://github.com/jacobcowanr/PDFAnalyst/releases/tag/v1.0.0
