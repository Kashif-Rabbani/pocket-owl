// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint
// Modified for Pocket Owl, 2026: stripped lid dimming (DisplayServices / brightness),
// notch hooks, feature gating, localization, notifications and system-teardown
// resume; preferences moved to KeepAwakeSettings; processes via ClamshellSudoers
// (OwlCore.Proc); logging via OwlCore.Log with private values.

import AppKit
import Combine
import IOKit.ps
import IOKit.pwr_mgt
import OwlCore
import os

/// Core of the Keep Awake feature: manages sessions through IOKit power assertions,
/// the closed-lid mode (pmset disablesleep through a restricted password-free rule)
/// and the battery protection watchdog.
final class KeepAwakeManager: ObservableObject {
    static let shared = KeepAwakeManager()
    private static let log = Log.make("keep-awake")

    enum EndReason { case manual, timer, battery, quit }
    enum SessionTrigger { case manual, launch, automation }

    @Published private(set) var isActive = false
    @Published private(set) var endDate: Date? // nil = indefinite
    @Published private(set) var sessionTrigger: SessionTrigger?
    /// The preset the session started from; nil for an end time or automation.
    @Published private(set) var sessionMinutes: Int?
    @Published private(set) var runningAppBundleIDs: [String] = []
    @Published private(set) var activeAutomationConditions = Set<KeepAwakeAutomationCondition>()
    @Published private(set) var waitingForPower = false
    @Published private(set) var clamshellActive = false
    @Published private(set) var passwordlessClamshell = false
    @Published private(set) var clamshellSetupInProgress = false
    @Published private(set) var clamshellSetupFailed = false

    /// Persistent preference: when on, every keep-awake session also disables
    /// lid sleep, and ending the session restores it.
    @Published var clamshellPreferred: Bool {
        didSet {
            guard clamshellPreferred != oldValue else { return }
            prefs[KeepAwakeKeys.lidClosed] = clamshellPreferred
            clamshellSetupFailed = false
            guard !isTerminating else { return }
            if clamshellPreferred {
                if !sessionPausedForScreenLock { applyClamshellPreference() }
            } else if clamshellNeedsRestore {
                clamshellSetupInProgress = false
                clamshellSetupID = nil
                disableClamshell(synchronous: false)
            } else {
                clamshellSetupInProgress = false
                clamshellSetupID = nil
            }
        }
    }

    let prefs: KeepAwakeSettings
    private let lidControl: ClamshellSudoers

    private var systemAssertion = IOPMAssertionID(0)
    private var displayAssertion = IOPMAssertionID(0)
    private var hasSystemAssertion = false
    private var hasDisplayAssertion = false
    private var endTimer: Timer?
    private var batteryTimer: Timer?
    private var mouseJiggleTimer: Timer?
    private var pendingMouseReturn: DispatchWorkItem?
    private var defaultsObserver: AnyCancellable?
    private var screenParametersObserver: NSObjectProtocol?
    private var screenLockObservers: [NSObjectProtocol] = []
    private var powerSourceRunLoopSource: CFRunLoopSource?
    private var runningAppsObservation: NSKeyValueObservation?
    private var automationEvaluationWorkItem: DispatchWorkItem?
    private var powerDisconnectGrace = KeepAwakePowerDisconnectGrace()
    private var powerDisconnectEvaluation: (deadline: ContinuousClock.Instant, task: Task<Void, Never>)?
    private var lastExternalDisplayConnected: Bool?
    private var lastExternalPowerConnected = false
    private(set) var screenLocked = false
    /// Reads the real lock state from the login session. The distributed lock
    /// notifications can be posted by any process, so they are only a hint.
    private let readScreenLocked: () -> Bool
    private var sessionPausedForScreenLock = false
    private var automationSuppressedUntilConditionsClear = false
    /// Whether power was connected at some point during the current session.
    /// Only then can losing it end an open-ended session that is not automatic.
    private var sessionSawPower = false
    private var recoveryCompleted = false
    private var launchActivationPending = true
    private var isTerminating = false
    private var clamshellEnablePending = false
    private var clamshellRestorePending = false
    /// Rule removals waiting for an in-flight restore to finish.
    private var pendingRuleRemoval: [(Bool) -> Void] = []
    private var clamshellOperationGeneration = 0
    private var clamshellSetupID: UUID?
    private var lidSleepGeneration = 0
    private var lidSleepAttemptsRemaining = 0
    private static let screenLockNotification = Notification.Name("com.apple.screenIsLocked")
    private static let screenUnlockNotification = Notification.Name("com.apple.screenIsUnlocked")
    /// Guards the closed-lid setup against an infinite retry loop: one automatic
    /// re-acquire per user attempt, then give up.
    private var clamshellSetupRetried = false
    /// A reply to a settings change already waiting for the next run loop turn.
    private var preferenceSyncScheduled = false

    init(prefs: KeepAwakeSettings = .shared, lidControl: ClamshellSudoers = .shared,
         readScreenLocked: @escaping () -> Bool = KeepAwakeManager.sessionScreenLocked) {
        self.prefs = prefs
        self.lidControl = lidControl
        self.readScreenLocked = readScreenLocked
        clamshellPreferred = prefs[KeepAwakeKeys.lidClosed]
        refreshPasswordlessStatus()
        // Every settings write announces itself, including the ones made from
        // inside this class, so a burst folds into a single reply on the next
        // turn of the run loop rather than one full pass per write.
        defaultsObserver = NotificationCenter.default
            .publisher(for: UserDefaults.didChangeNotification, object: prefs.store.defaults)
            .sink { [weak self] _ in
                guard let self, !self.preferenceSyncScheduled else { return }
                self.preferenceSyncScheduled = true
                DispatchQueue.main.async { [weak self] in
                    guard let self else { return }
                    self.preferenceSyncScheduled = false
                    self.syncWithPreferences()
                }
            }
    }

    /// Refreshes (in the background) whether the closed-lid rule is installed.
    func refreshPasswordlessStatus() {
        guard !isTerminating, !clamshellRestorePending else { return }
        let generation = clamshellOperationGeneration
        let lidControl = lidControl
        DispatchQueue.global(qos: .utility).async {
            let configured = lidControl.isConfigured()
            DispatchQueue.main.async {
                guard !self.isTerminating, !self.clamshellRestorePending,
                      self.clamshellOperationGeneration == generation else { return }
                self.passwordlessClamshell = configured
            }
        }
    }

