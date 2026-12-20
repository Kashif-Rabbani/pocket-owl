// SPDX-License-Identifier: GPL-3.0-or-later
import AppKit
import Carbon.HIToolbox
import Combine
import ImageIO
import OwlCore

/// State and keyboard routing for the clipboard panel. The panel controller supplies the host callbacks.
@MainActor
final class PanelModel: ObservableObject {
    enum Overlay: Equatable { case none, actions, deleteRange, types, edit }
    enum Focus: Hashable { case filter, menuSearch, typeSearch, editor }

    let store: ClipboardStore
    private var storeSink: AnyCancellable?

    @Published var query = "" { didSet { if query != oldValue { selectedID = nil; marked = []; anchorID = nil; cachedGroups = nil } } }
    @Published var typeFilter: TypeFilter = .all { didSet { cachedGroups = nil } }
    private var cachedGroups: [(day: String, items: [ClipEntry])]?
    @Published var selectedID: UUID?
    /// Multi-selection (⌘-click, ⇧-click, ⇧↑↓, ⌘A). Empty or one entry: the single selection rules.
    @Published var marked: Set<UUID> = []
    private var anchorID: UUID?
    @Published var overlay: Overlay = .none
    @Published var menuQuery = "" { didSet { menuIndex = 0 } }
    @Published var typeQuery = "" { didSet { menuIndex = 0 } }
    @Published var menuIndex = 0
    @Published var editText = ""
    @Published var focus: Focus? = .filter
    private(set) var editingID: UUID?
    private(set) var targetApp: NSRunningApplication?

    // Host callbacks (replaced by the panel controller; injectable in tests).
    var close: () -> Void = {}
    var openSettings: () -> Void = {}
    var share: (_ items: [Any]) -> Void = { _ in }
    var confirm: (_ title: String, _ detail: String, _ button: String) -> Bool = { Confirm.destructive(title: $0, detail: $1, button: $2) }
    var openURL: (URL) -> Void = { NSWorkspace.shared.open($0) }
    var now: () -> Date = Date.init

    private let images = NSCache<NSString, NSImage>()

    init(store: ClipboardStore) {
        self.store = store
        images.countLimit = 60
        storeSink = store.objectWillChange.sink { [weak self] _ in
            self?.cachedGroups = nil
            self?.objectWillChange.send()
        }
    }

    func reset(target: NSRunningApplication?) {
        query = ""
        typeFilter = .all
        selectedID = nil
        marked = []
        anchorID = nil
        overlay = .none
        focus = .filter
        targetApp = target
        cachedGroups = nil // day labels may have rolled over since the last show
    }

    // MARK: Derived state

    /// Cached; cleared when query, type filter or the store change.
    var groups: [(day: String, items: [ClipEntry])] {
        if let cachedGroups { return cachedGroups }
        let fresh = store.filtered(query: query, kind: typeFilter.kind)
        cachedGroups = fresh
        return fresh
    }
    var flat: [ClipEntry] { groups.flatMap(\.items) }

    var selected: ClipEntry? {
        let list = flat
        return list.first { $0.id == selectedID } ?? list.first
    }

    var appName: String { targetApp?.localizedName ?? "Active App" }

    var targetIcon: NSImage? { targetApp?.icon }

    /// Marked entries in list order.
    var markedEntries: [ClipEntry] { marked.isEmpty ? [] : flat.filter { marked.contains($0.id) } }
    var isMulti: Bool { markedEntries.count > 1 }

    var availableActions: [ClipAction] {
        isMulti ? ClipAction.multiActions : ClipAction.available(for: selected)
    }

