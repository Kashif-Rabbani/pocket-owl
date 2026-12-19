// SPDX-License-Identifier: GPL-3.0-or-later
import AppKit

/// Confirmation for destructive actions. Cancel is the default (Return) button.
@MainActor
public enum Confirm {
    public static func destructive(title: String, detail: String, button: String) -> Bool {
        let alert = makeAlert(title: title, detail: detail, button: button)
        NSApp.activate(ignoringOtherApps: true)
        return alert.runModal() == .alertSecondButtonReturn
    }

    /// Buttons: [0] Cancel (default, Return), [1] the destructive action.
    /// Giving Cancel "\r" drops NSAlert's automatic Esc binding, so Esc does not dismiss;
    /// the destructive button has no key equivalent at all.
    static func makeAlert(title: String, detail: String, button: String) -> NSAlert {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = title
        alert.informativeText = detail
        let cancel = alert.addButton(withTitle: "Cancel")
        cancel.keyEquivalent = "\r"
        let destroy = alert.addButton(withTitle: button)
        destroy.keyEquivalent = ""
        destroy.hasDestructiveAction = true
        return alert
    }
}
