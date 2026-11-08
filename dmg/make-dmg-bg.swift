// DMG background for the Standard-mode install window: calm charcoal with a soft
// top-to-bottom gradient, a headline and one-line subtitle, a dashed teal route from
// the app icon to the Applications alias, and the plain duck mark as a faint watermark.
// Run from the repo root: it reads project.yml and Resources/Marks/mark-plain.pdf.
// Icon centres come from make-dmg.sh: x 150 and 470, y 240 from the top, which is
// y 180 here (AppKit draws bottom-up). Finder draws the file names below the icons,
// so the band around AppKit y 110-140 stays empty.
// Baseline is dmg-bg@1x (620x420 at 72 DPI); the 2x rep is the same layout at
// 144 DPI (1240x840). The TIFF carries both reps.
import AppKit
import ImageIO

let W = 620.0, H = 420.0
let iconY = 180.0, leftX = 150.0, rightX = 470.0
let projectFile = "project.yml"
let markFile = "Resources/Marks/mark-plain.pdf"

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data("error: \(message)\n".utf8))
    exit(1)
}

// Reads the major.minor pair from the base MARKETING_VERSION (e.g. "2.0.0" -> "2.0").
// Returns nil when the file or the key is missing so the eyebrow falls back to no version.
func readMajorMinor() -> String? {
    guard let yaml = try? String(contentsOfFile: projectFile, encoding: .utf8) else {
        print("warning: \(projectFile) not readable; eyebrow will omit the version")
        return nil
    }
    let pattern = #"MARKETING_VERSION:\s*"(\d+)\.(\d+)(?:\.\d+)?""#
    let range = NSRange(yaml.startIndex..., in: yaml)
    guard let regex = try? NSRegularExpression(pattern: pattern),
          let match = regex.firstMatch(in: yaml, range: range),
          let major = Range(match.range(at: 1), in: yaml),
          let minor = Range(match.range(at: 2), in: yaml) else {
        print("warning: MARKETING_VERSION not found in \(projectFile); eyebrow will omit the version")
        return nil
    }
    return "\(yaml[major]).\(yaml[minor])"
}

let versionLabel = readMajorMinor()

guard let mark = NSImage(contentsOfFile: markFile), mark.size.width > 0, mark.size.height > 0 else {
    fail("could not load \(markFile)")
}

