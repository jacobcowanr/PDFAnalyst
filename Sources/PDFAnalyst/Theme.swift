import AppKit

// MARK: - Brand palette
//
// Restrained red / black / white. Red is reserved for "you are here" states
// (selected tool, selected tab, active toggle). Everything else uses system
// semantic colors so light/dark mode and Increase Contrast work for free.

private func isDark(_ appearance: NSAppearance) -> Bool {
  appearance.bestMatch(from: [.darkAqua, .aqua, .accessibilityHighContrastDarkAqua, .accessibilityHighContrastAqua])
    .map { $0 == .darkAqua || $0 == .accessibilityHighContrastDarkAqua } ?? false
}

// Top-level (nonisolated) providers: AppKit may resolve dynamic colors off the
// main thread, so these must not be MainActor-isolated closures.
private func brandRedProvider(_ a: NSAppearance) -> NSColor {
  isDark(a)
    ? NSColor(srgbRed: 0.96, green: 0.36, blue: 0.36, alpha: 1)   // lifted for contrast on dark
    : NSColor(srgbRed: 0.74, green: 0.10, blue: 0.14, alpha: 1)   // deep, calm crimson
}

private func canvasProvider(_ a: NSAppearance) -> NSColor {
  isDark(a)
    ? NSColor(srgbRed: 0.115, green: 0.110, blue: 0.105, alpha: 1)
    : NSColor(srgbRed: 0.910, green: 0.890, blue: 0.850, alpha: 1)   // warm putty behind pages
}

private func hoverFillProvider(_ a: NSAppearance) -> NSColor {
  isDark(a) ? NSColor(white: 1, alpha: 0.08) : NSColor(white: 0, alpha: 0.055)
}

private func selectedFillProvider(_ a: NSAppearance) -> NSColor {
  isDark(a)
    ? NSColor(srgbRed: 0.96, green: 0.36, blue: 0.36, alpha: 0.18)
    : NSColor(srgbRed: 0.74, green: 0.10, blue: 0.14, alpha: 0.10)
}

private func chipSelectedProvider(_ a: NSAppearance) -> NSColor {
  isDark(a) ? NSColor(white: 1, alpha: 0.10) : NSColor(white: 1, alpha: 1)
}

@MainActor
enum Brand {
  /// Accent used sparingly for selection / active state.
  static let red = NSColor(name: "PDFAnalyst.red", dynamicProvider: brandRedProvider)
  /// Neutral backdrop behind pages (Preview-like light gray / near-black).
  static let canvas = NSColor(name: "PDFAnalyst.canvas", dynamicProvider: canvasProvider)
  /// Calm hover wash for custom controls.
  static let hoverFill = NSColor(name: "PDFAnalyst.hover", dynamicProvider: hoverFillProvider)
  /// Tinted wash behind a selected tool.
  static let selectedFill = NSColor(name: "PDFAnalyst.selected", dynamicProvider: selectedFillProvider)
  /// Fill for the selected document tab.
  static let chipSelected = NSColor(name: "PDFAnalyst.chip", dynamicProvider: chipSelectedProvider)

  // Cream / red / white house palette. The window is pinned to the light (Aqua)
  // appearance so these read the same whatever the system setting is.
  /// Main cream surface (home content, bars).
  static let cream = NSColor(srgbRed: 0.973, green: 0.957, blue: 0.918, alpha: 1)      // #F8F4EA
  /// Slightly deeper cream for navigation columns and the tab bar.
  static let creamDeep = NSColor(srgbRed: 0.937, green: 0.914, blue: 0.863, alpha: 1)  // #EFE9DC
  /// Cards and raised surfaces.
  static let card = NSColor.white
  /// Hairline border for cards and the drop zone.
  static let cardBorder = NSColor(srgbRed: 0.878, green: 0.851, blue: 0.796, alpha: 1) // #E0D9CB
  /// Warm near-black for primary text on cream.
  static let ink = NSColor(srgbRed: 0.137, green: 0.114, blue: 0.098, alpha: 1)        // #231D19
  /// Muted warm gray for secondary text on cream.
  static let inkSecondary = NSColor(srgbRed: 0.478, green: 0.443, blue: 0.400, alpha: 1)
  /// Soft red wash for selected navigation rows.
  static let redWash = NSColor(srgbRed: 0.74, green: 0.10, blue: 0.14, alpha: 0.09)

