// DMG background generator: Supports both the original custom background (dmg/ai-dmg-bg.png)
// and procedural fallback, producing pixel-perfect multi-resolution representations:
// - @1x (620x420 at 72 DPI) for standard displays
// - @2x (1240x840 at 144 DPI) for Retina displays
// - dmg/dmg-bg.tiff combining both into Apple's native resolution-independent format.
import AppKit
import ImageIO

let W = 620.0, H = 420.0

func makeRep(from image: NSImage, scale: Double) -> NSBitmapImageRep {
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
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    image.draw(in: NSRect(x: 0, y: 0, width: W, height: H),
               from: .zero,
               operation: .sourceOver,
               fraction: 1.0)
    NSGraphicsContext.restoreGraphicsState()
    return rep
}

func renderProceduralRep(scale: Double) -> NSBitmapImageRep {
    let MINT = NSColor(calibratedRed: 0.42, green: 0.78, blue: 0.76, alpha: 1)
    let INK  = NSColor(calibratedRed: 0.62, green: 0.67, blue: 0.72, alpha: 1)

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
    let c = ctx.cgContext
    c.scaleBy(x: scale, y: scale)

    func symbol(_ name: String, _ size: Double, _ weight: NSFont.Weight, _ color: NSColor) -> NSImage {
        let cfg = NSImage.SymbolConfiguration(pointSize: size, weight: weight)
        let img = NSImage(systemSymbolName: name, accessibilityDescription: nil)!
            .withSymbolConfiguration(cfg)!
        return NSImage(size: img.size, flipped: false) { r in
            img.draw(in: r); color.withAlphaComponent(1).set(); r.fill(using: .sourceAtop); return true
        }
    }

    let bodyTop = NSColor(calibratedRed: 0.10, green: 0.15, blue: 0.17, alpha: 1)
    let bodyBot = NSColor(calibratedRed: 0.06, green: 0.10, blue: 0.12, alpha: 1)
    NSGradient(starting: bodyBot, ending: bodyTop)!.draw(in: NSRect(x: 0, y: 0, width: W, height: H), angle: 90)

    let glow = NSGradient(colors: [MINT.withAlphaComponent(0.10), .clear])!
    glow.draw(fromCenter: NSPoint(x: W/2, y: 195), radius: 0,
              toCenter: NSPoint(x: W/2, y: 195), radius: 230, options: [])

    if let arch = NSImage(contentsOfFile: "icon.png") {
        let s = 250.0
        arch.draw(in: NSRect(x: W/2 - s/2, y: 185 - s/2, width: s, height: s),
                  from: .zero, operation: .sourceOver, fraction: 0.06)
    }

    let TB = 52.0
    NSColor(white: 1, alpha: 0.045).setFill()
    NSBezierPath(rect: NSRect(x: 0, y: H - TB, width: W, height: TB)).fill()
    NSColor(white: 1, alpha: 0.08).setFill()
    NSBezierPath(rect: NSRect(x: 0, y: H - TB - 1, width: W, height: 1)).fill()

    let lights: [NSColor] = [
        NSColor(calibratedRed: 1.00, green: 0.37, blue: 0.34, alpha: 1),
        NSColor(calibratedRed: 1.00, green: 0.74, blue: 0.18, alpha: 1),
        NSColor(calibratedRed: 0.16, green: 0.78, blue: 0.25, alpha: 1)]
    for (i, col) in lights.enumerated() {
        col.withAlphaComponent(0.9).setFill()
        NSBezierPath(ovalIn: NSRect(x: 20 + Double(i)*20, y: H - TB/2 - 6, width: 12, height: 12)).fill()
    }

    let navGroup = NSRect(x: 92, y: H - TB + 12, width: 62, height: 28)
    NSColor(white: 1, alpha: 0.06).setFill()
    NSBezierPath(roundedRect: navGroup, xRadius: 14, yRadius: 14).fill()
    for (i, name) in ["chevron.left", "chevron.right"].enumerated() {
        let img = symbol(name, 12, .semibold, INK)
        let cx = navGroup.midX + (i == 0 ? -13.0 : 13.0)
        img.draw(at: NSPoint(x: cx - img.size.width/2, y: navGroup.midY - img.size.height/2),
                 from: .zero, operation: .sourceOver, fraction: i == 0 ? 0.8 : 0.35)
    }

    let pill = NSRect(x: 180, y: H - TB + 12, width: 280, height: 28)
    NSColor(white: 1, alpha: 0.07).setFill()
    NSBezierPath(roundedRect: pill, xRadius: 14, yRadius: 14).fill()
    let page = symbol("macwindow", 11, .medium, INK)
    page.draw(at: NSPoint(x: pill.minX + 10, y: pill.midY - page.size.height/2), from: .zero, operation: .sourceOver, fraction: 0.6)
    let reload = symbol("arrow.clockwise", 11, .medium, INK)
    reload.draw(at: NSPoint(x: pill.maxX - 10 - reload.size.width, y: pill.midY - reload.size.height/2), from: .zero, operation: .sourceOver, fraction: 0.6)
    let urlFont = NSFont.systemFont(ofSize: 12, weight: .regular)
    let url = NSAttributedString(string: "chromewebstore.google.com",
        attributes: [.font: urlFont, .foregroundColor: INK.withAlphaComponent(0.85)])
    url.draw(at: NSPoint(x: pill.midX - url.size().width/2, y: pill.midY - url.size().height/2))

    let tabGroup = NSRect(x: W - 20 - 62, y: H - TB + 12, width: 62, height: 28)
    NSColor(white: 1, alpha: 0.06).setFill()
    NSBezierPath(roundedRect: tabGroup, xRadius: 14, yRadius: 14).fill()
    for (i, name) in ["plus", "square.on.square"].enumerated() {
        let img = symbol(name, 13, .medium, INK)
        let cx = tabGroup.midX + (i == 0 ? -13.0 : 13.0)
        img.draw(at: NSPoint(x: cx - img.size.width/2, y: tabGroup.midY - img.size.height/2),
                 from: .zero, operation: .sourceOver, fraction: 0.55)
    }

    let hl = NSFont.systemFont(ofSize: 25, weight: .bold)
    let h1 = NSAttributedString(string: "Your Chrome extensions, ",
        attributes: [.font: hl, .foregroundColor: NSColor(white: 0.92, alpha: 0.92)])
    let h2 = NSAttributedString(string: "native in Safari.",
        attributes: [.font: hl, .foregroundColor: MINT])
    let hw = h1.size().width + h2.size().width
    let hx = (W - hw)/2, hy = H - TB - 62
    h1.draw(at: NSPoint(x: hx, y: hy))
    h2.draw(at: NSPoint(x: hx + h1.size().width, y: hy))

    let ay = 180.0
    let arrow = NSBezierPath()
    arrow.move(to: NSPoint(x: 252, y: ay))
    arrow.line(to: NSPoint(x: 350, y: ay))
    arrow.lineWidth = 9
    arrow.lineCapStyle = .round
    MINT.setStroke()
    arrow.stroke()
    let head = NSBezierPath()
    head.move(to: NSPoint(x: 370, y: ay))
    head.line(to: NSPoint(x: 348, y: ay + 13))
    head.line(to: NSPoint(x: 348, y: ay - 13))
    head.close()
    head.lineWidth = 7
    head.lineJoinStyle = .round
    MINT.setFill()
    MINT.setStroke()
    head.fill()
    head.stroke()

    return rep
}

