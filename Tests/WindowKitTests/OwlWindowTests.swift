// SPDX-License-Identifier: GPL-3.0-or-later
// Pocket Owl-specific WindowKit tests: default shortcut table (FEATURES.md F5), MASCompat, shortcut
// section layout, and the WindowFeature facade.
import Carbon.HIToolbox
import OwlCore
import XCTest
@testable import WindowKit

final class DefaultShortcutTests: XCTestCase {

    /// The F5 table, row for row: action, display string, key code, modifiers.
    private let table: [(WindowAction, String, Int, NSEvent.ModifierFlags)] = [
        (.leftHalf, "⌥⌘←", kVK_LeftArrow, [.option, .command]),
        (.rightHalf, "⌥⌘→", kVK_RightArrow, [.option, .command]),
        (.topHalf, "⌥⌘↑", kVK_UpArrow, [.option, .command]),
        (.bottomHalf, "⌥⌘↓", kVK_DownArrow, [.option, .command]),
        (.topLeft, "⌃⌘←", kVK_LeftArrow, [.control, .command]),
        (.topRight, "⌃⌘→", kVK_RightArrow, [.control, .command]),
        (.bottomLeft, "⌃⇧⌘←", kVK_LeftArrow, [.control, .shift, .command]),
        (.bottomRight, "⌃⇧⌘→", kVK_RightArrow, [.control, .shift, .command]),
        (.maximize, "⌥⌘F", kVK_ANSI_F, [.option, .command]),
        (.maximizeHeight, "⌃⌥⇧↑", kVK_UpArrow, [.control, .option, .shift]),
        (.smaller, "⌃⌥⇧←", kVK_LeftArrow, [.control, .option, .shift]),
        (.larger, "⌃⌥⇧→", kVK_RightArrow, [.control, .option, .shift]),
        (.center, "⌥⌘C", kVK_ANSI_C, [.option, .command]),
        (.restore, "⌃⌥⌫", kVK_Delete, [.control, .option]),
        (.nextDisplay, "⌃⌥⌘→", kVK_RightArrow, [.control, .option, .command]),
        (.previousDisplay, "⌃⌥⌘←", kVK_LeftArrow, [.control, .option, .command]),
    ]

    func testAllSixteenRowsMatchTheTable() throws {
        XCTAssertEqual(table.count, 16)
        for (action, display, keyCode, mods) in table {
            let shortcut = try XCTUnwrap(action.spectacleDefault, "\(action.name) has no default")
            XCTAssertEqual(shortcut.keyCode, keyCode, action.name)
            XCTAssertEqual(NSEvent.ModifierFlags(rawValue: shortcut.modifierFlags), mods, action.name)
            XCTAssertEqual(shortcut.displayString(), display, action.name)
        }
    }

    func testOnlyTheTableActionsHaveDefaults() {
        let withDefaults = Set(WindowAction.active.filter { $0.spectacleDefault != nil })
        XCTAssertEqual(withDefaults, Set(table.map(\.0)))
    }

    func testListedActionsHaveNoDefault() {
        let unbound: [WindowAction] = [
            .centerHalf, .almostMaximize,
            .firstThird, .centerThird, .lastThird, .firstTwoThirds, .centerTwoThirds, .lastTwoThirds,
            .firstFourth, .secondFourth, .thirdFourth, .lastFourth,
            .firstThreeFourths, .centerThreeFourths, .lastThreeFourths,
            .topLeftSixth, .topCenterSixth, .topRightSixth, .bottomLeftSixth, .bottomCenterSixth, .bottomRightSixth,
            .moveLeft, .moveRight, .moveUp, .moveDown,
        ]
        for action in unbound {
            XCTAssertNil(action.spectacleDefault, action.name)
        }
    }

    func testDefaultsAreUniqueSoNoActionCyclesWithAnother() {
        let identities = table.compactMap { $0.0.spectacleDefault }.map { "\($0.keyCode)-\($0.modifierFlags)" }
        XCTAssertEqual(Set(identities).count, 16)
    }

