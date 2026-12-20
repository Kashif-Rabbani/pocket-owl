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
        Form {
            if !axTrusted {
                Section {
                    LabeledContent {
                        Button("Open Accessibility Settings") { Permissions.openAccessibilitySettings() }
                    } label: {
                        Label("Needs Accessibility permission", systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                    }
                }
            }
            ShortcutsSection(allowAnyShortcut: app.allowAnyShortcut, recordingObserver: recordingObserver)
            SnapSection(viewModel: snap)
            AdvancedSection(behavior: behavior, snap: snap, app: app)
        }
        .formStyle(.grouped)
        .toggleStyle(.switch)
        .onReceive(tick) { _ in axTrusted = Permissions.accessibilityTrusted }
    }
}

// MARK: - Keyboard shortcuts

private struct ShortcutsSection: View {
    let allowAnyShortcut: Bool
    let recordingObserver: ShortcutRecordingObserver

    var body: some View {
        Section {
            ForEach(ShortcutGroups.inline, id: \.title) { group in
                Text(group.title).font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                rows(group.actions)
            }
            DisclosureGroup(ShortcutGroups.moreTitle) {
                ForEach(ShortcutGroups.more, id: \.title) { group in
                    DisclosureGroup(group.title) { rows(group.actions) }
                }
            }
        } header: {
            Text(WindowSettingsText.shortcutsTitle)
        } footer: {
            Caption(WindowSettingsText.shortcutsCaption)
        }
    }

