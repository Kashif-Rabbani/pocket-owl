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
        let pb = pasteboard
        pb.clearContents()
        let item = NSPasteboardItem()
        item.setData(Data(), forType: NSPasteboard.PasteboardType(CapturePolicy.selfWriteType))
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
            var items = [item]
            for url in urls.dropFirst() {
                let extra = NSPasteboardItem()
                extra.setString(url.absoluteString, forType: .fileURL)
                items.append(extra)
            }
            item.setString(urls.map(\.path).joined(separator: "\n"), forType: .string)
            pb.writeObjects(items)
            finish(entry)
            return
        case .image:
            if let data = store?.imageData(for: entry) {
                item.setData(data, forType: isPNG(data) ? .png : .tiff)
            }
        }
        pb.writeObjects([item])
        finish(entry)
    }

    private static func finish(_ entry: ClipEntry) {
        if settings.updateHistoryAfterAction { store?.promote(id: entry.id) }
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
        copy(entry)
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
