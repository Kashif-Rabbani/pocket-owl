// SPDX-License-Identifier: GPL-3.0-or-later
import AppKit
import Combine
import KeepAwakeKit
import OwlCore
import SwiftUI

/// Status item #1: the Pocket Owl glyph (Keep Awake icon while active); click opens the Pocket Owl popover.
@MainActor
final class StatusItemController: NSObject {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let popover = NSPopover()
    private var iconSub: AnyCancellable?
    /// The app that was frontmost before the popover opened; never Pocket Owl itself.
    private var targetPID: pid_t?

    override init() {
        super.init()
        popover.behavior = .transient
        let host = NSHostingController(rootView: PopoverView(
            target: { [weak self] in self?.targetPID },
            anchor: { [weak self] in self?.item.button },
            dismiss: { [weak self] in self?.popover.performClose(nil) },
            openSettings: { [weak self] tab in
                self?.popover.performClose(nil)
                SettingsWindowController.shared.show(tab: tab)
            },
            quit: { NSApp.terminate(nil) }
        ))
        host.sizingOptions = .preferredContentSize
        popover.contentViewController = host
        item.button?.target = self
        item.button?.action = #selector(toggle(_:))
        item.button?.setAccessibilityLabel("Pocket Owl")
        iconSub = KeepAwakeFeature.shared.$activeIcon
            .receive(on: DispatchQueue.main)
            .sink { [weak self] icon in
                MainActor.assumeIsolated { self?.item.button?.image = icon ?? Self.idleIcon }
            }
    }

    private static let idleIcon = OwlGlyph.image()

    @objc private func toggle(_ sender: Any?) {
        if popover.isShown {
            popover.performClose(sender)
        } else if let button = item.button {
            let front = NSWorkspace.shared.frontmostApplication
            targetPID = front?.processIdentifier == ProcessInfo.processInfo.processIdentifier ? nil : front?.processIdentifier
            popover.appearance = Appearance.current()
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            popover.contentViewController?.view.window?.makeKey()
        }
    }
}
