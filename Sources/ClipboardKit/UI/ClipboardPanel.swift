// SPDX-License-Identifier: GPL-3.0-or-later
import AppKit
import OwlCore
import SwiftUI

/// Borderless panel that takes key focus without activating Pocket Owl, so the previous app stays frontmost.
final class KeyPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

/// Owns the floating panel: centered on the active screen, remembers the paste target,
/// closes on Esc or focus loss, routes keys through `PanelModel`.
@MainActor
final class ClipboardPanelController: NSObject, NSWindowDelegate {
    static let size = NSSize(width: 760, height: 480)

    let model: PanelModel
    private var panel: KeyPanel?
    private var keyMonitor: Any?
    /// True while a modal (confirmation) or share picker is up, so focus loss does not close the panel.
    private var holdOpen = false

    init(store: ClipboardStore) {
        model = PanelModel(store: store)
        super.init()
        model.close = { [weak self] in self?.close() }
        model.openSettings = { [weak self] in
            self?.close()
            ClipboardFeature.shared.openSettings()
        }
        model.share = { [weak self] items in self?.share(items) }
        model.confirm = { [weak self] title, detail, button in
            guard let self else { return false }
            self.holdOpen = true
            defer {
                self.holdOpen = false
                self.panel?.makeKeyAndOrderFront(nil)
            }
            return Confirm.destructive(title: title, detail: detail, button: button)
        }
    }

    var isVisible: Bool { panel?.isVisible ?? false }

    func toggle() {
        if isVisible { close() } else { show() }
    }

    func show() {
        model.store.trim() // enforce retention even when nothing new was copied for days
        let front = NSWorkspace.shared.frontmostApplication
        let isSelf = front?.processIdentifier == ProcessInfo.processInfo.processIdentifier
        model.reset(target: isSelf ? nil : front)
        let panel = self.panel ?? makePanel()
        self.panel = panel
        panel.setFrame(Self.centeredFrame(on: Self.activeScreen()), display: false)
        panel.makeKeyAndOrderFront(nil)
        installKeyMonitor()
    }

    func close() {
        removeKeyMonitor()
        panel?.orderOut(nil)
    }

    // MARK: NSWindowDelegate

    func windowDidResignKey(_ notification: Notification) {
        guard !holdOpen else { return }
        close()
    }

    // MARK: Private

    private func makePanel() -> KeyPanel {
        let panel = KeyPanel(contentRect: NSRect(origin: .zero, size: Self.size),
                             styleMask: [.borderless, .nonactivatingPanel, .fullSizeContentView],
                             backing: .buffered, defer: false)
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.isMovableByWindowBackground = true
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.appearance = NSAppearance(named: .darkAqua)
        panel.delegate = self
        let host = NSHostingView(rootView: PanelView(model: model))
        host.frame = NSRect(origin: .zero, size: Self.size)
        panel.contentView = host
        return panel
    }

    private static func activeScreen() -> NSScreen? {
        let mouse = NSEvent.mouseLocation
        return NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? NSScreen.main
    }

    /// Centered horizontally, slightly above the vertical center.
    static func centeredFrame(on screen: NSScreen?) -> NSRect {
        let visible = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let x = visible.midX - size.width / 2
        let y = visible.midY - size.height / 2 + visible.height * 0.08
        return NSRect(x: x.rounded(), y: min(y, visible.maxY - size.height).rounded(), width: size.width, height: size.height)
    }

    private func installKeyMonitor() {
        guard keyMonitor == nil else { return }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, let panel = self.panel, event.window === panel else { return event }
            return self.model.handleKey(keyCode: Int(event.keyCode), modifiers: event.modifierFlags) ? nil : event
        }
    }

    private func removeKeyMonitor() {
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        keyMonitor = nil
    }

    private func share(_ items: [Any]) {
        guard !items.isEmpty, let view = panel?.contentView else { return }
        holdOpen = true
        let picker = NSSharingServicePicker(items: items)
        picker.delegate = self
        let anchor = NSRect(x: view.bounds.maxX - 200, y: 0, width: 180, height: 42)
        picker.show(relativeTo: anchor, of: view, preferredEdge: .maxY)
    }
}

extension ClipboardPanelController: NSSharingServicePickerDelegate {
    nonisolated func sharingServicePicker(_ picker: NSSharingServicePicker, didChoose service: NSSharingService?) {
        let chosen = service != nil
        MainActor.assumeIsolated {
            holdOpen = false
            if chosen { close() } else { panel?.makeKeyAndOrderFront(nil) }
        }
    }
}
