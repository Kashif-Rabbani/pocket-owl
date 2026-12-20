// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint
// Modified for Pocket Owl, 2026: merged SudoersSupport, the Sudoers enum and the AdminShell
// parts of ShellSupport; renamed rule file; no legacy paths; install writes a temp file,
// validates it and moves it into place; every child process goes through OwlCore.Proc
// (injectable for tests).
//
// This file is the only place in Pocket Owl where the admin prompt, the rule file and
// its validator are named (security gate, PLAN section 4.2).

import AppKit
import Darwin
import OwlCore

/// Pure strings for the closed-lid mode. Tests assert them exactly.
enum ClamshellRule {
    static let rulePath = "/etc/sudoers.d/pocketowl-clamshell"
    /// sudo ignores files in sudoers.d whose name contains a dot, so a half-written
    /// temp file is never read as a rule.
    static let tempPath = "/etc/sudoers.d/pocketowl-clamshell.tmp"

    static let installPrompt = "Pocket Owl will add a restricted rule (pmset disablesleep 1 or 0 only) so it can keep the Mac going with the lid closed without asking for a password. This is the only time the password is needed."
    static let removePrompt = "Pocket Owl will remove its password-free closed-lid rule."
    static let restorePrompt = "Pocket Owl needs your password to restore the Mac's normal sleep."
    static let recoverPrompt = "Pocket Owl quit while the Mac's sleep was disabled. Enter your password to restore normal sleep."

    /// True when a `pmset -g` report lists lid sleep as disabled.
    static func sleepDisabled(inPmsetOutput output: String) -> Bool {
        output.range(of: #"SleepDisabled\s+1"#, options: .regularExpression) != nil
    }

    /// The closed-lid NOPASSWD rule, granted by uid (`#uid` user spec). A uid
    /// interpolates as bare digits, which neither sudo nor the shell can read as
    /// anything else.
    static func clamshellRule(uid: uid_t) -> String {
        "#\(uid) ALL=(root) NOPASSWD: /usr/bin/pmset disablesleep 1, /usr/bin/pmset disablesleep 0"
    }

    /// Fixed root script; the only interpolated value is the uid (digits) inside the rule.
    /// Writes the temp file, locks its mode, validates it, then moves it into place.
    /// Any failure removes the temp file and exits non-zero.
    static func installCommand(uid: uid_t) -> String {
        "/bin/mkdir -p /etc/sudoers.d"
            + " && /bin/echo '\(clamshellRule(uid: uid))' > \(tempPath)"
            + " && /bin/chmod 0440 \(tempPath)"
            + " && /usr/sbin/visudo -c -f \(tempPath)"
            + " && /bin/mv -f \(tempPath) \(rulePath)"
            + " || { /bin/rm -f \(tempPath); exit 1; }"
    }

    static let removeCommand = "/bin/rm -f \(rulePath)"
    static let restoreSleepCommand = "/usr/bin/pmset disablesleep 0"

    static let toggleOnArguments = ["-n", "/usr/bin/pmset", "disablesleep", "1"]
    static let toggleOffArguments = ["-n", "/usr/bin/pmset", "disablesleep", "0"]

    /// `do shell script "<cmd>" with administrator privileges with prompt "<text>"`.
    static func appleScriptSource(command: String, prompt: String) -> String {
        "do shell script \(appleScriptString(command)) with administrator privileges with prompt \(appleScriptString(prompt))"
    }

    static func appleScriptString(_ value: String) -> String {
        let escaped = value
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
        return "\"\(escaped)\""
    }
}

/// Runs the closed-lid commands. NOPASSWD rule restricted to `pmset disablesleep 0/1`,
/// so the mode toggles without a password; the password is asked once, to install
/// (or remove) the rule.
final class ClamshellSudoers: @unchecked Sendable {
    typealias Runner = (Proc.Tool, [String], TimeInterval) -> (status: Int32, stdout: String)

    static let shared = ClamshellSudoers()

    /// A command that stops answering must not keep a thread forever.
    static let defaultTimeout: TimeInterval = 5
    /// A person typing a password is not a stuck command.
    static let promptTimeout: TimeInterval = 600

    private let runner: Runner
    private let activateApp: () -> Void
    private let uid: uid_t
    private let ruleFileExists: () -> Bool

    /// Serializes native writes and read/reapply probes. Authorization runs separately
    /// with probes suspended, so a probe cannot resurrect a stale "1" after a restore
    /// cleared it and leave lid sleep off without a marker.
    private let sleepStateQueue = DispatchQueue(label: "io.github.kashif-rabbani.PocketOwl.pmset-state")
    private var sleepStateProbeSuspensions = 0

    private let promptLock = NSLock()
    private var prompting = false

