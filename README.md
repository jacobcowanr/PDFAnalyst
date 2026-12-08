# PDF Analyst

A native macOS PDF viewer and editor written in Swift with AppKit and PDFKit. Open a PDF, mark it up, fill it in, sign it, and save. Everything you add stays editable when you reopen the file.

![Filling out a form and signing it](docs/demo.gif)

The demo fills in a plain, non-fillable PDF ([docs/sample-form.pdf](docs/sample-form.pdf)) with the Text Box tool, then places a saved signature. Full-quality video: [docs/demo.mp4](docs/demo.mp4).

## Screenshots

| Home | Tools |
|---|---|
| ![Home](docs/home.png) | ![Tools](docs/tools.png) |

| Filled-in form | Saved signatures |
|---|---|
| ![Filled form](docs/filled-form.png) | ![Signatures](docs/signatures.png) |

## Features

**Viewing**
- Tabs, page thumbnails, outline, text search, recent files, drag and drop
- Continuous scrolling, zoom, fit page or width, rotate

**Annotating** (saved as real PDF annotations, editable after reopening)
- Highlight, underline, strikethrough
- Sticky notes, text boxes, freehand ink, rectangles, ovals, lines
- Edit or insert text on the page, redline (insertions and deletions)
- Measure distances in inches or millimetres

**Forms and signatures**
- Fill AcroForm text fields, or type anywhere on a flat PDF with text boxes
- Save up to 5 signatures: draw one, or import a photo or scan of your signature (the paper background is removed automatically)
- Place a signature with a click or a drag, then move, resize or delete it

**Tools**
- Organize: manage pages (reorder, rotate, delete, insert, extract), merge, compress, page numbers, page resize
- Recognize text (OCR with Apple Vision) to make scans searchable
- Redact: permanently blacks out marked areas on a copy
- Compare two PDFs and get a highlighted copy plus a report of the changes
- Set a password, create a blank PDF
- Convert to PDF: images, Word, spreadsheets, text and other files
- Export PDF: Word, Excel, PowerPoint, PNG or JPEG

Everything runs on your Mac. Nothing is uploaded.

## Requirements

- macOS 13 or later
- Xcode or the Swift 6 toolchain
- Optional: [LibreOffice](https://www.libreoffice.org) in `/Applications`. It is only used for Word, PowerPoint and spreadsheet conversions and for layout-preserving Word export. Every other feature works without it.

## Build and run

```bash
git clone https://github.com/jacobcowanr/PDFAnalyst.git && cd PDFAnalyst && ./build.sh
```

`build.sh` builds a release binary, wraps it in `PDF Analyst.app`, signs it ad hoc, installs it to `/Applications` (moving any older copy to `/tmp`), and then runs two checks: an annotation round trip (`ROUNDTRIP_OK`) and the tools check (`OPS_OK`).

To build without installing:

```bash
swift build -c release && .build/release/PDFAnalyst
```

Signatures are stored as PNG files in `~/Library/Application Support/PDF Analyst/Signatures`.

## Project layout

```
Sources/PDFAnalyst/   app code (AppKit + PDFKit)
Tests/                round-trip and tools checks used by build.sh
Resources/            Info.plist and app icon
docs/                 screenshots, demo video, sample form
```

## About

PDF Analyst is an original, clean-room implementation. No code or artwork was copied from any other PDF app. It has no built-in AI features.

## License

[MIT](LICENSE)
