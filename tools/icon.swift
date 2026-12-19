// Draws the Parallel app icon: the website favicon's mark (a short line with a dot on
// it) in white on a black macOS icon tile. Usage: icon <size> <out.png>
// Run tools/make-icon.sh to rebuild packaging/AppIcon.icns from this.
import AppKit

let size = Int(CommandLine.arguments[1])!, out = CommandLine.arguments[2]
let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8,
                           samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                           colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
let ctx = NSGraphicsContext.current!.cgContext
ctx.scaleBy(x: CGFloat(size) / 1024, y: CGFloat(size) / 1024)

// macOS icon grid on a 1024 canvas: an 824 x 824 rounded square, centered, with a soft shadow.
let body = CGRect(x: 100, y: 100, width: 824, height: 824)
let shape = NSBezierPath(roundedRect: body, xRadius: 185, yRadius: 185)
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -10), blur: 28, color: NSColor(white: 0, alpha: 0.3).cgColor)
NSColor.black.setFill(); shape.fill()
ctx.restoreGState()
shape.addClip()
NSGradient(starting: NSColor(white: 0.13, alpha: 1), ending: .black)!.draw(in: body, angle: -90)

// Same proportions as website/favicon.svg: a line 26 long and 3 thick, a dot 14 across (of 32).
let len: CGFloat = 500, k = len / 26
NSColor.white.setStroke(); NSColor.white.setFill()
let line = NSBezierPath()
line.move(to: CGPoint(x: 512 - len / 2, y: 512))
line.line(to: CGPoint(x: 512 + len / 2, y: 512))
line.lineWidth = 3 * k
line.lineCapStyle = .round
line.stroke()
let d = 14 * k
NSBezierPath(ovalIn: CGRect(x: 512 - d / 2, y: 512 - d / 2, width: d, height: d)).fill()

NSGraphicsContext.restoreGraphicsState()
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