    /// Removes the password-free rule (one admin prompt). Turns the lid option off first.
    /// Removal waits for any lid-sleep restore that turning the option off started:
    /// deleting the rule first would make that `sudo -n` restore fail and race a
    /// second admin prompt against this one.
    func removeClamshellRule(completion: @escaping (Bool) -> Void) {
        clamshellPreferred = false
        if clamshellRestorePending {
            pendingRuleRemoval.append(completion)
            return
        }
        performRuleRemoval(completion: completion)
    }

    /// Runs removals queued behind a restore. If the restore failed, sleep may still
    /// be disabled, so the rule stays for the next restore and removal reports failure.
    private func drainPendingRuleRemoval(restored: Bool) {
        let waiting = pendingRuleRemoval
        pendingRuleRemoval = []
        guard !waiting.isEmpty else { return }
        guard restored else {
            waiting.forEach { $0(false) }
            return
        }
        performRuleRemoval { ok in waiting.forEach { $0(ok) } }
    }

    private func performRuleRemoval(completion: @escaping (Bool) -> Void) {
        lidControl.remove { ok in
            DispatchQueue.main.async {
                if ok { self.passwordlessClamshell = false }
                completion(ok)
            }
        }
    }

    var clamshellRuleFilePresent: Bool { lidControl.ruleFilePresent }

    // MARK: - Session

    var session: KeepAwakeSession? {
        isActive ? KeepAwakeSession(end: endDate, minutes: sessionMinutes) : nil
    }

    func toggle() {
        if isActive {
            // A session can outlive its last real match while waiting for power.
            // In that case the next connection is a new activation.
            automationSuppressedUntilConditionsClear = automationConditionsHold()
            deactivate(reason: .manual)
        } else {
            startLastPick()
        }
    }

    func syncWithPreferences() {
        guard !isTerminating else { return }
        syncAutomationMonitoring()
        if isActive, !sessionPausedForScreenLock, !applyAssertions() { return }
        syncMouseJiggleTimer()
    }

    /// Called by automation controls so a deliberate preference change can
    /// resume evaluation after a manually stopped automatic session.
    func automationPreferencesDidChange() {
        automationSuppressedUntilConditionsClear = false
        syncWithPreferences()
    }

    /// `minutes <= 0` activates indefinitely.
    func activate(minutes: Int, trigger: SessionTrigger = .manual) {
        automationSuppressedUntilConditionsClear = false
        let minutes = KeepAwakeKeys.durations.contains(minutes) ? minutes : 0
        let started = KeepAwakeSession.starting(minutes: minutes, now: Date())
        activate(end: started.end, trigger: trigger, minutes: minutes)
        guard isActive else { return }
        // Every entry point records the pick, so each switch restarts the same session.
        prefs[KeepAwakeKeys.duration] = minutes
        prefs[KeepAwakeKeys.usesUntil] = false
    }

    func activate(until date: Date) {
        guard date > Date() else { return }
        automationSuppressedUntilConditionsClear = false
        activate(end: date, trigger: .manual)
        guard isActive else { return }
        prefs[KeepAwakeKeys.usesUntil] = true
        prefs[KeepAwakeKeys.untilTime] = date.timeIntervalSinceReferenceDate
    }

    /// Restarts the last pick: the saved end time while it is still ahead,
    /// otherwise the saved duration. A passed end time never rolls to tomorrow here.
    func startLastPick() {
        let end = Date(timeIntervalSinceReferenceDate: prefs[KeepAwakeKeys.untilTime])
        if prefs[KeepAwakeKeys.usesUntil], end > Date() {
            activate(until: end)
        } else {
            activate(minutes: prefs[KeepAwakeKeys.duration])
        }
    }

    private func activate(end: Date?, trigger: SessionTrigger, minutes: Int? = nil,
                          assertionFailureReason: EndReason = .manual, battery: BatteryInfo? = nil) {
        guard !isTerminating else { return }
        clearPowerDisconnectGrace()
        lidSleepGeneration &+= 1
        lidSleepAttemptsRemaining = 0
        endTimer?.invalidate()
        endTimer = nil
        syncScreenLockMonitoring()
        sessionPausedForScreenLock = screenLocked && prefs[KeepAwakeKeys.pauseWhenLocked]
        guard sessionPausedForScreenLock || applyAssertions(orEndWith: assertionFailureReason,
                                                            automationMatched: trigger == .automation ? true : nil)
        else { return }
        sessionTrigger = trigger
        sessionMinutes = minutes
        let tracksPower = end == nil && trigger != .automation && currentEnabledAutomationConditions().contains(.power)
        let initialBattery = trigger == .automation ? battery : batterySnapshot(powerEnabled: tracksPower)
        if trigger != .automation {
            // The first evaluation may already be on battery. Record the
            // connection now so that unplugging still gets the configured delay.
            lastExternalPowerConnected = tracksPower && initialBattery?.isOnExternalPower == true
            activeAutomationConditions = lastExternalPowerConnected ? [.power] : []
        }
        sessionSawPower = activeAutomationConditions.contains(.power)
        isActive = true
        if let end {
            endDate = end
            scheduleEnd(at: end)
        } else {
            endDate = nil
        }
        if trigger == .manual {
            saveManualSession()
        } else {
            prefs.reset(KeepAwakeKeys.savedSession)
        }
        if !sessionPausedForScreenLock { startBatteryWatch(battery: initialBattery) }
        guard isActive else { return }
        syncMouseJiggleTimer()
        if clamshellPreferred, !sessionPausedForScreenLock {
            applyClamshellPreference()
        }
    }

    func activateOnLaunchIfNeeded() {
        guard launchActivationPending, !isTerminating else { return }
        launchActivationPending = false
        guard !isActive else { return }
        guard !restoreSessionIfNeeded(), prefs[KeepAwakeKeys.startOnLaunch] else { return }
        activate(minutes: prefs[KeepAwakeKeys.duration], trigger: .launch)
    }

