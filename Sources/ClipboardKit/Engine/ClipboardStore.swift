// SPDX-License-Identifier: GPL-3.0-or-later
import Combine
import CryptoKit
import Foundation
import OwlCore

/// Clipboard history, encrypted at rest.
/// Layout (dir 0700, files 0600): `index.bin` = sealed JSON `[ClipEntry]`, `blobs/<uuid>.bin` = sealed image bytes.
@MainActor
public final class ClipboardStore: ObservableObject {
    /// Newest first.
    @Published public private(set) var entries: [ClipEntry] = []

    public let directory: URL
    private let secure: SecureStore
    private let settings: ClipboardSettings
    private let now: () -> Date
    private var calendar: Calendar
    private var saveTask: Task<Void, Never>?
    private let log = Log.make("clipboard.store")

    var indexURL: URL { directory.appendingPathComponent("index.bin") }
    var badIndexURL: URL { directory.appendingPathComponent("index.bad") }
    var blobsDir: URL { directory.appendingPathComponent("blobs", isDirectory: true) }

    /// `directory` is created 0700. Loads the index; a corrupt or undecryptable one is moved aside to `index.bad`.
    /// Rotates the key when no index proves it (none yet, or the key does not open it).
    /// Throws (leaving files untouched) if the key itself is unavailable, e.g. Keychain access denied.
    public init(directory: URL, secure: SecureStore, settings: ClipboardSettings,
                calendar: Calendar = .current, now: @escaping () -> Date = Date.init) throws {
        self.directory = try PrivateFiles.ensurePrivate(directory)
        self.secure = secure
        self.settings = settings
        self.calendar = calendar
        self.now = now
        try PrivateFiles.ensurePrivate(blobsDir)
        try load()
    }

    // MARK: Query

    public func entry(id: UUID) -> ClipEntry? { entries.first { $0.id == id } }

    /// Matching entries grouped for the list: "Pinned" first, then by day ("Today", "Yesterday", ...).
    public func filtered(query: String, kind: ClipKind?) -> [(day: String, items: [ClipEntry])] {
        let hits = entries.filter { (kind == nil || $0.kind == kind) && $0.matches(query) }
        return Self.group(hits, now: now(), calendar: calendar)
    }

    nonisolated static func group(_ items: [ClipEntry], now: Date, calendar: Calendar) -> [(day: String, items: [ClipEntry])] {
        // One group per label (unique ids for the list), in first-seen order, even if copiedAt is not monotonic.
        var groups: [(day: String, items: [ClipEntry])] = []
        var index: [String: Int] = [:]
        let pinned = items.filter(\.pinned)
        if !pinned.isEmpty { groups.append((day: "Pinned", items: pinned)) }
        for item in items where !item.pinned {
            let label = dayLabel(item.copiedAt, now: now, calendar: calendar)
            if let i = index[label] {
                groups[i].items.append(item)
            } else {
                index[label] = groups.count
                groups.append((day: label, items: [item]))
            }
        }
        return groups
    }

    nonisolated static func dayLabel(_ date: Date, now: Date, calendar: Calendar) -> String {
        let start = calendar.startOfDay(for: now)
        let day = calendar.startOfDay(for: date)
        let days = calendar.dateComponents([.day], from: day, to: start).day ?? 0
        switch days {
        case ...0: return "Today"
        case 1: return "Yesterday"
        default:
            let f = DateFormatter()
            f.calendar = calendar
            f.timeZone = calendar.timeZone
            f.locale = Locale(identifier: "en_US_POSIX")
            f.dateFormat = days < 7 ? "EEEE" : (calendar.isDate(date, equalTo: now, toGranularity: .year) ? "d MMMM" : "d MMMM yyyy")
            return f.string(from: date)
        }
    }

    /// Decrypted image bytes for an `.image` entry.
    public func imageData(for entry: ClipEntry) -> Data? {
        guard let blobID = entry.blobID else { return nil }
        do {
            return try secure.read(from: blobURL(blobID))
        } catch {
            log.error("blob read failed: \(String(describing: error), privacy: .private)")
            return nil
        }
    }

