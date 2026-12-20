// SPDX-License-Identifier: GPL-3.0-or-later
import AppKit
import Carbon.HIToolbox

/// Click to record, press a combo to set it, Esc cancels, Delete clears.
/// A local key monitor exists only while recording. `recording` is KVO-compliant.
open class ShortcutRecorderView: NSView {
    /// Current value. Setting it redraws; user edits also call `shortcutDidChange()`.
    open var shortcut: Shortcut? {
        didSet { needsDisplay = true }
    }

    /// Return false to reject a recorded shortcut (recording continues).
    open var validator: ((Shortcut) -> Bool)?

    /// Called after the user records or clears a shortcut.
    open var onChange: ((Shortcut?) -> Void)?

    open var isEnabled = true {
        didSet {
            if !isEnabled { isRecording = false }
            needsDisplay = true
        }
    }

    @objc(recording) open dynamic var isRecording = false {
        didSet {
            guard isRecording != oldValue else { return }
            updateMonitor()
            // ponytail: one Bool per recorder, no count across recorders; only one records at a time in practice.
            if postsRecordingNotification {
                NotificationCenter.default.post(name: HotKeyCenter.recordingNotification, object: isRecording)
            }
            needsDisplay = true
        }
    }

    /// Posts `HotKeyCenter.recordingNotification` on recording changes. Off for recorders whose
    /// owner posts it already (WindowKit's ShortcutRecordingObserver counts its views).
    open var postsRecordingNotification: Bool { true }

    private var keyMonitor: Any?

    public override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
    }

    open override var intrinsicContentSize: NSSize { NSSize(width: 140, height: 22) }

    open override func mouseDown(with event: NSEvent) {
        guard isEnabled else { return }
        isRecording.toggle()
    }

    open override func viewWillMove(toWindow newWindow: NSWindow?) {
        if newWindow == nil { isRecording = false }
        super.viewWillMove(toWindow: newWindow)
    }

    /// Subclass hook, called after a user edit.
    open func shortcutDidChange() {}

    /// Handles a key press while recording. Returns true if the event was consumed.
    @discardableResult
    func handleKey(keyCode: Int, modifierFlags: NSEvent.ModifierFlags) -> Bool {
        guard isRecording else { return false }
        let mods = modifierFlags.intersection(Shortcut.relevantModifiers)
        if mods.isEmpty && keyCode == kVK_Escape {
            isRecording = false
            return true
        }
        if mods.isEmpty && (keyCode == kVK_Delete || keyCode == kVK_ForwardDelete) {
            commit(nil)
            return true
        }
        let candidate = Shortcut(keyCode: keyCode, modifierFlags: mods)
        guard candidate.isValidGlobalShortcut, validator?(candidate) ?? true else {
            NSSound.beep()
            return true
        }
        commit(candidate)
        return true
    }

    private func commit(_ value: Shortcut?) {
        shortcut = value
        isRecording = false
        shortcutDidChange()
        onChange?(value)
    }

    private func updateMonitor() {
        if isRecording, keyMonitor == nil {
            keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                guard let self else { return event }
                return self.handleKey(keyCode: Int(event.keyCode), modifierFlags: event.modifierFlags) ? nil : event
            }
        } else if !isRecording, let monitor = keyMonitor {
            NSEvent.removeMonitor(monitor)
            keyMonitor = nil
        }
    }

    /// Text shown in the control.
    open var displayText: String {
        if isRecording { return "Type shortcut…" }
        return shortcut?.displayString ?? "Record Shortcut"
    }

    open override func draw(_ dirtyRect: NSRect) {
        let rect = bounds.insetBy(dx: 0.5, dy: 0.5)
        let path = NSBezierPath(roundedRect: rect, xRadius: 5, yRadius: 5)
        (isRecording ? NSColor.controlAccentColor.withAlphaComponent(0.15) : NSColor.controlBackgroundColor).setFill()
        path.fill()
        (isRecording ? NSColor.controlAccentColor : NSColor.separatorColor).setStroke()
        path.stroke()
        let color: NSColor = isEnabled ? (shortcut == nil && !isRecording ? .secondaryLabelColor : .labelColor) : .disabledControlTextColor
        let style = NSMutableParagraphStyle()
        style.alignment = .center
        let text = NSAttributedString(string: displayText, attributes: [
            .font: NSFont.systemFont(ofSize: NSFont.smallSystemFontSize),
            .foregroundColor: color,
            .paragraphStyle: style,
        ])
        let size = text.size()
        text.draw(in: NSRect(x: rect.minX, y: rect.midY - size.height / 2, width: rect.width, height: size.height))
    }

    isolated deinit {
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
    }
}
