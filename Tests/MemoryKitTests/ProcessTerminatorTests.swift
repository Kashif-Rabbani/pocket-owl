// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation
import XCTest
@testable import MemoryKit

/// Injected process table. Thread-safe because the provider protocol is Sendable.
final class FakeProvider: ProcessInfoProvider, @unchecked Sendable {
    private let lock = NSLock()
    private var table: [pid_t: ProcInfo]
    init(_ table: [pid_t: ProcInfo]) { self.table = table }
    func info(pid: pid_t) -> ProcInfo? { lock.withLock { table[pid] } }
    func set(_ pid: pid_t, _ info: ProcInfo?) { lock.withLock { table[pid] = info } }
}

@MainActor
final class ProcessTerminatorTests: XCTestCase {
    private let me: uid_t = 501
    private let ownPID: pid_t = 4242
    private let target = ProcIdentity(pid: 777, name: "sleep", startTime: 1_700_000_000_000_000)
    private var signals: [String] = []
    private var confirms: [String] = []

    private func live(_ name: String = "sleep", start: UInt64 = 1_700_000_000_000_000, uid: uid_t = 501, ruid: uid_t = 501) -> ProcInfo {
        ProcInfo(uid: uid, ruid: ruid, name: name, startTime: start)
    }

    private func make(_ provider: FakeProvider, confirm: Bool = true,
                      onGraceful: @escaping @MainActor () -> Void = {},
                      onForce: @escaping @MainActor () -> Void = {}) -> ProcessTerminator {
        ProcessTerminator(provider: provider, ownPID: ownPID, uid: me, grace: .milliseconds(300),
                          confirmForce: { [unowned self] name in confirms.append(name); return confirm },
                          graceful: { [unowned self] pid in signals.append("TERM \(pid)"); onGraceful() },
                          force: { [unowned self] pid in signals.append("KILL \(pid)"); onForce() })
    }

    func testGuardsRefuseProtectedOwnOtherUserAndReusedPIDs() {
        let p = FakeProvider([
            0: live(), 1: live("launchd", uid: 0, ruid: 0), ownPID: live("PocketOwl"),
            777: live(), 800: live(uid: 0), 801: live(ruid: 0),
            802: live(start: 1), 803: live("other"),
            804: ProcInfo(uid: 501, ruid: 501, name: "sleep", startTime: target.startTime, zombie: true),
        ])
        let t = make(p)
        func id(_ pid: pid_t) -> ProcIdentity { ProcIdentity(pid: pid, name: target.name, startTime: target.startTime) }
        XCTAssertEqual(t.validate(id(0)), .protectedPID)
        XCTAssertEqual(t.validate(id(1)), .protectedPID)
        XCTAssertEqual(t.validate(id(-1)), .protectedPID)
        XCTAssertEqual(t.validate(id(ownPID)), .ownProcess)
        XCTAssertEqual(t.validate(id(800)), .otherUser)       // effective uid mismatch
        XCTAssertEqual(t.validate(id(801)), .otherUser)       // real uid mismatch
        XCTAssertEqual(t.validate(id(802)), .reused)          // start time mismatch
        XCTAssertEqual(t.validate(id(803)), .reused)          // name mismatch
        XCTAssertEqual(t.validate(id(804)), .gone)            // zombie
        XCTAssertEqual(t.validate(id(999)), .gone)            // not running
        XCTAssertNil(t.validate(id(777)))
    }

    func testRefusedTargetSendsNoSignal() async {
        let t = make(FakeProvider([777: live(uid: 0)]))
        let outcome = await t.terminate(target, displayName: "sleep")
        XCTAssertEqual(outcome, .refused(.otherUser))
        XCTAssertEqual(signals, [])
        XCTAssertEqual(confirms, [])
    }

    func testGracefulExitNeedsNoConfirmation() async {
        let p = FakeProvider([777: live()])
        let t = make(p, onGraceful: { p.set(777, nil) })
        let outcome = await t.terminate(target, displayName: "sleep")
        XCTAssertEqual(outcome, .terminated)
        XCTAssertEqual(signals, ["TERM 777"])
        XCTAssertEqual(confirms, [])
    }

    func testPIDReusedDuringGraceCountsAsExited() async {
        let p = FakeProvider([777: live()])
        let t = make(p, onGraceful: { p.set(777, self.live(start: 5)) })
        let outcome = await t.terminate(target, displayName: "sleep")
        XCTAssertEqual(outcome, .terminated)
        XCTAssertEqual(signals, ["TERM 777"])   // never SIGKILL a different process
    }