    // MARK: Mutation

    /// Records a capture. A duplicate (same content hash) is promoted instead. Returns the resulting entry.
    @discardableResult
    public func add(_ content: CaptureContent, sourceBundleID: String?, sourceName: String?) -> ClipEntry? {
        var entry = ClipEntry(kind: .text, sourceBundleID: sourceBundleID, sourceName: sourceName, copiedAt: now())
        var blob: Data?
        switch content {
        case .text(let s):
            entry.kind = KindDetector.kind(forText: s)
            entry.text = s
            entry.charCount = s.count
            entry.byteCount = s.utf8.count
            entry.contentHash = CapturePolicy.contentHash(kind: entry.kind, payload: Data(s.utf8))
        case .files(let urls):
            entry.kind = .file
            entry.fileURLs = urls.map(\.absoluteString)
            entry.contentHash = CapturePolicy.contentHash(kind: .file, payload: Data(entry.fileURLs.joined(separator: "\n").utf8))
        case .image(let data):
            entry.kind = .image
            let size = CapturePolicy.pixelSize(of: data)
            entry.pixelWidth = size?.width
            entry.pixelHeight = size?.height
            entry.byteCount = data.count
            entry.contentHash = CapturePolicy.contentHash(kind: .image, payload: data)
            blob = data
        }
        if let existing = entries.first(where: { $0.contentHash == entry.contentHash }) {
            promote(id: existing.id)
            return self.entry(id: existing.id)
        }
        if let blob {
            let id = UUID()
            do {
                try secure.write(blob, to: blobURL(id))
            } catch {
                log.error("blob write failed: \(String(describing: error), privacy: .private)")
                return nil
            }
            entry.blobID = id
        }
        entries.insert(entry, at: 0)
        trim()
        scheduleSave()
        return entry
    }

    /// Moves an entry to the top and stamps it as copied now.
    public func promote(id: UUID) {
        guard let index = entries.firstIndex(where: { $0.id == id }) else { return }
        var entry = entries.remove(at: index)
        entry.copiedAt = now()
        entries.insert(entry, at: 0)
        scheduleSave()
    }

    public func setPinned(_ pinned: Bool, id: UUID) {
        guard let index = entries.firstIndex(where: { $0.id == id }) else { return }
        entries[index].pinned = pinned
        scheduleSave()
    }

    /// Replaces the text of a text, link or color entry; the kind is re-detected.
    public func updateText(id: UUID, text: String) {
        guard let index = entries.firstIndex(where: { $0.id == id }),
              entries[index].text != nil, !text.isEmpty, text.count <= CapturePolicy.maxTextChars else { return }
        let kind = KindDetector.kind(forText: text)
        entries[index].kind = kind
        entries[index].text = text
        entries[index].charCount = text.count
        entries[index].byteCount = text.utf8.count
        entries[index].contentHash = CapturePolicy.contentHash(kind: kind, payload: Data(text.utf8))
        scheduleSave()
    }

    public func delete(ids: Set<UUID>) {
        guard !ids.isEmpty else { return }
        let gone = entries.filter { ids.contains($0.id) }
        entries.removeAll { ids.contains($0.id) }
        removeBlobs(of: gone)
        scheduleSave()
    }

    /// Also removes moved-aside indexes and orphan blobs. Without pinned entries left, the key is rotated
    /// so any copy missed here (a backup, a leftover file) can no longer be opened.
    /// Returns false if that rotation failed (the entries are still deleted).
    @discardableResult
    public func deleteAll(keepPinned: Bool) -> Bool {
        var rotated = true
        delete(ids: Set(entries.filter { !(keepPinned && $0.pinned) }.map(\.id)))
        removeBadIndexes(olderThan: nil)
        removeOrphanBlobs()
        if entries.isEmpty {
            do {
                try secure.rotateKey()
            } catch {
                log.error("key rotation failed: \(String(describing: error), privacy: .private)")
                rotated = false
            }
        }
        flush()
        return rotated
    }