    private func saveManualSession() {
        // The default duration can change while this preset or end time is running.
        prefs[KeepAwakeKeys.savedSession] = SavedKeepAwakeSession(
            end: endDate?.timeIntervalSinceReferenceDate ?? 0, minutes: sessionMinutes)
    }

    /// Picks up the manual session that was running when the app last quit,
    /// restarted or crashed. A timed one resumes with the time it has left;
    /// one whose end passed while the app was closed stays ended.
    private func restoreSessionIfNeeded() -> Bool {
        guard let saved = prefs[KeepAwakeKeys.savedSession] else {
            prefs.reset(KeepAwakeKeys.savedSession)
            return false
        }
        guard saved.end == 0 || saved.end > Date.timeIntervalSinceReferenceDate else {
            prefs.reset(KeepAwakeKeys.savedSession)
            return false
        }
        let end = saved.end == 0 ? nil : Date(timeIntervalSinceReferenceDate: saved.end)
        let minutes = end == nil ? 0 : saved.minutes
        activate(end: end, trigger: .manual, minutes: minutes)
        // Battery protection can end this session immediately. It still consumed
        // the launch request, so start-at-launch must not try again.
        return true
    }

    func extend(minutes: Int) {
        guard isActive, let current = endDate else { return }
        let newEnd = KeepAwakeSession.extendedEnd(current: current, minutes: minutes, now: Date())
        endDate = newEnd
        scheduleEnd(at: newEnd)
        if sessionTrigger == .manual {
            saveManualSession()
        }
    }

    func deactivate(reason: EndReason) {
        // A stop during asynchronous recovery takes precedence over start-at-launch.
        launchActivationPending = false
        clearPowerDisconnectGrace()
        if reason == .quit {
            isTerminating = true
            clamshellSetupID = nil
            clamshellSetupInProgress = false
            stopAutomationMonitoring()
        }
        endTimer?.invalidate()
        endTimer = nil
        endDate = nil
        // Quitting keeps the record so the next launch resumes the session;
        // every other end, the user's own included, is final.
        if reason != .quit {
            prefs.reset(KeepAwakeKeys.savedSession)
        }
        releaseAssertions()
        sessionTrigger = nil
        sessionMinutes = nil
        activeAutomationConditions.removeAll()
        isActive = false
        sessionPausedForScreenLock = false
        stopBatteryWatch()
        stopMouseJiggleTimer()
        // An enable can still be on the serialized native queue even though
        // its main-thread reply has not marked the session active yet.
        if clamshellNeedsRestore {
            disableClamshell(synchronous: reason == .quit)
        } else if reason == .quit, lidSleepAttemptsRemaining > 0 {
            sleepIfLidAlreadyClosed(attemptsLeft: lidSleepAttemptsRemaining, synchronous: true)
        }
        if reason == .battery {
            Self.log.info("Keep Awake ended by battery protection")
        }
    }

    // MARK: - Automatic sessions

    private func syncAutomationMonitoring() {
        let selectedApps = prefs[KeepAwakeKeys.runningAppBundleIDs]
        if runningAppBundleIDs != selectedApps { runningAppBundleIDs = selectedApps }
        syncScreenLockMonitoring()
        setScreenMonitoringEnabled(prefs[KeepAwakeKeys.externalDisplay])
        setPowerMonitoringEnabled(prefs[KeepAwakeKeys.power])
        setRunningAppsMonitoringEnabled(prefs[KeepAwakeKeys.runningApps] && !runningAppBundleIDs.isEmpty)
        evaluateAutomation()
    }

    private func syncScreenLockMonitoring() {
        let enabled = prefs[KeepAwakeKeys.pauseWhenLocked]
        let center = DistributedNotificationCenter.default()

        if enabled {
            guard screenLockObservers.isEmpty else { return }
            screenLockObservers = [
                center.addObserver(forName: Self.screenLockNotification,
                                   object: nil, queue: .main) { [weak self] _ in
                    self?.screenLockHintReceived()
                },
                center.addObserver(forName: Self.screenUnlockNotification,
                                   object: nil, queue: .main) { [weak self] _ in
                    self?.screenLockHintReceived()
                },
            ]
            screenLocked = readScreenLocked()
            syncSessionWithScreenLock()
        } else {
            guard !screenLockObservers.isEmpty else { return }
            for observer in screenLockObservers { center.removeObserver(observer) }
            screenLockObservers.removeAll()
            screenLocked = false
            syncSessionWithScreenLock()
        }
    }

    static func sessionScreenLocked() -> Bool {
        KeepAwakeAutomationSupport.isScreenLocked(
            sessionDictionary: CGSessionCopyCurrentDictionary() as? [String: Any]
        )
    }

    /// Called for either lock notification. The name is ignored: any process can
    /// post it, so the session dictionary decides.
    func screenLockHintReceived() {
        let locked = readScreenLocked()
        guard screenLocked != locked else { return }
        screenLocked = locked
        syncSessionWithScreenLock()
        evaluateAutomation()
    }

    private func syncSessionWithScreenLock() {
        // Pause immediately. The next evaluation decides whether to resume
        // before reacquiring assertions or enabling closed-lid mode.
        guard isActive, !sessionPausedForScreenLock, screenLocked,
              prefs[KeepAwakeKeys.pauseWhenLocked] else { return }
        sessionPausedForScreenLock = true
        releaseAssertions()
        if clamshellNeedsRestore { disableClamshell(synchronous: false) }
        stopBatteryWatch()
        stopMouseJiggleTimer()
    }

    private func setScreenMonitoringEnabled(_ enabled: Bool) {
        if enabled {
            guard screenParametersObserver == nil else { return }
            screenParametersObserver = NotificationCenter.default.addObserver(
                forName: NSApplication.didChangeScreenParametersNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                self?.scheduleAutomationEvaluation(after: 0.35)
            }
        } else if let screenParametersObserver {
            NotificationCenter.default.removeObserver(screenParametersObserver)
            self.screenParametersObserver = nil
            lastExternalDisplayConnected = nil
        }
    }

