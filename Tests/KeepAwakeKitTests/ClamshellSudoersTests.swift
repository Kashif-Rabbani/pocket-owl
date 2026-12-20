// SPDX-License-Identifier: GPL-3.0-or-later
// Exact strings for the one root action, and the command flow with an injected runner.
// Nothing here starts a process.
import XCTest
import OwlCore
@testable import KeepAwakeKit

final class ClamshellSudoersTests: XCTestCase {
    private let expectedInstall501 =
        "/bin/mkdir -p /etc/sudoers.d"
        + " && /bin/echo '#501 ALL=(root) NOPASSWD: /usr/bin/pmset disablesleep 1, /usr/bin/pmset disablesleep 0'"
        + " > /etc/sudoers.d/pocketowl-clamshell.tmp"
        + " && /bin/chmod 0440 /etc/sudoers.d/pocketowl-clamshell.tmp"
        + " && /usr/sbin/visudo -c -f /etc/sudoers.d/pocketowl-clamshell.tmp"
        + " && /bin/mv -f /etc/sudoers.d/pocketowl-clamshell.tmp /etc/sudoers.d/pocketowl-clamshell"
        + " || { /bin/rm -f /etc/sudoers.d/pocketowl-clamshell.tmp; exit 1; }"

    func testRuleIsExact() {
        XCTAssertEqual(ClamshellRule.clamshellRule(uid: 501),
                       "#501 ALL=(root) NOPASSWD: /usr/bin/pmset disablesleep 1, /usr/bin/pmset disablesleep 0")
        XCTAssertEqual(ClamshellRule.rulePath, "/etc/sudoers.d/pocketowl-clamshell")
    }

    func testInstallCommandIsExactForUid501() {
        XCTAssertEqual(ClamshellRule.installCommand(uid: 501), expectedInstall501)
    }

    func testInstallCommandInterpolatesOnlyTheUid() {
        // Changing the uid changes exactly the "#<uid>" token and nothing else.
        for uid: uid_t in [0, 7, 12345, uid_t.max] {
            XCTAssertEqual(ClamshellRule.installCommand(uid: uid),
                           expectedInstall501.replacingOccurrences(of: "#501 ", with: "#\(uid) "))
        }
        XCTAssertEqual(expectedInstall501.components(separatedBy: "501").count, 2, "uid appears once")
        // Every binary in the root script is absolute.
        for binary in ["mkdir", "echo", "chmod", "visudo", "mv", "rm"] {
            XCTAssertFalse(expectedInstall501.contains(" \(binary) "), binary)
            XCTAssertFalse(expectedInstall501.hasPrefix("\(binary) "), binary)
        }
    }

    func testRemoveAndToggleCommandsAreExact() {
        XCTAssertEqual(ClamshellRule.removeCommand, "/bin/rm -f /etc/sudoers.d/pocketowl-clamshell")
        XCTAssertEqual(ClamshellRule.toggleOnArguments, ["-n", "/usr/bin/pmset", "disablesleep", "1"])
        XCTAssertEqual(ClamshellRule.toggleOffArguments, ["-n", "/usr/bin/pmset", "disablesleep", "0"])
    }

    func testAppleScriptSourceShape() {
        XCTAssertEqual(ClamshellRule.appleScriptSource(command: "/bin/rm -f /x", prompt: "Say \"hi\" \\ ok"),
                       "do shell script \"/bin/rm -f /x\" with administrator privileges with prompt \"Say \\\"hi\\\" \\\\ ok\"")
    }

    func testSleepDisabledParsesPmsetOutput() {
        XCTAssertTrue(ClamshellRule.sleepDisabled(inPmsetOutput: "System-wide power settings:\n SleepDisabled\t\t1\n"))
        XCTAssertTrue(ClamshellRule.sleepDisabled(inPmsetOutput: " SleepDisabled 1"))
        XCTAssertFalse(ClamshellRule.sleepDisabled(inPmsetOutput: " SleepDisabled\t\t0\n"))
        XCTAssertFalse(ClamshellRule.sleepDisabled(inPmsetOutput: "Currently in use:\n standby 1\n"))
        XCTAssertFalse(ClamshellRule.sleepDisabled(inPmsetOutput: ""))
    }

