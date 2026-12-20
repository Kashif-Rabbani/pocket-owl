// SPDX-License-Identifier: GPL-3.0-or-later
import AppKit
import Combine
import KeepAwakeKit
import SwiftUI

/// Status item #1: Keep Awake icon; click opens the Keep Awake | Storage popover.
@MainActor
final class StatusItemController: NSObject {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let popover = NSPopover()
    private var iconSub: AnyCancellable?

    override init() {
        super.init()
        popover.behavior = .transient
        popover.contentViewController = NSHostingController(rootView: PopoverView(
            openSettings: { [weak self] in
                self?.popover.performClose(nil)
                SettingsWindowController.shared.show()
            },
            quit: { NSApp.terminate(nil) }
        ))
        item.button?.target = self
        item.button?.action = #selector(toggle(_:))
        item.button?.setAccessibilityLabel("Nook")
        iconSub = KeepAwakeFeature.shared.$activeIcon
            .receive(on: DispatchQueue.main)
            .sink { [weak self] icon in
                MainActor.assumeIsolated { self?.item.button?.image = icon ?? Self.idleIcon }
            }
    }

    private static let idleIcon: NSImage? = {
        let image = NSImage(systemSymbolName: "tray.fill", accessibilityDescription: "Nook")
        image?.isTemplate = true
        return image
    }()

    @objc private func toggle(_ sender: Any?) {
        if popover.isShown {
            popover.performClose(sender)
        } else if let button = item.button {
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            popover.contentViewController?.view.window?.makeKey()
        }
    }
}