    private final class RegisteringStore: ShortcutBindingStore {
        var registered = [String: MASShortcut]()
        func configure() {}
        func registerDefaultShortcuts(_ shortcuts: [String: MASShortcut]) { registered = shortcuts }
        func bindShortcut(withDefaultsKey defaultsKey: String, toAction action: @escaping () -> Void) {}
        func breakBinding(withDefaultsKey defaultsKey: String) {}
    }

    private final class NoMouseButtons: MouseButtonBindingStore {
        func bindShortcut(_ shortcut: MASShortcut, toAction action: @escaping (MouseButtonPress) -> Void) {}
        func breakAllBindings() {}
    }

    func testShortcutManagerRegistersExactlyTheTable() {
        let saved = Defaults.alternateDefaultShortcuts.enabled
        Defaults.alternateDefaultShortcuts.enabled = false
        defer { Defaults.alternateDefaultShortcuts.enabled = saved }
        let store = RegisteringStore()
        let manager = ShortcutManager(windowManager: WindowManager(), bindingStore: store,
                                      mouseButtonBindingStore: NoMouseButtons(),
                                      notificationCenter: NotificationCenter(),
                                      workspaceNotificationCenter: NotificationCenter(),
                                      shortcutsProvider: { [:] }, activeStateProvider: { false })
        withExtendedLifetime(manager) {
            XCTAssertEqual(Set(store.registered.keys), Set(table.map(\.0.name)))
            for (action, display, _, _) in table {
                XCTAssertEqual(store.registered[action.name]?.description, display, action.name)
            }
        }
    }

    func testBinderRegistersTheTableAsReadableDefaults() throws {
        let suiteName = "DefaultShortcutTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        let binder = try XCTUnwrap(MASShortcutBinder.shared())
        let saved = binder.userDefaults
        binder.userDefaults = defaults
        defer {
            binder.userDefaults = saved
            defaults.removePersistentDomain(forName: suiteName)
        }
        var registered = [String: MASShortcut]()
        for (action, _, _, _) in table {
            registered[action.name] = action.spectacleDefault?.toMASSHortcut()
        }
        binder.registerDefaultShortcuts(registered)

        for (action, display, _, _) in table {
            let stored = try XCTUnwrap(ShortcutCycle.shortcut(for: action, userDefaults: defaults), action.name)
            XCTAssertEqual(stored.description, display, action.name)
        }
        XCTAssertNil(ShortcutCycle.shortcut(for: .centerHalf, userDefaults: defaults))
    }
}

final class MASCompatTests: XCTestCase {

    private var transformer: ValueTransformer {
        ValueTransformer(forName: NSValueTransformerName(MASDictionaryTransformerName))!
    }

    func testTransformerIsRegisteredUnderTheMASName() {
        XCTAssertEqual(MASDictionaryTransformerName, "MASDictionaryTransformer")
        XCTAssertTrue(ValueTransformer(forName: NSValueTransformerName(MASDictionaryTransformerName)) is MASDictionaryTransformer)
    }

    func testDictionaryFormatIsKeyCodeAndModifierFlags() throws {
        let shortcut = MASShortcut(keyCode: kVK_LeftArrow, modifierFlags: [.option, .command])
        let dict = try XCTUnwrap(transformer.reverseTransformedValue(shortcut) as? [String: Any])
        XCTAssertEqual(Set(dict.keys), ["keyCode", "modifierFlags"])
        XCTAssertEqual((dict["keyCode"] as? NSNumber)?.intValue, kVK_LeftArrow)
        XCTAssertEqual((dict["modifierFlags"] as? NSNumber)?.uintValue,
                       NSEvent.ModifierFlags([.option, .command]).rawValue)
    }

    func testNilShortcutBecomesAnEmptyDictionary() throws {
        let dict = try XCTUnwrap(transformer.reverseTransformedValue(nil) as? [String: Any])
        XCTAssertTrue(dict.isEmpty)
        XCTAssertNil(transformer.transformedValue(dict))
    }

