// SPDX-License-Identifier: GPL-3.0-or-later
// Active menu-bar icon (5 Nook-mark variants, 4 SF Symbols) and its color (6 choices).
import SwiftUI

struct KeepAwakeIconPicker: View {
    @ObservedObject var prefs: KeepAwakeSettings

    private var icon: KeepAwakeActiveIcon { prefs[KeepAwakeKeys.activeIcon] }
    private var tint: KeepAwakeIconTint { prefs[KeepAwakeKeys.iconTint] }

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            header("Active icon", value: icon.title)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 5), spacing: 6) {
                ForEach(KeepAwakeActiveIcon.allCases) { choice in
                    Button {
                        prefs[KeepAwakeKeys.activeIcon] = choice
                    } label: {
                        Group {
                            if let image = KeepAwakeFeature.iconImage(icon: choice, tint: tint, pointSize: 13) {
                                Image(nsImage: image).renderingMode(tint.color == nil ? .template : .original)
                            }
                        }
                            .foregroundStyle(Color.primary)
                            .frame(maxWidth: .infinity, minHeight: 26)
                            .background(tile(selected: choice == icon))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(choice.title)
                    .accessibilityAddTraits(choice == icon ? .isSelected : [])
                }
            }
            header("Active icon color", value: tint.title)
            HStack(spacing: 6) {
                ForEach(KeepAwakeIconTint.allCases) { choice in
                    Button {
                        prefs[KeepAwakeKeys.iconTint] = choice
                    } label: {
                        Group {
                            if let color = choice.color {
                                Circle().fill(Color(nsColor: color)).frame(width: 11, height: 11)
                            } else {
                                Image(systemName: "circle.slash")
                                    .font(.system(size: 12))
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .frame(maxWidth: .infinity, minHeight: 24)
                        .background(tile(selected: choice == tint))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(choice.title)
                    .accessibilityAddTraits(choice == tint ? .isSelected : [])
                }
            }
        }
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.primary.opacity(0.04)))
    }

    private func header(_ title: String, value: String) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.secondary)
            Spacer()
            Text(value)
                .font(.system(size: 10.5))
                .foregroundStyle(.tertiary)
        }
    }

    private func tile(selected: Bool) -> some View {
        RoundedRectangle(cornerRadius: 7, style: .continuous)
            .fill(Color.primary.opacity(selected ? 0.10 : 0.05))
            .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous)
                .strokeBorder(selected ? Color.accentColor : Color.clear, lineWidth: 1.5))
    }
}
