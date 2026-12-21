import AppKit
import MergeCueUI

/// D116: Settings › Notifications › Morning digest, and Settings › General › Keyboard (triage keys, a shortcut
/// another app owns). Tall windows so the whole pane is in the picture.
func digestScenes() -> [Scene] {
    [
        Scene(name: "window-settings-notifications-digest", size: NSSize(width: windowSize.width, height: 1_150), configure: { model in
            model.screen = .settings
            model.settingsTab = .notifications
        }, kind: window),
        Scene(name: "window-settings-notifications-digest-off", size: NSSize(width: windowSize.width, height: 1_150), configure: { model in
            model.morningDigest.isOn = false
            model.screen = .settings
            model.settingsTab = .notifications
        }, kind: window),
        Scene(name: "window-settings-general-keyboard", size: NSSize(width: windowSize.width, height: 2_000), configure: { model in
            model.globalHotKeyUnavailable = .controlOptionCommandM
            model.screen = .settings
            model.settingsTab = .general
        }, kind: window),
    ]
}
