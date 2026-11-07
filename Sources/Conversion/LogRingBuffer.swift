import Foundation

/// A fixed-capacity line buffer. Once it is full, each append overwrites the oldest
/// line, so trimming costs the same no matter how long the log has grown.
struct LogRingBuffer {
    let capacity: Int
    private var storage: [String] = []
    /// The slot the next append overwrites, once the buffer is full.
    private var next = 0

    init(capacity: Int) {
        precondition(capacity > 0, "a log buffer needs room for at least one line")
        self.capacity = capacity
        storage.reserveCapacity(capacity)
    }

    var count: Int { storage.count }

    mutating func append(_ line: String) {
        if storage.count < capacity {
            storage.append(line)
        } else {
            storage[next] = line
            next = (next + 1) % capacity
        }
    }

    /// The lines, oldest first.
    var lines: [String] {
        guard storage.count == capacity, next != 0 else { return storage }
        return Array(storage[next...] + storage[..<next])
    }

    mutating func removeAll() {
        storage.removeAll(keepingCapacity: true)
        next = 0
    }
}
