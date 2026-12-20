// SPDX-License-Identifier: GPL-3.0-or-later
import AppKit
import OwlCore

/// The app was called "Nook" before. On the first launch under the new name, moves its
/// settings, clipboard folder and clipboard key across so nothing is lost. Each step runs only
/// while the new location is empty, so later launches change nothing.
// ponytail: rename migration; delete once no install predates the rename.
enum LegacyMigration {
    static let oldBundleID = "app.nook.Nook"

    static func run(defaults: UserDefaults = .standard) {
        // The old app writes the same data while it runs; move it only once it has quit.
        guard NSRunningApplication.runningApplications(withBundleIdentifier: oldBundleID).isEmpty,
              let newID = Bundle.main.bundleIdentifier else { return }
        if let old = defaults.persistentDomain(forName: oldBundleID), !old.isEmpty,
           defaults.persistentDomain(forName: newID)?.isEmpty ?? true {
            defaults.setPersistentDomain(old, forName: newID)
            defaults.removePersistentDomain(forName: oldBundleID)
        }
        PrivateFiles.migrateLegacyFolder(named: "Nook")
        KeychainKeyProvider.migrateLegacyKey(fromService: "\(oldBundleID).clipboard")
    }
}
