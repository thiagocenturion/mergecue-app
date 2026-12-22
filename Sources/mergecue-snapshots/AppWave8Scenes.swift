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
        // No CI task yet anywhere: every failing pull request of yours offers "Investigate with AI" (cards, stack rows).
        Scene(name: "window-board-prs-investigate", size: NSSize(width: windowSize.width, height: 1_400), configure: { model in
            model.screen = .changeRequests
            model.setViewMode(.grid, for: .pullRequests)
        }, kind: window, prepare: { state in state.tasks.removeAll { $0.task.type == .investigateCI } }),
        Scene(name: "window-board-prs-investigate-list", size: NSSize(width: windowSize.width, height: 2_400), configure: { model in
            model.screen = .changeRequests
            model.setViewMode(.list, for: .pullRequests)
        }, kind: window, prepare: { state in state.tasks.removeAll { $0.task.type == .investigateCI } }),
    ]
}
