// SPDX-License-Identifier: GPL-3.0-or-later
import AppKit
import ClipboardKit
import KeepAwakeKit
import NookCore
import SwiftUI
import WindowKit

/// Toolbar-style settings: General, Keep Awake, Clipboard, then the window-management tabs.
@MainActor
final class SettingsWindowController: NSWindowController {
    static let shared = SettingsWindowController()

    private init() {
        let tabs = SettingsTabsController()
        tabs.tabStyle = .toolbar
        let builtIn: [SettingsTab] = [
            SettingsTab(title: "General", symbol: "gearshape") { hosting(GeneralSettingsView()) },
            SettingsTab(title: "Keep Awake", symbol: "cup.and.saucer") { hosting(KeepAwakeFeature.shared.settingsView()) },
            SettingsTab(title: "Clipboard", symbol: "doc.on.clipboard") { hosting(ClipboardFeature.shared.settingsView()) },
        ]
        for tab in builtIn + WindowFeature.shared.settingsTabs() {
            let vc = tab.makeViewController()
            vc.title = tab.title
            let item = NSTabViewItem(viewController: vc)
            item.label = tab.title
            item.image = NSImage(systemSymbolName: tab.symbol, accessibilityDescription: tab.title)
            tabs.addTabViewItem(item)
        }
        let window = NSWindow(contentViewController: tabs)
        window.styleMask = [.titled, .closable, .miniaturizable]
        window.toolbarStyle = .preference
        window.isReleasedWhenClosed = false
        super.init(window: window)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    /// `tab` selects a tab by its title, e.g. "Shortcuts".
    func show(tab: String? = nil) {
        let tabs = contentViewController as? SettingsTabsController
        if let tab, let tabs, let index = tabs.tabViewItems.firstIndex(where: { $0.label == tab }) {
            tabs.selectedTabViewItemIndex = index
        }
        tabs?.fitWindow(animate: false)
        window?.center()
        NSApp.activate()
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
    }
}

@MainActor private func hosting<V: View>(_ view: V) -> NSViewController {
    let vc = NSHostingController(rootView: view)
    vc.sizingOptions = [.preferredContentSize]
    return vc
}

/// Sizes the window to the selected tab (upstream's settings window controller is not ported).
final class SettingsTabsController: NSTabViewController {
    override func tabView(_ tabView: NSTabView, didSelect tabViewItem: NSTabViewItem?) {
        super.tabView(tabView, didSelect: tabViewItem)
        fitWindow(animate: true)
    }

    func fitWindow(animate: Bool) {
        guard let window = view.window,
              let vc = tabViewItems[safe: selectedTabViewItemIndex]?.viewController else { return }
        var size = vc.preferredContentSize
        if size.width < 1 || size.height < 1 { size = vc.view.fittingSize }
        guard size.width >= 1, size.height >= 1 else { return }
        window.title = vc.title ?? "Settings"
        var frame = window.frameRect(forContentRect: NSRect(origin: .zero, size: size))
        frame.origin = NSPoint(x: window.frame.minX, y: window.frame.maxY - frame.height)  // keep top edge
        window.setFrame(frame, display: true, animate: animate && window.isVisible)
    }
}

private extension Array {
    subscript(safe i: Int) -> Element? { indices.contains(i) ? self[i] : nil }
}