  // MARK: Chrome (titlebar, tab strip, navigation columns)
  // Glossy dark grey frame around the cream content; red stays the accent.
  /// Top bar (titlebar + tab strip): glossy dark grey.
  static let topGlossTop = NSColor(srgbRed: 0.255, green: 0.260, blue: 0.275, alpha: 1)  // #414246 titlebar top
  static let topGlossMid = NSColor(srgbRed: 0.170, green: 0.175, blue: 0.185, alpha: 1)  // #2B2D2F titlebar/tab seam
  static let topGlossBottom = NSColor(srgbRed: 0.130, green: 0.135, blue: 0.145, alpha: 1) // #212225 tab strip bottom
  /// Navigation sidebars: glossy dark grey, top to bottom.
  static let navGlossTop = NSColor(srgbRed: 0.205, green: 0.210, blue: 0.222, alpha: 1)  // #34363A
  static let navGlossBottom = NSColor(srgbRed: 0.125, green: 0.130, blue: 0.140, alpha: 1) // #202124
  /// Primary text / icons on chrome.
  static let chromeText = NSColor.white
  /// Secondary text / icons on chrome.
  static let chromeTextSecondary = NSColor(white: 1, alpha: 0.72)
  /// Hover wash on chrome.
  static let chromeHover = NSColor(white: 1, alpha: 0.12)
  /// Hairline between chrome and content.
  static let chromeDivider = NSColor(white: 0, alpha: 0.22)
  /// Dark appearance so system controls (search field, segments, title) render light-on-dark over chrome.
  static let chromeAppearance = NSAppearance(named: .darkAqua)

  /// Preset annotation colors shown as swatches. Kept short and muted.
  static let swatches: [(name: String, color: NSColor)] = [
    ("Yellow", NSColor(srgbRed: 1.00, green: 0.84, blue: 0.20, alpha: 1)),
    ("Red", NSColor(srgbRed: 0.85, green: 0.20, blue: 0.22, alpha: 1)),
    ("Green", NSColor(srgbRed: 0.30, green: 0.72, blue: 0.40, alpha: 1)),
    ("Blue", NSColor(srgbRed: 0.24, green: 0.50, blue: 0.92, alpha: 1)),
    ("Black", NSColor(srgbRed: 0.10, green: 0.10, blue: 0.11, alpha: 1)),
  ]

  /// Symbol drawn in brand red with hierarchical shading (used for cards and nav).
  static func redSymbol(_ name: String, _ description: String, pointSize: CGFloat) -> NSImage? {
    let cfg = NSImage.SymbolConfiguration(pointSize: pointSize, weight: .regular)
      .applying(NSImage.SymbolConfiguration(hierarchicalColor: Brand.red))
    return NSImage(systemSymbolName: name, accessibilityDescription: description)?.withSymbolConfiguration(cfg)
  }

  static func symbol(_ name: String, _ description: String, pointSize: CGFloat = 14, weight: NSFont.Weight = .regular) -> NSImage? {
    let cfg = NSImage.SymbolConfiguration(pointSize: pointSize, weight: weight)
    return NSImage(systemSymbolName: name, accessibilityDescription: description)?.withSymbolConfiguration(cfg)
  }
}

// MARK: - Small reusable views

/// Flat bar background with a hairline separator at the bottom.
@MainActor
final class BarBackgroundView: NSView {
  var drawsBottomSeparator = true
  override var isFlipped: Bool { false }
  override func draw(_ dirtyRect: NSRect) {
    Brand.cream.setFill()
    bounds.fill()
    if drawsBottomSeparator {
      Brand.cardBorder.setFill()
      NSRect(x: 0, y: 0, width: bounds.width, height: 1).fill()
    }
  }
}

