// SPDX-License-Identifier: GPL-3.0-or-later
// Windows pane of the Pocket Owl settings window. Controls and view models are ported from
// Rectangle's settings (MIT, (c) Ryan Hanson); the layout is Pocket Owl's.
import AppKit
import Combine
import OwlCore
import SwiftUI

/// Shortcut rows of the Windows pane, in display order.
enum ShortcutGroups {
    typealias Group = (title: String, actions: [WindowAction])

    /// Always visible.
    static let inline: [Group] = [
        ("Halves", [.leftHalf, .rightHalf, .centerHalf, .topHalf, .bottomHalf]),
        ("Corners", [.topLeft, .topRight, .bottomLeft, .bottomRight]),
        ("Maximize & Size", [.maximize, .almostMaximize, .maximizeHeight, .larger, .smaller, .center, .restore]),
        ("Displays", [.nextDisplay, .previousDisplay]),
    ]

    static let moreTitle = "More layouts"

    /// Collapsed sub-groups under "More layouts".
    static let more: [Group] = [
        ("Thirds", [.firstThird, .centerThird, .lastThird, .firstTwoThirds, .centerTwoThirds, .lastTwoThirds,
                    .topVerticalThird, .middleVerticalThird, .bottomVerticalThird,
                    .topVerticalTwoThirds, .bottomVerticalTwoThirds,
                    .topLeftThird, .topRightThird, .bottomLeftThird, .bottomRightThird]),
        ("Fourths", [.firstFourth, .secondFourth, .thirdFourth, .lastFourth,
                     .firstThreeFourths, .centerThreeFourths, .lastThreeFourths]),
        ("Sixths", [.topLeftSixth, .topCenterSixth, .topRightSixth,
                    .bottomLeftSixth, .bottomCenterSixth, .bottomRightSixth,
                    .firstVerticalSixth, .secondVerticalSixth, .thirdVerticalSixth,
                    .fourthVerticalSixth, .fifthVerticalSixth, .lastVerticalSixth]),
        ("Move", [.moveLeft, .moveRight, .moveUp, .moveDown]),
        ("Eighths", [.topLeftEighth, .topCenterLeftEighth, .topCenterRightEighth, .topRightEighth,
                     .bottomLeftEighth, .bottomCenterLeftEighth, .bottomCenterRightEighth, .bottomRightEighth,
                     .firstVerticalEighth, .secondVerticalEighth, .thirdVerticalEighth, .fourthVerticalEighth,
                     .fifthVerticalEighth, .sixthVerticalEighth, .seventhVerticalEighth, .lastVerticalEighth]),
        ("Ninths", [.topLeftNinth, .topCenterNinth, .topRightNinth,
                    .middleLeftNinth, .middleCenterNinth, .middleRightNinth,
                    .bottomLeftNinth, .bottomCenterNinth, .bottomRightNinth]),
        ("Twelfths", [.topLeftTwelfth, .topCenterLeftTwelfth, .topCenterRightTwelfth, .topRightTwelfth,
                      .middleLeftTwelfth, .middleCenterLeftTwelfth, .middleCenterRightTwelfth, .middleRightTwelfth,
                      .bottomLeftTwelfth, .bottomCenterLeftTwelfth, .bottomCenterRightTwelfth, .bottomRightTwelfth]),
        ("Sixteenths", [.topLeftSixteenth, .topCenterLeftSixteenth, .topCenterRightSixteenth, .topRightSixteenth,
                        .upperMiddleLeftSixteenth, .upperMiddleCenterLeftSixteenth,
                        .upperMiddleCenterRightSixteenth, .upperMiddleRightSixteenth,
                        .lowerMiddleLeftSixteenth, .lowerMiddleCenterLeftSixteenth,
                        .lowerMiddleCenterRightSixteenth, .lowerMiddleRightSixteenth,
                        .bottomLeftSixteenth, .bottomCenterLeftSixteenth,
                        .bottomCenterRightSixteenth, .bottomRightSixteenth]),
        ("Other", [.largerWidth, .smallerWidth, .largerHeight, .smallerHeight, .centerProminently,
                   .doubleHeightUp, .doubleHeightDown, .doubleWidthLeft, .doubleWidthRight,
                   .halveHeightUp, .halveHeightDown, .halveWidthLeft, .halveWidthRight, .specified,
                   .displayOne, .displayTwo, .displayThree, .displayFour, .displayFive,
                   .displaySix, .displaySeven, .displayEight, .displayNine]),
    ]
}

