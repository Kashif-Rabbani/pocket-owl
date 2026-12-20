// SPDX-License-Identifier: GPL-3.0-or-later
import AppKit
import SwiftUI

/// Panel layout: filter field + type dropdown, day-grouped list, preview + Information, bottom bar.
struct PanelView: View {
    @ObservedObject var model: PanelModel
    @FocusState private var focus: PanelModel.Focus?

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            HStack(spacing: 0) {
                EntryList(model: model)
                    .frame(width: 285)
                Divider()
                if model.isMulti {
                    MultiPreview(model: model)
                } else {
                    PreviewPane(model: model, entry: model.selected)
                }
            }
            Divider()
            BottomBar(model: model)
        }
        .overlay(alignment: .topTrailing) {
            if model.overlay == .types {
                TypeMenuView(model: model, searchFocus: $focus)
                    .padding(.top, 50)
                    .padding(.trailing, 12)
            }
        }
        .overlay(alignment: .bottomTrailing) {
            if model.overlay == .actions || model.overlay == .deleteRange {
                ActionsMenuView(model: model, searchFocus: $focus)
                    .padding(.bottom, 46)
                    .padding(.trailing, 8)
            }
        }
        .overlay {
            if model.overlay == .edit {
                EditSheet(model: model, focus: $focus)
            }
        }
        .background(VisualEffect(material: .hudWindow))
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.white.opacity(0.12)))
        .environment(\.colorScheme, .dark)
        .onAppear { focus = model.focus }
        .onChange(of: model.focus) { _, new in focus = new }
        .onChange(of: focus) { _, new in if new != nil, new != model.focus { model.focus = new } }
    }

    private var header: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
                .font(.system(size: 15))
            TextField("Type to filter entries...", text: $model.query)
                .textFieldStyle(.plain)
                .font(.system(size: 17))
                .focused($focus, equals: .filter)
            Button {
                if model.overlay == .types { model.dismissOverlay() } else { model.openTypes() }
            } label: {
                HStack {
                    Text(model.typeFilter.title)
                    Spacer()
                    Image(systemName: model.overlay == .types ? "chevron.up" : "chevron.down")
                        .font(.system(size: 10, weight: .semibold))
                }
                .font(.system(size: 13))
                .padding(.horizontal, 10)
                .frame(width: 190, height: 30)
                .background(RoundedRectangle(cornerRadius: 7).fill(Color.white.opacity(0.05)))
                .overlay(RoundedRectangle(cornerRadius: 7).stroke(Color.white.opacity(0.15)))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 16)
        .frame(height: 56)
    }
}

// MARK: List

struct EntryList: View {
    @ObservedObject var model: PanelModel

    var body: some View {
        let groups = model.groups
        let selectedID = model.selected?.id
        let marked = model.isMulti ? model.marked : []
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 2) {
                    ForEach(groups, id: \.day) { group in
                        Text(group.day)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 10)
                            .padding(.top, 10)
                            .padding(.bottom, 4)
                        ForEach(group.items) { entry in
                            EntryRow(model: model, entry: entry, selected: entry.id == selectedID,
                                     marked: marked.contains(entry.id))
                                .id(entry.id)
                                .onTapGesture(count: 2) {
                                    guard NSEvent.modifierFlags.intersection([.command, .shift]).isEmpty else { return }
                                    model.click(entry.id, modifiers: [])
                                    model.perform(.paste)
                                }
                                .onTapGesture { model.click(entry.id, modifiers: NSEvent.modifierFlags) }
                        }
                    }
                    if groups.isEmpty {
                        Text(model.store.entries.isEmpty ? "Copied items appear here." : "No matching entries")
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity)
                            .padding(.top, 40)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.bottom, 8)
            }
            .onChange(of: model.selectedID) { _, id in
                if let id { proxy.scrollTo(id) }
            }
        }
    }
}

struct EntryRow: View {
    let model: PanelModel
    let entry: ClipEntry
    let selected: Bool
    var marked = false

