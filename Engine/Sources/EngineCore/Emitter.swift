import Foundation

/// Writes events to a sink, one JSON object per line, numbering them.
///
/// The sink is injected so a test can capture lines without a subprocess. In
/// production it is `FileHandle.standardOutput.write`, which is unbuffered —
/// `print` is not, and a 4 KB buffer would make the app's progress ring sit
/// still and then jump (§2).
public final class Emitter {
    public let version: Int
    private let sink: (String) -> Void
    private var seq = 0
    private var current: Phase?

    public init(version: Int, sink: @escaping (String) -> Void) {
        self.version = version
        self.sink = sink
    }

    /// The number of events written so far. `seq` on the wire is 1-based, so the
    /// next event carries `count + 1`.
    public var count: Int { seq }

    public func emit(_ event: Event) {
        // Advance the tracked phase before writing, so a `phase` event's own
        // envelope value and the tracked value agree.
        if case .phase(let phase, _) = event {
            current = phase
        }
        seq += 1
        sink(event.json(version: version, seq: seq, current: current).serialized())
    }
}