/// Glossy fill: vertical gradient, a soft sheen over the upper part, and a 1 pt top highlight.
@MainActor
func drawGloss(in rect: NSRect, top: NSColor, bottom: NSColor,
               sheenHeight: CGFloat? = nil, highlight: Bool = true) {
  NSGradient(starting: bottom, ending: top)?.draw(in: rect, angle: 90)
  let h = min(sheenHeight ?? rect.height * 0.5, rect.height)
  let sheen = NSRect(x: rect.minX, y: rect.maxY - h, width: rect.width, height: h)
  NSGradient(colors: [NSColor(white: 1, alpha: 0.0), NSColor(white: 1, alpha: 0.07), NSColor(white: 1, alpha: 0.12)],
             atLocations: [0, 0.7, 1], colorSpace: .sRGB)?.draw(in: sheen, angle: 90)
  if highlight {
    NSColor(white: 1, alpha: 0.18).setFill()
    NSRect(x: rect.minX, y: rect.maxY - 1, width: rect.width, height: 1).fill()
  }
}

/// A view that paints a glossy chrome fill (flipped-agnostic).
@MainActor
final class GlossView: NSView {
  var top: NSColor
  var bottom: NSColor
  var sheenHeight: CGFloat?
  var highlight = true
  init(top: NSColor, bottom: NSColor, sheenHeight: CGFloat? = nil) {
    self.top = top; self.bottom = bottom; self.sheenHeight = sheenHeight
    super.init(frame: .zero)
  }
  required init?(coder: NSCoder) { fatalError() }
  override var isFlipped: Bool { false }
  override func draw(_ dirtyRect: NSRect) {
    drawGloss(in: bounds, top: top, bottom: bottom, sheenHeight: sheenHeight, highlight: highlight)
  }
}

/// Glossy dark grey for the navigation columns.
@MainActor
func drawNavGloss(in rect: NSRect) {
  drawGloss(in: rect, top: Brand.navGlossTop, bottom: Brand.navGlossBottom, sheenHeight: 140)
}

/// Thin vertical divider used between tool groups.
@MainActor
func makeToolbarDivider() -> NSView {
  let box = NSBox()
  box.boxType = .separator
  box.translatesAutoresizingMaskIntoConstraints = false
  box.heightAnchor.constraint(equalToConstant: 18).isActive = true
  box.widthAnchor.constraint(equalToConstant: 1).isActive = true
  return box
}

/// Builds (or reuses) a plain text cell for view-based tables.
@MainActor
func makeTextCell(in tableView: NSTableView, id: String, text: String,
                  font: NSFont = .systemFont(ofSize: NSFont.systemFontSize),
                  color: NSColor = .labelColor) -> NSTableCellView {
  let ident = NSUserInterfaceItemIdentifier(id)
  let cell: NSTableCellView
  if let reused = tableView.makeView(withIdentifier: ident, owner: nil) as? NSTableCellView {
    cell = reused
  } else {
    cell = NSTableCellView()
    cell.identifier = ident
    let tf = NSTextField(labelWithString: "")
    tf.translatesAutoresizingMaskIntoConstraints = false
    tf.lineBreakMode = .byTruncatingTail
    tf.cell?.truncatesLastVisibleLine = true
    cell.addSubview(tf)
    cell.textField = tf
    NSLayoutConstraint.activate([
      tf.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 4),
      tf.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -4),
      tf.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
    ])
  }
  cell.textField?.stringValue = text
  cell.textField?.font = font
  cell.textField?.textColor = color
  return cell
}

// MARK: - Path helper

extension NSBezierPath {
  /// Returns a copy with every point passed through `f`. Handles move/line/curve/close.
  func mapped(_ f: (NSPoint) -> NSPoint) -> NSBezierPath {
    let out = NSBezierPath()
    var pts = [NSPoint](repeating: .zero, count: 3)
    for i in 0..<elementCount {
      let type = element(at: i, associatedPoints: &pts)
      switch type {
      case .moveTo: out.move(to: f(pts[0]))
      case .lineTo: out.line(to: f(pts[0]))
      case .closePath: out.close()
      default:
        // cubic curve: [control1, control2, end]
        out.curve(to: f(pts[2]), controlPoint1: f(pts[0]), controlPoint2: f(pts[1]))
      }
    }
    return out
  }
}