    var body: some View {
        HStack(spacing: 10) {
            if marked {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 13))
                    .foregroundStyle(Color.accentColor)
            }
            EntryIcon(model: model, entry: entry)
                .frame(width: 22, height: 22)
            Text(entry.title.isEmpty ? " " : entry.title)
                .font(.system(size: 13, weight: .medium))
                .lineLimit(1)
                .truncationMode(.tail)
            Spacer(minLength: 0)
            if entry.pinned {
                Image(systemName: "pin.fill").font(.system(size: 10)).foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 10)
        .frame(height: 38)
        .background(RoundedRectangle(cornerRadius: 8)
            .fill(marked ? Color.accentColor.opacity(0.28) : selected ? Color.white.opacity(0.1) : .clear))
        .contentShape(Rectangle())
        .accessibilityAddTraits(marked || selected ? .isSelected : [])
    }
}

struct EntryIcon: View {
    let model: PanelModel
    let entry: ClipEntry

    var body: some View {
        switch entry.kind {
        case .image:
            if let image = model.image(for: entry, maxPixel: 64) {
                Image(nsImage: image).resizable().aspectRatio(contentMode: .fill)
                    .frame(width: 22, height: 22).clipShape(RoundedRectangle(cornerRadius: 3))
            } else {
                Image(systemName: "photo")
            }
        case .link:
            Image(systemName: "link").font(.system(size: 15))
        case .text:
            Image(systemName: "doc.plaintext").font(.system(size: 15))
        case .color:
            Circle().fill(Color(nsColor: entry.nsColor ?? .clear))
                .overlay(Circle().stroke(Color.white.opacity(0.3)))
                .frame(width: 16, height: 16)
        case .file:
            if let url = entry.files.first {
                Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable()
            } else {
                Image(systemName: "doc")
            }
        }
    }
}

extension ClipEntry {
    var nsColor: NSColor? {
        guard kind == .color, let c = text.flatMap(ColorParser.parse) else { return nil }
        return NSColor(srgbRed: c.red, green: c.green, blue: c.blue, alpha: c.alpha)
    }
}

// MARK: Preview

struct PreviewPane: View {
    @ObservedObject var model: PanelModel
    let entry: ClipEntry?

    var body: some View {
        VStack(spacing: 0) {
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            Divider()
            if let entry {
                InfoPane(entry: entry)
            }
        }
    }

