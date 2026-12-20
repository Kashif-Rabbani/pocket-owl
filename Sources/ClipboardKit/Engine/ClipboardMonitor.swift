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
    /// Every app frontmost since the last processed change: the copy may have happened in any of them.
    private var seenSinceLastChange: Set<String> = []
    private var timer: Timer?
    private var activationObserver: NSObjectProtocol?
    /// Test hook: runs after content is read, before the change count is re-checked.
    var afterRead: (@MainActor () -> Void)?
    private let log = Log.make("clipboard.monitor")

    public init(store: ClipboardStore, settings: ClipboardSettings, pasteboard: NSPasteboard = .general,
                frontmost: @escaping @MainActor () -> (bundleID: String?, name: String?) = ClipboardMonitor.frontmostApp) {
        self.store = store
        self.settings = settings
        self.pasteboard = pasteboard
        self.frontmost = frontmost
        lastChangeCount = pasteboard.changeCount
        resetSeen()
    }

    public static func frontmostApp() -> (bundleID: String?, name: String?) {
        let app = NSWorkspace.shared.frontmostApplication
        return (app?.bundleIdentifier, app?.localizedName)
    }

    public func start() {
        guard timer == nil else { return }
        lastChangeCount = pasteboard.changeCount
        resetSeen()
        activationObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] note in
            let id = (note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.bundleIdentifier
            MainActor.assumeIsolated { self?.noteActivated(id) }
        }
        timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { _ = self?.poll() }
        }
    }

    public func stop() {
        timer?.invalidate()
        timer = nil
        if let activationObserver { NSWorkspace.shared.notificationCenter.removeObserver(activationObserver) }
        activationObserver = nil
    }

    func noteActivated(_ bundleID: String?) {
        if let bundleID { seenSinceLastChange.insert(bundleID) }
    }

    private func resetSeen() {
        seenSinceLastChange = Set([frontmost().bundleID].compactMap { $0 })
    }

    /// The bundle ID the policy judges: a disabled app seen since the last change wins over the current one. Pure.
    static func policySource(current: String?, seenSinceLastChange: Set<String>, disabledApps: Set<String>) -> String? {
        seenSinceLastChange.filter(disabledApps.contains).min() ?? current
    }

    /// Checks once. Returns the decision for a new change, nil if nothing changed.
    @discardableResult
    func poll() -> CaptureDecision? {
        let count = pasteboard.changeCount
        guard count != lastChangeCount else {
            resetSeen()
            return nil
        }
        let types = Set((pasteboard.types ?? []).map(\.rawValue))
        let source = frontmost()
        let disabled = Set(settings.disabledApps)
        let judged = Self.policySource(current: source.bundleID, seenSinceLastChange: seenSinceLastChange,
                                       disabledApps: disabled)
        // Check types and source before reading any data.
        var decision = CapturePolicy.decide(types: types, sourceBundleID: judged, content: .text("x"),
                                            disabledApps: disabled)
        var content: CaptureContent?
        if decision == .record {
            content = Self.read(pasteboard, types: types)
            afterRead?()
            // Changed while reading: the types and source checked above may not describe this data.
            guard pasteboard.changeCount == count else { return nil }
            decision = CapturePolicy.decide(types: types, sourceBundleID: judged, content: content,
                                            disabledApps: disabled)
        }
        lastChangeCount = count
        resetSeen()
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
            // Policy rejects both before anything decodes the pixels.
            guard tiff.count <= CapturePolicy.maxImageBytes * 4, !CapturePolicy.isOverPixelBound(tiff) else { return .image(tiff) }
            // ponytail: TIFF->PNG on the main thread; move off-main if large screenshots stall the UI.
            let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:])
            return .image(png ?? tiff)
        }
        return nil
    }
}
