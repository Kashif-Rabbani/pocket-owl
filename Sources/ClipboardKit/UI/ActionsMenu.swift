// SPDX-License-Identifier: GPL-3.0-or-later
import AppKit
import Carbon.HIToolbox
import SwiftUI

/// Panel actions with their fixed shortcuts (PLAN F6). Not built: AI chat, snippets, quicklinks.
enum ClipAction: String, CaseIterable, Identifiable {
    case paste, copy, pasteKeepOpen, openInBrowser, share, edit, pin, delete, deleteEntries, deleteAll

    var id: String { rawValue }

    var keyCode: Int {
        switch self {
        case .paste, .copy, .pasteKeepOpen: kVK_Return
        case .openInBrowser: kVK_ANSI_O
        case .share, .edit: kVK_ANSI_E
        case .pin: kVK_ANSI_P
        case .delete, .deleteEntries, .deleteAll: kVK_ANSI_X
        }
    }

    var modifiers: NSEvent.ModifierFlags {
        switch self {
        case .paste: []
        case .copy, .openInBrowser, .edit: [.command]
        case .pasteKeepOpen: [.option]
        case .share, .pin, .deleteEntries: [.shift, .command]
        case .delete: [.control]
        case .deleteAll: [.control, .shift]
        }
    }

    /// Keycap glyphs in display order, e.g. ["⇧", "⌘", "E"].
    var keyGlyphs: [String] {
        var g: [String] = []
        if modifiers.contains(.control) { g.append("⌃") }
        if modifiers.contains(.option) { g.append("⌥") }
        if modifiers.contains(.shift) { g.append("⇧") }
        if modifiers.contains(.command) { g.append("⌘") }
        switch keyCode {
        case kVK_Return: g.append("↵")
        case kVK_ANSI_O: g.append("O")
        case kVK_ANSI_E: g.append("E")
        case kVK_ANSI_P: g.append("P")
        default: g.append("X")
        }
        return g
    }

    var isDestructive: Bool { [.delete, .deleteEntries, .deleteAll].contains(self) }

    /// Rows separated by dividers: paste/copy, entry actions, deletion.
    var section: Int {
        switch self {
        case .paste, .copy, .pasteKeepOpen: 0
        case .openInBrowser, .share, .edit, .pin: 1
        case .delete, .deleteEntries, .deleteAll: 2
        }
    }

    var symbol: String {
        switch self {
        case .paste, .pasteKeepOpen: "arrow.down.doc"
        case .copy: "doc.on.clipboard"
        case .openInBrowser: "globe"
        case .share: "square.and.arrow.up"
        case .edit: "pencil"
        case .pin: "pin"
        case .delete, .deleteEntries, .deleteAll: "trash"
        }
    }

    func title(for entry: ClipEntry?, appName: String) -> String {
        switch self {
        case .paste: "Paste to \(appName)"
        case .copy: "Copy to Clipboard"
        case .pasteKeepOpen: "Paste and Keep Window Open"
        case .openInBrowser: "Open in Browser"
        case .share: "Share…"
        case .edit: "Edit Content"
        case .pin: entry?.pinned == true ? "Unpin Entry" : "Pin Entry"
        case .delete: "Delete Entry"
        case .deleteEntries: "Delete Entries…"
        case .deleteAll: "Delete All Entries"
        }
    }

    /// Actions offered while several entries are selected.
    static let multiActions: [ClipAction] = [.paste, .copy, .pasteKeepOpen, .pin, .delete]

    func title(for entries: [ClipEntry], appName: String) -> String {
        let n = entries.count
        switch self {
        case .paste: return "Paste \(n) Items to \(appName)"
        case .copy: return "Copy \(n) Items"
        case .pasteKeepOpen: return "Paste \(n) Items and Keep Window Open"
        case .pin: return entries.allSatisfy(\.pinned) ? "Unpin \(n) Entries" : "Pin \(n) Entries"
        case .delete: return "Delete \(n) Entries…"
        default: return title(for: entries.first, appName: appName)
        }
    }

    /// Actions offered for the selection. With no selection only bulk deletion remains.
    static func available(for entry: ClipEntry?) -> [ClipAction] {
        guard let entry else { return [.deleteEntries, .deleteAll] }
        return allCases.filter { action in
            switch action {
            case .openInBrowser: KindDetector.browserURL(for: entry) != nil
            case .edit: entry.text != nil
            default: true
            }
        }
    }

    /// The action bound to a key press, if any.
    static func matching(keyCode: Int, modifiers: NSEvent.ModifierFlags) -> ClipAction? {
        let mods = modifiers.intersection([.control, .option, .shift, .command])
        let code = keyCode == kVK_ANSI_KeypadEnter ? kVK_Return : keyCode
        return allCases.first { $0.keyCode == code && $0.modifiers == mods }
    }
}

/// "Delete Entries…" ranges. Pinned entries are never included.
enum DeleteRange: Int, CaseIterable, Identifiable {
    case fiveMinutes = 300, hour = 3600, day = 86_400, week = 604_800

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .fiveMinutes: "Last 5 Minutes"
        case .hour: "Last Hour"
        case .day: "Last 24 Hours"
        case .week: "Last 7 Days"
        }
    }

    func ids(in entries: [ClipEntry], now: Date) -> Set<UUID> {
        let cutoff = now.addingTimeInterval(-TimeInterval(rawValue))
        return Set(entries.filter { !$0.pinned && $0.copiedAt >= cutoff }.map(\.id))
    }
}

