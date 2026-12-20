// SPDX-License-Identifier: GPL-3.0-or-later
import AppKit
import NookCore

/// One row of the top-processes list.
public struct SampledProcess: Sendable, Equatable {
    public var row: ProcRow
    /// nil when the process could not be re-identified (exited, other user, name mismatch):
    /// such rows can be shown but never killed.
    public var identity: ProcIdentity?
}

/// Runs `top` through NookCore.Proc only while the popup is open, every 2 s, off the main thread.
@MainActor
final class ProcessSampler {
    var onUpdate: (([SampledProcess]) -> Void)?
    private var task: Task<Void, Never>?
    var isRunning: Bool { task != nil }

    func start() {
        guard task == nil else { return }
        task = Task { [weak self] in
            while !Task.isCancelled {
                let rows = await Task.detached(priority: .utility) { ProcessSampler.sample() }.value
                guard !Task.isCancelled else { break }
                self?.onUpdate?(rows)
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }

    func stop() {
        task?.cancel()
        task = nil
    }

    func refreshNow() {
        guard isRunning else { return }
        stop()
        start()
    }

    nonisolated static func sample(provider: ProcessInfoProvider = LiveProcessInfoProvider()) -> [SampledProcess] {
        let result = Proc.run(.top, TopParser.arguments, timeout: 10)
        guard result.status == 0 else { return [] }
        return identify(TopParser.parse(result.stdout), provider: provider)
    }

    /// Captures name + start time right after top ran, for the terminator's pid-reuse check.
    /// top truncates COMMAND, so either name may be a prefix of the other.
    nonisolated static func identify(_ rows: [ProcRow], provider: ProcessInfoProvider) -> [SampledProcess] {
        rows.map { row in
            guard let info = provider.info(pid: row.pid), !info.zombie, !info.name.isEmpty,
                  info.name.hasPrefix(row.name) || row.name.hasPrefix(info.name) else {
                return SampledProcess(row: row, identity: nil)
            }
            return SampledProcess(row: row, identity: ProcIdentity(pid: row.pid, name: info.name, startTime: info.startTime))
        }
    }
}
