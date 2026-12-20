// SPDX-License-Identifier: GPL-3.0-or-later
import AppKit
import NookCore

/// Polls the pasteboard change count every 0.5 s and records new content through `CapturePolicy`.
@MainActor
public final class ClipboardMonitor {
    private let pasteboard: NSPasteboard
    private let store: ClipboardStore
    private let settings: ClipboardSettings
    /// Source app at change time (bundle ID, name).
    private let frontmost: @MainActor () -> (bundleID: String?, name: String?)
    private var lastChangeCount: Int
    private var timer: Timer?
    private let log = Log.make("clipboard.monitor")

    public init(store: ClipboardStore, settings: ClipboardSettings, pasteboard: NSPasteboard = .general,
                frontmost: @escaping @MainActor () -> (bundleID: String?, name: String?) = ClipboardMonitor.frontmostApp) {
        self.store = store
        self.settings = settings
        self.pasteboard = pasteboard
        self.frontmost = frontmost
        lastChangeCount = pasteboard.changeCount
    }

    public static func frontmostApp() -> (bundleID: String?, name: String?) {
        let app = NSWorkspace.shared.frontmostApplication
        return (app?.bundleIdentifier, app?.localizedName)
    }

    public func start() {
        guard timer == nil else { return }
        lastChangeCount = pasteboard.changeCount
        timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { _ = self?.poll() }
        }
    }

    public func stop() {
        timer?.invalidate()
        timer = nil
    }

    /// Checks once. Returns the decision for a new change, nil if nothing changed.
    @discardableResult
    func poll() -> CaptureDecision? {
        let count = pasteboard.changeCount
        guard count != lastChangeCount else { return nil }
        lastChangeCount = count
        let types = Set((pasteboard.types ?? []).map(\.rawValue))
        let source = frontmost()
        // Check types and source before reading any data.
        let early = CapturePolicy.decide(types: types, sourceBundleID: source.bundleID, content: .text("x"),
                                         disabledApps: Set(settings.disabledApps))
        guard early == .record else { return early }
        let content = Self.read(pasteboard, types: types)
        let decision = CapturePolicy.decide(types: types, sourceBundleID: source.bundleID, content: content,
                                            disabledApps: Set(settings.disabledApps))
        if decision == .record, let content {
            store.add(content, sourceBundleID: source.bundleID, sourceName: source.name)
        } else {
            log.debug("skipped clipboard change: \(String(describing: decision), privacy: .private)")
        }
        return decision
    }

    /// Priority: file URLs, then text, then PNG/TIFF image (TIFF stored as PNG).
    static func read(_ pb: NSPasteboard, types: Set<String>) -> CaptureContent? {
        if types.contains(NSPasteboard.PasteboardType.fileURL.rawValue),
           let urls = pb.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL],
           !urls.isEmpty {
            return .files(urls)
        }
        if let s = pb.string(forType: .string) { return .text(s) }
        if let png = pb.data(forType: .png) { return .image(png) }
        if let tiff = pb.data(forType: .tiff) {
            guard tiff.count <= CapturePolicy.maxImageBytes * 4 else { return .image(tiff) } // policy rejects
            // ponytail: TIFF->PNG on the main thread; move off-main if large screenshots stall the UI.
            let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:])
            return .image(png ?? tiff)
        }
        return nil
    }
}