    var menuRows: [MenuRow] {
        let q = menuQuery.trimmingCharacters(in: .whitespaces)
        switch overlay {
        case .deleteRange:
            return DeleteRange.allCases.map {
                MenuRow(id: "range-\($0.rawValue)", title: "Delete \($0.title)", symbol: "trash", glyphs: [],
                        destructive: true, section: 0)
            }.filter { q.isEmpty || $0.title.localizedCaseInsensitiveContains(q) }
        default:
            let entry = selected
            let many = isMulti ? markedEntries : []
            return availableActions.map { action in
                MenuRow(id: action.rawValue,
                        title: many.isEmpty ? action.title(for: entry, appName: appName)
                                            : action.title(for: many, appName: appName),
                        symbol: action.symbol,
                        icon: (action == .paste || action == .pasteKeepOpen) ? targetIcon : nil,
                        glyphs: action.keyGlyphs, destructive: action.isDestructive, section: action.section)
            }.filter { q.isEmpty || $0.title.localizedCaseInsensitiveContains(q) }
        }
    }

    var typeOptions: [TypeFilter] {
        let q = typeQuery.trimmingCharacters(in: .whitespaces)
        return TypeFilter.allCases.filter { q.isEmpty || $0.title.localizedCaseInsensitiveContains(q) }
    }

    /// Downsampled for display: never holds a full-size decode. 64 px for row icons, 1024 for the preview.
    func image(for entry: ClipEntry, maxPixel: Int) -> NSImage? {
        guard entry.kind == .image else { return nil }
        let key = "\(entry.id.uuidString)-\(maxPixel)" as NSString
        if let cached = images.object(forKey: key) { return cached }
        // ponytail: decrypts and downsamples on the main thread; capture caps pixels at CapturePolicy.maxImagePixels.
        guard let data = store.imageData(for: entry), let image = Self.thumbnail(data, maxPixel: maxPixel) else { return nil }
        images.setObject(image, forKey: key)
        return image
    }