    private func rows(_ actions: [WindowAction]) -> some View {
        ForEach(actions, id: \.rawValue) { action in
            // Not LabeledContent: it stacks AppKit recorders under the label.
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
        Section {
            Toggle("Snap windows by dragging", isOn: $viewModel.windowSnapping)
            Toggle("Restore window size when unsnapped", isOn: $viewModel.unsnapRestore)
            Toggle("Also restore windows resized with Larger or Smaller", isOn: $viewModel.unsnapRestoreFromSizeChange)
                .disabled(!viewModel.unsnapRestore)
        } header: {
            Text(WindowSettingsText.snapTitle)
        } footer: {
            Caption(WindowSettingsText.snapCaption)
        }
        Section(viewModel.isPortraitConnected ? WindowSettingsText.gridTitle + " (landscape displays)" : WindowSettingsText.gridTitle) {
            SnapAreaGridView(viewModel: viewModel, orientation: .landscape)
                .padding(.vertical, 4)
        }
        .disabled(!viewModel.windowSnapping)
        if viewModel.isPortraitConnected {
            Section(WindowSettingsText.gridTitle + " (portrait displays)") {
                SnapAreaGridView(viewModel: viewModel, orientation: .portrait)
                    .padding(.vertical, 4)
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
        Section {
            DisclosureGroup(WindowSettingsText.advancedTitle) {
                repeating
                gaps
                maximize
                displays
                feel
                if behavior.stageCapable { stageManager }
                other
                backup
            }
        } footer: {
            Caption(WindowSettingsText.advancedCaption)
        }
        .animation(.easeInOut(duration: 0.2), value: behavior.subsequentExecutionMode)
    }

    @ViewBuilder private var repeating: some View {
        SubHeader("Repeating a shortcut")
        Picker("When you press the same shortcut again", selection: $behavior.subsequentExecutionMode) {
            ForEach(SubsequentExecutionMode.ordered, id: \.self) { Text($0.title).tag($0) }
        }
        .pickerStyle(.menu)
        if behavior.subsequentExecutionMode.resizes {
            LabeledContent("Cycle through") {
                HStack(spacing: 10) {
                    ForEach(CycleSize.sortedSizes, id: \.self) { size in
                        Toggle(size.title, isOn: behavior.binding(for: size)).toggleStyle(.checkbox)
                    }
                }
            }
            Picker("Corner layouts grow", selection: $behavior.cornerCycleExpansionMode) {
                Text("Horizontally").tag(CornerCycleExpansionMode.horizontal)
                Text("Vertically").tag(CornerCycleExpansionMode.vertical)
                Text("Based on display orientation").tag(CornerCycleExpansionMode.displayOrientation)
            }
            .pickerStyle(.menu)
        }
    }

    @ViewBuilder private var gaps: some View {
        SubHeader("Gaps")
        LabeledContent("Gaps between windows") {
            HStack {
                Slider(value: $behavior.gapSize, in: 0...100) { editing in
                    if !editing { behavior.commitGapSize() }
                }
                .frame(width: 180)
                Text("\(Int(behavior.gapSize)) px").monospacedDigit().frame(width: 45, alignment: .trailing)
            }
        }
        if behavior.gapSize > 0 {
            Toggle("Remove top gap when snapping to top edge", isOn: $behavior.skipGapTopEdge)
        }
    }

    @ViewBuilder private var maximize: some View {
        SubHeader("Maximize")
        Toggle("Double-click window title bar to maximize/restore", isOn: $behavior.doubleClickTitleBar)
        Toggle("Repeated maximize restores the previous size and position", isOn: $behavior.repeatedMaximizeRestoresPrevious)
        Toggle(isOn: $behavior.greenButtonOverride) {
            Text("Green button maximizes instead of Full Screen")
            Text("Hold any modifier key or use the window menu for the macOS behavior.")
        }
    }

    @ViewBuilder private var displays: some View {
        SubHeader("Multiple displays")
        Toggle(isOn: $behavior.useCursorScreenDetection) {
            Text("Move window to display where cursor is")
            Text("Commands use the display containing the cursor instead of the window.")
        }
        Toggle("Move cursor along with window across displays", isOn: $behavior.moveCursorAcrossDisplays)
        Toggle("Preserve maximize state when moving across displays", isOn: $behavior.autoMaximize)
        Toggle(isOn: $behavior.centerAcrossDisplays) {
            Text("Center windows when moving across displays")
            Text("When off, window-to-screen edges are preserved where applicable.")
        }
        if behavior.showCombinedDisplayMode {
            Toggle(isOn: $behavior.combinedDisplayMode) {
                Text("Treat multiple displays as one")
                Text("Requires System Settings > Desktop & Dock > \"Displays have separate Spaces\" to be off.")
            }
        }
    }

    @ViewBuilder private var feel: some View {
        SubHeader("Snapping feel")
        Toggle("Haptic feedback", isOn: $snap.hapticFeedback)
        Toggle("Animate the snap preview", isOn: $snap.animateFootprint)
        if !snap.reduceTransparency {
            Toggle("Blur the snap preview", isOn: $snap.footprintBlur)
            if snap.footprintBlur {
                if #available(macOS 26, *) {
                    Toggle("Use Liquid Glass", isOn: $snap.liquidGlassForBlurFootprint)
                        .accessibilityIdentifier("liquidGlassForBlurFootprint")
                }
                Picker("Blur appearance", selection: $snap.blurAppearance) {
                    Text("Follow System").tag(BlurAppearance.system)
                    Text("Light").tag(BlurAppearance.light)
                    Text("Dark").tag(BlurAppearance.dark)
                }
                .pickerStyle(.menu)
            }
        }
        Toggle("Snap a little before the edge", isOn: $snap.snapBeforeReachingEdges)
        if snap.showMissionControlDragging {
            Toggle("Prevent Mission Control from triggering while dragging", isOn: $snap.preventMissionControlDragging)
        }
    }

    @ViewBuilder private var stageManager: some View {
        SubHeader("Stage Manager")
        LabeledContent {
            HStack {
                Slider(value: $behavior.stageSize, in: 0...400) { editing in
                    if !editing { behavior.commitStageSize() }
                }
                .frame(width: 180)
                Text("\(Int(behavior.stageSize)) px").monospacedDigit().frame(width: 45, alignment: .trailing)
            }
        } label: {
            Text("Space left for Stage Manager's app strip")
            Text("If the space is too small, the recent apps are hidden.")
        }
    }

    @ViewBuilder private var other: some View {
        SubHeader("Other")
        Toggle(isOn: $behavior.cyclingOverlapOffset) {
            Text("Offset windows that land on top of each other")
            Text("Leaves a little of the window below showing. Works best with gaps.")
        }
        LabeledContent {
            EmptyView()
        } label: {
            Text("Left/right and top/bottom split")
            Text("Where side and corner layouts divide the screen.")
        }
        splitRow("Left / right split", ratio: $behavior.horizontalSplitRatio,
                 preset: Binding(get: { behavior.selectedHSplitPreset }, set: { behavior.selectHSplitPreset($0) }))
        splitRow("Top / bottom split", ratio: $behavior.verticalSplitRatio,
                 preset: Binding(get: { behavior.selectedVSplitPreset }, set: { behavior.selectVSplitPreset($0) }))
        Toggle("Halves keep the window's other dimension", isOn: $behavior.halvesPreserveOtherAxisSize)
        Toggle("Fill the space beside a snapped window", isOn: $behavior.fitBesideSnappedWindows)
            .accessibilityIdentifier("fitBesideSnappedWindows")
        Toggle("Show warning when windows cannot be resized small enough", isOn: $behavior.showMinimumWindowSizeWarning)
        Toggle(isOn: $behavior.mouseButtonShortcutsUseWindowUnderCursor) {
            Text("Mouse button shortcuts act on the window under the pointer")
            Text("Keyboard shortcuts always act on the focused window.")
        }
        LabeledContent("Larger/Smaller width step") {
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
        LabeledContent(title) {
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
        Toggle("Allow any key combination", isOn: Binding(get: { app.allowAnyShortcut }, set: { app.allowAnyShortcut = $0 }))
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
            .padding(.top, 6)
            .accessibilityAddTraits(.isHeader)
    }
}

private struct Caption: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text).font(.caption).foregroundStyle(.secondary)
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
