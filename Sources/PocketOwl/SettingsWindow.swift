// SPDX-License-Identifier: GPL-3.0-or-later
import AppKit
import ClipboardKit
import KeepAwakeKit
import OwlCore
import SwiftUI
import WindowKit

/// Which pane the settings window shows; set from `show(tab:)`.
@MainActor @Observable
final class SettingsSelection {
    var pane: SettingsPaneID = .general
}

/// Fixed-size settings window: a sidebar of five panes, each one scrolling Form.
@MainActor
final class SettingsWindowController: NSWindowController {
    static let shared = SettingsWindowController()
    static let size = NSSize(width: 760, height: 560)

    private let selection = SettingsSelection()

    private init() {
        let host = NSHostingController(rootView: SettingsRootView(selection: selection))
        host.sizingOptions = []
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: Self.size),
                              styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView],
                              backing: .buffered, defer: false)
        window.contentViewController = host
        window.setContentSize(Self.size)
        window.title = "Pocket Owl Settings"
        window.isReleasedWhenClosed = false
        super.init(window: window)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    /// `tab` names a pane ("Clipboard") or an old tab title ("Shortcuts" opens Windows).
    func show(tab: String? = nil) {
        if let tab, let pane = SettingsPaneID(tab: tab) { selection.pane = pane }
        if window?.isVisible != true { window?.center() }
        NSApp.activate()
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
    }
}

struct SettingsRootView: View {
    @Bindable var selection: SettingsSelection

    var body: some View {
        NavigationSplitView {
            List(SettingsPaneID.allCases, selection: Binding(get: { selection.pane },
                                                             set: { if let pane = $0 { selection.pane = pane } })) { pane in
                Label(pane.title, systemImage: pane.symbol).tag(pane)
            }
            .navigationSplitViewColumnWidth(190)
            .toolbar(removing: .sidebarToggle)
        } detail: {
            SettingsPane(title: selection.pane.title, subtitle: selection.pane.subtitle) {
                content(for: selection.pane)
            }
            .id(selection.pane)
        }
        .frame(width: SettingsWindowController.size.width, height: SettingsWindowController.size.height)
    }

    @ViewBuilder
    private func content(for pane: SettingsPaneID) -> some View {
        switch pane {
        case .general: GeneralSettingsView()
        case .keepAwake: KeepAwakeFeature.shared.settingsView()
        case .clipboard: ClipboardFeature.shared.settingsView()
        case .windows: WindowFeature.shared.settingsView()
        case .about: AboutSettingsView()
        }
    }
}