    func testRoundTripAndIrrelevantModifiersDropped() throws {
        let raw = NSEvent.ModifierFlags([.control, .shift, .capsLock, .function]).rawValue
        let shortcut = try XCTUnwrap(transformer.transformedValue(["keyCode": kVK_ANSI_F, "modifierFlags": raw]) as? MASShortcut)
        XCTAssertEqual(shortcut.keyCode, kVK_ANSI_F)
        XCTAssertEqual(shortcut.modifierFlags, [.control, .shift])
        XCTAssertEqual(shortcut.description, "⌃⇧F")
    }

    func testMalformedDefaultsDecodeToNil() {
        XCTAssertNil(transformer.transformedValue("not a dict"))
        XCTAssertNil(transformer.transformedValue(["keyCode": "12", "modifierFlags": 0]))
        XCTAssertNil(transformer.transformedValue(["keyCode": 0x1_0000, "modifierFlags": 0]))
        XCTAssertNil(transformer.transformedValue(["keyCode": -1, "modifierFlags": 0]))
        XCTAssertNil(transformer.transformedValue(["modifierFlags": 0]))
    }

    func testMouseButtonCodesSurviveTheTransformer() throws {
        let button = MouseButtonShortcut(buttonNumber: 3, modifierFlags: [.option])
        let dict = transformer.reverseTransformedValue(button)
        let back = try XCTUnwrap(transformer.transformedValue(dict) as? MASShortcut)
        XCTAssertTrue(MouseButtonShortcut.isMouseButton(back))
        XCTAssertEqual(MouseButtonShortcut.displayable(back).description, "⌥ Button 4")
    }

    func testValidatorFollowsMASRules() {
        let validator = MASShortcutValidator()
        func valid(_ key: Int, _ mods: NSEvent.ModifierFlags) -> Bool {
            validator.isShortcutValid(MASShortcut(keyCode: key, modifierFlags: mods))
        }
        XCTAssertTrue(valid(kVK_LeftArrow, [.option, .command]))
        XCTAssertTrue(valid(kVK_Delete, [.control, .option]))
        XCTAssertTrue(valid(kVK_F5, []))
        XCTAssertTrue(valid(kVK_Space, [.option]))
        XCTAssertFalse(valid(kVK_ANSI_A, []))
        XCTAssertFalse(valid(kVK_ANSI_A, [.shift]))
        XCTAssertFalse(valid(kVK_ANSI_A, [.option]))
        XCTAssertFalse(valid(kVK_ANSI_A, [.option, .shift]))
        XCTAssertTrue(PassthroughShortcutValidator().isShortcutValid(MASShortcut(keyCode: kVK_ANSI_A, modifierFlags: [])))
    }

    func testKeyEquivalentStrings() {
        XCTAssertEqual(MASShortcut(keyCode: kVK_ANSI_F, modifierFlags: [.command]).keyCodeStringForKeyEquivalent, "f")
        XCTAssertEqual(MASShortcut(keyCode: kVK_Return, modifierFlags: [.command]).keyCodeStringForKeyEquivalent, "\r")
        XCTAssertEqual(MouseButtonShortcut(buttonNumber: 2, modifierFlags: []).keyCodeStringForKeyEquivalent, "")
    }
}

@MainActor
final class MASShortcutViewTests: XCTestCase {
    private var suiteName = ""
    private var defaults: UserDefaults!
    // Registered defaults are process-wide, so a real action name could already be set.
    private let key = "MASShortcutViewTests-\(UUID().uuidString)"

    override func setUp() {
        super.setUp()
        suiteName = "MASShortcutViewTests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        super.tearDown()
    }

    private func makeView() -> MASShortcutView {
        let view = MASShortcutView(frame: NSRect(x: 0, y: 0, width: 160, height: 22))
        view.userDefaults = defaults
        view.setAssociatedUserDefaultsKey(key, withTransformerName: MASDictionaryTransformerName)
        return view
    }