let rep1x: NSBitmapImageRep
let rep2x: NSBitmapImageRep

if FileManager.default.fileExists(atPath: "dmg/ai-dmg-bg.png"),
   let customImg = NSImage(contentsOfFile: "dmg/ai-dmg-bg.png") {
    print("Using custom DMG background from dmg/ai-dmg-bg.png")
    rep1x = makeRep(from: customImg, scale: 1.0)
    rep2x = makeRep(from: customImg, scale: 2.0)
} else {
    print("Rendering procedural DMG background")
    rep1x = renderProceduralRep(scale: 1.0)
    rep2x = renderProceduralRep(scale: 2.0)
}

let data1x = rep1x.representation(using: .png, properties: [:])!
try! data1x.write(to: URL(fileURLWithPath: "dmg/dmg-bg@1x.png"))
print("wrote dmg/dmg-bg@1x.png (620x420 @ 72 DPI)")

let data2x = rep2x.representation(using: .png, properties: [:])!
try! data2x.write(to: URL(fileURLWithPath: "dmg/dmg-bg@2x.png"))
try! data2x.write(to: URL(fileURLWithPath: "dmg/dmg-bg.png"))
print("wrote dmg/dmg-bg@2x.png (1240x840 @ 144 DPI)")

// Multi-resolution TIFF with both 1x (72 DPI) and 2x (144 DPI) representations
let tiffURL = URL(fileURLWithPath: "dmg/dmg-bg.tiff") as CFURL
if let dest = CGImageDestinationCreateWithURL(tiffURL, "public.tiff" as CFString, 2, nil) {
    CGImageDestinationAddImage(dest, rep1x.cgImage!, [kCGImagePropertyDPIWidth as String: 72, kCGImagePropertyDPIHeight as String: 72] as CFDictionary)
    CGImageDestinationAddImage(dest, rep2x.cgImage!, [kCGImagePropertyDPIWidth as String: 144, kCGImagePropertyDPIHeight as String: 144] as CFDictionary)
    if CGImageDestinationFinalize(dest) {
        print("wrote dmg/dmg-bg.tiff (multi-resolution 1x + 2x)")
    }
}
