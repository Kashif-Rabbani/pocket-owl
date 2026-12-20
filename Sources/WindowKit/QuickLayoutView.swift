// SPDX-License-Identifier: GPL-3.0-or-later
// Pocket Owl popover grid of window layouts. Original Pocket Owl code, 2026.
import AppKit
import OwlCore
import SwiftUI

struct QuickLayoutView: View {
    let actions: [WindowAction]
    let target: () -> pid_t?
    let openShortcuts: () -> Void
    let run: (WindowAction, pid_t?) -> Void

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 6), count: 6)

    var body: some View {
        // Re-reads the Accessibility grant while the popover is open.
        TimelineView(.periodic(from: .now, by: 2)) { _ in
            let trusted = Permissions.accessibilityTrusted
            VStack(alignment: .leading, spacing: 8) {
                LazyVGrid(columns: columns, spacing: 6) {
                    ForEach(actions, id: \.self) { action in
                        let title = action.displayName ?? action.name
                        Button { run(action, target()) } label: {
                            Image(nsImage: action.image)
                                .renderingMode(.template)
                                .foregroundStyle(.primary)
                        }
                        .buttonStyle(GridButtonStyle())
                        .help(title)
                        .accessibilityLabel(title)
                        .disabled(!trusted)
                    }
                }
                if trusted { hint } else { permission }
            }
        }
    }

    private var hint: some View {
        HStack(spacing: 4) {
            Text(Self.hintText(left: ShortcutCycle.shortcut(for: .leftHalf)?.description,
                               maximize: ShortcutCycle.shortcut(for: .maximize)?.description))
                .lineLimit(1)
            Spacer(minLength: 4)
            Button("Customize…", action: openShortcuts)
                .buttonStyle(.borderless)
        }
        .font(.system(size: 10))
        .foregroundStyle(.secondary)
    }

    private var permission: some View {
        HStack {
            Text("Needs Accessibility permission")
                .font(.system(size: 10))
                .foregroundStyle(.red)
            Spacer()
            Button("Grant…") {
                _ = Permissions.requestAccessibility()
                Permissions.openAccessibilitySettings()
            }
            .controlSize(.small)
        }
    }

    /// "⌥⌘← Left Half · ⌥⌘F Maximize"; shortcuts that are off are left out.
    static func hintText(left: String?, maximize: String?) -> String {
        let parts = [left.map { "\($0) Left Half" }, maximize.map { "\($0) Maximize" }].compactMap { $0 }
        return parts.isEmpty ? "No layout shortcuts set" : parts.joined(separator: " · ")
    }
}

private struct GridButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .frame(maxWidth: .infinity, minHeight: 30, maxHeight: 30)
            .background(RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(Color.primary.opacity(configuration.isPressed ? 0.16 : 0.08)))
            .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            .opacity(isEnabled ? 1 : 0.4)
    }
}
