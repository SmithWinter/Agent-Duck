import Foundation

/// WCAG 2.x contrast math on sRGB `0xRRGGBB` values. Pure functions, so the
/// palette can be checked without rendering a view.
enum Contrast {
    /// WCAG relative luminance of an opaque `0xRRGGBB` value, from 0 to 1.
    static func relativeLuminance(_ hex: UInt) -> Double {
        func linear(_ shift: UInt) -> Double {
            let value = Double((hex >> shift) & 0xFF) / 255
            return value <= 0.03928 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(16) + 0.7152 * linear(8) + 0.0722 * linear(0)
    }

    /// WCAG contrast ratio between two opaque colours, from 1 to 21.
    static func ratio(_ first: UInt, _ second: UInt) -> Double {
        let a = relativeLuminance(first)
        let b = relativeLuminance(second)
        return (max(a, b) + 0.05) / (min(a, b) + 0.05)
    }

    /// The colour `foreground` at `alpha` over an opaque `background`, blended
    /// per sRGB channel the way SwiftUI composites `.opacity`.
    static func blend(_ foreground: UInt, over background: UInt, alpha: Double) -> UInt {
        func channel(_ shift: UInt) -> UInt {
            let fg = Double((foreground >> shift) & 0xFF)
            let bg = Double((background >> shift) & 0xFF)
            return UInt((alpha * fg + (1 - alpha) * bg).rounded())
        }
        return (channel(16) << 16) | (channel(8) << 8) | channel(0)
    }
}
