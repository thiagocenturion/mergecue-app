import AppKit
import MergeCueCore
import MergeCueUI
import SwiftUI

/// App wave 8: the bot-token warning in each provider's words, and the one CI action label (D126).
func appWave8Scenes() -> [Scene] {
    // Every preview account signed in as a bot, so each card shows its provider's warning.
    let bots: (inout AppState) -> Void = { state in
        for index in state.accounts.indices { state.accounts[index].account.signedInAsBot = true }
    }
    return [
        Scene(name: "window-settings-accounts-bot", size: NSSize(width: windowSize.width, height: 2_900), configure: { model in
            model.screen = .settings
            model.settingsTab = .accounts
        }, kind: window, prepare: bots),
    ]
}
