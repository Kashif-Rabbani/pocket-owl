// Ported from Rectangle (MIT, (c) Ryan Hanson). Modified for Nook.
/// NotificationExtension.swift

import Cocoa

extension Notification.Name {
    static let blurStyleChanged = Notification.Name("blurStyleChanged")
    static let blurAppearanceChanged = Notification.Name("blurAppearanceChanged")
    static let windowActionWillExecute = Notification.Name("windowActionWillExecute")
  
    static let configImported = Notification.Name("configImported")
    static let fitBesideSnappedWindowsChanged = Notification.Name("fitBesideSnappedWindowsChanged")
    static let windowActionCompleted = Notification.Name("windowActionCompleted")
    static let windowSnapping = Notification.Name("windowSnapping")
    static let frontAppChanged = Notification.Name("frontAppChanged")
    static let allowAnyShortcut = Notification.Name("allowAnyShortcutToggle")
    static let changeDefaults = Notification.Name("changeDefaults")
    static let appWillBecomeActive = Notification.Name("appWillBecomeActive")
    static let missionControlDragging = Notification.Name("missionControlDragging")
    static let windowTitleBar = Notification.Name("windowTitleBar")
    static let greenButtonOverride = Notification.Name("greenButtonOverride")
    static let defaultSnapAreas = Notification.Name("defaultSnapAreas")
    static let showAdditionalSizesInMenuChanged = Notification.Name("showAdditionalSizesInMenuChanged")
    static let shortcutRecording = Notification.Name("shortcutRecording")
    static let snapAreaSettingsNeedsResize = Notification.Name("snapAreaSettingsNeedsResize")

    func post(
        center: NotificationCenter = NotificationCenter.default,
        object: Any? = nil,
        userInfo: [AnyHashable : Any]? = nil) {
        
        center.post(name: self, object: object, userInfo: userInfo)
    }
    
    @discardableResult
    func onPost(
        center: NotificationCenter = NotificationCenter.default,
        object: Any? = nil,
        queue: OperationQueue? = nil,
        using: @escaping (Notification) -> Void)
    -> NSObjectProtocol {
        
        return center.addObserver(
            forName: self,
            object: object,
            queue: queue,
            using: using)
    }

}
