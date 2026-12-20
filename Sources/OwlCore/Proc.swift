// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

/// The only place Pocket Owl starts a child process. A closed set of tools at fixed absolute
/// paths, argv passed as an array (no shell), empty environment except PATH and LC_ALL.
/// Blocking: call off the main thread.
public enum Proc {
    public enum Tool: Sendable, CaseIterable {
        case top, pmset, sudo, osascript

        public var path: String {
            switch self {
            case .top: "/usr/bin/top"
            case .pmset: "/usr/bin/pmset"
            case .sudo: "/usr/bin/sudo"
            case .osascript: "/usr/bin/osascript"
            }
        }
    }

    static let environment = ["PATH": "/usr/bin:/bin:/usr/sbin:/sbin", "LC_ALL": "C"]

    /// Status -1 means the tool could not start or was killed after `timeout` seconds.
    public static func run(_ tool: Tool, _ args: [String], timeout: TimeInterval) -> (status: Int32, stdout: String) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: tool.path)
        process.arguments = args
        process.environment = environment
        process.currentDirectoryURL = URL(fileURLWithPath: "/")
        process.standardInput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        let pipe = Pipe()
        process.standardOutput = pipe

        let exited = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in exited.signal() }
        do {
            try process.run()
        } catch {
            return (-1, "")
        }

        // Drain stdout concurrently so a full pipe can't block the child.
        let output = OutputBox()
        let drained = DispatchSemaphore(value: 0)
        let reader = pipe.fileHandleForReading
        DispatchQueue.global(qos: .utility).async {
            output.data = reader.readDataToEndOfFile()
            drained.signal()
        }

        let deadline = DispatchTime.now() + timeout
        if exited.wait(timeout: deadline) == .timedOut {
            // SIGTERM, then bounded waits: a child ignoring SIGTERM or a grandchild holding
            // the pipe open must not block the caller past the timeout.
            process.terminate()
            if exited.wait(timeout: .now() + 2) == .timedOut {
                // Ignored SIGTERM: the caller is told -1, so the child must not live on
                // and finish its work later (e.g. an admin install reported as failed).
                kill(process.processIdentifier, SIGKILL)
                _ = exited.wait(timeout: .now() + 1)
            }
            _ = drained.wait(timeout: .now() + 1)
            return (-1, "")
        }
        // A grandchild that inherited stdout can keep the pipe open after the child exits;
        // never wait past the caller's deadline (plus a short grace) for EOF.
        if drained.wait(timeout: max(deadline, .now() + 1)) == .timedOut {
            return (process.terminationStatus, "")
        }
        return (process.terminationStatus, String(decoding: output.data, as: UTF8.self))
    }

    private final class OutputBox: @unchecked Sendable {
        var data = Data()
    }
}
