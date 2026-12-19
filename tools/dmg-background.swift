// Draws the disk image window background: an arrow (SF Symbol "arrow.right") from the
// app to Applications, with "Drag to Applications" above it.
// Usage: dmg-background <scale> <out.png>
// The window is 600 x 400 points; make-dmg.sh places the icons at x 150 and 450, y 210.
// The background is transparent. With any background picture Finder fills the window
// white and draws icon labels in black, even in dark mode, so the arrow uses that same
// label color.
import AppKit

let scale = CGFloat(Int(CommandLine.arguments[1])!), out = CommandLine.arguments[2]
let w = 600, h = 400
let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: w * Int(scale), pixelsHigh: h * Int(scale),
                           bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                           colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
rep.size = NSSize(width: w, height: h)   // points, so the @2x image draws at the same size
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

// Drawing is bottom-up; the icons' centers are 210 points from the top.
let y = CGFloat(h) - 210
let label = NSColor(white: 0, alpha: 0.85)        // Finder's label color on this window
let ink = NSColor(white: 0.55, alpha: 1)          // secondary text

let cfg = NSImage.SymbolConfiguration(pointSize: 40, weight: .regular)
    .applying(NSImage.SymbolConfiguration(paletteColors: [label]))
let arrow = NSImage(systemSymbolName: "arrow.right", accessibilityDescription: nil)!.withSymbolConfiguration(cfg)!
let a = arrow.size
arrow.draw(in: NSRect(x: 300 - a.width / 2, y: y - a.height / 2, width: a.width, height: a.height))

let text = NSAttributedString(string: "Drag to Applications", attributes: [
    .font: NSFont.systemFont(ofSize: 16, weight: .medium),
    .foregroundColor: ink,
])
let size = text.size()
text.draw(at: CGPoint(x: (CGFloat(w) - size.width) / 2, y: CGFloat(h) - 90))

NSGraphicsContext.restoreGraphicsState()
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
