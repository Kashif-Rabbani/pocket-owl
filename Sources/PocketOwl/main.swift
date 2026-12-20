// SPDX-License-Identifier: GPL-3.0-or-later
import AppKit
import OwlCore

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
MainActor.assumeIsolated {
    app.mainMenu = MainMenu.make()  // visible only with "Show in Dock"; also routes ⌘C/⌘V in text fields
    Appearance.applyDockPolicy()
}
app.run()
