import SwiftUI

/// Geometry of the duck mark. Every shape is drawn in the 768 x 768 space of
/// design/logo-transform/icon-layered.svg; `DuckMark` scales that canvas as a
/// whole, so one layer list serves every size from 16 pt to 256 pt.
enum DuckGeometry {
    static let canvas: CGFloat = 768

    static let ink = Color(hex: 0x1D252A)
    static let shadow = Color(hex: 0x081014)
    static let tealSolid = Color(hex: 0x2CD5C4)

    /// The body and hat fill, with the SVG's three teal stops.
    static let teal = LinearGradient(
        stops: [
            .init(color: Color(hex: 0x2CD5C4), location: 0),
            .init(color: Color(hex: 0x16A094), location: 0.5),
            .init(color: Color(hex: 0x0C625B), location: 1),
        ],
        startPoint: UnitPoint(x: 0.15, y: 0.05),
        endPoint: UnitPoint(x: 0.85, y: 0.95))

    /// Transform origins from the SVG layer table, as fractions of the canvas.
    static let bodyPivot = UnitPoint(x: 395 / canvas, y: 681 / canvas)
    static let eyePivot = UnitPoint(x: 500.2 / canvas, y: 294 / canvas)
    static let hatPivot = UnitPoint(x: 500 / canvas, y: 225 / canvas)
    static let brimPivot = UnitPoint(x: 500 / canvas, y: 224 / canvas)
}

/// The path data of the mark, copied from icon-layered.svg. Only the absolute
/// M, L, Q, C and Z commands appear in it.
enum DuckPaths {
    static let body = SVGPath.path("M 575.8 326.7 L 643.0 326.7 C 673.2 326.7 691.7 348.6 688.4 377.1 C 683.3 405.7 658.1 425.0 617.8 425.0 L 552.3 425.0 C 574.1 467.0 588.4 517.4 588.4 572.0 C 588.4 639.2 542.2 681.2 458.2 681.2 L 197.8 681.2 C 147.4 681.2 112.1 639.2 109.6 588.8 C 105.4 530.0 101.2 475.4 101.2 458.6 C 101.2 439.3 118.0 429.2 134.8 441.8 C 164.2 462.8 218.8 496.4 269.2 500.6 C 319.6 504.8 357.4 475.4 382.6 429.2 C 407.8 387.2 424.6 341.0 424.6 294.8 C 424.6 245.0 455.0 198.0 500.2 198.0 C 545.0 198.0 582.0 250.0 582.0 285.0 C 582.0 305.0 578.0 320.0 575.8 326.7 Z M 354.0 630.8 L 461.6 630.8 Q 475.0 630.8 475.0 617.4 L 475.0 546.8 C 475.0 509.0 445.6 479.6 407.8 479.6 C 370.0 479.6 340.6 509.0 340.6 546.8 L 340.6 617.4 Q 340.6 630.8 354.0 630.8 Z")

    static let crown = SVGPath.path("M 424.0 176.0 C 434.0 144.0 450.0 106.0 474.0 98.0 C 494.0 92.0 514.0 114.0 536.0 114.0 C 552.0 114.0 568.0 102.0 584.0 118.0 C 596.0 134.0 604.0 166.0 600.0 194.0 C 538.0 186.0 475.0 186.0 424.0 176.0 Z")

    static let band = SVGPath.path("M 424.0 176.0 C 475.0 186.0 538.0 186.0 600.0 194.0 L 602.0 214.0 C 538.0 212.0 475.0 206.0 422.0 196.0 Z")

    static let brim = SVGPath.path("M 326.0 214.0 C 310.0 190.0 328.0 178.0 352.0 178.0 C 380.0 178.0 406.0 186.0 428.0 192.0 L 422.0 196.0 C 475.0 206.0 538.0 212.0 602.0 214.0 L 662.0 214.0 C 684.0 220.0 690.0 236.0 678.0 248.0 C 662.0 260.0 640.0 256.0 612.0 248.0 C 552.0 232.0 482.0 224.0 405.0 224.0 C 365.0 224.0 334.0 224.0 326.0 214.0 Z")