    func testReadsTheBoundValueAndShowsIt() {
        defaults.set(["keyCode": kVK_LeftArrow, "modifierFlags": NSEvent.ModifierFlags([.option, .command]).rawValue],
                     forKey: key)
        let view = makeView()
        XCTAssertEqual(view.shortcutValue?.keyCode, kVK_LeftArrow)
        XCTAssertEqual(view.displayText, "⌥⌘←")
    }

    func testRecordingWritesTheDefaultsKey() throws {
        let view = makeView()
        view.shortcut = OwlCore.Shortcut(keyCode: kVK_ANSI_C, modifierFlags: [.option, .command])
        view.shortcutDidChange()
        let dict = try XCTUnwrap(defaults.dictionary(forKey: key))
        XCTAssertEqual((dict["keyCode"] as? NSNumber)?.intValue, kVK_ANSI_C)
        XCTAssertEqual(view.shortcutValue?.description, "⌥⌘C")
    }

    func testClearingStoresAnEmptyDictionarySoTheDefaultStaysOff() throws {
        defaults.set(["keyCode": kVK_LeftArrow, "modifierFlags": NSEvent.ModifierFlags.command.rawValue], forKey: key)
        let view = makeView()
        XCTAssertNotNil(view.shortcutValue)
        view.shortcutValue = nil
        XCTAssertEqual(try XCTUnwrap(defaults.dictionary(forKey: key)).count, 0)
        XCTAssertNil(ShortcutCycle.shortcut(forDefaultsKey: key, userDefaults: defaults))
        XCTAssertEqual(view.displayText, "Record Shortcut")
    }

    func testUnbindingStopsWritingDefaults() {
        let view = makeView()
        view.associatedUserDefaultsKey = nil
        view.shortcutValue = MASShortcut(keyCode: kVK_ANSI_F, modifierFlags: [.command])
        XCTAssertNil(defaults.object(forKey: key))
    }

    func testValidatorGatesTheRecorder() throws {
        let view = makeView()
        view.shortcutValidator = MASShortcutValidator()
        let validator = try XCTUnwrap(view.validator)
        XCTAssertFalse(validator(OwlCore.Shortcut(keyCode: kVK_ANSI_A, modifierFlags: [])))
        view.shortcutValidator = PassthroughShortcutValidator()
        XCTAssertTrue(try XCTUnwrap(view.validator)(OwlCore.Shortcut(keyCode: kVK_ANSI_A, modifierFlags: [])))
    }

    func testRecordingIsKeyValueObservableUnderTheMASKey() {
        let view = makeView()
        var seen: [Bool] = []
        let observation = view.observe(\.isRecording, options: [.new]) { _, change in
            if let value = change.newValue { seen.append(value) }
        }
        defer { observation.invalidate() }
        view.isRecording = true
        view.isRecording = false
        XCTAssertEqual(seen, [true, false])
        XCTAssertEqual(view.value(forKey: "recording") as? Bool, false)
    }
}

final class ShortcutSectionLayoutTests: XCTestCase {

    private var all: [WindowAction] { (ShortcutGroups.inline + ShortcutGroups.more).flatMap(\.actions) }

    func testGroupOrder() {
        XCTAssertEqual(ShortcutGroups.inline.map(\.title), ["Halves", "Corners", "Maximize & Size", "Displays"])
        XCTAssertEqual(ShortcutGroups.moreTitle, "More layouts")
        XCTAssertEqual(ShortcutGroups.more.map(\.title),
                       ["Thirds", "Fourths", "Sixths", "Move", "Eighths", "Ninths", "Twelfths", "Sixteenths", "Other"])
    }

    /// The old Shortcuts tab listed every active action once (132 rows); the groups keep each one exactly once.
    func testEveryActionAppearsExactlyOnce() {
        XCTAssertEqual(all.count, 132)
        XCTAssertEqual(all.count, Set(all).count, "an action is listed twice")
        XCTAssertEqual(Set(all), Set(WindowAction.active))
    }

