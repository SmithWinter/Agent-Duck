import SwiftUI

/// A one-shot confetti burst for a delivered conversion.
///
/// ~40 small rectangles that shoot up from the card's centre, drift outward,
/// spin and fall with a little gravity, fading out over ~1.1 s. Every frame is
/// a pure function of `progress` (0...1), so the whole burst is transforms and
/// opacity — GPU only, no timers, no per-frame state. Callers advance
/// `progress` once with a linear animation and the burst plays itself out.
///
/// Reduce Motion: callers skip the burst entirely (see DeliveredCard).
struct ConfettiBurst: View {
    /// 0...1 progress of the burst.
    let progress: CGFloat
    let colors: [Color]

    var body: some View {
        GeometryReader { geo in
            let cx = geo.size.width / 2
            let cy = geo.size.height * 0.35
            ForEach(0..<40, id: \.self) { i in
                let h1 = Self.hash(i, salt: 1)
                let h2 = Self.hash(i, salt: 2)
                let h3 = Self.hash(i, salt: 3)
                let dx = (h1 - 0.5) * geo.size.width * 0.9
                let vy = -(120 + h2 * 180)
                let x = cx + dx * progress
                let y = cy + (vy + 300 * progress) * progress
                Rectangle()
                    .fill(colors[i % colors.count])
                    .frame(width: 5 + h3 * 4, height: 8 + h3 * 6)
                    .rotationEffect(.degrees(h1 * 720 * progress))
                    .position(x: x, y: y)
                    .opacity(progress < 0.7 ? 1 : max(0, 1 - (progress - 0.7) / 0.3))
            }
        }
    }

    /// Deterministic 0...1 hash so the burst is identical on every replay
    /// (testable) and needs no RNG state.
    static func hash(_ i: Int, salt: Int) -> Double {
        let x = sin(Double(i * 31 + salt) * 127.1) * 43758.5453
        return x - floor(x)
    }
}
