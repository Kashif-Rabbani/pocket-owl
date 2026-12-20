// SPDX-License-Identifier: GPL-3.0-or-later
import AppKit
import Combine

struct ProcessItem: Identifiable {
    var id: pid_t { sample.row.pid }
    var sample: SampledProcess
    var name: String
    var icon: NSImage?
}

/// State behind the RAM popup and label. Main actor only.
@MainActor
final class MemoryModel: ObservableObject {
    @Published private(set) var usage: MemoryUsage?
    @Published private(set) var history = History<Double>(capacity: 120)
    @Published private(set) var processes: [ProcessItem] = []
    @Published var selected: pid_t?
    @Published private(set) var killing: pid_t?
    /// Mirrors the "Show RAM in menu bar" setting.
    @Published var menuBarItemVisible = true

    let sampler = ProcessSampler()
    private let terminator: ProcessTerminator

    init(terminator: ProcessTerminator = ProcessTerminator()) {
        self.terminator = terminator
        sampler.onUpdate = { [weak self] in self?.setProcesses($0) }
    }

    func record(_ usage: MemoryUsage) {
        self.usage = usage
        history.append(usage.fraction)
    }

    func setProcesses(_ samples: [SampledProcess]) {
        processes = samples.map { s in
            let app = NSRunningApplication(processIdentifier: s.row.pid)
            return ProcessItem(sample: s, name: app?.localizedName ?? s.row.name, icon: app?.icon)
        }
        if let sel = selected, !processes.contains(where: { $0.id == sel }) { selected = nil }
    }

    func popupClosed() {
        sampler.stop()
        selected = nil
    }

    func quit(_ item: ProcessItem) {
        guard killing == nil, let identity = item.sample.identity else { return }
        killing = item.id
        Task {
            _ = await terminator.terminate(identity, displayName: item.name)
            killing = nil
            selected = nil
            sampler.refreshNow()
        }
    }
}
