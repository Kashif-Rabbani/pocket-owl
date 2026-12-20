// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

/// "Paste Sequentially": each `next()` returns the next older entry of a snapshot taken at the
/// first call. The snapshot resets after `timeout` seconds without a call.
@MainActor
public final class PasteSequence {
    public var timeout: TimeInterval
    private let source: @MainActor () -> [ClipEntry]
    private let now: () -> Date
    private var queue: [UUID] = []
    private var cursor = 0
    private var lastUse: Date?

    /// `source` gives the current entries, newest first.
    public init(timeout: TimeInterval = 60, now: @escaping () -> Date = Date.init,
                source: @escaping @MainActor () -> [ClipEntry]) {
        self.timeout = timeout
        self.now = now
        self.source = source
    }

    public convenience init(store: ClipboardStore, timeout: TimeInterval = 60) {
        self.init(timeout: timeout) { [weak store] in store?.entries ?? [] }
    }

    /// Queues specific entries (in the given order) as the next sequence.
    public func load(_ entries: [ClipEntry]) {
        queue = entries.map(\.id)
        cursor = 0
        lastUse = now()
    }

    public func reset() {
        queue = []
        cursor = 0
        lastUse = nil
    }

    public func next() -> ClipEntry? {
        let t = now()
        if let lastUse, t.timeIntervalSince(lastUse) > timeout { reset() }
        let current = source()
        if lastUse == nil || queue.isEmpty {
            queue = current.map(\.id)
            cursor = 0
        }
        lastUse = t
        // Skip entries deleted since the snapshot.
        while cursor < queue.count {
            let id = queue[cursor]
            cursor += 1
            if let entry = current.first(where: { $0.id == id }) { return entry }
        }
        return nil
    }
}
