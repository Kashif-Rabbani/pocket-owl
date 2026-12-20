// SPDX-License-Identifier: GPL-3.0-or-later
// The only `kill(` user in Pocket Owl (PLAN.md section 2, kill flow). No shell, no admin kill.
import AppKit
import Darwin
import OwlCore

/// Identity of a sampled process, captured right after `top` ran. Used to detect pid reuse.
public struct ProcIdentity: Sendable, Equatable {
    public var pid: pid_t
    public var name: String
    public var startTime: UInt64   // microseconds since 1970

    public init(pid: pid_t, name: String, startTime: UInt64) {
        self.pid = pid
        self.name = name
        self.startTime = startTime
    }
}

public struct ProcInfo: Sendable, Equatable {
    public var uid: uid_t        // effective
    public var ruid: uid_t       // real
    public var name: String
    public var startTime: UInt64
    public var zombie: Bool

    public init(uid: uid_t, ruid: uid_t, name: String, startTime: UInt64, zombie: Bool = false) {
        self.uid = uid
        self.ruid = ruid
        self.name = name
        self.startTime = startTime
        self.zombie = zombie
    }
}

public protocol ProcessInfoProvider: Sendable {
    func info(pid: pid_t) -> ProcInfo?
}

/// `proc_pidinfo(PROC_PIDTBSDINFO)`: works for our own processes without privileges.
public struct LiveProcessInfoProvider: ProcessInfoProvider {
    public init() {}

    public func info(pid: pid_t) -> ProcInfo? {
        var bsd = proc_bsdinfo()
        let size = Int32(MemoryLayout<proc_bsdinfo>.size)
        guard pid > 0, proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &bsd, size) == size else { return nil }
        let name = withUnsafeBytes(of: bsd.pbi_comm) { raw in
            String(decoding: raw.prefix(while: { $0 != 0 }), as: UTF8.self)
        }
        return ProcInfo(uid: bsd.pbi_uid, ruid: bsd.pbi_ruid, name: name,
                        startTime: bsd.pbi_start_tvsec &* 1_000_000 &+ bsd.pbi_start_tvusec,
                        zombie: bsd.pbi_status == UInt32(SZOMB))
    }
}

@MainActor
public final class ProcessTerminator {
    public enum Refusal: Error, Equatable {
        case protectedPID, ownProcess, gone, otherUser, reused
    }

    public enum Outcome: Equatable {
        case refused(Refusal), terminated, forceKilled, cancelled, stillRunning
    }

    private let provider: ProcessInfoProvider
    private let ownPID: pid_t
    private let uid: uid_t
    private let grace: Duration
    private let confirmForce: @MainActor (String) -> Bool
    private let graceful: @MainActor (pid_t) -> Void
    private let force: @MainActor (pid_t) -> Void
    private let log = Log.make("memory")

    public init(provider: ProcessInfoProvider = LiveProcessInfoProvider(),
                ownPID: pid_t = getpid(), uid: uid_t = getuid(), grace: Duration = .seconds(3),
                confirmForce: @escaping @MainActor (String) -> Bool = ProcessTerminator.confirmForceQuit,
                graceful: @escaping @MainActor (pid_t) -> Void = ProcessTerminator.sendGraceful,
                force: @escaping @MainActor (pid_t) -> Void = { _ = kill($0, SIGKILL) }) {
        self.provider = provider
        self.ownPID = ownPID
        self.uid = uid
        self.grace = grace
        self.confirmForce = confirmForce
        self.graceful = graceful
        self.force = force
    }

    /// Guards from PLAN.md: pid > 1, not Pocket Owl, same user, and the same process that was sampled.
    public func validate(_ target: ProcIdentity) -> Refusal? {
        guard target.pid > 1 else { return .protectedPID }
        guard target.pid != ownPID else { return .ownProcess }
        guard let info = provider.info(pid: target.pid), !info.zombie else { return .gone }
        guard info.uid == uid, info.ruid == uid else { return .otherUser }
        guard info.startTime == target.startTime, info.name == target.name else { return .reused }
        return nil
    }

    /// Graceful quit, wait up to `grace`, then SIGKILL only after the user confirms.
    public func terminate(_ target: ProcIdentity, displayName: String) async -> Outcome {
        if let refusal = validate(target) {
            log.notice("kill refused: \(String(describing: refusal), privacy: .private)")
            return .refused(refusal)
        }
        graceful(target.pid)
        if await waitForExit(target) { return .terminated }

        guard confirmForce(displayName) else { return .cancelled }
        // The modal may have been open for a while: the process could have exited and its pid
        // been reused. Re-check everything right before SIGKILL.
        if let refusal = validate(target) {
            return refusal == .gone ? .terminated : .refused(refusal)
        }
        force(target.pid)
        return await waitForExit(target) ? .forceKilled : .stillRunning
    }

    private func isAlive(_ target: ProcIdentity) -> Bool {
        guard let info = provider.info(pid: target.pid), !info.zombie else { return false }
        return info.startTime == target.startTime
    }

    private func waitForExit(_ target: ProcIdentity) async -> Bool {
        let clock = ContinuousClock()
        let deadline = clock.now + grace
        while clock.now < deadline {
            if !isAlive(target) { return true }
            try? await Task.sleep(for: .milliseconds(100))
        }
        return !isAlive(target)
    }

    public static func sendGraceful(_ pid: pid_t) {
        if let app = NSRunningApplication(processIdentifier: pid), app.terminate() { return }
        _ = kill(pid, SIGTERM)
    }

    public static func confirmForceQuit(_ name: String) -> Bool {
        Confirm.destructive(title: "Force quit \(name)?",
                            detail: "It did not quit within 3 seconds. Unsaved changes will be lost.",
                            button: "Force Quit")
    }
}