    func testTableActionsAreInTheInlineGroups() {
        let visible = Set(ShortcutGroups.inline.flatMap(\.actions))
        for action in WindowAction.active where action.spectacleDefault != nil {
            XCTAssertTrue(visible.contains(action), "\(action.name) is hidden under More layouts")
        }
        XCTAssertEqual(ShortcutGroups.inline[0].actions, [.leftHalf, .rightHalf, .centerHalf, .topHalf, .bottomHalf])
        XCTAssertEqual(ShortcutGroups.inline[3].actions, [.nextDisplay, .previousDisplay])
        XCTAssertEqual(ShortcutGroups.more[3].actions, [.moveLeft, .moveRight, .moveUp, .moveDown])
    }

    func testRowsUseTheSettingsDisplayName() {
        XCTAssertEqual(WindowAction.leftHalf.displayName, "Left")
        XCTAssertNil(WindowAction.leftHalf.settingsDisplayName)
        XCTAssertEqual(WindowAction.topLeftNinth.settingsDisplayName, "Ninths (3x3)")
    }

    func testWindowsPaneCaptions() {
        XCTAssertEqual(WindowSettingsText.shortcutsTitle, "Keyboard shortcuts")
        XCTAssertEqual(WindowSettingsText.snapTitle, "Drag to screen edge")
        XCTAssertEqual(WindowSettingsText.gridTitle, "What each edge does")
        XCTAssertEqual(WindowSettingsText.advancedTitle, "Advanced")
    }
}

/// The settings sources carry the renamed labels and none of the old ones.
final class SettingsLabelTests: XCTestCase {

    private static let renames: [(old: String, new: String)] = [
        ("\"Repeated commands\"", "When you press the same shortcut again"),
        ("Cyclic corner shortcuts expand", "Corner layouts grow"),
        ("Animate footprint", "Animate the snap preview"),
        ("\"Blur footprint\"", "Blur the snap preview"),
        ("Liquid Glass for Blur footprint", "Use Liquid Glass"),
        ("Snap before reaching screen edges", "Snap a little before the edge"),
        ("Green stoplight button", "Green button maximizes instead of Full Screen"),
        ("Recent apps area", "Space left for Stage Manager's app strip"),
        ("Side Split Ratio", "Left/right and top/bottom split"),
        ("Horizontal (L/R, %)", "Left / right split"),
        ("Vertical (T/B, %)", "Top / bottom split"),
        ("Preserve side axis size", "Halves keep the window's other dimension"),
        ("Fit remaining space on side actions", "Fill the space beside a snapped window"),
        ("Offset window position on overlap", "Offset windows that land on top of each other"),
        ("Remove keyboard shortcut restrictions", "Allow any key combination"),
        ("Width Step (px)", "Larger/Smaller width step"),
        ("Restore Default Shortcuts & Snap Areas", "Restore Defaults…"),
        ("\"Shortcuts…\"", "\"Customize…\""),
        ("Switch starts", "Default duration"),
        ("Update history after action", "Move used items to the top"),
    ]

    private static let sourceFiles = [
        "WindowKit/SettingsWindow/WindowSettingsView.swift",
        "WindowKit/QuickLayoutView.swift",
        "KeepAwakeKit/UI/KeepAwakeSettingsView.swift",
        "ClipboardKit/UI/ClipboardSettingsView.swift",
    ]

    func testRenamedLabelsReplaceTheOldOnes() throws {
        let sources = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Sources")
        let text = try Self.sourceFiles
            .map { try String(contentsOf: sources.appendingPathComponent($0), encoding: .utf8) }
            .joined(separator: "\n")
        for rename in Self.renames {
            XCTAssertTrue(text.contains(rename.new), "missing \(rename.new)")
            XCTAssertFalse(text.contains(rename.old), "old label \(rename.old) is still shown")
        }
    }
}

@MainActor
final class WindowFeatureTests: XCTestCase {

    func testSettingsViewBuilds() {
        _ = WindowFeature.shared.settingsView()
    }

    func testMissingAssetFallsBackToAnEmptyImage() {
        let image = NSImage.wk("noSuchAssetTemplate")
        XCTAssertEqual(image.size, NSSize(width: 21, height: 14))
    }
}