    static func thumbnail(_ data: Data, maxPixel: Int) -> NSImage? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel,
        ]
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        return NSImage(cgImage: cg, size: .zero)
    }

    // MARK: Navigation

    func moveSelection(_ delta: Int, extend: Bool = false) {
        let list = flat
        guard !list.isEmpty else { return }
        let current = list.firstIndex { $0.id == selected?.id } ?? 0
        let next = list[min(max(current + delta, 0), list.count - 1)].id
        if extend {
            extendSelection(to: next)
        } else {
            marked = []
            anchorID = next
            selectedID = next
        }
    }

    /// A click on a row: plain selects it alone, ⌘ adds or removes it, ⇧ selects the range from the anchor.
    func click(_ id: UUID, modifiers: NSEvent.ModifierFlags) {
        if modifiers.contains(.command) {
            if marked.isEmpty, let current = selected?.id { marked = [current] }
            if marked.contains(id) { marked.remove(id) } else { marked.insert(id) }
            // The preview and the ⇧ anchor follow the click, or a remaining entry when the click removed one.
            selectedID = marked.contains(id) ? id : (flat.first { marked.contains($0.id) }?.id ?? id)
            anchorID = selectedID
            if marked.count < 2 { marked = [] }
        } else if modifiers.contains(.shift) {
            extendSelection(to: id)
        } else {
            marked = []
            anchorID = id
            selectedID = id
        }
    }

    func extendSelection(to id: UUID) {
        let list = flat
        // A stale anchor (filtered out, deleted) falls back to the visible selection.
        let anchor = anchorID.flatMap { a in list.contains { $0.id == a } ? a : nil } ?? selected?.id ?? id
        guard let a = list.firstIndex(where: { $0.id == anchor }),
              let b = list.firstIndex(where: { $0.id == id }) else { return }
        marked = a == b ? [] : Set(list[min(a, b)...max(a, b)].map(\.id))
        anchorID = anchor
        selectedID = id
    }

    func selectAll() {
        let list = flat
        guard list.count > 1 else { return }
        marked = Set(list.map(\.id))
        anchorID = list.first?.id
    }

    func openActions() {
        menuQuery = ""
        menuIndex = 0
        overlay = .actions
        focus = .menuSearch
    }

    func openTypes() {
        typeQuery = ""
        menuIndex = TypeFilter.allCases.firstIndex(of: typeFilter) ?? 0
        overlay = .types
        focus = .typeSearch
    }

    func dismissOverlay() {
        overlay = .none
        editingID = nil
        focus = .filter
    }

    func chooseType(_ option: TypeFilter) {
        typeFilter = option
        selectedID = nil
        marked = []
        anchorID = nil
        dismissOverlay()
    }

    func activateMenuRow() {
        switch overlay {
        case .types:
            let options = typeOptions
            if options.indices.contains(menuIndex) { chooseType(options[menuIndex]) }
        case .deleteRange:
            let ranges = DeleteRange.allCases.filter { r in
                menuRows.contains { $0.id == "range-\(r.rawValue)" }
            }
            if ranges.indices.contains(menuIndex) { deleteEntries(in: ranges[menuIndex]) }
        case .actions:
            let rows = menuRows
            guard rows.indices.contains(menuIndex), let action = ClipAction(rawValue: rows[menuIndex].id) else { return }
            perform(action)
        case .none, .edit:
            break
        }
    }

    // MARK: Keyboard

    /// Returns true if the key was consumed; false lets it reach the focused text field.
    func handleKey(keyCode: Int, modifiers: NSEvent.ModifierFlags) -> Bool {
        let mods = modifiers.intersection([.control, .option, .shift, .command])
        let isReturn = keyCode == kVK_Return || keyCode == kVK_ANSI_KeypadEnter
        switch overlay {
        case .edit:
            if keyCode == kVK_Escape { dismissOverlay(); return true }
            if mods == .command, keyCode == kVK_ANSI_S || isReturn { saveEdit(); return true }
            return false
        case .actions, .deleteRange, .types:
            if keyCode == kVK_Escape {
                if overlay == .deleteRange { openActions() } else { dismissOverlay() }
                return true
            }
            if keyCode == kVK_UpArrow || keyCode == kVK_DownArrow {
                let count = overlay == .types ? typeOptions.count : menuRows.count
                menuIndex = min(max(menuIndex + (keyCode == kVK_UpArrow ? -1 : 1), 0), max(count - 1, 0))
                return true
            }
            if isReturn, mods.isEmpty { activateMenuRow(); return true }
            if keyCode == kVK_ANSI_K, mods == .command, overlay != .types { dismissOverlay(); return true }
            if overlay == .actions, let action = ClipAction.matching(keyCode: keyCode, modifiers: mods),
               availableActions.contains(action) {
                perform(action)
                return true
            }
            return false
        case .none:
            switch keyCode {
            case kVK_Escape:
                if !marked.isEmpty { marked = [] } else if query.isEmpty { close() } else { query = "" }
                return true
            case kVK_UpArrow, kVK_DownArrow:
                guard mods.isEmpty || mods == .shift else { return false }
                moveSelection(keyCode == kVK_UpArrow ? -1 : 1, extend: mods == .shift)
                return true
            case kVK_ANSI_A where mods == .command && query.isEmpty:
                selectAll()
                return true
            case kVK_ANSI_C where mods == .command && isMulti:
                perform(.copy)
                return true
            case kVK_Delete where mods == .command && isMulti:
                perform(.delete)
                return true
            case kVK_ANSI_Comma where mods == .command:
                openSettings()
                return true
            case kVK_ANSI_K where mods == .command:
                openActions()
                return true
            case kVK_ANSI_P where mods == .command:
                openTypes()
                return true
            default:
                guard let action = ClipAction.matching(keyCode: keyCode, modifiers: mods),
                      availableActions.contains(action) else { return false }
                perform(action)
                return true
            }
        }
    }

    // MARK: Actions

    func perform(_ action: ClipAction) {
        if isMulti {
            // Single-entry actions (edit, share, open) are not offered while several are selected.
            if ClipAction.multiActions.contains(action) { performOnMarked(action); return }
            guard [.deleteEntries, .deleteAll].contains(action) else { return }
        }
        let entry = selected
        if entry == nil, ![.deleteEntries, .deleteAll].contains(action) { return }
        switch action {
        case .paste, .pasteKeepOpen:
            guard let entry else { return }
            let keepOpen = action == .pasteKeepOpen
            if keepOpen { dismissOverlay() } else { close() }
            Paster.paste(entry, into: targetApp)
        case .copy:
            guard let entry else { return }
            Paster.copy(entry)
            close()
        case .openInBrowser:
            guard let entry, let url = KindDetector.browserURL(for: entry) else { return }
            close()
            openURL(url)
        case .share:
            guard let entry else { return }
            dismissOverlay()
            share(shareItems(for: entry))
        case .edit:
            guard let entry, let text = entry.text else { return }
            editingID = entry.id
            editText = text
            overlay = .edit
            focus = .editor
        case .pin:
            guard let entry else { return }
            store.setPinned(!entry.pinned, id: entry.id)
            selectedID = entry.id
            dismissOverlay()
        case .delete:
            guard let entry else { return }
            let list = flat
            let index = list.firstIndex { $0.id == entry.id } ?? 0
            let neighbor = list.indices.contains(index + 1) ? list[index + 1] : (index > 0 ? list[index - 1] : nil)
            store.delete(ids: [entry.id])
            selectedID = neighbor?.id
            dismissOverlay()
        case .deleteEntries:
            menuQuery = ""
            menuIndex = 0
            overlay = .deleteRange
            focus = .menuSearch
        case .deleteAll:
            dismissOverlay()
            let pinned = store.entries.contains(where: \.pinned)
            if confirm("Delete all clipboard entries?",
                       pinned ? "Pinned entries are kept. This cannot be undone." : "This cannot be undone.",
                       "Delete All") {
                store.deleteAll(keepPinned: true)
                selectedID = nil
            }
        }
    }

    /// The action on every marked entry, in list order.
    private func performOnMarked(_ action: ClipAction) {
        let entries = markedEntries
        switch action {
        case .paste, .pasteKeepOpen:
            let keepOpen = action == .pasteKeepOpen
            if keepOpen { dismissOverlay() } else { close() }
            Paster.paste(entries, into: targetApp)
        case .copy:
            Paster.copy(entries)
            close()
        case .pin:
            let pin = !entries.allSatisfy(\.pinned)
            for entry in entries where entry.pinned != pin { store.setPinned(pin, id: entry.id) }
            dismissOverlay()
        case .delete:
            dismissOverlay()
            let pinned = entries.filter(\.pinned).count
            let detail = (pinned > 0 ? "Includes \(pinned) pinned. " : "") + "This cannot be undone."
            if confirm("Delete \(entries.count) entries?", detail, "Delete") {
                store.delete(ids: Set(entries.map(\.id)))
                marked = []
                selectedID = nil
            }
        default:
            break
        }
    }

    func deleteEntries(in range: DeleteRange) {
        let ids = range.ids(in: store.entries, now: now())
        dismissOverlay()
        guard !ids.isEmpty else { return }
        let noun = ids.count == 1 ? "entry" : "entries"
        if confirm("Delete \(ids.count) \(noun) from the \(range.title.lowercased())?",
                   "Pinned entries are kept. This cannot be undone.", "Delete") {
            store.delete(ids: ids)
            selectedID = nil
        }
    }

    func saveEdit() {
        if let id = editingID {
            store.updateText(id: id, text: editText)
            selectedID = id
        }
        dismissOverlay()
    }

    func shareItems(for entry: ClipEntry) -> [Any] {
        switch entry.kind {
        case .text, .color: return [entry.text ?? ""]
        case .link: return KindDetector.browserURL(for: entry).map { [$0] } ?? [entry.text ?? ""]
        case .file: return entry.files
        case .image: return store.imageData(for: entry).flatMap { NSImage(data: $0) }.map { [$0] } ?? []
        }
    }
}
