// SPDX-License-Identifier: GPL-3.0-or-later
import AppKit
import Carbon.HIToolbox
import OwlCore

/// Puts entries back on the pasteboard and pastes them into a target app.
@MainActor
public enum Paster {
    /// Source of image bytes and "update history after action" promotion. Set by `ClipboardFeature`.
    public static weak var store: ClipboardStore?
    public static var settings = ClipboardSettings()
    /// Injected in tests (a private named pasteboard).
    static var pasteboard: NSPasteboard = .general
    private static let log = Log.make("clipboard.paste")

    /// Writes the entry with the `io.github.kashif-rabbani.PocketOwl.self-write` marker so the monitor skips it.
    /// With "update history after action" on, the entry moves to the top.
    public static func copy(_ entry: ClipEntry) {
        copy([entry])
    }

    /// Several entries at once. All text (text, links, colors): one string, one entry per line.
    /// Otherwise one pasteboard item per entry (and per file), so apps that accept several get them all.
    public static func copy(_ entries: [ClipEntry]) {
        guard !entries.isEmpty else { return }
        var items: [NSPasteboardItem]
        if entries.count > 1, entries.allSatisfy({ $0.text != nil && $0.kind != .file }) {
            let item = NSPasteboardItem()
            item.setString(entries.compactMap(\.text).joined(separator: "\n"), forType: .string)
            items = [item]
        } else {
            items = entries.flatMap(pasteboardItems)
        }
        if items.isEmpty { items = [NSPasteboardItem()] }
        items[0].setData(Data(), forType: NSPasteboard.PasteboardType(CapturePolicy.selfWriteType))
        let pb = pasteboard
        pb.clearContents()
        pb.writeObjects(items)
        // Reversed, so the first entry ends up on top.
        if settings.updateHistoryAfterAction { entries.reversed().forEach { store?.promote(id: $0.id) } }
    }

    private static func pasteboardItems(_ entry: ClipEntry) -> [NSPasteboardItem] {
        let item = NSPasteboardItem()
        switch entry.kind {
        case .text, .color:
            item.setString(entry.text ?? "", forType: .string)
        case .link:
            let text = entry.text ?? ""
            item.setString(text, forType: .string)
            if KindDetector.isLink(text) { item.setString(text.trimmingCharacters(in: .whitespacesAndNewlines), forType: .URL) }
        case .file:
            // One item per file so Finder and other apps see every URL.
            let urls = entry.files
            if let first = urls.first { item.setString(first.absoluteString, forType: .fileURL) }
            item.setString(urls.map(\.path).joined(separator: "\n"), forType: .string)
            return [item] + urls.dropFirst().map { url in
                let extra = NSPasteboardItem()
                extra.setString(url.absoluteString, forType: .fileURL)
                return extra
            }
        case .image:
            if let data = store?.imageData(for: entry) {
                item.setData(data, forType: isPNG(data) ? .png : .tiff)
            }
        }
        return [item]
    }

    static func isPNG(_ data: Data) -> Bool {
        data.starts(with: [0x89, 0x50, 0x4E, 0x47])
    }

    /// Whether `app` may receive a synthetic paste: running, not Pocket Owl itself.
    static func isValidTarget(_ app: NSRunningApplication?) -> Bool {
        guard let app, !app.isTerminated, app.processIdentifier > 0,
              app.processIdentifier != ProcessInfo.processInfo.processIdentifier else { return false }
        return true
    }

    /// Copies the entry, activates `app` and posts ⌘V to that pid only. Needs Accessibility.
    /// Returns false (after copying) if the target is invalid or Accessibility is missing.
    @discardableResult
    public static func paste(_ entry: ClipEntry, into app: NSRunningApplication?) -> Bool {
        paste([entry], into: app)
    }

    /// `copy(_ entries:)`, then ⌘V into `app`, as for one entry.
    @discardableResult
    public static func paste(_ entries: [ClipEntry], into app: NSRunningApplication?) -> Bool {
        copy(entries)
        guard isValidTarget(app), let app else { return false }
        guard Permissions.accessibilityTrusted else {
            Permissions.requestAccessibility()
            return false
        }
        let pid = app.processIdentifier
        // The panel never activates Pocket Owl, so the target is usually still active; activating it
        // unconditionally would steal key from a panel kept open ("Paste and Keep Window Open").
        if !app.isActive { app.activate() }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
            // Re-check: the app may have quit and its pid been reused.
            guard isValidTarget(app), app.processIdentifier == pid else { return }
            postCommandV(to: pid)
        }
        return true
    }

    private static func postCommandV(to pid: pid_t) {
        let source = CGEventSource(stateID: .privateState)
        let key = CGKeyCode(kVK_ANSI_V)
        guard let down = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: true),
              let up = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: false) else {
            log.error("could not create paste event")
            return
        }
        down.flags = .maskCommand
        up.flags = .maskCommand
        down.postToPid(pid)
        up.postToPid(pid)
    }
}