    /// Drops unpinned entries older than the retention window, then the oldest unpinned beyond `maxItems`.
    public func trim() {
        let cutoff = now().addingTimeInterval(-Double(settings.retentionDays) * 86_400)
        removeBadIndexes(olderThan: cutoff)
        var drop = Set(entries.filter { !$0.pinned && $0.copiedAt < cutoff }.map(\.id))
        var kept = entries.count - drop.count
        for entry in entries.reversed() where kept > settings.maxItems && !entry.pinned && !drop.contains(entry.id) {
            drop.insert(entry.id)
            kept -= 1
        }
        if !drop.isEmpty { delete(ids: drop) }
    }

    // MARK: Persistence

    /// Writes the index now. Call on quit.
    public func flush() {
        saveTask?.cancel()
        saveTask = nil
        do {
            try secure.write(JSONEncoder().encode(entries), to: indexURL)
        } catch {
            log.error("index save failed: \(String(describing: error), privacy: .private)")
        }
    }

    private func scheduleSave() {
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 500_000_000)
            guard !Task.isCancelled else { return }
            self?.flush()
        }
    }

    private func load() throws {
        let fm = FileManager.default
        if fm.fileExists(atPath: indexURL.path) {
            do {
                entries = try JSONDecoder().decode([ClipEntry].self, from: secure.read(from: indexURL))
            } catch let error as KeychainKeyError {
                throw error // No key is not corruption: never discard history for it.
            } catch {
                log.error("index unreadable, moved aside: \(String(describing: error), privacy: .private)")
                try? fm.moveItem(at: indexURL, to: freeBadIndexURL())
                entries = []
                // Wrong key: this Keychain item did not seal the history, so nothing shows it is Pocket Owl's.
                if error is CryptoKitError { try secure.rotateKey() }
                // The blobs may belong to the moved-aside index: keep them this session.
                trim()
                return
            }
            // Stored before the pixel bound existed: drawing them would stall the panel.
            delete(ids: Set(entries.filter {
                CapturePolicy.isOverPixelBound(width: $0.pixelWidth ?? 0, height: $0.pixelHeight ?? 0)
            }.map(\.id)))
        } else {
            // No history to prove the Keychain item was made by Pocket Owl (it may be planted): start fresh.
            try secure.rotateKey()
        }
        removeOrphanBlobs()
        trim()
    }

    /// `index.bad`, else the first free `index.bad.N`. Never overwrites an earlier bad index.
    private func freeBadIndexURL() -> URL {
        var url = badIndexURL
        var n = 0
        while FileManager.default.fileExists(atPath: url.path) {
            n += 1
            url = directory.appendingPathComponent("index.bad.\(n)")
        }
        return url
    }

    /// Moved-aside indexes are history too: they follow Clear History (`nil`) and retention (by mtime).
    private func removeBadIndexes(olderThan cutoff: Date?) {
        let fm = FileManager.default
        let names = (try? fm.contentsOfDirectory(atPath: directory.path)) ?? []
        for name in names where name == "index.bad" || name.hasPrefix("index.bad.") {
            let url = directory.appendingPathComponent(name)
            guard let attrs = try? fm.attributesOfItem(atPath: url.path), attrs[.type] as? FileAttributeType == .typeRegular
            else { continue }
            if let cutoff, let modified = attrs[.modificationDate] as? Date, modified >= cutoff { continue }
            try? fm.removeItem(at: url)
        }
    }

    private func blobURL(_ id: UUID) -> URL { blobsDir.appendingPathComponent("\(id.uuidString).bin") }

    private func removeBlobs(of gone: [ClipEntry]) {
        for blobID in gone.compactMap(\.blobID) {
            try? FileManager.default.removeItem(at: blobURL(blobID))
        }
    }

    private func removeOrphanBlobs() {
        let live = Set(entries.compactMap(\.blobID).map { "\($0.uuidString).bin" })
        let names = (try? FileManager.default.contentsOfDirectory(atPath: blobsDir.path)) ?? []
        for name in names where !live.contains(name) {
            try? FileManager.default.removeItem(at: blobsDir.appendingPathComponent(name))
        }
    }
}
