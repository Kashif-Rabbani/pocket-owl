// SPDX-License-Identifier: GPL-3.0-or-later
// Row + close-button interaction follows Stats' process list.
import SwiftUI

/// Top processes by memory. Click a row to reveal its X; click the X to quit the process.
struct ProcessList: View {
    @ObservedObject var model: MemoryModel

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Process")
                Spacer()
                Text("Usage")
            }
            .font(.system(size: 11))
            .foregroundStyle(.secondary)
            .frame(height: 22)
            if model.processes.isEmpty {
                Text("Loading…").font(.system(size: 11)).foregroundStyle(.secondary).frame(height: 22)
            }
            ForEach(model.processes) { item in
                ProcessRow(item: item, selected: model.selected == item.id, killing: model.killing == item.id,
                           onSelect: { model.selected = model.selected == item.id ? nil : item.id },
                           onKill: { model.quit(item) })
            }
        }
    }
}

private struct ProcessRow: View {
    var item: ProcessItem
    var selected: Bool
    var killing: Bool
    var onSelect: () -> Void
    var onKill: () -> Void

    var body: some View {
        HStack(spacing: 6) {
            Group {
                if let icon = item.icon {
                    Image(nsImage: icon).resizable()
                } else {
                    Image(systemName: "app.dashed").resizable().foregroundStyle(.secondary)
                }
            }
            .frame(width: 14, height: 14)
            Text(item.name).lineLimit(1).truncationMode(.tail)
            Spacer(minLength: 4)
            Text(MemoryMath.format(bytes: item.sample.row.bytes)).monospacedDigit()
            if killing {
                ProgressView().controlSize(.mini).frame(width: 16)
            } else if selected {
                Button(action: onKill) {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.red)
                }
                .buttonStyle(.plain)
                .frame(width: 16)
                .disabled(item.sample.identity == nil)
                .help(item.sample.identity == nil ? "Can't quit this process" : "Quit \(item.name)")
                .accessibilityLabel("Quit \(item.name)")
            }
        }
        .font(.system(size: 12))
        .frame(height: 22)
        .padding(.horizontal, 4)
        .background(RoundedRectangle(cornerRadius: 4).fill(selected ? Color.primary.opacity(0.1) : .clear))
        .contentShape(Rectangle())
        .onTapGesture(perform: onSelect)
        .accessibilityAddTraits(.isButton)
    }
}
