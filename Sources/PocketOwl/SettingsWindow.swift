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

/// Resizable settings window (size and place remembered): a sidebar of five panes, each one scrolling Form.
@MainActor
final class SettingsWindowController: NSWindowController {
    static let shared = SettingsWindowController()
    static let size = NSSize(width: 760, height: 560)
    static let minSize = NSSize(width: 620, height: 420)

    private let selection = SettingsSelection()
    private var placed: Bool

    private init() {
        let host = NSHostingController(rootView: SettingsRootView(selection: selection))
        host.sizingOptions = []
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: Self.size),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                              backing: .buffered, defer: false)
        window.contentViewController = host
        window.setContentSize(Self.size)
        window.title = "Pocket Owl Settings"   // Window menu and VoiceOver; not drawn
        // One surface like System Settings: the sidebar and the pane both run under the traffic lights,
        // instead of a title strip with a hairline over the pane only.
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.titlebarSeparatorStyle = .none
        window.isReleasedWhenClosed = false
        window.contentMinSize = Self.minSize
        placed = window.setFrameUsingName("PocketOwlSettings")
        window.setFrameAutosaveName("PocketOwlSettings")
        super.init(window: window)
    }

    func applyTheme() { window?.appearance = Appearance.current() }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    /// `tab` names a pane ("Clipboard") or an old tab title ("Shortcuts" opens Windows).
    func show(tab: String? = nil) {
        if let tab, let pane = SettingsPaneID(tab: tab) { selection.pane = pane }
        if !placed { window?.center(); placed = true }
        applyTheme()
        NSApp.activate()
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
    }
}

struct SettingsRootView: View {
    @Bindable var selection: SettingsSelection
    @State private var query = ""
    @FocusState private var searchFocused: Bool

    private var matches: [SettingsPaneID] { SettingsPaneID.allCases.filter { $0.searchMatch(query) != nil } }

    var body: some View {
        NavigationSplitView {
            List(selection: Binding(get: { selection.pane },
                                    set: { if let pane = $0 { selection.pane = pane } })) {
                ForEach(Self.groups, id: \.self) { group in
                    let panes = SettingsPaneID.allCases.filter { $0.group == group && $0.searchMatch(query) != nil }
                    if !panes.isEmpty {
                        Section(group) {
                            ForEach(panes) { pane in
                                row(pane, match: pane.searchMatch(query) ?? "")
                            }
                        }
                    }
                }
            }
            .overlay {
                if matches.isEmpty {
                    Text("No settings match “\(query.trimmingCharacters(in: .whitespaces))”")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 12)
                }
            }
            .safeAreaInset(edge: .top, spacing: 8) { searchField }
            .listStyle(.sidebar)
            .navigationSplitViewColumnWidth(min: 190, ideal: 200, max: 240)
            .toolbar(removing: .sidebarToggle)
        } detail: {
            SettingsPane(title: selection.pane.title) {
                content(for: selection.pane)
            }
            .id(selection.pane)
        }
        .frame(minWidth: SettingsWindowController.minSize.width, maxWidth: .infinity,
               minHeight: SettingsWindowController.minSize.height, maxHeight: .infinity)
    }

    private func row(_ pane: SettingsPaneID, match: String) -> some View {
        Label {
            VStack(alignment: .leading, spacing: 1) {
                Text(pane.title)
                if !match.isEmpty {
                    Text(match)
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
        } icon: {
            Image(systemName: pane.symbol)
        }
        .padding(.vertical, 3)
        .tag(pane)
    }

    private var searchField: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField("Search", text: $query)
                .textFieldStyle(.plain)
                .frame(maxWidth: .infinity)
                .focused($searchFocused)
                .onSubmit { if let first = matches.first { selection.pane = first } }
            if !query.isEmpty {
                Button { query = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
            }
        }
        .font(.system(size: 13))
        .padding(.horizontal, 8)
        .frame(maxWidth: .infinity, minHeight: 28, maxHeight: 28)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.primary.opacity(0.07)))
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous)
            .strokeBorder(searchFocused ? Color.accentColor.opacity(0.6) : Color.primary.opacity(0.08)))
        .padding(.horizontal, 10)
        .padding(.top, 6)
        .onChange(of: query) { _, _ in
            // Keep the detail on a visible pane while filtering.
            if let first = matches.first, !matches.contains(selection.pane) { selection.pane = first }
        }
    }

    /// Sidebar headings in pane order.
    private static let groups = SettingsPaneID.allCases.map(\.group).reduce(into: [String]()) {
        if !$0.contains($1) { $0.append($1) }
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