/// Section titles and captions of the Windows pane.
enum WindowSettingsText {
    static let shortcutsTitle = "Keyboard shortcuts"
    static let shortcutsCaption = "Press a shortcut to move the front window into place. Click a field to change it."
    static let snapTitle = "Drag to screen edge"
    static let snapCaption = "Drag a window to an edge or corner of the screen and it snaps to that layout."
    static let gridTitle = "What each edge does"
    static let advancedTitle = "Advanced"
    static let advancedCaption = "Fine-tuning. The defaults suit most people."
}

struct WindowSettingsView: View {
    @State private var behavior = BehaviorSettingsViewModel()
    @State private var snap = SnapAreaViewModel()
    @State private var app = AppSettingsViewModel()
    @State private var recordingObserver = ShortcutRecordingObserver()
    @State private var axTrusted = Permissions.accessibilityTrusted
    private let tick = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        SettingsPage {
            if !axTrusted {
                SettingsCard {
                    HStack {
                        Label("Needs Accessibility permission", systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                        Spacer(minLength: 12)
                        Button("Open Accessibility Settings") { Permissions.openAccessibilitySettings() }
                    }
                }
            }
            ShortcutsSection(allowAnyShortcut: app.allowAnyShortcut, recordingObserver: recordingObserver)
            SnapSection(viewModel: snap)
            AdvancedSection(behavior: behavior, snap: snap, app: app)
        }
        .onReceive(tick) { _ in axTrusted = Permissions.accessibilityTrusted }
    }
}

// MARK: - Keyboard shortcuts

private struct ShortcutsSection: View {
    let allowAnyShortcut: Bool
    let recordingObserver: ShortcutRecordingObserver

    var body: some View {
        SettingsCard(WindowSettingsText.shortcutsTitle, footer: WindowSettingsText.shortcutsCaption) {
            ForEach(ShortcutGroups.inline, id: \.title) { group in
                SubHeader(group.title)
                rows(group.actions)
                SettingsDivider()
            }
            DisclosureGroup(ShortcutGroups.moreTitle) {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(ShortcutGroups.more, id: \.title) { group in
                        DisclosureGroup(group.title) {
                            VStack(alignment: .leading, spacing: 12) { rows(group.actions) }
                                .padding(.vertical, 6)
                        }
                    }
                }
                .padding(.top, 8)
            }
        }
    }

    private func rows(_ actions: [WindowAction]) -> some View {
        ForEach(actions, id: \.rawValue) { action in
            // Not LabeledContent or SettingsRow: they stack or hide AppKit recorders.
            HStack {
                Label {
                    Text(action.settingsDisplayName ?? action.displayName ?? action.name)
                } icon: {
                    Image(nsImage: action.image)
                }
                Spacer()
                MASShortcutViewRepresentable(defaultsKey: action.name,
                                             validator: allowAnyShortcut ? PassthroughShortcutValidator() : MASShortcutValidator(),
                                             recordingObserver: recordingObserver,
                                             recordsMouseButtons: true)
                    .frame(width: 140, height: 22)
            }
        }
    }
}

// MARK: - Drag to screen edge

private struct SnapSection: View {
    @Bindable var viewModel: SnapAreaViewModel

