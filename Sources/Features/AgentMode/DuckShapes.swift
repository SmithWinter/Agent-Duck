import SwiftUI

/// Geometry of the duck mark. Every shape is drawn in the 768 x 768 space of
/// plans/261106-2105-v170-ui-ux-redesign/design/logo-transform/icon-layered.svg; `DuckMark` scales that canvas as a
/// whole, so one layer list serves every size from 16 pt to 256 pt.
enum DuckGeometry {
    static let canvas: CGFloat = 768

    static let ink = Color(hex: 0x1D252A)
    static let shadow = Color(hex: 0x081014)
    static let tealSolid = Color(hex: 0x2CD5C4)
    /// The hatband: the dark stop of the teal gradient.
    static let hatband = Color(hex: 0x0C625B)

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
    /// The head apex: the hat's pivot for its drop, squash, tip and its 10 degree forward tilt.
    static let hatPivot = UnitPoint(x: 505 / canvas, y: 215 / canvas)
    static let brimPivot = UnitPoint(x: 507 / canvas, y: 215 / canvas)
    /// Tilt of the whole fedora. Positive turns it clockwise on screen, so the front (right) brim
    /// dips down — the spy look (Agent P style). Matches the +10 rotation in the menubar SVG.
    static let hatTilt: Double = 10
}

/// The path data of the mark, copied from icon-layered.svg. Only the absolute
/// M, L, Q, C and Z commands appear in it.
enum DuckPaths {
    static let body = SVGPath.path("M 575.8 326.7 L 643.0 326.7 C 673.2 326.7 691.7 348.6 688.4 377.1 C 683.3 405.7 658.1 425.0 617.8 425.0 L 552.3 425.0 C 574.1 467.0 588.4 517.4 588.4 572.0 C 588.4 639.2 542.2 681.2 458.2 681.2 L 197.8 681.2 C 147.4 681.2 112.1 639.2 109.6 588.8 C 105.4 530.0 101.2 475.4 101.2 458.6 C 101.2 439.3 118.0 429.2 134.8 441.8 C 164.2 462.8 218.8 496.4 269.2 500.6 C 319.6 504.8 357.4 475.4 382.6 429.2 C 407.8 387.2 424.6 341.0 424.6 294.8 C 424.6 245.0 455.0 198.0 500.2 198.0 C 545.0 198.0 582.0 250.0 582.0 285.0 C 582.0 305.0 578.0 320.0 575.8 326.7 Z M 354.0 630.8 L 461.6 630.8 Q 475.0 630.8 475.0 617.4 L 475.0 546.8 C 475.0 509.0 445.6 479.6 407.8 479.6 C 370.0 479.6 340.6 509.0 340.6 546.8 L 340.6 617.4 Q 340.6 630.8 354.0 630.8 Z")

    /// The fedora crown, before the hat's tilt. The dip in its top is the crease.
    static let crown = SVGPath.path("M 602 206 C 608 170 604 130 590 108 C 574 96 546 98 524 110 C 502 118 474 106 446 110 C 432 114 428 132 428 150 C 428 170 424 190 422 206 C 482 200 550 200 602 206 Z")

    static let band = SVGPath.path("M 604 182 C 552 176 476 178 424 184 L 422 206 C 482 200 550 200 602 206 Z")

    static let brim = SVGPath.path("M 682 202 C 686 192 674 188 658 192 C 610 198 552 204 502 206 C 440 208 380 210 332 222 C 316 226 316 242 332 242 C 382 238 442 230 502 228 C 562 226 622 222 664 216 C 678 214 684 210 682 202 Z")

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

/// The fedora crown.
struct DuckCrownShape: Shape {
    func path(in rect: CGRect) -> Path { DuckPaths.scaled(DuckPaths.crown, to: rect) }
}

/// The hatband.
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
