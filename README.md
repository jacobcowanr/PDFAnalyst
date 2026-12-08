<div align="center">

<img src="docs/logo.png" width="128" height="128" alt="PDF Analyst icon">

# PDF Analyst

**A fast, native PDF viewer and editor for macOS.**<br>
Read, mark up, fill in, sign, organize and convert PDFs, all on your Mac, with an optional AI assistant.

[![Release](https://img.shields.io/github/v/release/jacobcowanr/PDFAnalyst?sort=semver)](https://github.com/jacobcowanr/PDFAnalyst/releases/latest)
[![CI](https://github.com/jacobcowanr/PDFAnalyst/actions/workflows/ci.yml/badge.svg)](https://github.com/jacobcowanr/PDFAnalyst/actions/workflows/ci.yml)
![Platform](https://img.shields.io/badge/platform-macOS%2013%2B-lightgrey?logo=apple)
![Swift](https://img.shields.io/badge/Swift-6-F05138?logo=swift&logoColor=white)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)

[Download](https://github.com/jacobcowanr/PDFAnalyst/releases/latest) · [Features](#features) · [Install](#install) · [Usage](#usage) · [Build from source](#build-from-source)

<img src="docs/demo.gif" width="800" alt="Filling out a plain PDF form with text boxes and a saved signature">

</div>

## Contents

- [Why PDF Analyst](#why-pdf-analyst)
- [Features](#features)
- [Screenshots](#screenshots)
- [Install](#install)
- [Usage](#usage)
- [AI Assistant (optional)](#ai-assistant-optional)
- [Keyboard shortcuts](#keyboard-shortcuts)
- [Build from source](#build-from-source)
- [How it works](#how-it-works)
- [Privacy](#privacy)
- [Contributing](#contributing)
- [License](#license)

## Why PDF Analyst

- **Native.** Written in Swift with AppKit and PDFKit. It launches instantly and feels like a Mac app.
- **Edits you can undo later.** Highlights, notes, shapes, text boxes and signatures are saved as standard PDF annotations. They reopen as editable objects here and show up in Preview, Acrobat and other readers.
- **Private.** Everything happens on your Mac. No account, no uploads, no tracking. The AI assistant is optional and off until you turn it on, and it can run entirely on your Mac with Ollama.
- **Free and open source** under the MIT license.

## Features

### Viewing
| | |
|---|---|
| Tabs | Open several PDFs in one window and switch with ⌃Tab |
| Sidebar | Page thumbnails, the document outline (bookmarks), and full-text search results |
| Navigation | Continuous scrolling, zoom presets, Fit Page, Fit Width, Actual Size, rotate left or right |
| Opening files | Open dialog, drag and drop onto the window, Open Recent, and a Home screen with recent files and favorites |

### Annotate and edit
Pick a tool from the markup toolbar (⇧⌘A), then click or drag on the page.

| Tool | What it does |
|---|---|
| Highlight, Underline, Strikethrough | Select text to mark it up, in any of the toolbar colors |
| Note | Adds a sticky note you can open and edit later |
| Text Box | Types text straight onto the page, which is ideal for filling in forms that have no fields |
| Ink | Freehand drawing with an adjustable line width |
| Rectangle, Ellipse, Line | Drag to draw shapes |
| Edit Text | Click a line of text to change what it says |
| Insert Text | Adds a red caret and the new wording, for redlining |
| Text Field, Checkbox | Add a fillable form field: drag for a text field, click for a checkbox |
| Edit Fields | Move, resize, rename (double-click) or delete form fields |
| Measure | Drag between two points to label the distance in inches or millimetres, following your system setting |
| Redact | Drag over anything that must be removed, then apply it from the Tools page |

### Forms and signatures
- **Create Form** turns a flat PDF into a fillable one. It finds blank underlines, boxes and checkbox squares, turns them into real AcroForm text fields, multi-line fields and checkboxes, and names each one from the label next to it. You can also add fields by hand with the **Text Field** and **Checkbox** tools. With **Edit Fields**, drag a field to move it, drag its corner to resize it, double-click it to rename it, or press Delete to remove it. The saved file is a standard fillable PDF that also works in Preview, Acrobat and browsers.
- **Fill Form** lists every field in a fillable (AcroForm) PDF so you can type values in. The values stay editable after saving.
- **Flat PDFs** (scans or forms without fields) can be filled in with the Text Box tool, as shown in the demo above.
- **Saved signatures:** keep up to 5. Draw one with the mouse or trackpad, or import a photo or scan of your signature. With **Remove the paper background** checked, the paper turns transparent and the image is cropped to the ink.
- **Placing a signature:** click to drop it at a standard size, or drag to set the size. Afterwards, with the Select tool, drag it to move it, drag its bottom-right corner to resize it, or press Delete to remove it.

### Tools page
Open it from **Home ▸ Tools** or with ⇧⌘T.

| Group | Tool | What it does |
|---|---|---|
| Edit PDFs | Annotate, Edit Text, Sign PDF, Fill Form, Comment | Shortcuts into the tools above |
| | Create Form | Detects blank lines, boxes and checkboxes and makes them fillable fields |
| | Page Resize | Puts every page on a new paper size: Letter, Legal, Tabloid, A3, A4 or A5 |
| Organize and Optimize | Recognize Text | OCR with Apple's Vision framework. It adds an invisible text layer, so scanned pages become searchable and selectable |
| | Manage Pages | Reorder, rotate, delete, insert and extract pages |
| | Compress PDF | *Balanced* recompresses images and keeps the text. *Smallest* turns the pages into images |
| | Merge PDFs | Combines several PDFs into one |
| | Compare PDFs | Diffs the text of two versions. You get a copy of the newer file with additions highlighted, plus a change report |
| | Page Numbers | Six positions and four formats (`1`, `Page 1`, `Page 1 of N`, `1 / N`), added as editable text |
| Toolbox | Blank PDF | Creates a new document with any number of pages |
| | Measure, Redline, Draw | Measuring, insert/delete markup, freehand ink |
| | Redact | Burns the marked areas into a copy of the page, so the hidden content is really gone, then runs OCR on that page again |
| | Set Password | Saves a copy that needs a password to open |
| | AI Assistant | Ask questions, summarize, translate, and let the assistant fill forms or mark up text after you approve each change. Optional and off by default |
| Convert to PDF | Images to PDF | Photos and scans, one page per image |
| | Word, Spreadsheet, Other Files to PDF | `.docx`, `.doc`, `.odt`, `.rtf`, `.pages`, `.xlsx`, `.csv`, `.numbers`, `.pptx`, `.key`, `.txt`, `.md`, `.html` and more |
| Export PDF | PDF to Word | Editable text that flows like a normal document, or *keep the layout* (LibreOffice) |
| | PDF to Excel | Detects tables and writes a real `.xlsx` |
| | PDF to Image | PNG or JPEG for every page, at the resolution you pick |
| | PDF to PowerPoint | One slide per page (LibreOffice) |

## Screenshots

| Home | Tools |
|---|---|
| ![Home screen with quick tools and recent files](docs/home.png) | ![Tools page](docs/tools.png) |

| A plain PDF filled in and signed | Saved signatures |
|---|---|
| ![Filled-in form](docs/filled-form.png) | ![Signatures window](docs/signatures.png) |

| Create Form: fields found automatically on a flat PDF |
|---|
| ![Create Form with detected fields outlined and named](docs/create-form.png) |

## Install

### Download (easiest)

1. Download `PDF-Analyst-<version>-macOS.zip` from the [latest release](https://github.com/jacobcowanr/PDFAnalyst/releases/latest).
2. Unzip it and drag **PDF Analyst.app** into **Applications**.
3. The first time you open it, macOS will block it, because the app is ad-hoc signed and not notarized by Apple. Open **System Settings ▸ Privacy & Security**, scroll down, and click **Open Anyway**. Or run this once in Terminal:

   ```bash
   xattr -dr com.apple.quarantine "/Applications/PDF Analyst.app"
   ```

### Optional: LibreOffice

Install [LibreOffice](https://www.libreoffice.org/download/) (free) for:
- Word, PowerPoint, Pages, Keynote and spreadsheet files to PDF
- PDF to PowerPoint
- PDF to Word with the original page layout kept

Text, RTF, HTML, Markdown, `.docx`, CSV and images convert without it. PDF Analyst finds LibreOffice in `/Applications`, `~/Applications` or Homebrew automatically.

## Usage

**Fill in a form that has no fields**
1. Open the PDF and press ⇧⌘A to show the markup toolbar.
2. Choose **Text Box**, click on a blank line, type, and press Return.
3. Choose **Tools ▸ Sign PDF**, pick a signature, and click or drag where it goes.
4. Press ⌘S.

**Make a flat PDF fillable**
1. Open the PDF and choose **Tools ▸ Create Form**. The fields it finds are outlined and named.
2. Adjust them with **Edit Fields**, or add more with **Text Field** and **Checkbox**.
3. Press ⌘S. Anyone can now fill in the form in any PDF app. Try it on [docs/sample-form-for-fields.pdf](docs/sample-form-for-fields.pdf).

**Fill in a fillable form:** click **Fill Form…** in the toolbar, select a field, type its value and choose **Set Value**.

**Add a signature:** go to **Tools ▸ Sign PDF** and use **Draw New…** or **Import Image…**. You can save up to 5 signatures. Select one and click **Delete** to remove it.

**Make a scan searchable:** open it and run **Tools ▸ Recognize Text**. Then use ⌘F to search it.

**Redact:** in the markup toolbar choose **Redact** and drag over the content. Then run **Tools ▸ Redact**, which saves a redacted copy and leaves your original as it was.

## AI Assistant (optional)

The assistant is **off by default**. Turn it on in **PDF Analyst ▸ Settings** (⌘,), pick a provider, and paste a key. Then open it with **View ▸ Show AI Assistant** (⌥⌘I) or **Tools ▸ AI Assistant**.

| What it does | How |
|---|---|
| Answer questions about the open PDF | Type a question. Answers cite page numbers |
| Summarize, list key points | One click each |
| Translate | Pick from 16 languages |
| Fill in a form | "Fill this in for Sam Lee, weekends only" |
| Highlight, add notes, mark redactions | "Highlight every deadline", "Mark all account numbers for redaction" |

**You approve every change.** When the assistant wants to change the document, it shows a list of its proposed changes. Nothing is applied until you click **Apply**, and you can untick anything you don't want.

| Ask about the PDF and get changes for review | Settings |
|---|---|
| ![The assistant filled in a form after approval](docs/ai-assistant.png) | ![AI Assistant settings](docs/ai-settings.png) |

![Review sheet listing the assistant's proposed changes](docs/ai-review.png)

### Providers

| Provider | What you need |
|---|---|
| **OpenRouter** | An [OpenRouter key](https://openrouter.ai/keys). It covers hundreds of models, including Nous Research's **Hermes 4** (the default), Llama, Mistral, Qwen, GPT and Claude |
| **OpenAI** | An [OpenAI API key](https://platform.openai.com/api-keys) |
| **Anthropic (Claude)** | An [Anthropic API key](https://console.anthropic.com/settings/keys) |
| **Nous Portal or Hermes Agent** | The address of a Hermes Agent API server (default `http://localhost:8642/v1`) or another Nous endpoint, plus a key if it needs one |
| **Ollama** | [Ollama](https://ollama.com) running on your Mac. Free and private, and nothing leaves your Mac |
| **Other** | Any OpenAI-compatible `/v1/chat/completions` service, such as LM Studio, Together, Groq or vLLM |

Click **Load Models** to list the models your account can use, and **Test Connection** to check that everything works.

**About paid subscriptions:** pay-as-you-go API accounts and prepaid credits (OpenAI, Anthropic, OpenRouter, Nous Portal) all work with a key. Signing in with a consumer chat plan does not:
- **Claude Pro/Max:** Anthropic's terms don't allow these sign-ins to be used in other apps.
- **ChatGPT Plus/Pro:** OpenAI's plan sign-in is only open to apps it has approved.

**Privacy:** API keys are stored in your macOS Keychain. Your question and the PDF's text (about 120,000 characters at most, or 16,000 for local models) go only to the provider you chose, and only when you ask something. Requests to remote servers must use HTTPS.

## Keyboard shortcuts

| Action | Shortcut |
|---|---|
| Open / New / Save / Save As | ⌘O / ⌘N / ⌘S / ⇧⌘S |
| Close tab | ⌘W |
| Next / previous tab | ⌃Tab / ⌃⇧Tab |
| Home / All Tools | ⇧⌘H / ⇧⌘T |
| Show markup toolbar | ⇧⌘A |
| Show AI Assistant / Settings | ⌥⌘I / ⌘, |
| Find | ⌘F |
| Zoom in / out / actual size | ⌘= / ⌘- / ⌘0 |
| Fit page / fit width | ⌘1 / ⌘2 |
| Rotate left / right | ⌘L / ⌘R |
| Toggle sidebar | ⌃⌘S |
| Sidebar: thumbnails / outline / search | ⌃⌘T / ⌥⌘O / ⌃⌥⌘F |
| Undo / redo | ⌘Z / ⇧⌘Z |
| Delete selected signature | Delete |

## Build from source

Requirements: macOS 13 or later, and Xcode 16 or later (or the Swift 6 toolchain).

```bash
git clone https://github.com/jacobcowanr/PDFAnalyst.git && cd PDFAnalyst && ./build.sh
```

| Command | What it does |
|---|---|
| `./build.sh` | Builds, signs, installs to `/Applications` (moving any older copy to `/tmp`), then runs the checks |
| `./scripts/package.sh` | Builds an ad-hoc signed `dist/PDF Analyst.app` without installing it. Add `--zip` to also make a release zip |
| `./scripts/check.sh` | Runs the automated checks. They must print `ROUNDTRIP_OK` and `OPS_OK` |
| `swift build && .build/debug/PDFAnalyst` | Quick debug build and run |

### Project layout

```
Sources/PDFAnalyst/
  App.swift, AppDelegate.swift   app entry, menus, shortcuts
  DocumentWindow.swift           window, toolbar, tabs
  HomeView.swift                 Home, Tools, Recents and Favorites pages
  PDFTabController.swift         viewer and markup tools for one document
  SidebarController.swift        thumbnails, outline, search
  FormSheet.swift                AcroForm filling
  PDFOps+Forms.swift             Create Form: field detection and AcroForm saving
  SignatureView.swift            signature pad and the saved-signatures window
  SignatureStore.swift           signature storage, image import, signature stamps
  Tools.swift                    the Tools page actions
  AIService.swift                AI providers, Keychain, and the API client (OpenAI-compatible and Anthropic)
  AIAssistant.swift              document context and the changes the assistant may propose
  AIPanelView.swift              the assistant side panel and the review sheet
  AISettingsWindow.swift         Settings ▸ AI Assistant
  PDFOps*.swift                  document operations (no UI): pages, OCR, redaction,
                                 compare, conversions
  Theme.swift                    colors and styling
Tests/        round-trip and tools checks (run by scripts/check.sh and CI)
Resources/    Info.plist and the app icon
scripts/      packaging and check scripts
docs/         screenshots, demo video, sample forms
```

## How it works

- **Annotations** are standard PDF annotation objects written through PDFKit. The round-trip check saves every kind, reopens the file, and confirms each one is still there and still editable.
- **Signatures** are PNG files in `~/Library/Application Support/PDF Analyst/Signatures`. A placed signature is a stamp annotation whose appearance is the image, so other readers show it too.
- **OCR** uses `VNRecognizeTextRequest` and draws the recognized text in invisible mode on top of the page image.
- **Redaction** never just covers content. The page is rendered at 220 dpi with the boxes burned in, so nothing underneath survives.
- **Create Form** renders each page to grayscale and looks for thin horizontal and vertical strokes. Two matching horizontal lines joined by vertical ones make a box: small squares become checkboxes, short boxes become text fields, and tall boxes become multi-line fields. A long line with clear space above it becomes a text field, while text that sits right on its line counts as underlined text and is skipped. PDFKit doesn't write the AcroForm dictionary other readers need, so saving appends a small incremental update that adds it.
- **Excel export** rebuilds table rows from character positions and writes the `.xlsx` package directly.

## Privacy

PDF Analyst makes no network requests unless you turn on the AI Assistant. Even then, it only contacts the provider you picked, and only when you ask it something. Your files, signatures and settings stay on your Mac. macOS records your account name as the author of annotations you add, as it does in every app that uses PDFKit.

## Contributing

Bug reports, ideas and pull requests are welcome. See [CONTRIBUTING.md](CONTRIBUTING.md), and use the issue templates for bugs and feature requests.

## License

Released under the [MIT License](LICENSE). PDF Analyst is an original, clean-room implementation: no code or artwork was copied from any other PDF app.
