// SPDX-License-Identifier: GPL-3.0-or-later
import KeepAwakeKit
import StorageKit
import SwiftUI

struct PopoverView: View {
    enum Tab: String, CaseIterable, Identifiable {
        case keepAwake = "Keep Awake"
        case storage = "Storage"
        var id: Self { self }
    }

    let openSettings: () -> Void
    let quit: () -> Void
    @State private var tab: Tab = .keepAwake

    var body: some View {
        VStack(spacing: 0) {
            Picker("", selection: $tab) {
                ForEach(Tab.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .padding(10)

            Group {
                switch tab {
                case .keepAwake: KeepAwakeFeature.shared.panelView()
                case .storage: StorageFeature.shared.diskCardView()
                }
            }
            .frame(maxWidth: .infinity, alignment: .top)

            Divider()
            HStack {
                Button("Settings…", action: openSettings)
                    .keyboardShortcut(",", modifiers: .command)
                Spacer()
                Button("Quit Nook", action: quit)
                    .keyboardShortcut("q", modifiers: .command)
            }
            .buttonStyle(.borderless)
            .padding(10)
        }
        .frame(width: 340)
    }
}
