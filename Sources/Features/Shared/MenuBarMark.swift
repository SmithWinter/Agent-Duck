import AppKit

/// The one place the menu-bar glyph is built. Every state goes through
/// `image(mode:needsAttention:)`, so a later phase can swap the artwork (plain
/// or hat silhouette) here and the status item picks it up everywhere.
enum MenuBarMark {
    /// The duck silhouette as a template image, so macOS tints it for the menu
    /// bar's appearance: the plain duck in Standard, the fedora duck in Agent
    /// mode (Resources/Marks). Built once per look.
    private static let plain = template(hat: false)
    private static let hat = template(hat: true)
    private static let plainAttention = attention(over: plain)
    private static let hatAttention = attention(over: hat)

    private static func template(hat: Bool) -> NSImage {
        let source = AgentMarks.silhouette(hat: hat)
            ?? Bundle.main.image(forResource: "menubar-icon")
            ?? NSImage(systemSymbolName: "shippingbox", accessibilityDescription: "Vibeduck")!
        let image = source.copy() as! NSImage
        let height: CGFloat = 18
        image.size = NSSize(width: height * (image.size.width / max(image.size.height, 1)),
                            height: height)
        image.isTemplate = true
        image.accessibilityDescription = "Vibeduck"
        return image
    }

    /// The same silhouette with a red dot, for "an installed extension needs
    /// attention". A template cannot hold a second color, so the duck is drawn
    /// in the label color (resolved for the menu bar's appearance on every
    /// draw) and the dot is red.
    private static func attention(over base: NSImage) -> NSImage {
        NSImage(size: base.size, flipped: false) { rect in
            NSColor.labelColor.setFill()
            rect.fill()
            base.draw(in: rect, from: .zero, operation: .destinationIn, fraction: 1)
            let diameter: CGFloat = 6
            NSColor.systemRed.setFill()
            NSBezierPath(ovalIn: NSRect(x: rect.maxX - diameter, y: rect.maxY - diameter,
                                        width: diameter, height: diameter)).fill()
            return true
        }
    }

    /// The status item's image for the given mode and health.
    static func image(mode: AppMode, needsAttention: Bool) -> NSImage {
        switch (mode, needsAttention) {
        case (.standard, false): return plain
        case (.standard, true):  return plainAttention
        case (.agent, false):    return hat
        case (.agent, true):     return hatAttention
        }
    }
}