    // MARK: - Runner flow

    private final class FakeRunner: @unchecked Sendable {
        var calls: [(Proc.Tool, [String])] = []
        var pmsetOutput = " SleepDisabled\t\t0\n"
        var sudoStatus: Int32 = 0
        var osascriptStatus: Int32 = 0
        let lock = NSLock()

        func run(_ tool: Proc.Tool, _ args: [String], _ timeout: TimeInterval) -> (status: Int32, stdout: String) {
            lock.lock(); defer { lock.unlock() }
            calls.append((tool, args))
            switch tool {
            case .pmset: return (0, pmsetOutput)
            case .sudo: return (sudoStatus, "")
            case .osascript: return (osascriptStatus, "")
            case .top: return (-1, "")
            }
        }
    }

    private func make(_ fake: FakeRunner) -> ClamshellSudoers {
        ClamshellSudoers(runner: fake.run, uid: 501, ruleFileExists: { true }, activateApp: {})
    }

    func testIsConfiguredDoesNotProbeSudoWithoutRuleFile() {
        let fake = FakeRunner()
        let sudoers = ClamshellSudoers(runner: fake.run, uid: 501, ruleFileExists: { false }, activateApp: {})
        XCTAssertFalse(sudoers.isConfigured())
        XCTAssertFalse(sudoers.ruleFilePresent)
        XCTAssertTrue(fake.calls.isEmpty, "no sudo -n attempt (and no failed-auth log) without a rule")
    }

    func testIsConfiguredReappliesCurrentStateThroughSudoN() {
        let fake = FakeRunner()
        fake.pmsetOutput = " SleepDisabled\t\t1\n"
        XCTAssertTrue(make(fake).isConfigured())
        XCTAssertEqual(fake.calls.map(\.0), [.pmset, .sudo])
        XCTAssertEqual(fake.calls[0].1, ["-g"])
        XCTAssertEqual(fake.calls[1].1, ["-n", "/usr/bin/pmset", "disablesleep", "1"])

        let failing = FakeRunner()
        failing.sudoStatus = 1
        XCTAssertFalse(make(failing).isConfigured())
        XCTAssertEqual(failing.calls.last?.1, ["-n", "/usr/bin/pmset", "disablesleep", "0"])
    }

    func testToggleUsesExactSudoArguments() {
        let fake = FakeRunner()
        let sudoers = make(fake)
        XCTAssertTrue(sudoers.pmsetDisableSleep(true))
        XCTAssertTrue(sudoers.pmsetDisableSleep(false))
        XCTAssertEqual(fake.calls.map(\.0), [.sudo, .sudo])
        XCTAssertEqual(fake.calls.map(\.1), [ClamshellRule.toggleOnArguments, ClamshellRule.toggleOffArguments])
    }

    func testInstallRunsOsascriptWithExactSourceThenVerifies() {
        let fake = FakeRunner()
        let done = expectation(description: "install")
        var result: Bool?
        make(fake).install { ok in result = ok; done.fulfill() }
        wait(for: [done], timeout: 5)
        XCTAssertEqual(result, true)
        XCTAssertEqual(fake.calls.first?.0, .osascript)
        XCTAssertEqual(fake.calls.first?.1, [
            "-e",
            "do shell script \"\(expectedInstall501)\" with administrator privileges with prompt \"\(ClamshellRule.installPrompt)\"",
        ])
        XCTAssertEqual(fake.calls.dropFirst().map(\.0), [.pmset, .sudo])
    }

    func testInstallFailsWhenPromptIsCancelled() {
        let fake = FakeRunner()
        fake.osascriptStatus = 1
        let done = expectation(description: "install")
        var result: Bool?
        make(fake).install { ok in result = ok; done.fulfill() }
        wait(for: [done], timeout: 5)
        XCTAssertEqual(result, false)
        XCTAssertEqual(fake.calls.map(\.0), [.osascript], "no verification after a cancelled prompt")
    }