func renderRep(scale: Double) -> NSBitmapImageRep {
    let TEAL = NSColor(calibratedRed: 0.17, green: 0.84, blue: 0.77, alpha: 1)    // #2CD5C4
    let BODY = NSColor(white: 0.93, alpha: 0.95)
    let MUTED = NSColor(calibratedRed: 0.62, green: 0.67, blue: 0.72, alpha: 1)

    guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil,
                                     pixelsWide: Int(W * scale),
                                     pixelsHigh: Int(H * scale),
                                     bitsPerSample: 8,
                                     samplesPerPixel: 4,
                                     hasAlpha: true,
                                     isPlanar: false,
                                     colorSpaceName: .deviceRGB,
                                     bytesPerRow: 0,
                                     bitsPerPixel: 0) else {
        fail("could not create bitmap at scale \(scale)")
    }
    // rep.size must be set before the context is created so AppKit scales the
    // drawing CTM from points to pixels; the drawing code below works in points.
    rep.size = NSSize(width: W, height: H)
    guard let ctx = NSGraphicsContext(bitmapImageRep: rep) else {
        fail("could not create graphics context at scale \(scale)")
    }
    NSGraphicsContext.current = ctx

    func text(_ s: String, _ font: NSFont, _ color: NSColor, kern: Double = 0) -> NSAttributedString {
        NSAttributedString(string: s, attributes: [.font: font, .foregroundColor: color, .kern: kern])
    }

    func drawCentered(_ s: NSAttributedString, y: Double) {
        s.draw(at: NSPoint(x: (W - s.size().width) / 2, y: y))
    }

    // Background: charcoal #1d252a in the middle, a little lighter at the top and darker at the bottom.
    let topColor = NSColor(calibratedRed: 0.137, green: 0.173, blue: 0.196, alpha: 1)
    let bottomColor = NSColor(calibratedRed: 0.086, green: 0.110, blue: 0.125, alpha: 1)
    NSGradient(starting: bottomColor, ending: topColor)!
        .draw(in: NSRect(x: 0, y: 0, width: W, height: H), angle: 90)

    // Very soft teal light pooled behind the route.
    let glow = NSGradient(colors: [TEAL.withAlphaComponent(0.09), .clear])!
    glow.draw(fromCenter: NSPoint(x: W / 2, y: iconY), radius: 0,
              toCenter: NSPoint(x: W / 2, y: iconY), radius: 240, options: [])

    // Plain duck watermark, bottom right, fitted to a 180 pt box with its top edge at AppKit y 100
    // so it stays clear of the icon labels.
    let box = 180.0
    let fit = min(box / mark.size.width, box / mark.size.height)
    let markW = mark.size.width * fit, markH = mark.size.height * fit
    mark.draw(in: NSRect(x: W - markW + 10, y: 100 - markH, width: markW, height: markH),
              from: .zero, operation: .sourceOver, fraction: 0.06)

    // Eyebrow, headline, subtitle, stacked from the top.
    let eyebrowText = versionLabel.map { "VIBEDUCK \($0)" } ?? "VIBEDUCK"
    drawCentered(text(eyebrowText, .systemFont(ofSize: 11, weight: .semibold),
                      TEAL.withAlphaComponent(0.9), kern: 2.0),
                 y: H - 58)

    let headlineFont = NSFont.systemFont(ofSize: 26, weight: .bold)
    let headlineLead = text("Drag Vibeduck to ", headlineFont, BODY)
    let headlineAccent = text("Applications", headlineFont, TEAL)
    let headlineWidth = headlineLead.size().width + headlineAccent.size().width
    let headlineX = (W - headlineWidth) / 2, headlineY = H - 94
    headlineLead.draw(at: NSPoint(x: headlineX, y: headlineY))
    headlineAccent.draw(at: NSPoint(x: headlineX + headlineLead.size().width, y: headlineY))

    drawCentered(text("Then open it and drop in your first Chrome extension.",
                      .systemFont(ofSize: 13, weight: .regular), MUTED),
                 y: H - 126)

    // Route: a dashed teal line from the app icon to the Applications icon, ending in an arrowhead.
    // Gaps of about 10 pt keep the line clear of the 96 pt icon artwork.
    let startX = leftX + 58, tipX = rightX - 58, baseX = tipX - 14
    let route = NSBezierPath()
    route.move(to: NSPoint(x: startX, y: iconY))
    route.line(to: NSPoint(x: baseX, y: iconY))
    route.lineWidth = 3
    route.lineCapStyle = .round
    route.setLineDash([8, 7], count: 2, phase: 0)
    TEAL.withAlphaComponent(0.85).setStroke()
    route.stroke()

    let head = NSBezierPath()
    head.move(to: NSPoint(x: tipX, y: iconY))
    head.line(to: NSPoint(x: baseX, y: iconY + 9))
    head.line(to: NSPoint(x: baseX, y: iconY - 9))
    head.close()
    TEAL.setFill()
    head.fill()

    // Low-contrast nod at the bottom edge, well below the icon labels.
    drawCentered(text("Psst \u{2014} Agent mode is in Settings.",
                      .systemFont(ofSize: 11, weight: .regular),
                      NSColor(white: 1, alpha: 0.32)),
                 y: 18)

    return rep
}

print("==> Rendering Standard-mode DMG background (baseline: 1x @ 620x420)...")
let rep1x = renderRep(scale: 1.0)
let rep2x = renderRep(scale: 2.0)

guard let data1x = rep1x.representation(using: .png, properties: [:]),
      let data2x = rep2x.representation(using: .png, properties: [:]) else {
    fail("could not encode PNG representations")
}

do {
    try data1x.write(to: URL(fileURLWithPath: "dmg/dmg-bg@1x.png"))
    print("wrote dmg/dmg-bg@1x.png (620x420 @ 72 DPI) - BASELINE")

    try data2x.write(to: URL(fileURLWithPath: "dmg/dmg-bg@2x.png"))
    try data2x.write(to: URL(fileURLWithPath: "dmg/dmg-bg.png"))
    print("wrote dmg/dmg-bg@2x.png & dmg/dmg-bg.png (1240x840 @ 144 DPI) - SYNCHRONIZED")
} catch {
    fail("could not write PNG outputs: \(error.localizedDescription)")
}

// Multi-resolution TIFF with both 1x (72 DPI) and 2x (144 DPI) representations.
guard let cg1x = rep1x.cgImage, let cg2x = rep2x.cgImage else {
    fail("could not obtain CGImage for TIFF output")
}
let tiffURL = URL(fileURLWithPath: "dmg/dmg-bg.tiff") as CFURL
guard let dest = CGImageDestinationCreateWithURL(tiffURL, "public.tiff" as CFString, 2, nil) else {
    fail("could not create TIFF destination dmg/dmg-bg.tiff")
}
CGImageDestinationAddImage(dest, cg1x,
                           [kCGImagePropertyDPIWidth as String: 72, kCGImagePropertyDPIHeight as String: 72] as CFDictionary)
CGImageDestinationAddImage(dest, cg2x,
                           [kCGImagePropertyDPIWidth as String: 144, kCGImagePropertyDPIHeight as String: 144] as CFDictionary)
guard CGImageDestinationFinalize(dest) else {
    fail("could not finalize dmg/dmg-bg.tiff")
}
print("wrote dmg/dmg-bg.tiff (multi-resolution 1x + 2x)")