    func testStubbornProcessIsForceKilledOnlyAfterConfirm() async {
        let p = FakeProvider([777: live()])
        let t = make(p, confirm: true, onForce: { p.set(777, nil) })
        let outcome = await t.terminate(target, displayName: "Stubborn")
        XCTAssertEqual(outcome, .forceKilled)
        XCTAssertEqual(signals, ["TERM 777", "KILL 777"])
        XCTAssertEqual(confirms, ["Stubborn"])
    }

    func testDecliningConfirmationSendsNoSIGKILL() async {
        let t = make(FakeProvider([777: live()]), confirm: false)
        let outcome = await t.terminate(target, displayName: "Stubborn")
        XCTAssertEqual(outcome, .cancelled)
        XCTAssertEqual(signals, ["TERM 777"])
    }

    func testGuardsRecheckedAfterConfirm() async {
        let p = FakeProvider([777: live()])
        // While the dialog is open the pid gets reused by another user's process.
        let t = ProcessTerminator(provider: p, ownPID: ownPID, uid: me, grace: .milliseconds(200),
                                  confirmForce: { _ in p.set(777, self.live(uid: 0)); return true },
                                  graceful: { [unowned self] _ in signals.append("TERM") },
                                  force: { [unowned self] _ in signals.append("KILL") })
        let outcome = await t.terminate(target, displayName: "x")
        XCTAssertEqual(outcome, .refused(.otherUser))
        XCTAssertEqual(signals, ["TERM"])
    }

    func testLiveProviderSeesOwnProcess() throws {
        let info = try XCTUnwrap(LiveProcessInfoProvider().info(pid: getpid()))
        XCTAssertEqual(info.uid, getuid())
        XCTAssertEqual(info.ruid, getuid())
        XCTAssertFalse(info.name.isEmpty)
        XCTAssertFalse(info.zombie)
        let now = UInt64(Date().timeIntervalSince1970 * 1_000_000)
        XCTAssertLessThan(info.startTime, now)
        XCTAssertGreaterThan(info.startTime, now - 86_400_000_000)   // started within the last day
        XCTAssertNil(LiveProcessInfoProvider().info(pid: -3))
        // Real guard: the default terminator refuses Pocket Owl's own pid and launchd.
        let t = ProcessTerminator()
        XCTAssertEqual(t.validate(ProcIdentity(pid: getpid(), name: info.name, startTime: info.startTime)), .ownProcess)
        XCTAssertEqual(t.validate(ProcIdentity(pid: 1, name: "launchd", startTime: 0)), .protectedPID)
    }
}

final class ProcessSamplerTests: XCTestCase {
    func testIdentifyCapturesStartTimeAndDropsMismatches() {
        let p = FakeProvider([
            10: ProcInfo(uid: 501, ruid: 501, name: "Google Chrome He", startTime: 99),
            11: ProcInfo(uid: 501, ruid: 501, name: "java", startTime: 5),
            12: ProcInfo(uid: 501, ruid: 501, name: "zsh", startTime: 7, zombie: true),
            13: ProcInfo(uid: 501, ruid: 501, name: "Xcode", startTime: 8),
        ])
        let rows = [
            ProcRow(pid: 10, name: "Google Chrome He", bytes: 1),   // exact
            ProcRow(pid: 11, name: "Notes", bytes: 1),              // pid reused by another program
            ProcRow(pid: 12, name: "zsh", bytes: 1),                // zombie
            ProcRow(pid: 13, name: "Xcode Helper", bytes: 1),       // top name longer: prefix ok
            ProcRow(pid: 14, name: "gone", bytes: 1),               // exited
        ]
        let out = ProcessSampler.identify(rows, provider: p)
        XCTAssertEqual(out.map(\.row), rows)
        XCTAssertEqual(out[0].identity, ProcIdentity(pid: 10, name: "Google Chrome He", startTime: 99))
        XCTAssertNil(out[1].identity)
        XCTAssertNil(out[2].identity)
        XCTAssertEqual(out[3].identity, ProcIdentity(pid: 13, name: "Xcode", startTime: 8))
        XCTAssertNil(out[4].identity)
    }

    func testLiveSampleThroughProcReturnsIdentifiedRows() {
        // Runs the real /usr/bin/top via OwlCore.Proc (no shell); at least some rows are ours.
        let rows = ProcessSampler.sample()
        XCTAssertFalse(rows.isEmpty)
        XCTAssertLessThanOrEqual(rows.count, 8)
        XCTAssertTrue(rows.allSatisfy { $0.row.pid > 0 && $0.row.bytes > 0 })
        XCTAssertTrue(rows.contains { $0.identity != nil })
    }
}