    private func setPowerMonitoringEnabled(_ enabled: Bool) {
        if enabled {
            guard powerSourceRunLoopSource == nil else { return }
            let context = UnsafeMutableRawPointer(Unmanaged.passUnretained(self).toOpaque())
            powerSourceRunLoopSource = IOPSNotificationCreateRunLoopSource({ context in
                guard let context else { return }
                let manager = Unmanaged<KeepAwakeManager>.fromOpaque(context).takeUnretainedValue()
                // This source runs on the main run loop. Read the source now so
                // a brief reconnect between two drops starts a fresh deadline.
                if manager.powerDisconnectDelay > 0 {
                    manager.evaluateAutomation()
                } else {
                    manager.scheduleAutomationEvaluation(after: 0.1)
                }
            }, context)?.takeRetainedValue()
            if let powerSourceRunLoopSource {
                CFRunLoopAddSource(CFRunLoopGetMain(), powerSourceRunLoopSource, .commonModes)
            }
        } else if let powerSourceRunLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), powerSourceRunLoopSource, .commonModes)
            self.powerSourceRunLoopSource = nil
        }
    }

    private func setRunningAppsMonitoringEnabled(_ enabled: Bool) {
        if enabled {
            guard runningAppsObservation == nil else { return }
            // The running-apps list rather than launch and terminate notifications:
            // macOS posts neither for some background helper apps nested in another
            // app's bundle, while the list still gains and loses them.
            runningAppsObservation = NSWorkspace.shared.observe(\.runningApplications) { [weak self] _, _ in
                DispatchQueue.main.async {
                    self?.scheduleAutomationEvaluation(after: 0.1)
                }
            }
        } else {
            runningAppsObservation?.invalidate()
            runningAppsObservation = nil
        }
    }

    private func scheduleAutomationEvaluation(after delay: TimeInterval) {
        automationEvaluationWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            self?.automationEvaluationWorkItem = nil
            self?.evaluateAutomation()
        }
        automationEvaluationWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private func stopAutomationMonitoring() {
        automationEvaluationWorkItem?.cancel()
        automationEvaluationWorkItem = nil
        setScreenMonitoringEnabled(false)
        setPowerMonitoringEnabled(false)
        setRunningAppsMonitoringEnabled(false)
        let center = DistributedNotificationCenter.default()
        for observer in screenLockObservers { center.removeObserver(observer) }
        screenLockObservers.removeAll()
        screenLocked = false
        sessionPausedForScreenLock = false
        activeAutomationConditions.removeAll()
    }

    private func evaluateAutomation() {
        guard recoveryCompleted, !isTerminating else { return }
        let paused = screenLocked && prefs[KeepAwakeKeys.pauseWhenLocked]
        let resuming = sessionPausedForScreenLock && !paused
        if resuming {
            sessionPausedForScreenLock = false
            if let endDate, endDate <= Date() {
                // The handoff already checks the rules and battery together.
                if !continueAutomaticallyAfterTimerIfNeeded() { deactivate(reason: .timer) }
                return
            }
        }
        let enabled = currentEnabledAutomationConditions()
        let powerEnabled = enabled.contains(.power)
        let battery = powerEnabled || resuming ? batterySnapshot(powerEnabled: powerEnabled) : nil
        let matches = currentMatchingAutomationConditions(enabled: enabled, battery: battery)
        let requireAll = prefs[KeepAwakeKeys.requireAll]
        let satisfied = KeepAwakeAutomationSupport.conditionsSatisfied(
            matching: matches, enabled: enabled, requireAll: requireAll)

        if automationSuppressedUntilConditionsClear {
            if !satisfied {
                automationSuppressedUntilConditionsClear = false
            }
            if sessionTrigger == .automation {
                deactivate(reason: .manual)
            }
            return
        }

        let automaticSessionActive = isActive && sessionTrigger == .automation
        if !powerEnabled, sessionSawPower {
            sessionSawPower = false
            if powerDisconnectEvaluation != nil { clearPowerDisconnectGrace() }
            activeAutomationConditions.remove(.power)
        } else if isActive, matches.contains(.power) {
            sessionSawPower = true
        }
        // An open-ended session that is not automatic (a manual one, or the
        // one restored on relaunch) follows the Power rule too, grace included.
        let followsPowerRule = KeepAwakeAutomationSupport.powerRuleFollowsSession(
            sessionActive: isActive,
            automatic: automaticSessionActive,
            openEnded: endDate == nil,
            sawPower: sessionSawPower,
            powerRuleEnabled: powerEnabled)
        let effectiveMatches = automaticSessionActive || followsPowerRule
            ? activeAutomationMatches(matches, enabled: enabled) : matches
        // Such a session ends only when the power itself is gone, so another
        // enabled condition that is missing (All mode) cannot end it on AC.
        let sessionEndsWithRules = automaticSessionActive
            || (followsPowerRule && !effectiveMatches.contains(.power))
        if paused {
            waitingForPower = false
            return
        }
        if resuming || powerDisconnectEvaluation != nil, batteryProtectionPercent(for: battery) != nil {
            deactivate(reason: .battery)
            return
        }
        let action = KeepAwakeAutomationSupport.action(
            featureAvailable: true,
            matchingConditions: effectiveMatches,
            enabledConditions: enabled,
            requireAll: requireAll,
            sessionActive: isActive,
            automaticSessionActive: sessionEndsWithRules
        )
        switch action {
        case .none:
            // Another Any match can keep the session alive without the delay.
            waitingForPower = powerDisconnectEvaluation != nil && !satisfied
            if resuming {
                startBatteryWatch(battery: battery)
                guard isActive, applyAssertions(automationMatched: satisfied) else { return }
                syncMouseJiggleTimer()
                if clamshellPreferred { applyClamshellPreference() }
            }
        case .activate:
            let initialBattery = powerEnabled ? battery : batterySnapshot()
            guard batteryProtectionPercent(for: initialBattery) == nil else { return }
            activeAutomationConditions = matches
            activate(end: nil, trigger: .automation, battery: initialBattery)
        case .deactivate:
            deactivate(reason: .manual)
        }
    }

    private var powerDisconnectDelay: Int { prefs[KeepAwakeKeys.powerGrace] }

    private func activeAutomationMatches(_ matches: Set<KeepAwakeAutomationCondition>,
                                         enabled: Set<KeepAwakeAutomationCondition>)
        -> Set<KeepAwakeAutomationCondition> {
        let deadline = powerDisconnectGrace.deadline(
            powerEnabled: enabled.contains(.power),
            wasOnPower: activeAutomationConditions.contains(.power),
            onPower: matches.contains(.power),
            delaySeconds: powerDisconnectDelay
        )
        activeAutomationConditions = matches
        if powerDisconnectEvaluation?.deadline != deadline {
            powerDisconnectEvaluation?.task.cancel()
            powerDisconnectEvaluation = deadline.map { deadline in
                let task = Task { @MainActor [weak self] in
                    try? await Task.sleep(until: deadline, clock: .continuous)
                    guard !Task.isCancelled else { return }
                    self?.evaluateAutomation()
                }
                return (deadline, task)
            }
        }
        // Only Power gets a grace period. All still needs every other condition.
        return deadline == nil ? matches : matches.union([.power])
    }

    private func clearPowerDisconnectGrace() {
        waitingForPower = false
        powerDisconnectGrace = KeepAwakePowerDisconnectGrace()
        powerDisconnectEvaluation?.task.cancel()
        powerDisconnectEvaluation = nil
    }

    private func currentEnabledAutomationConditions() -> Set<KeepAwakeAutomationCondition> {
        KeepAwakeAutomationSupport.enabledConditions(
            externalDisplayEnabled: prefs[KeepAwakeKeys.externalDisplay],
            powerEnabled: prefs[KeepAwakeKeys.power],
            runningAppsEnabled: prefs[KeepAwakeKeys.runningApps],
            hasSelectedApps: !runningAppBundleIDs.isEmpty
        )
    }

    /// Whether the automation currently asks for a session, in either match mode.
    /// Under All, a session that stops being wanted still has a non-empty matching set.
    private func automationConditionsHold() -> Bool {
        let enabled = currentEnabledAutomationConditions()
        let battery = enabled.contains(.power) ? batterySnapshot(powerEnabled: true) : nil
        let matches = currentMatchingAutomationConditions(enabled: enabled, battery: battery)
        return KeepAwakeAutomationSupport.conditionsSatisfied(
            matching: matches,
            enabled: enabled,
            requireAll: prefs[KeepAwakeKeys.requireAll])
    }

    private func currentMatchingAutomationConditions(enabled: Set<KeepAwakeAutomationCondition>,
                                                     battery: BatteryInfo?)
        -> Set<KeepAwakeAutomationCondition> {
        let powerEnabled = enabled.contains(.power)
        // A missing source or state is not an unplug or a reconnect. Keep the
        // last confirmed state only for a running session or a suppressed rule.
        if !powerEnabled || battery?.isOnBattery == true {
            lastExternalPowerConnected = false
        } else if battery?.isOnExternalPower == true {
            lastExternalPowerConnected = true
        } else if !automationSuppressedUntilConditionsClear && (!isActive || endDate != nil) {
            lastExternalPowerConnected = false
        }

        let externalDisplayEnabled = enabled.contains(.externalDisplay)
        let externalDisplayConnected: Bool
        if externalDisplayEnabled {
            if let current = Self.hasExternalDisplay() {
                lastExternalDisplayConnected = current
            }
            externalDisplayConnected = lastExternalDisplayConnected ?? false
        } else {
            externalDisplayConnected = false
        }

        let runningAppsEnabled = enabled.contains(.runningApps)
        let selectedAppsRunning: Bool
        if runningAppsEnabled, !runningAppBundleIDs.isEmpty {
            let running = NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier)
            selectedAppsRunning = KeepAwakeAutomationSupport.selectedAppsAreRunning(
                selectedBundleIDs: runningAppBundleIDs,
                runningBundleIDs: running
            )
        } else {
            selectedAppsRunning = false
        }

        return KeepAwakeAutomationSupport.matchingConditions(
            externalDisplayEnabled: externalDisplayEnabled,
            externalDisplayConnected: externalDisplayConnected,
            powerEnabled: powerEnabled,
            connectedToPower: lastExternalPowerConnected,
            runningAppsEnabled: runningAppsEnabled,
            selectedAppsRunning: selectedAppsRunning
        )
    }

    private static func hasExternalDisplay() -> Bool? {
        var count: UInt32 = 0
        guard CGGetOnlineDisplayList(0, nil, &count) == .success else { return nil }
        guard count > 0 else { return false }

        var displays = [CGDirectDisplayID](repeating: 0, count: Int(count))
        guard CGGetOnlineDisplayList(count, &displays, &count) == .success else { return nil }
        let builtInFlags = displays.prefix(Int(count)).map { CGDisplayIsBuiltin($0) != 0 }
        return KeepAwakeAutomationSupport.hasExternalDisplay(builtInFlags: builtInFlags)
    }

    private func continueAutomaticallyAfterTimerIfNeeded() -> Bool {
        guard sessionTrigger == .manual || sessionTrigger == .launch,
              !automationSuppressedUntilConditionsClear else { return false }
        // The same full match the automation itself would need to start a session.
        let enabled = currentEnabledAutomationConditions()
        let battery = batterySnapshot(powerEnabled: enabled.contains(.power))
        guard batteryProtectionPercent(for: battery) == nil else { return false }
        let matches = currentMatchingAutomationConditions(enabled: enabled, battery: battery)
        guard KeepAwakeAutomationSupport.conditionsSatisfied(
                matching: matches,
                enabled: enabled,
                requireAll: prefs[KeepAwakeKeys.requireAll]) else { return false }
        activeAutomationConditions = matches
        // The timer has expired even if the automatic session cannot take over.
        activate(end: nil, trigger: .automation, assertionFailureReason: .timer, battery: battery)
        return true
    }

    private func scheduleEnd(at date: Date) {
        endTimer?.invalidate()
        let t = Timer(fire: date, interval: 0, repeats: false) { [weak self] _ in
            guard let self else { return }
            if !self.continueAutomaticallyAfterTimerIfNeeded() {
                self.deactivate(reason: .timer)
            }
        }
        RunLoop.main.add(t, forMode: .common)
        endTimer = t
    }

    // MARK: - IOKit assertions

    private func applyAssertions(orEndWith reason: EndReason = .manual, automationMatched: Bool? = nil) -> Bool {
        if !hasSystemAssertion {
            var id = IOPMAssertionID(0)
            let ok = IOPMAssertionCreateWithName("PreventUserIdleSystemSleep" as CFString,
                                                 IOPMAssertionLevel(kIOPMAssertionLevelOn),
                                                 "Pocket Owl: keep the Mac awake" as CFString,
                                                 &id)
            if ok == kIOReturnSuccess {
                systemAssertion = id
                hasSystemAssertion = true
            } else {
                Self.log.error("Could not keep the Mac awake (IOKit status \(ok, privacy: .private)).")
            }
        }
        let allowDisplaySleep = prefs[KeepAwakeKeys.allowDisplaySleep]
        if allowDisplaySleep, hasDisplayAssertion {
            IOPMAssertionRelease(displayAssertion)
            hasDisplayAssertion = false
        } else if hasSystemAssertion, !allowDisplaySleep, !hasDisplayAssertion {
            var id = IOPMAssertionID(0)
            let ok = IOPMAssertionCreateWithName("PreventUserIdleDisplaySleep" as CFString,
                                                 IOPMAssertionLevel(kIOPMAssertionLevelOn),
                                                 "Pocket Owl: keep the display on" as CFString,
                                                 &id)
            if ok == kIOReturnSuccess {
                displayAssertion = id
                hasDisplayAssertion = true
            } else {
                Self.log.error("Could not keep the display awake (IOKit status \(ok, privacy: .private)).")
            }
        }
        guard hasSystemAssertion, allowDisplaySleep || hasDisplayAssertion else {
            // Ending the session writes preferences and schedules another automation evaluation.
            // A second power reading here could undo suppression and retry immediately.
            automationSuppressedUntilConditionsClear = automationMatched ?? automationConditionsHold()
            deactivate(reason: reason)
            return false
        }
        return true
    }

    private func releaseAssertions() {
        if hasSystemAssertion {
            IOPMAssertionRelease(systemAssertion)
            hasSystemAssertion = false
        }
        if hasDisplayAssertion {
            IOPMAssertionRelease(displayAssertion)
            hasDisplayAssertion = false
        }
    }

    // MARK: - Closed lid (pmset disablesleep)

    private var clamshellNeedsRestore: Bool {
        clamshellActive || clamshellEnablePending || clamshellRestorePending
            || prefs[KeepAwakeKeys.sleepDisabledMarker]
    }

    private func applyClamshellPreference() {
        guard !isTerminating, !clamshellRestorePending else { return }
        // A fresh user-driven attempt (toggle on, or a new session) gets one
        // automatic setup retry again.
        clamshellSetupRetried = false
        if passwordlessClamshell {
            if isActive, !sessionPausedForScreenLock {
                enableClamshell()
            }
        } else {
            prepareClamshellPreference()
        }
    }

    private func prepareClamshellPreference() {
        guard !isTerminating, !clamshellRestorePending,
              clamshellPreferred, !clamshellSetupInProgress else { return }
        let requestID = UUID()
        clamshellSetupID = requestID
        clamshellSetupInProgress = true
        clamshellSetupFailed = false
        let lidControl = lidControl

        DispatchQueue.global(qos: .userInitiated).async {
            let configured = lidControl.isConfigured()
            DispatchQueue.main.async {
                guard !self.isTerminating, self.clamshellSetupID == requestID else { return }
                if configured {
                    self.finishClamshellSetup(ok: true, requestID: requestID)
                } else {
                    lidControl.install { ok in
                        DispatchQueue.main.async {
                            self.finishClamshellSetup(ok: ok, requestID: requestID)
                        }
                    }
                }
            }
        }
    }

    private func finishClamshellSetup(ok: Bool, requestID: UUID) {
        guard !isTerminating, clamshellSetupID == requestID else { return }
        clamshellSetupID = nil
        clamshellSetupInProgress = false
        passwordlessClamshell = ok

        guard ok else {
            markClamshellSetupFailed()
            return
        }

        if isActive, clamshellPreferred, !sessionPausedForScreenLock {
            enableClamshell()
        }
    }

    /// Turns the preference back off and surfaces the error, ending any retry
    /// loop. Setting `clamshellPreferred` false runs its `didSet`, which clears
    /// the in-progress/failed flags, so the failure flag is raised afterwards.
    private func markClamshellSetupFailed() {
        clamshellSetupInProgress = false
        guard clamshellPreferred else { return }
        clamshellPreferred = false
        clamshellSetupFailed = true
    }

    private func enableClamshell() {
        guard !isTerminating, isActive, clamshellPreferred, !sessionPausedForScreenLock,
              !clamshellActive, !clamshellEnablePending, !clamshellRestorePending else { return }
        clamshellOperationGeneration &+= 1
        let generation = clamshellOperationGeneration
        clamshellEnablePending = true
        // Persist before submitting the write: quitting or crashing before
        // its reply must not leave an unrecorded system-wide sleep override.
        prefs[KeepAwakeKeys.sleepDisabledMarker] = true
        lidControl.pmsetDisableSleep(true) { ok in
            DispatchQueue.main.async {
                guard !self.isTerminating, self.clamshellOperationGeneration == generation else { return }
                self.clamshellEnablePending = false
                guard ok else {
                    // Repair the passwordless path once per deliberate attempt.
                    self.passwordlessClamshell = false
                    guard self.isActive, self.clamshellPreferred, !self.sessionPausedForScreenLock else { return }
                    if self.clamshellSetupRetried {
                        self.markClamshellSetupFailed()
                    } else {
                        self.clamshellSetupRetried = true
                        self.prepareClamshellPreference()
                    }
                    return
                }
                self.passwordlessClamshell = true
                if self.isActive, self.clamshellPreferred, !self.sessionPausedForScreenLock {
                    self.clamshellActive = true
                } else {
                    self.disableClamshell(synchronous: false)
                }
            }
        }
    }

    private func disableClamshell(synchronous: Bool) {
        // A new session waits for an outstanding restore, including its
        // authorization fallback, so an old off cannot overwrite a new on.
        guard synchronous || !clamshellRestorePending else { return }
        clamshellSetupID = nil
        clamshellSetupInProgress = false
        clamshellOperationGeneration &+= 1
        let generation = clamshellOperationGeneration
        lidSleepGeneration &+= 1
        lidSleepAttemptsRemaining = 0
        clamshellActive = false
        clamshellEnablePending = false
        clamshellRestorePending = true
        if synchronous {
            // This drains earlier native writes, including a pending enable.
            // Complete here: no main-queue callback survives process teardown.
            let ok = lidControl.pmsetDisableSleep(false)
            finishClamshellRestore(ok: ok, usedPasswordless: true,
                                   generation: generation, synchronous: true)
        } else {
            lidControl.pmsetDisableSleep(false) { ok in
                DispatchQueue.main.async {
                    guard !self.isTerminating, self.clamshellOperationGeneration == generation else { return }
                    if ok {
                        self.finishClamshellRestore(ok: true, usedPasswordless: true,
                                                    generation: generation, synchronous: false)
                    } else {
                        // Never wait for a prompt on the native queue:
                        // quit drains that queue while running on the main thread.
                        self.lidControl.restoreSleepWithAuthorization(
                            prompt: ClamshellRule.restorePrompt,
                            shouldProceed: { !self.isTerminating && self.clamshellOperationGeneration == generation }
                        ) { restored in
                            DispatchQueue.main.async {
                                guard !self.isTerminating else { return }
                                self.finishClamshellRestore(ok: restored, usedPasswordless: false,
                                                            generation: generation, synchronous: false)
                            }
                        }
                    }
                }
            }
        }
    }

    private func finishClamshellRestore(ok: Bool, usedPasswordless: Bool,
                                        generation: Int, synchronous: Bool) {
        guard clamshellOperationGeneration == generation else { return }
        clamshellRestorePending = false
        if !usedPasswordless { passwordlessClamshell = false }
        if !synchronous { drainPendingRuleRemoval(restored: ok) }
        // Keep the recovery marker on failure; never request sleep while the
        // system-wide override may still be set.
        guard ok else { return }
        prefs[KeepAwakeKeys.sleepDisabledMarker] = false
        if !isTerminating, isActive, clamshellPreferred, !sessionPausedForScreenLock {
            enableClamshell()
        } else {
            sleepIfLidAlreadyClosed(synchronous: synchronous)
        }
    }

    /// Clearing `disablesleep` only clears a kernel flag. macOS evaluates the
    /// lid when it opens or closes, so a lid that shut during the session is
    /// never looked at again. Request the sleep that closing the lid would have
    /// caused. `pmset` returns before powerd has handed the cleared flag to the
    /// kernel, which refuses sleep until it has, so a refusal is retried.
    private func sleepIfLidAlreadyClosed(attemptsLeft: Int = 10, synchronous: Bool = false,
                                         generation: Int? = nil) {
        let generation = generation ?? lidSleepGeneration
        guard generation == lidSleepGeneration else { return }
        lidSleepAttemptsRemaining = 0
        guard !isActive || sessionPausedForScreenLock, !clamshellActive else { return }
        guard LidState.lidClosed() == true, Self.lidSleepIsAllowed() else { return }
        let rootDomain = IOPMFindPowerManagement(kIOMainPortDefault)
        guard rootDomain != 0 else { return }
        let result = IOPMSleepSystem(rootDomain)
        IOServiceClose(rootDomain)
        guard result != kIOReturnSuccess, attemptsLeft > 1 else { return }
        if synchronous {
            // The bounded retry must finish before quit returns.
            Thread.sleep(forTimeInterval: 0.5)
            sleepIfLidAlreadyClosed(attemptsLeft: attemptsLeft - 1, synchronous: true,
                                    generation: generation)
        } else {
            lidSleepAttemptsRemaining = attemptsLeft - 1
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
                guard let self, !self.isTerminating else { return }
                self.sleepIfLidAlreadyClosed(attemptsLeft: attemptsLeft - 1, generation: generation)
            }
        }
    }

    private static func lidSleepIsAllowed() -> Bool {
        let service = IOServiceGetMatchingService(kIOMainPortDefault,
                                                  IOServiceMatching("IOPMrootDomain"))
        guard service != 0 else { return false }
        defer { IOObjectRelease(service) }
        let allowsSleep = IORegistryEntryCreateCFProperty(
            service, kAppleClamshellCausesSleepKey as CFString,
            kCFAllocatorDefault, 0)?.takeRetainedValue() as? Bool
        guard allowsSleep == true else { return false }

        // The kernel does not republish its lid policy for every assertion
        // change. Read live protections as well, especially display hot-plug.
        var snapshot: Unmanaged<CFDictionary>?
        let result = IOPMCopyAssertionsByProcess(&snapshot)
        let values = snapshot?.takeRetainedValue()
        guard result == kIOReturnSuccess,
              let assertions = values as? [AnyHashable: [[String: Any]]]
        else { return false }
        return KeepAwakeAutomationSupport.lidSleepIsAllowed(
            systemAllowsSleep: allowsSleep, externalDisplayConnected: hasExternalDisplay(),
            connectedToPower: Battery.snapshot().map { !$0.isOnBattery },
            assertions: assertions.values.flatMap { $0 })
    }

    /// If the app died unexpectedly while sleep was disabled, restores normal
    /// behavior on the next launch.
    func recoverIfNeeded(completion: (() -> Void)? = nil) {
        guard !isTerminating else { return }
        guard prefs[KeepAwakeKeys.sleepDisabledMarker] else {
            finishRecovery(completion)
            return
        }
        // A manual session may start while launch recovery is asking for
        // authorization. Its enable must wait until that older off is done.
        clamshellSetupID = nil
        clamshellSetupInProgress = false
        clamshellOperationGeneration &+= 1
        let generation = clamshellOperationGeneration
        clamshellRestorePending = true
        let finish: (Bool) -> Void = { ok in
            guard !self.isTerminating, self.clamshellOperationGeneration == generation else { return }
            self.clamshellRestorePending = false
            if ok { self.prefs[KeepAwakeKeys.sleepDisabledMarker] = false }
            self.drainPendingRuleRemoval(restored: ok)
            self.finishRecovery(completion)
            if ok, self.isActive, self.clamshellPreferred, !self.sessionPausedForScreenLock {
                self.enableClamshell()
            }
        }
        let lidControl = lidControl
        DispatchQueue.global(qos: .utility).async {
            let report = lidControl.pmsetReport()
            let stillDisabled = ClamshellRule.sleepDisabled(inPmsetOutput: report.output)
            // An unreadable report is not evidence that a persisted override
            // has disappeared. Keep its recovery marker unless an off succeeds.
            if report.status == 0, !stillDisabled {
                DispatchQueue.main.async { finish(true) }
            } else if lidControl.pmsetDisableSleep(false) {
                DispatchQueue.main.async { finish(true) }
            } else {
                DispatchQueue.main.async {
                    guard !self.isTerminating, self.clamshellOperationGeneration == generation else { return }
                    lidControl.restoreSleepWithAuthorization(
                        prompt: ClamshellRule.recoverPrompt,
                        shouldProceed: { !self.isTerminating && self.clamshellOperationGeneration == generation }
                    ) { ok in
                        DispatchQueue.main.async { finish(ok) }
                    }
                }
            }
        }
    }

    private func finishRecovery(_ completion: (() -> Void)?) {
        guard !isTerminating else { return }
        recoveryCompleted = true
        completion?()
        syncWithPreferences()
    }

    // MARK: - Battery protection

    private var batteryLimit: Int { prefs[KeepAwakeKeys.batteryCutoff] }

    private func batterySnapshot(powerEnabled: Bool = false) -> BatteryInfo? {
        guard powerEnabled || batteryLimit > 0 else { return nil }
        return Battery.snapshot()
    }

    private func startBatteryWatch(battery: BatteryInfo?) {
        stopBatteryWatch()
        let t = Timer(timeInterval: 30, repeats: true) { [weak self] _ in
            guard let self else { return }
            self.checkBattery(battery: self.batterySnapshot())
        }
        t.tolerance = 5
        RunLoop.main.add(t, forMode: .common)
        batteryTimer = t
        checkBattery(battery: battery)
    }

    private func stopBatteryWatch() {
        batteryTimer?.invalidate()
        batteryTimer = nil
    }

    private func checkBattery(battery: BatteryInfo?) {
        guard isActive, batteryProtectionPercent(for: battery) != nil else { return }
        deactivate(reason: .battery)
    }

    /// The battery level while battery protection would end any session at
    /// once (on battery, at or below the limit); nil when a session can run.
    func batteryProtectionPercent() -> Int? {
        batteryProtectionPercent(for: batterySnapshot())
    }

    private func batteryProtectionPercent(for battery: BatteryInfo?) -> Int? {
        Battery.protectionPercent(limit: batteryLimit, battery: battery)
    }

    // MARK: - Optional pointer activity

    private func syncMouseJiggleTimer() {
        guard isActive,
              !sessionPausedForScreenLock,
              prefs[KeepAwakeKeys.jiggle]
        else {
            stopMouseJiggleTimer()
            return
        }

        let interval = TimeInterval(prefs[KeepAwakeKeys.jiggleInterval] * 60)
        if mouseJiggleTimer?.timeInterval == interval { return }

        stopMouseJiggleTimer()
        let timer = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            self?.jiggleMousePointer()
        }
        timer.tolerance = min(10, interval * 0.1)
        RunLoop.main.add(timer, forMode: .common)
        mouseJiggleTimer = timer
    }

    private func stopMouseJiggleTimer() {
        mouseJiggleTimer?.invalidate()
        mouseJiggleTimer = nil
        pendingMouseReturn?.cancel()
        pendingMouseReturn = nil
    }

    private func jiggleMousePointer() {
        guard isActive,
              prefs[KeepAwakeKeys.jiggle],
              let original = Self.currentMouseLocation(),
              let bounds = Self.displayBounds(containing: original),
              let target = Self.mouseJiggleTarget(from: original, displayBounds: bounds)
        else {
            syncMouseJiggleTimer()
            return
        }

        guard Self.postMouseMove(to: target) else { return }

        pendingMouseReturn?.cancel()
        let returnMove = DispatchWorkItem { [weak self] in
            self?.pendingMouseReturn = nil
            guard let current = Self.currentMouseLocation() else { return }
            guard abs(current.x - target.x) <= 2,
                  abs(current.y - target.y) <= 2 else { return }
            _ = Self.postMouseMove(to: original)
        }
        pendingMouseReturn = returnMove
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08, execute: returnMove)
    }

    private static func currentMouseLocation() -> CGPoint? {
        CGEvent(source: nil)?.location
    }

    /// A point one pixel away from `original`, kept at least 2 px inside the display.
    static func mouseJiggleTarget(from original: CGPoint, displayBounds bounds: CGRect) -> CGPoint? {
        let safeFrame = bounds.insetBy(dx: 2, dy: 2)
        guard !safeFrame.isNull, safeFrame.width >= 0, safeFrame.height >= 0 else { return nil }
        let x = min(max(original.x, safeFrame.minX), safeFrame.maxX)
        let y = min(max(original.y, safeFrame.minY), safeFrame.maxY)

        if x + 1 <= safeFrame.maxX {
            return CGPoint(x: x + 1, y: y)
        }
        if x - 1 >= safeFrame.minX {
            return CGPoint(x: x - 1, y: y)
        }
        if y + 1 <= safeFrame.maxY {
            return CGPoint(x: x, y: y + 1)
        }
        if y - 1 >= safeFrame.minY {
            return CGPoint(x: x, y: y - 1)
        }
        return nil
    }

    private static func displayBounds(containing point: CGPoint) -> CGRect? {
        var count: UInt32 = 0
        guard CGGetActiveDisplayList(0, nil, &count) == .success, count > 0 else {
            return nil
        }

        var displays = [CGDirectDisplayID](repeating: 0, count: Int(count))
        guard CGGetActiveDisplayList(count, &displays, &count) == .success else {
            return nil
        }

        for display in displays.prefix(Int(count)) {
            let bounds = CGDisplayBounds(display)
            if point.x >= bounds.minX, point.x <= bounds.maxX,
               point.y >= bounds.minY, point.y <= bounds.maxY {
                return bounds
            }
        }
        return nil
    }

    private static func postMouseMove(to point: CGPoint) -> Bool {
        let source = CGEventSource(stateID: .hidSystemState)
        guard let event = CGEvent(mouseEventSource: source,
                                  mouseType: .mouseMoved,
                                  mouseCursorPosition: point,
                                  mouseButton: .left) else { return false }
        event.post(tap: .cghidEventTap)
        return true
    }
}
