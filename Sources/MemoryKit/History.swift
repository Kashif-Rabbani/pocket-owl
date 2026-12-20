// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

/// Fixed-size in-memory ring buffer. Never written to disk.
public struct History<Element>: Sendable where Element: Sendable {
    public let capacity: Int
    private var storage: [Element] = []
    private var head = 0

    public init(capacity: Int = 120) {
        precondition(capacity > 0)
        self.capacity = capacity
        storage.reserveCapacity(capacity)
    }

    public mutating func append(_ value: Element) {
        if storage.count < capacity {
            storage.append(value)
        } else {
            storage[head] = value
            head = (head + 1) % capacity
        }
    }

    /// Oldest first.
    public var values: [Element] { Array(storage[head...] + storage[..<head]) }
    public var count: Int { storage.count }
}
