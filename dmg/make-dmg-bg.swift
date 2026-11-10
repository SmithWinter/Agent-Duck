// DMG background: a mission map. Agent D's file on a dark charcoal table, a faint
// map grid, a TOP SECRET stamp, and a dashed smuggling route from the pick-up
// (Vibeduck.app) to the safe house (Applications), with a crate halfway across.
// Icon centres come from make-dmg.sh: x 150 and 470, y 240 from the top, which is
// y 180 here (AppKit draws bottom-up). Labels sit above the icons because Finder
// draws the file names below them.
// Baseline is dmg-bg@1x (620x420 at 72 DPI); the 2x rep is the same layout at
// 144 DPI (1240x840).
import AppKit
import ImageIO

func renderMissionRep(scale: Double) -> NSBitmapImageRep {
    let W = 620.0, H = 420.0
    let TEAL = NSColor(calibratedRed: 0.17, green: 0.84, blue: 0.77, alpha: 1)   // #2CD5C4
    let MINT = NSColor(calibratedRed: 0.42, green: 0.78, blue: 0.76, alpha: 1)
    let INK  = NSColor(calibratedRed: 0.62, green: 0.67, blue: 0.72, alpha: 1)
    let STAMP = NSColor(calibratedRed: 0.90, green: 0.38, blue: 0.35, alpha: 1)
    let iconY = 180.0, leftX = 150.0, rightX = 470.0

    let rep = NSBitmapImageRep(bitmapDataPlanes: nil,
                               pixelsWide: Int(W * scale),
                               pixelsHigh: Int(H * scale),
                               bitsPerSample: 8,
                               samplesPerPixel: 4,
                               hasAlpha: true,
                               isPlanar: false,
                               colorSpaceName: .deviceRGB,
                               bytesPerRow: 0,
                               bitsPerPixel: 0)!
    rep.size = NSSize(width: W, height: H)
    let ctx = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.current = ctx
    // AppKit scales the CTM from rep.size to pixelsWide; don't scale again here.

    func symbol(_ name: String, _ size: Double, _ weight: NSFont.Weight, _ color: NSColor) -> NSImage {
        let cfg = NSImage.SymbolConfiguration(pointSize: size, weight: weight)
        let img = NSImage(systemSymbolName: name, accessibilityDescription: nil)!
            .withSymbolConfiguration(cfg)!
        return NSImage(size: img.size, flipped: false) { r in
            img.draw(in: r); color.set(); r.fill(using: .sourceAtop); return true
        }
    }

    func text(_ s: String, _ font: NSFont, _ color: NSColor, kern: Double = 0) -> NSAttributedString {
        NSAttributedString(string: s, attributes: [.font: font, .foregroundColor: color, .kern: kern])
    }

    // Table: dark charcoal, slightly lighter at the top, like a desk lamp overhead.
    let top = NSColor(calibratedRed: 0.12, green: 0.15, blue: 0.17, alpha: 1)
    let bottom = NSColor(calibratedRed: 0.07, green: 0.09, blue: 0.11, alpha: 1)
    NSGradient(starting: bottom, ending: top)!.draw(in: NSRect(x: 0, y: 0, width: W, height: H), angle: 90)

    // Map grid: fine lines every 20 pt, a stronger line every 100 pt.
    for i in stride(from: 0.0, through: W, by: 20) {
        NSColor(white: 1, alpha: i.truncatingRemainder(dividingBy: 100) == 0 ? 0.045 : 0.018).setFill()
        NSBezierPath(rect: NSRect(x: i, y: 0, width: 1, height: H)).fill()
    }
    for j in stride(from: 0.0, through: H, by: 20) {
        NSColor(white: 1, alpha: j.truncatingRemainder(dividingBy: 100) == 0 ? 0.045 : 0.018).setFill()
        NSBezierPath(rect: NSRect(x: 0, y: j, width: W, height: 1)).fill()
    }

    // Soft light pooled on the route.
    let glow = NSGradient(colors: [TEAL.withAlphaComponent(0.11), .clear])!
    glow.draw(fromCenter: NSPoint(x: W/2, y: iconY), radius: 0,
              toCenter: NSPoint(x: W/2, y: iconY), radius: 260, options: [])

    // Agent D watermark, bottom right, barely there.
    if let mark = NSImage(contentsOfFile: "icon.png") {
        let s = 230.0
        mark.draw(in: NSRect(x: W - s + 30, y: -34, width: s, height: s),
                  from: .zero, operation: .sourceOver, fraction: 0.05)
    }

    // TOP SECRET stamp, top left, tilted like it was slammed on in a hurry.
    if let c = NSGraphicsContext.current?.cgContext {
        c.saveGState()
        c.translateBy(x: 92, y: H - 46)
        c.rotate(by: 8 * .pi / 180)
        let label = text("TOP SECRET", .systemFont(ofSize: 13, weight: .heavy), STAMP.withAlphaComponent(0.75), kern: 2.2)
        let box = NSRect(x: -label.size().width/2 - 10, y: -12, width: label.size().width + 20, height: 24)
        let border = NSBezierPath(roundedRect: box, xRadius: 4, yRadius: 4)
        border.lineWidth = 2
        STAMP.withAlphaComponent(0.6).setStroke()
        border.stroke()
        label.draw(at: NSPoint(x: -label.size().width/2, y: -label.size().height/2))
        c.restoreGState()
    }

    // Eyebrow + headline + one line of instructions.
    let eyebrow = text("MISSION FILE  ·  VIBEDUCK", .systemFont(ofSize: 11, weight: .semibold), INK.withAlphaComponent(0.8), kern: 2.0)
    eyebrow.draw(at: NSPoint(x: (W - eyebrow.size().width)/2, y: H - 84))

    let hl = NSFont.systemFont(ofSize: 25, weight: .bold)
    let h1 = text("Smuggle Vibeduck ", hl, NSColor(white: 0.93, alpha: 0.95))
    let h2 = text("into Applications.", hl, TEAL)
    let hw = h1.size().width + h2.size().width
    let hx = (W - hw)/2, hy = H - 122
    h1.draw(at: NSPoint(x: hx, y: hy))
    h2.draw(at: NSPoint(x: hx + h1.size().width, y: hy))

    let sub = text("Drag the duck across the line. Agent D takes it from there.",
                   .systemFont(ofSize: 13, weight: .regular), INK)
    sub.draw(at: NSPoint(x: (W - sub.size().width)/2, y: hy - 24))

    // Zone tags above each icon.
    func tag(_ s: String, centerX: Double, symbolName: String) {
        let t = text(s, .systemFont(ofSize: 10, weight: .bold), MINT, kern: 1.6)
        let icon = symbol(symbolName, 10, .bold, MINT)
        let w = icon.size.width + 6 + t.size().width + 20
        let r = NSRect(x: centerX - w/2, y: iconY + 56, width: w, height: 20)
        NSColor(white: 1, alpha: 0.06).setFill()
        NSBezierPath(roundedRect: r, xRadius: 10, yRadius: 10).fill()
        MINT.withAlphaComponent(0.35).setStroke()
        let outline = NSBezierPath(roundedRect: r.insetBy(dx: 0.5, dy: 0.5), xRadius: 10, yRadius: 10)
        outline.lineWidth = 1
        outline.stroke()
        icon.draw(at: NSPoint(x: r.minX + 10, y: r.midY - icon.size.height/2), from: .zero, operation: .sourceOver, fraction: 1)
        t.draw(at: NSPoint(x: r.minX + 10 + icon.size.width + 6, y: r.midY - t.size().height/2))
    }
    tag("PICK-UP", centerX: leftX, symbolName: "mappin.and.ellipse")
    tag("SAFE HOUSE", centerX: rightX, symbolName: "house.fill")

    // The route: dashed, from the pick-up to the safe house, ending in an arrow.
    let startX = leftX + 66, endX = rightX - 72
    let route = NSBezierPath()
    route.move(to: NSPoint(x: startX, y: iconY))
    route.line(to: NSPoint(x: endX, y: iconY))
    route.lineWidth = 4
    route.lineCapStyle = .round
    route.setLineDash([2, 11], count: 2, phase: 0)
    MINT.withAlphaComponent(0.85).setStroke()
    route.stroke()

    let head = NSBezierPath()
    head.move(to: NSPoint(x: endX + 16, y: iconY))
    head.line(to: NSPoint(x: endX - 2, y: iconY + 11))
    head.line(to: NSPoint(x: endX - 2, y: iconY - 11))
    head.close()
    head.lineWidth = 5
    head.lineJoinStyle = .round
    MINT.setFill()
    MINT.setStroke()
    head.fill()
    head.stroke()

    // The crate, mid-route, on a small dark plate so the dashes don't run through it.
    let crate = symbol("shippingbox.fill", 22, .regular, TEAL)
    let cx = (startX + endX)/2
    let plate = NSRect(x: cx - 22, y: iconY - 20, width: 44, height: 40)
    top.setFill()
    NSBezierPath(roundedRect: plate, xRadius: 12, yRadius: 12).fill()
    crate.draw(at: NSPoint(x: cx - crate.size.width/2, y: iconY - crate.size.height/2), from: .zero, operation: .sourceOver, fraction: 1)

    return rep
}

