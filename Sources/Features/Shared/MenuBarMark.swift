import AppKit
import SwiftUI

/// The one place the menu-bar glyph is built. Every look is rendered once, on
/// first use, and handed out by identity: the status item receives the same
/// `NSImage` instance for the same look, so nothing is re-rasterized while the
/// icon changes between cached variants.
enum MenuBarMark {
    /// Which dot sits on the mark. An attention dot wins over an update dot.
    enum Badge: CaseIterable, Hashable {
        case none
        /// An installed extension needs attention.
        case attention
        /// A newer app version is available.
        case update

        /// The dot's color, or nil when there is no dot. Resolved at draw time
        /// so the teal follows the current appearance.
        var dotColor: NSColor? {
            switch self {
            case .none: return nil
            case .attention: return .systemRed
            case .update: return NSColor(Theme.Colors.primary)
            }
        }
    }

    /// Everything that changes the drawn glyph. `dimmed` is the low phase of the
    /// working pulse: the whole mark, badge included, at reduced opacity.
    struct Look: Hashable {
        var mode: AppMode
        var badge: Badge
        var dimmed: Bool
    }

    /// Opacity of the low phase of the working pulse.
    static let dimmedOpacity: CGFloat = 0.35

    /// The duck silhouette as a template image, so macOS tints it for the menu
    /// bar's appearance: the plain duck in Standard, the fedora duck in Agent
    /// mode (Resources/Marks).
    private static let plainDuck = template(hat: false)
    private static let hatDuck = template(hat: true)

    /// Every look, rendered at first use. The lookup in `image(for:)` can
    /// therefore never miss.
    private static let images: [Look: NSImage] = {
        var images: [Look: NSImage] = [:]
        for mode in [AppMode.standard, .agent] {
            for badge in Badge.allCases {
                for dimmed in [false, true] {
                    let look = Look(mode: mode, badge: badge, dimmed: dimmed)
                    images[look] = render(look)
                }
            }
        }
        return images
    }()

    /// The status item's image for the given look.
    static func image(for look: Look) -> NSImage {
        guard let image = images[look] else {
            preconditionFailure("MenuBarMark renders every Look at startup")
        }
        return image
    }

    private static func template(hat: Bool) -> NSImage {
        let source = AgentMarks.silhouette(hat: hat)
            ?? Bundle.main.image(forResource: "menubar-icon")
            ?? NSImage(systemSymbolName: "shippingbox", accessibilityDescription: "Agent Duck")!
        let image = source.copy() as! NSImage
        let height: CGFloat = 18
        image.size = NSSize(width: height * (image.size.width / max(image.size.height, 1)),
                            height: height)
        image.isTemplate = true
        image.accessibilityDescription = "Agent Duck"
        return image
    }

    private static func render(_ look: Look) -> NSImage {
        let duck = look.mode == .agent ? hatDuck : plainDuck
        let mark = look.badge == .none ? duck : badged(duck, look.badge)
        let image = look.dimmed ? faded(mark) : mark
        image.accessibilityDescription = "Agent Duck"
        return image
    }

    /// The duck with a dot in the top-right corner. A template cannot hold a
    /// second color, so the duck is drawn in the label color (resolved for the
    /// menu bar's appearance on every draw) and the dot keeps its own color.
    private static func badged(_ base: NSImage, _ badge: Badge) -> NSImage {
        NSImage(size: base.size, flipped: false) { rect in
            NSColor.labelColor.setFill()
            rect.fill()
            base.draw(in: rect, from: .zero, operation: .destinationIn, fraction: 1)
            if let dot = badge.dotColor {
                let diameter: CGFloat = 6
                dot.setFill()
                NSBezierPath(ovalIn: NSRect(x: rect.maxX - diameter, y: rect.maxY - diameter,
                                            width: diameter, height: diameter)).fill()
            }
            return true
        }
    }

    /// The same mark at `dimmedOpacity`. Keeps the template flag, so a template
    /// stays a template and is still tinted by the system.
    private static func faded(_ image: NSImage) -> NSImage {
        let result = NSImage(size: image.size, flipped: false) { rect in
            image.draw(in: rect, from: .zero, operation: .sourceOver, fraction: dimmedOpacity)
            return true
        }
        result.isTemplate = image.isTemplate
        return result
    }
}