    func testRemoveRunsExactCommand() {
        let fake = FakeRunner()
        let done = expectation(description: "remove")
        make(fake).remove { _ in done.fulfill() }
        wait(for: [done], timeout: 5)
        XCTAssertEqual(fake.calls.map(\.1), [[
            "-e",
            "do shell script \"/bin/rm -f /etc/sudoers.d/pocketowl-clamshell\" with administrator privileges with prompt \"\(ClamshellRule.removePrompt)\"",
        ]])
    }

    func testRestoreSkipsPromptWhenSleepAlreadyEnabled() {
        let fake = FakeRunner()
        let done = expectation(description: "restore")
        var result: Bool?
        make(fake).restoreSleepWithAuthorization(prompt: "x", shouldProceed: { true }) { ok in
            result = ok
            done.fulfill()
        }
        wait(for: [done], timeout: 5)
        XCTAssertEqual(result, true)
        XCTAssertEqual(fake.calls.map(\.0), [.pmset], "no admin prompt when SleepDisabled is already 0")
    }

    // MARK: - Remove waits for the restore it triggers

    private func makePrefs() -> KeepAwakeSettings {
        let name = "pocketowl.keepawake.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        addTeardownBlock { defaults.removePersistentDomain(forName: name) }
        return KeepAwakeSettings(store: Settings(defaults: defaults))
    }

    private static let removeArgs = [
        "-e",
        "do shell script \"/bin/rm -f /etc/sudoers.d/pocketowl-clamshell\" with administrator privileges with prompt \"\(ClamshellRule.removePrompt)\"",
    ]

    /// Sleep disabled (marker set) and the lid option on: Remove turns the option off,
    /// which restores sleep through `sudo -n`. The rule must still exist for that call.
    private func runRemoveWhileRestoring(sudoStatus: Int32) -> (result: Bool?, calls: [(Proc.Tool, [String])]) {
        let prefs = makePrefs()
        prefs[KeepAwakeKeys.lidClosed] = true
        prefs[KeepAwakeKeys.sleepDisabledMarker] = true
        let fake = FakeRunner()
        fake.sudoStatus = sudoStatus
        fake.pmsetOutput = " SleepDisabled\t\t1\n"
        let gate = DispatchSemaphore(value: 0)
        let lid = ClamshellSudoers(runner: { tool, args, timeout in
            if tool == .sudo { gate.wait() }
            return fake.run(tool, args, timeout)
        }, uid: 501, ruleFileExists: { false }, activateApp: {})
        // On the failure path, the auth fallback prompt is "cancelled".
        fake.osascriptStatus = sudoStatus == 0 ? 0 : 1
        let manager = KeepAwakeManager(prefs: prefs, lidControl: lid, readScreenLocked: { false })

        let done = expectation(description: "remove")
        var result: Bool?
        manager.removeClamshellRule { ok in result = ok; done.fulfill() }
        XCTAssertFalse(manager.clamshellPreferred)
        // The restore is blocked in sudo; the rule removal must not have started.
        Thread.sleep(forTimeInterval: 0.3)
        fake.lock.lock()
        let early = fake.calls.map(\.1)
        fake.lock.unlock()
        XCTAssertFalse(early.contains(Self.removeArgs), "rm ran before the restore finished")
        gate.signal()
        wait(for: [done], timeout: 5)
        fake.lock.lock(); defer { fake.lock.unlock() }
        return (result, fake.calls)
    }

    func testRemoveRunsOnlyAfterSudoRestoreSucceeds() {
        let (result, calls) = runRemoveWhileRestoring(sudoStatus: 0)
        XCTAssertEqual(result, true)
        let restore = calls.firstIndex { $0.0 == .sudo && $0.1 == ClamshellRule.toggleOffArguments }
        let remove = calls.firstIndex { $0.1 == Self.removeArgs }
        XCTAssertNotNil(restore)
        XCTAssertNotNil(remove)
        if let restore, let remove { XCTAssertLessThan(restore, remove) }
    }

    func testRemoveIsRefusedWhenRestoreFails() {
        let (result, calls) = runRemoveWhileRestoring(sudoStatus: 1)
        XCTAssertEqual(result, false)
        XCTAssertFalse(calls.contains { $0.1 == Self.removeArgs },
                       "the rule stays while sleep may still be disabled")
    }
}
