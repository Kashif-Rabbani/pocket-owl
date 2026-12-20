// Ported from Rectangle (MIT, (c) Ryan Hanson). Modified for Pocket Owl.
/// AppSettingsViewModel.swift

import SwiftUI
import AppKit

@Observable
final class AppSettingsViewModel {
    // MARK: - General Settings
     var allowAnyShortcut: Bool {
        didSet {
            Defaults.allowAnyShortcut.enabled = allowAnyShortcut
            Notification.Name.allowAnyShortcut.post(object: allowAnyShortcut)
        }
    }

    // MARK: - Initialization
    init() {
        self.allowAnyShortcut = Defaults.allowAnyShortcut.enabled

        setupObservers()
    }

    private func setupObservers() {
        Notification.Name.configImported.onPost { [weak self] _ in
            self?.reloadFromDefaults()
        }
    }

    func reloadFromDefaults() {
        self.allowAnyShortcut = Defaults.allowAnyShortcut.enabled
    }

    func restoreDefaults() {
        // Pocket Owl: one default set (the Spectacle layout, which is the user's shortcut table).
        let response = AlertUtil.twoButtonAlert(question: String(localized: "Restore default shortcuts and snap areas?"),
                                                text: String(localized: "Your custom window shortcuts and snap areas will be replaced."),
                                                confirmText: String(localized: "Restore"),
                                                cancelText: String(localized: "Cancel"))
        guard response == .alertFirstButtonReturn else { return }

        WindowAction.active.forEach { UserDefaults.standard.removeObject(forKey: $0.name) }
        Defaults.alternateDefaultShortcuts.enabled = false
        Notification.Name.changeDefaults.post()

        Defaults.portraitSnapAreas.typedValue = nil
        Defaults.landscapeSnapAreas.typedValue = nil
        Notification.Name.defaultSnapAreas.post()
    }

    func exportConfig() {
        Notification.Name.windowSnapping.post(object: false)
        let savePanel = NSSavePanel()
        savePanel.allowedContentTypes = [.json]
        savePanel.nameFieldStringValue = "WindowConfig"
        
        if savePanel.runModal() == .OK, let url = savePanel.url {
            do {
                if let jsonString = Defaults.encoded() {
                    try jsonString.write(to: url, atomically: false, encoding: .utf8)
                }
            } catch {
                WKLog.log(error.localizedDescription)
            }
        }
        Notification.Name.windowSnapping.post(object: true)
    }

    func importConfig() {
        Notification.Name.windowSnapping.post(object: false)
        let openPanel = NSOpenPanel()
        openPanel.allowedContentTypes = [.json]
        
        if openPanel.runModal() == .OK, let url = openPanel.url {
            Defaults.load(fileUrl: url)
        }
        Notification.Name.windowSnapping.post(object: true)
    }
}
