// SPDX-License-Identifier: GPL-3.0-or-later
// Pocket Owl v2 popover: every feature visible at once, no tabs (DESIGN-v2.md).
import AppKit
import ClipboardKit
import KeepAwakeKit
import OwlCore
import MemoryKit
import StorageKit
import SwiftUI
import WindowKit

struct PopoverView: View {
    let target: () -> pid_t?
    let anchor: () -> NSView?
    let dismiss: () -> Void
    let openSettings: (String?) -> Void
    let quit: () -> Void

    @ObservedObject private var awake = KeepAwakeFeature.shared
    @State private var contentHeight: CGFloat = 600
    @AppStorage(AppearanceKeys.background.name) private var background = AppearanceKeys.background.defaultValue

    // Built once: the facades hand back fresh AnyViews on every call.
    private let keepAwake = KeepAwakeFeature.shared.panelView()
    private let storage = StorageFeature.shared.diskCardView()

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            ScrollView {
                sections
                    .padding(12)
                    .background(GeometryReader { proxy in
                        Color.clear.preference(key: ContentHeightKey.self, value: proxy.size.height)
                    })
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(height: min(contentHeight, maxScrollHeight))
            .onPreferenceChange(ContentHeightKey.self) { contentHeight = $0 }
            Divider()
            footer
        }
        .frame(width: 360)
        .background(background == .solid ? Color(nsColor: .windowBackgroundColor) : .clear)
    }

    /// Screen height minus 24 pt, minus the fixed header and footer.
    private var maxScrollHeight: CGFloat {
        let screen = NSScreen.main?.visibleFrame.height ?? 800
        return max(200, screen - 24 - 44 - 40 - 2)
    }

    private var header: some View {
        HStack(spacing: 8) {
            Image(nsImage: OwlGlyph.image(size: 22))
                .renderingMode(.template)
                .foregroundStyle(.primary)
                .accessibilityHidden(true)
            Text("Pocket Owl").font(.system(size: 15, weight: .semibold))
            Spacer()
            Text(awake.statusText ?? "Idle")
                .font(.system(size: 11))
                .monospacedDigit()
                .foregroundStyle(awake.statusText == nil ? Color.secondary : Color.accentColor)
        }
        .padding(.horizontal, 12)
        .frame(height: 44)
    }

    private var sections: some View {
        VStack(alignment: .leading, spacing: 14) {
            section("Keep Awake", symbol: "cup.and.saucer") { keepAwake }
            section("Windows", symbol: "rectangle.split.2x2") {
                card(WindowFeature.shared.quickLayoutView(target: target, openShortcuts: { openSettings("Windows") }))
            }
            section("Clipboard", symbol: "doc.on.clipboard",
                    action: ("Open history" + (ClipboardFeature.shared.historyHotkeyText.map { " " + $0 } ?? ""), {
                        dismiss()
                        ClipboardFeature.shared.showPanel()
                    })) {
                card(ClipboardFeature.shared.recentView(dismiss: dismiss))
            }
            section("Memory", symbol: "memorychip") {
                MemoryFeature.shared.compactView(anchor: anchor, dismiss: dismiss)
            }
            section("Storage", symbol: "internaldrive") { storage }
        }
    }

    private var footer: some View {
        HStack {
            Button { openSettings(nil) } label: { Label("Settings", systemImage: "gearshape") }
                .keyboardShortcut(",", modifiers: .command)
            Spacer()
            Button(action: quit) { Label("Quit", systemImage: "power") }
                .keyboardShortcut("q", modifiers: .command)
        }
        .buttonStyle(.borderless)
        .padding(.horizontal, 12)
        .frame(height: 40)
    }

    private func section<Content: View>(_ title: String, symbol: String, action: (String, () -> Void)? = nil,
                                        @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 5) {
                Image(systemName: symbol).font(.system(size: 12))
                Text(title).font(.system(size: 11, weight: .semibold))
                Spacer()
                if let action {
                    Button(action.0, action: action.1)
                        .buttonStyle(.borderless)
                        .font(.system(size: 11))
                }
            }
            .foregroundStyle(.secondary)
            .accessibilityAddTraits(.isHeader)
            content()
        }
    }

    private func card(_ content: AnyView) -> some View {
        content
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .owlCard()
    }
}

private struct ContentHeightKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}
