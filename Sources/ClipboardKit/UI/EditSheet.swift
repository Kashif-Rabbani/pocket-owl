// SPDX-License-Identifier: GPL-3.0-or-later
import SwiftUI

/// "Edit Content" (⌘E): inline editor over the panel. ⌘S or ⌘↵ saves, Esc cancels.
struct EditSheet: View {
    @ObservedObject var model: PanelModel
    var focus: FocusState<PanelModel.Focus?>.Binding

    var body: some View {
        ZStack {
            Color.black.opacity(0.45)
            VStack(alignment: .leading, spacing: 10) {
                Text("Edit Content").font(.system(size: 14, weight: .semibold))
                TextEditor(text: $model.editText)
                    .font(.system(size: 12, design: .monospaced))
                    .scrollContentBackground(.hidden)
                    .padding(6)
                    .background(RoundedRectangle(cornerRadius: 6).fill(Color.black.opacity(0.3)))
                    .focused(focus, equals: .editor)
                HStack {
                    Text("\(model.editText.count) characters").foregroundStyle(.secondary).font(.system(size: 11))
                    Spacer()
                    Button("Cancel") { model.dismissOverlay() }
                    Button("Save") { model.saveEdit() }
                        .keyboardShortcut("s", modifiers: .command)
                        .disabled(model.editText.isEmpty)
                }
            }
            .padding(16)
            .frame(width: 560, height: 340)
            .background(VisualEffect(material: .menu))
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.white.opacity(0.12)))
        }
    }
}