    @ViewBuilder private var content: some View {
        if let entry {
            switch entry.kind {
            case .image:
                if let image = model.image(for: entry, maxPixel: 1024) {
                    Image(nsImage: image).resizable().aspectRatio(contentMode: .fit)
                        .frame(maxWidth: .infinity, maxHeight: .infinity).padding(12)
                } else {
                    placeholder("Image unavailable")
                }
            case .color:
                VStack(alignment: .leading, spacing: 12) {
                    RoundedRectangle(cornerRadius: 8).fill(Color(nsColor: entry.nsColor ?? .clear))
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.white.opacity(0.2)))
                        .frame(height: 90)
                    monospaced(entry.text ?? "")
                }
                .padding(16)
            case .file:
                ScrollView {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(entry.files, id: \.self) { url in
                            HStack(spacing: 8) {
                                Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable().frame(width: 32, height: 32)
                                monospaced(url.path)
                            }
                        }
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            case .text, .link:
                ScrollView {
                    // Cap what is laid out; the full text is still pasted.
                    monospaced(String((entry.text ?? "").prefix(20_000)))
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        } else {
            placeholder("No entry selected")
        }
    }

    private func monospaced(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 12, design: .monospaced))
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func placeholder(_ text: String) -> some View {
        Text(text).foregroundStyle(.secondary).frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Shown instead of the preview while several entries are selected.
struct MultiPreview: View {
    @ObservedObject var model: PanelModel

    var body: some View {
        let entries = model.markedEntries
        VStack(alignment: .leading, spacing: 12) {
            Text("\(entries.count) items selected").font(.system(size: 15, weight: .semibold))
            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(entries) { entry in
                        HStack(spacing: 8) {
                            EntryIcon(model: model, entry: entry).frame(width: 18, height: 18)
                            Text(entry.title.isEmpty ? " " : entry.title)
                                .font(.system(size: 12))
                                .lineLimit(1)
                                .truncationMode(.tail)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            Divider()
            VStack(alignment: .leading, spacing: 6) {
                hint("Paste all", ["↵"])
                hint("Copy all", ["⌘", "C"])
                hint("Pin or unpin", ["⇧", "⌘", "P"])
                hint("Delete", ["⌘", "⌫"])
                hint("Clear selection", ["esc"])
            }
            Text(entries.allSatisfy { $0.text != nil && $0.kind != .file }
                 ? "Text is joined, one entry per line."
                 : "Each entry goes on the clipboard as its own item.")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func hint(_ title: String, _ glyphs: [String]) -> some View {
        HStack {
            Text(title).font(.system(size: 12)).foregroundStyle(.secondary)
            Spacer()
            Keycaps(glyphs: glyphs)
        }
    }
}

struct InfoPane: View {
    let entry: ClipEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Information")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.secondary)
                .padding(.vertical, 8)
            ForEach(Array(InfoPane.rows(for: entry).enumerated()), id: \.offset) { index, row in
                if index > 0 { Divider() }
                HStack {
                    Text(row.label).foregroundStyle(.secondary)
                    Spacer()
                    if row.label == "Source", let icon = AppIcons.icon(bundleID: entry.sourceBundleID) {
                        Image(nsImage: icon).resizable().frame(width: 16, height: 16)
                    }
                    Text(row.value).lineLimit(1).truncationMode(.middle)
                }
                .font(.system(size: 13))
                .frame(height: 28)
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 6)
    }

    static func rows(for entry: ClipEntry, now: Date = Date(), calendar: Calendar = .current) -> [(label: String, value: String)] {
        var rows: [(label: String, value: String)] = [
            ("Source", entry.sourceName ?? "Unknown"),
            ("Content type", entry.kind.displayName),
        ]
        switch entry.kind {
        case .image:
            if let w = entry.pixelWidth, let h = entry.pixelHeight { rows.append(("Dimensions", "\(w)×\(h)")) }
            rows.append(("Image size", ByteCountFormatter.string(fromByteCount: Int64(entry.byteCount), countStyle: .file)))
        case .file:
            rows.append(entry.files.count == 1 ? ("Path", entry.files[0].path) : ("Files", "\(entry.files.count)"))
        case .text, .link, .color:
            rows.append(("Characters", "\(entry.charCount)"))
        }
        let day = ClipboardStore.dayLabel(entry.copiedAt, now: now, calendar: calendar)
        let time = DateFormatter.localizedString(from: entry.copiedAt, dateStyle: .none, timeStyle: .medium)
        rows.append(("Copied", "\(day) at \(time)"))
        return rows
    }
}

@MainActor
enum AppIcons {
    private static var cache: [String: NSImage] = [:]

    static func icon(bundleID: String?) -> NSImage? {
        guard let bundleID else { return nil }
        if let cached = cache[bundleID] { return cached }
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return nil }
        let icon = NSWorkspace.shared.icon(forFile: url.path)
        cache[bundleID] = icon
        return icon
    }

    static func name(bundleID: String) -> String {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return bundleID }
        return FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
    }
}

// MARK: Bottom bar

struct BottomBar: View {
    @ObservedObject var model: PanelModel

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "doc.on.clipboard.fill")
                .font(.system(size: 11))
                .foregroundStyle(.white)
                .frame(width: 20, height: 20)
                .background(RoundedRectangle(cornerRadius: 5).fill(Color.red))
            Text("Clipboard History").foregroundStyle(.secondary)
            Button { model.openSettings() } label: {
                Image(systemName: "gearshape")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .frame(width: 22, height: 22)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Clipboard Settings (⌘,)")
            .accessibilityLabel("Clipboard Settings")
            Spacer()
            Button { model.perform(.paste) } label: {
                HStack(spacing: 8) {
                    Text(model.isMulti ? "Paste \(model.markedEntries.count) to \(model.appName)"
                                       : "Paste to \(model.appName)").fontWeight(.semibold)
                    Keycaps(glyphs: ["↵"])
                }
            }
            .buttonStyle(.plain)
            .disabled(model.selected == nil)
            Rectangle().fill(Color.white.opacity(0.15)).frame(width: 1, height: 16)
            Button {
                if model.overlay == .actions { model.dismissOverlay() } else { model.openActions() }
            } label: {
                HStack(spacing: 8) {
                    Text("Actions").foregroundStyle(.secondary)
                    Keycaps(glyphs: ["⌘", "K"])
                }
                .padding(.horizontal, 6)
                .padding(.vertical, 3)
                .background(RoundedRectangle(cornerRadius: 6).fill(model.overlay == .actions ? Color.white.opacity(0.1) : .clear))
            }
            .buttonStyle(.plain)
        }
        .font(.system(size: 13))
        .padding(.horizontal, 12)
        .frame(height: 42)
        .background(Color.black.opacity(0.15))
    }
}