    var body: some View {
        SettingsCard(WindowSettingsText.snapTitle, footer: WindowSettingsText.snapCaption) {
            SettingsToggle("Snap windows by dragging", symbol: "cursorarrow", isOn: $viewModel.windowSnapping)
            SettingsToggle("Restore window size when unsnapped", symbol: "arrow.uturn.backward", isOn: $viewModel.unsnapRestore)
            SettingsToggle("Also restore windows resized with Larger or Smaller", indented: true,
                           isOn: $viewModel.unsnapRestoreFromSizeChange)
                .disabled(!viewModel.unsnapRestore)
        }
        SettingsCard(viewModel.isPortraitConnected ? WindowSettingsText.gridTitle + " (landscape displays)" : WindowSettingsText.gridTitle) {
            SnapAreaGridView(viewModel: viewModel, orientation: .landscape)
                .padding(.vertical, 4)
                .frame(maxWidth: .infinity)
        }
        .disabled(!viewModel.windowSnapping)
        if viewModel.isPortraitConnected {
            SettingsCard(WindowSettingsText.gridTitle + " (portrait displays)") {
                SnapAreaGridView(viewModel: viewModel, orientation: .portrait)
                    .padding(.vertical, 4)
                    .frame(maxWidth: .infinity)
            }
            .disabled(!viewModel.windowSnapping)
        }
    }
}

// MARK: - Advanced

private struct AdvancedSection: View {
    @Bindable var behavior: BehaviorSettingsViewModel
    @Bindable var snap: SnapAreaViewModel
    let app: AppSettingsViewModel
    @State private var widthStep = Int(Defaults.widthStepSize.value)

