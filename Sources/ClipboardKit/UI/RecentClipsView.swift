// SPDX-License-Identifier: GPL-3.0-or-later
// Compact clipboard rows for the Pocket Owl popover. Original Pocket Owl code, 2026.
import SwiftUI

extension ClipboardStore {
    /// Newest first, each entry once (pinned entries are not listed twice), at most `limit`.
    nonisolated static func recent(_ entries: [ClipEntry], limit: Int) -> [ClipEntry] {
        var seen = Set<UUID>()
        return Array(entries.sorted { $0.copiedAt > $1.copiedAt }
            .filter { seen.insert($0.id).inserted }
            .prefix(max(0, limit)))
    }
}

struct RecentClipsView: View {
    @ObservedObject var store: ClipboardStore
    let limit: Int
    let pick: (ClipEntry) -> Void

    private static let relative: RelativeDateTimeFormatter = {
        let f = RelativeDateTimeFormatter()
        f.unitsStyle = .abbreviated
        return f
    }()

    var body: some View {
        let items = ClipboardStore.recent(store.entries, limit: limit)
        if items.isEmpty {
            RecentClipsUnavailable(message: "Nothing copied yet")
        } else {
            TimelineView(.periodic(from: .now, by: 30)) { context in
                VStack(spacing: 0) {
                    ForEach(items) { entry in
                        Button { pick(entry) } label: {
                            HStack(spacing: 8) {
                                Image(systemName: entry.kind.symbol)
                                    .font(.system(size: 11))
                                    .foregroundStyle(.secondary)
                                    .frame(width: 16)
                                Text(entry.title.isEmpty ? entry.kind.displayName : entry.title)
                                    .font(.system(size: 12))
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                                Spacer(minLength: 6)
                                Text(Self.relative.localizedString(for: entry.copiedAt, relativeTo: context.date))
                                    .font(.system(size: 10))
                                    .monospacedDigit()
                                    .foregroundStyle(.tertiary)
                            }
                            .frame(height: 26)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help("Copy")
                    }
                }
            }
        }
    }
}

struct RecentClipsUnavailable: View {
    let message: String

    var body: some View {
        Text(message)
            .font(.system(size: 11))
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, minHeight: 26, alignment: .leading)
    }
}