    static let slyEye = SVGPath.path("M 473.0 292.0 C 485.0 288.0 515.0 292.0 528.0 297.0 C 522.0 312.0 495.0 316.0 473.0 292.0 Z")

    /// Scales a path from the 768 canvas to `rect`, which is a square.
    static func scaled(_ path: Path, to rect: CGRect) -> Path {
        let s = rect.width / DuckGeometry.canvas
        return path.applying(CGAffineTransform(a: s, b: 0, c: 0, d: s, tx: rect.minX, ty: rect.minY))
    }
}

/// Body with the arch doorway cut out (even-odd).
struct DuckBodyShape: Shape {
    func path(in rect: CGRect) -> Path { DuckPaths.scaled(DuckPaths.body, to: rect) }
}

/// The round standard-mode eye, r 28.6 at (500.2, 294).
struct DuckEyeShape: Shape {
    func path(in rect: CGRect) -> Path {
        DuckPaths.scaled(Path(ellipseIn: CGRect(x: 471.6, y: 265.4, width: 57.2, height: 57.2)), to: rect)
    }
}

/// The narrowed agent-mode eye.
struct DuckSlyEyeShape: Shape {
    func path(in rect: CGRect) -> Path { DuckPaths.scaled(DuckPaths.slyEye, to: rect) }
}

/// The creased fedora crown.
struct DuckCrownShape: Shape {
    func path(in rect: CGRect) -> Path { DuckPaths.scaled(DuckPaths.crown, to: rect) }
}

/// The charcoal ribbon band.
struct DuckBandShape: Shape {
    func path(in rect: CGRect) -> Path { DuckPaths.scaled(DuckPaths.band, to: rect) }
}

/// The fedora brim.
struct DuckBrimShape: Shape {
    func path(in rect: CGRect) -> Path { DuckPaths.scaled(DuckPaths.brim, to: rect) }
}

/// The dashed shockwave ring, r 140 around (500, 225).
struct DuckRingShape: Shape {
    func path(in rect: CGRect) -> Path {
        DuckPaths.scaled(Path(ellipseIn: CGRect(x: 360, y: 85, width: 280, height: 280)), to: rect)
    }
}

/// Parses the absolute M, L, Q, C and Z commands of an SVG path string.
enum SVGPath {
    private enum Token {
        case command(Character)
        case number(CGFloat)
    }

    static func path(_ data: String) -> Path {
        var tokens: [Token] = []
        var buffer = ""
        func flush() {
            if let value = Double(buffer) { tokens.append(.number(CGFloat(value))) }
            buffer = ""
        }
        for character in data {
            if character.isLetter {
                flush()
                tokens.append(.command(character))
            } else if character == "-" {
                flush()
                buffer = "-"
            } else if character.isNumber || character == "." {
                buffer.append(character)
            } else {
                flush()
            }
        }
        flush()

        var path = Path()
        var index = 0
        var command: Character = "M"

        func number() -> CGFloat? {
            guard index < tokens.count, case .number(let value) = tokens[index] else { return nil }
            index += 1
            return value
        }
        func point() -> CGPoint? {
            guard let x = number(), let y = number() else { return nil }
            return CGPoint(x: x, y: y)
        }

        while index < tokens.count {
            if case .command(let letter) = tokens[index] {
                index += 1
                if letter == "Z" || letter == "z" {
                    path.closeSubpath()
                } else {
                    command = letter
                }
                continue
            }
            switch command {
            case "M":
                guard let p = point() else { return path }
                path.move(to: p)
                command = "L"
            case "L":
                guard let p = point() else { return path }
                path.addLine(to: p)
            case "Q":
                guard let c = point(), let p = point() else { return path }
                path.addQuadCurve(to: p, control: c)
            case "C":
                guard let c1 = point(), let c2 = point(), let p = point() else { return path }
                path.addCurve(to: p, control1: c1, control2: c2)
            default:
                return path
            }
        }
        return path
    }
}