    private static let percentFormatter: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.allowsFloats = false
        formatter.minimum = 1
        formatter.maximum = 99
        return formatter
    }()

    private static let integerFormatter: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.allowsFloats = false
        formatter.minimum = 1
        return formatter
    }()

    var body: some View {
        SettingsCard(footer: WindowSettingsText.advancedCaption) {
            DisclosureGroup(WindowSettingsText.advancedTitle) {
                VStack(alignment: .leading, spacing: 12) {
                    repeating
                    SettingsDivider()
                    gaps
                    SettingsDivider()
                    maximize
                    SettingsDivider()
                    displays
                    SettingsDivider()
                    feel
                    if behavior.stageCapable {
                        SettingsDivider()
                        stageManager
                    }
                    SettingsDivider()
                    other
                    SettingsDivider()
                    backup
                }
                .padding(.top, 8)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: behavior.subsequentExecutionMode)
    }

    @ViewBuilder private var repeating: some View {
        SubHeader("Repeating a shortcut")
        SettingsMenu("When you press the same shortcut again", symbol: "repeat", selection: $behavior.subsequentExecutionMode) {
            ForEach(SubsequentExecutionMode.ordered, id: \.self) { Text($0.title).tag($0) }
        }
        if behavior.subsequentExecutionMode.resizes {
            SettingsRow("Cycle through", indented: true) {
                HStack(spacing: 10) {
                    ForEach(CycleSize.sortedSizes, id: \.self) { size in
                        Toggle(size.title, isOn: behavior.binding(for: size)).toggleStyle(.checkbox)
                    }
                }
            }
            SettingsMenu("Corner layouts grow", indented: true, selection: $behavior.cornerCycleExpansionMode) {
                Text("Horizontally").tag(CornerCycleExpansionMode.horizontal)
                Text("Vertically").tag(CornerCycleExpansionMode.vertical)
                Text("Based on display orientation").tag(CornerCycleExpansionMode.displayOrientation)
            }
        }
    }

    @ViewBuilder private var gaps: some View {
        SubHeader("Gaps")
        SettingsRow("Gaps between windows", symbol: "square.split.2x2") {
            HStack {
                Slider(value: $behavior.gapSize, in: 0...100) { editing in
                    if !editing { behavior.commitGapSize() }
                }
                .frame(width: 180)
                Text("\(Int(behavior.gapSize)) px").monospacedDigit().frame(width: 45, alignment: .trailing)
            }
        }
        if behavior.gapSize > 0 {
            SettingsToggle("Remove top gap when snapping to top edge", indented: true, isOn: $behavior.skipGapTopEdge)
        }
    }

    @ViewBuilder private var maximize: some View {
        SubHeader("Maximize")
        SettingsToggle("Double-click window title bar to maximize/restore", symbol: "macwindow",
                       isOn: $behavior.doubleClickTitleBar)
        SettingsToggle("Repeated maximize restores the previous size and position", symbol: "arrow.up.left.and.arrow.down.right",
                       isOn: $behavior.repeatedMaximizeRestoresPrevious)
        SettingsToggle("Green button maximizes instead of Full Screen", symbol: "circle.fill",
                       subtitle: "Hold any modifier key or use the window menu for the macOS behavior.",
                       isOn: $behavior.greenButtonOverride)
    }

    @ViewBuilder private var displays: some View {
        SubHeader("Multiple displays")
        SettingsToggle("Move window to display where cursor is", symbol: "display.2",
                       subtitle: "Commands use the display containing the cursor instead of the window.",
                       isOn: $behavior.useCursorScreenDetection)
        SettingsToggle("Move cursor along with window across displays", symbol: "cursorarrow.motionlines",
                       isOn: $behavior.moveCursorAcrossDisplays)
        SettingsToggle("Preserve maximize state when moving across displays", symbol: "arrow.up.backward.and.arrow.down.forward",
                       isOn: $behavior.autoMaximize)
        SettingsToggle("Center windows when moving across displays", symbol: "align.horizontal.center",
                       subtitle: "When off, window-to-screen edges are preserved where applicable.",
                       isOn: $behavior.centerAcrossDisplays)
        if behavior.showCombinedDisplayMode {
            SettingsToggle("Treat multiple displays as one", symbol: "rectangle.on.rectangle",
                           subtitle: "Requires System Settings > Desktop & Dock > \"Displays have separate Spaces\" to be off.",
                           isOn: $behavior.combinedDisplayMode)
        }
    }

    @ViewBuilder private var feel: some View {
        SubHeader("Snapping feel")
        SettingsToggle("Haptic feedback", symbol: "hand.tap", isOn: $snap.hapticFeedback)
        SettingsToggle("Animate the snap preview", symbol: "sparkles", isOn: $snap.animateFootprint)
        if !snap.reduceTransparency {
            SettingsToggle("Blur the snap preview", symbol: "square.dashed", isOn: $snap.footprintBlur)
            if snap.footprintBlur {
                if #available(macOS 26, *) {
                    SettingsToggle("Use Liquid Glass", indented: true, isOn: $snap.liquidGlassForBlurFootprint)
                        .accessibilityIdentifier("liquidGlassForBlurFootprint")
                }
                SettingsMenu("Blur appearance", indented: true, selection: $snap.blurAppearance) {
                    Text("Follow System").tag(BlurAppearance.system)
                    Text("Light").tag(BlurAppearance.light)
                    Text("Dark").tag(BlurAppearance.dark)
                }
            }
        }
        SettingsToggle("Snap a little before the edge", symbol: "arrow.right.to.line", isOn: $snap.snapBeforeReachingEdges)
        if snap.showMissionControlDragging {
            SettingsToggle("Prevent Mission Control from triggering while dragging", symbol: "rectangle.3.group",
                           isOn: $snap.preventMissionControlDragging)
        }
    }

    @ViewBuilder private var stageManager: some View {
        SubHeader("Stage Manager")
        SettingsRow("Space left for Stage Manager's app strip", symbol: "sidebar.left",
                   subtitle: "If the space is too small, the recent apps are hidden.") {
            HStack {
                Slider(value: $behavior.stageSize, in: 0...400) { editing in
                    if !editing { behavior.commitStageSize() }
                }
                .frame(width: 180)
                Text("\(Int(behavior.stageSize)) px").monospacedDigit().frame(width: 45, alignment: .trailing)
            }
        }
    }

    @ViewBuilder private var other: some View {
        SubHeader("Other")
        SettingsToggle("Offset windows that land on top of each other", symbol: "square.on.square",
                       subtitle: "Leaves a little of the window below showing. Works best with gaps.",
                       isOn: $behavior.cyclingOverlapOffset)
        SettingsRow("Left/right and top/bottom split", symbol: "rectangle.split.2x1",
                    subtitle: "Where side and corner layouts divide the screen.")
        splitRow("Left / right split", ratio: $behavior.horizontalSplitRatio,
                 preset: Binding(get: { behavior.selectedHSplitPreset }, set: { behavior.selectHSplitPreset($0) }))
        splitRow("Top / bottom split", ratio: $behavior.verticalSplitRatio,
                 preset: Binding(get: { behavior.selectedVSplitPreset }, set: { behavior.selectVSplitPreset($0) }))
        SettingsToggle("Halves keep the window's other dimension", symbol: "rectangle.lefthalf.filled",
                       isOn: $behavior.halvesPreserveOtherAxisSize)
        SettingsToggle("Fill the space beside a snapped window", symbol: "rectangle.righthalf.inset.filled",
                       isOn: $behavior.fitBesideSnappedWindows)
            .accessibilityIdentifier("fitBesideSnappedWindows")
        SettingsToggle("Show warning when windows cannot be resized small enough", symbol: "exclamationmark.triangle",
                       isOn: $behavior.showMinimumWindowSizeWarning)
        SettingsToggle("Mouse button shortcuts act on the window under the pointer", symbol: "computermouse",
                       subtitle: "Keyboard shortcuts always act on the focused window.",
                       isOn: $behavior.mouseButtonShortcutsUseWindowUnderCursor)
        SettingsRow("Larger/Smaller width step", symbol: "arrow.left.and.right") {
            HStack(spacing: 4) {
                TextField("", value: $widthStep, formatter: Self.integerFormatter)
                    .multilineTextAlignment(.trailing)
                    .labelsHidden()
                    .frame(width: 60)
                Text("px").foregroundStyle(.secondary)
            }
        }
        .onChange(of: widthStep) { _, value in Defaults.widthStepSize.value = Float(max(1, value)) }
    }

    private func splitRow(_ title: String, ratio: Binding<Float>, preset: Binding<CycleSize?>) -> some View {
        SettingsRow(title, indented: true) {
            HStack {
                if preset.wrappedValue == nil {
                    TextField("", value: ratio, formatter: Self.percentFormatter)
                        .multilineTextAlignment(.trailing)
                        .labelsHidden()
                        .frame(width: 50)
                    Text("%").foregroundStyle(.secondary)
                }
                Picker("", selection: preset) {
                    ForEach(CycleSize.sortedSizes, id: \.self) { Text($0.title).tag(Optional($0)) }
                    Text("Other").tag(CycleSize?.none)
                }
                .pickerStyle(.menu)
                .labelsHidden()
                .fixedSize()
            }
        }
    }

    @ViewBuilder private var backup: some View {
        SubHeader("Backup & reset")
        SettingsToggle("Allow any key combination", symbol: "keyboard.badge.ellipsis",
                       isOn: Binding(get: { app.allowAnyShortcut }, set: { app.allowAnyShortcut = $0 }))
        HStack {
            Button { app.importConfig() } label: { Label("Import…", systemImage: "square.and.arrow.down") }
            Button { app.exportConfig() } label: { Label("Export…", systemImage: "square.and.arrow.up") }
            Spacer()
            Button("Restore Defaults…") { app.restoreDefaults() }
        }
    }
}

// MARK: - Shared bits

private struct SubHeader: View {
    let title: String
    init(_ title: String) { self.title = title }

    var body: some View {
        Text(title)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.secondary)
            .accessibilityAddTraits(.isHeader)
    }
}

/// Accepts any shortcut, for "Allow any key combination".
final class PassthroughShortcutValidator: MASShortcutValidator {
    override func isShortcutValid(_ shortcut: MASShortcut!) -> Bool { true }

    override func isShortcutAlreadyTaken(bySystem shortcut: MASShortcut!,
                                         explanation: AutoreleasingUnsafeMutablePointer<NSString?>!) -> Bool { false }

    override func isShortcut(_ shortcut: MASShortcut!, alreadyTakenIn menu: NSMenu!,
                             explanation: AutoreleasingUnsafeMutablePointer<NSString?>!) -> Bool { false }
}