    init(runner: @escaping Runner = { Proc.run($0, $1, timeout: $2) },
         uid: uid_t = getuid(),
         ruleFileExists: @escaping () -> Bool = { FileManager.default.fileExists(atPath: ClamshellRule.rulePath) },
         activateApp: @escaping () -> Void = ClamshellSudoers.bringAppToFront) {
        self.runner = runner
        self.uid = uid
        self.ruleFileExists = ruleFileExists
        self.activateApp = activateApp
    }

    // MARK: - pmset

    /// `pmset -g` report. An unreadable report is not evidence of anything.
    func pmsetReport() -> (status: Int32, output: String) {
        let result = runner(.pmset, ["-g"], Self.defaultTimeout)
        return (result.status, result.stdout)
    }

    /// Proves the passwordless path by running it: re-applying the current
    /// SleepDisabled state through `sudo -n` changes nothing on the system and
    /// exercises the exact call the feature makes. Without a rule file there is
    /// nothing to prove, and a `sudo -n` attempt would only log a failed auth.
    func isConfigured() -> Bool {
        guard ruleFileExists() else { return false }
        return sleepStateQueue.sync {
            guard sleepStateProbeSuspensions == 0 else { return false }
            let report = pmsetReport()
            guard report.status == 0 else { return false }
            return pmsetDisableSleepOnQueue(ClamshellRule.sleepDisabled(inPmsetOutput: report.output))
        }
    }

    /// Toggles sleep through the password-free path. Returns false when the rule is
    /// not installed (sudo -n never prompts).
    @discardableResult
    func pmsetDisableSleep(_ on: Bool) -> Bool {
        sleepStateQueue.sync { pmsetDisableSleepOnQueue(on) }
    }

    /// Queues asynchronous writes in request order.
    func pmsetDisableSleep(_ on: Bool, completion: @escaping (Bool) -> Void) {
        sleepStateQueue.async {
            completion(self.pmsetDisableSleepOnQueue(on))
        }
    }

    private func pmsetDisableSleepOnQueue(_ on: Bool) -> Bool {
        runner(.sudo, on ? ClamshellRule.toggleOnArguments : ClamshellRule.toggleOffArguments,
               Self.defaultTimeout).status == 0
    }

    // MARK: - Rule install / removal (one admin prompt each)

    func install(completion: @escaping (Bool) -> Void) {
        let command = ClamshellRule.installCommand(uid: uid)
        runAdmin(command, prompt: ClamshellRule.installPrompt) { ok in
            completion(ok && self.isConfigured())
        }
    }

    func remove(completion: @escaping (Bool) -> Void) {
        runAdmin(ClamshellRule.removeCommand, prompt: ClamshellRule.removePrompt, completion: completion)
    }

    var ruleFilePresent: Bool { ruleFileExists() }

    /// Completes earlier probes before authorization can restore sleep and suspends
    /// later probes until it finishes.
    func restoreSleepWithAuthorization(prompt: String,
                                       shouldProceed: @escaping () -> Bool,
                                       completion: @escaping (Bool) -> Void) {
        sleepStateQueue.async {
            self.sleepStateProbeSuspensions += 1
            let finish: (Bool) -> Void = { ok in
                self.sleepStateQueue.async {
                    self.sleepStateProbeSuspensions -= 1
                    completion(ok)
                }
            }
            // A failed enable may never have set the override.
            let report = self.pmsetReport()
            if report.status == 0, !ClamshellRule.sleepDisabled(inPmsetOutput: report.output) {
                finish(true)
                return
            }
            DispatchQueue.main.async {
                guard shouldProceed() else {
                    finish(false)
                    return
                }
                self.runAdmin(ClamshellRule.restoreSleepCommand, prompt: prompt, completion: finish)
            }
        }
    }

    /// One admin prompt at a time: a second request while a dialog is up returns
    /// false instead of stacking another dialog.
    func runAdminSync(_ command: String, prompt: String) -> Bool {
        promptLock.lock()
        if prompting {
            promptLock.unlock()
            return false
        }
        prompting = true
        promptLock.unlock()
        defer {
            promptLock.lock()
            prompting = false
            promptLock.unlock()
        }
        activateApp()
        let source = ClamshellRule.appleScriptSource(command: command, prompt: prompt)
        return runner(.osascript, ["-e", source], Self.promptTimeout).status == 0
    }

    private func runAdmin(_ command: String, prompt: String, completion: @escaping (Bool) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async {
            completion(self.runAdminSync(command, prompt: prompt))
        }
    }

    /// Pocket Owl is a menu-bar agent; bring it forward so the password dialog opens in focus.
    static func bringAppToFront() {
        let activate = { NSApp?.activate(ignoringOtherApps: true) }
        if Thread.isMainThread {
            activate()
        } else {
            DispatchQueue.main.sync(execute: activate)
        }
        Thread.sleep(forTimeInterval: 0.12)
    }
}