print("==> Rendering mission-map DMG background (baseline: 1x @ 620x420)...")
let rep1x = renderMissionRep(scale: 1.0)
let rep2x = renderMissionRep(scale: 2.0)

let data1x = rep1x.representation(using: .png, properties: [:])!
try! data1x.write(to: URL(fileURLWithPath: "dmg/dmg-bg@1x.png"))
print("wrote dmg/dmg-bg@1x.png (620x420 @ 72 DPI) - BASELINE")

let data2x = rep2x.representation(using: .png, properties: [:])!
try! data2x.write(to: URL(fileURLWithPath: "dmg/dmg-bg@2x.png"))
try! data2x.write(to: URL(fileURLWithPath: "dmg/dmg-bg.png"))
print("wrote dmg/dmg-bg@2x.png & dmg/dmg-bg.png (1240x840 @ 144 DPI) - SYNCHRONIZED")

// Multi-resolution TIFF with both 1x (72 DPI) and 2x (144 DPI) representations
let tiffURL = URL(fileURLWithPath: "dmg/dmg-bg.tiff") as CFURL
if let dest = CGImageDestinationCreateWithURL(tiffURL, "public.tiff" as CFString, 2, nil) {
    CGImageDestinationAddImage(dest, rep1x.cgImage!, [kCGImagePropertyDPIWidth as String: 72, kCGImagePropertyDPIHeight as String: 72] as CFDictionary)
    CGImageDestinationAddImage(dest, rep2x.cgImage!, [kCGImagePropertyDPIWidth as String: 144, kCGImagePropertyDPIHeight as String: 144] as CFDictionary)
    if CGImageDestinationFinalize(dest) {
        print("wrote dmg/dmg-bg.tiff (multi-resolution 1x + 2x)")
    }
}