/// Type dropdown options, in the screenshot order.
enum TypeFilter: String, CaseIterable, Identifiable {
    case all, text, image, file, link, color

    var id: String { rawValue }

    var kind: ClipKind? {
        switch self {
        case .all: nil
        case .text: .text
        case .image: .image
        case .file: .file
        case .link: .link
        case .color: .color
        }
    }

    var title: String {
        switch self {
        case .all: "All Types"
        case .text: "Text Only"
        case .image: "Images Only"
        case .file: "Files Only"
        case .link: "Links Only"
        case .color: "Colors Only"
        }
    }
}

// MARK: Views

struct Keycaps: View {
    let glyphs: [String]

    var body: some View {
        HStack(spacing: 3) {
            ForEach(Array(glyphs.enumerated()), id: \.offset) { _, glyph in
                Text(glyph)
                    .font(.system(size: 11, weight: .medium))
                    .frame(minWidth: 20, minHeight: 20)
                    .padding(.horizontal, glyph.count > 1 ? 4 : 0)
                    .background(RoundedRectangle(cornerRadius: 4).fill(Color.white.opacity(0.1)))
                    .foregroundStyle(.secondary)
            }
        }
    }
}

/// Floating list for ⌘K, with its own search field at the bottom.
struct ActionsMenuView: View {
    @ObservedObject var model: PanelModel
    var searchFocus: FocusState<PanelModel.Focus?>.Binding

    var body: some View {
        let rows = model.menuRows
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                            if index > 0, row.section != rows[index - 1].section {
                                Divider().padding(.vertical, 4)
                            }
                            MenuRowView(row: row, selected: index == model.menuIndex)
                                .id(row.id)
                                .onTapGesture { model.menuIndex = index; model.activateMenuRow() }
                        }
                        if rows.isEmpty {
                            Text("No matching actions").foregroundStyle(.secondary).padding(12)
                        }
                    }
                    .padding(6)
                }
                .frame(maxHeight: 230)
                .onChange(of: model.menuIndex) { _, new in
                    if rows.indices.contains(new) { proxy.scrollTo(rows[new].id) }
                }
            }
            Divider()
            TextField("Search...", text: $model.menuQuery)
                .textFieldStyle(.plain)
                .font(.system(size: 13))
                .padding(.horizontal, 14)
                .frame(height: 40)
                .focused(searchFocus, equals: .menuSearch)
        }
        .frame(width: 350)
        .background(VisualEffect(material: .menu))
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.white.opacity(0.12)))
        .shadow(color: .black.opacity(0.4), radius: 16, y: 6)
    }
}

struct MenuRow: Identifiable {
    let id: String
    let title: String
    let symbol: String
    var icon: NSImage?
    let glyphs: [String]
    let destructive: Bool
    let section: Int
}

struct MenuRowView: View {
    let row: MenuRow
    let selected: Bool

    var body: some View {
        HStack(spacing: 10) {
            Group {
                if let icon = row.icon {
                    Image(nsImage: icon).resizable()
                } else {
                    Image(systemName: row.symbol)
                }
            }
            .frame(width: 16, height: 16)
            Text(row.title).lineLimit(1)
            Spacer()
            Keycaps(glyphs: row.glyphs)
        }
        .font(.system(size: 13))
        .foregroundStyle(row.destructive ? Color.red : Color.primary)
        .padding(.horizontal, 10)
        .frame(height: 36)
        .background(RoundedRectangle(cornerRadius: 6).fill(selected ? Color.white.opacity(0.1) : .clear))
        .contentShape(Rectangle())
    }
}

/// Searchable type dropdown (screenshot 11).
struct TypeMenuView: View {
    @ObservedObject var model: PanelModel
    var searchFocus: FocusState<PanelModel.Focus?>.Binding

    var body: some View {
        let options = model.typeOptions
        VStack(alignment: .leading, spacing: 0) {
            TextField("Search...", text: $model.typeQuery)
                .textFieldStyle(.plain)
                .padding(.horizontal, 12)
                .frame(height: 36)
                .focused(searchFocus, equals: .typeSearch)
            Divider()
            VStack(spacing: 0) {
                ForEach(Array(options.enumerated()), id: \.element.id) { index, option in
                    if index > 0, options[index - 1] == .all {
                        Divider().padding(.vertical, 4)
                    }
                    HStack {
                        Text(option.title)
                        Spacer()
                        if option == model.typeFilter { Image(systemName: "checkmark").font(.system(size: 11)) }
                    }
                    .font(.system(size: 13))
                    .padding(.horizontal, 10)
                    .frame(height: 30)
                    .background(RoundedRectangle(cornerRadius: 6).fill(index == model.menuIndex ? Color.white.opacity(0.1) : .clear))
                    .contentShape(Rectangle())
                    .onTapGesture { model.chooseType(option) }
                }
            }
            .padding(6)
        }
        .frame(width: 200)
        .background(VisualEffect(material: .menu))
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.white.opacity(0.12)))
        .shadow(color: .black.opacity(0.4), radius: 16, y: 6)
    }
}

struct VisualEffect: NSViewRepresentable {
    var material: NSVisualEffectView.Material = .hudWindow

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = .behindWindow
        view.state = .active
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {
        view.material = material
    }
}
