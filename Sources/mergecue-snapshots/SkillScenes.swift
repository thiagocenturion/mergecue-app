import AppKit
import MergeCueCore
import MergeCueUI
import SwiftUI

/// D106: the owner's Claude Code and Codex skills in the prompt editor (preview catalog, no folder is read).
func skillScenes() -> [Scene] {
    let body = "{{context}}\n\nFix the failing check on {{branch}}. {{skill:flaky-test-triage}} (ci_log: <ci_log>)\n\n"
        + "Then {{skill:swift-testing-style}} for the regression test.\n"
    let task = "fix_ci CI failure: flaky test timed out in RefundTests"
    let sheetSize = NSSize(width: 880, height: 700)
    let sheet: (Bool, String?) -> SceneKind = { allowed, typing in
        .view { model in
            MergeCuePreview.enableSkills(model, allowed: allowed)
            return AnyView(MergeCuePreview.promptEditorSheet(model: model, scenario: .address, name: "Fix CI with skills", body: body,
                                                             typing: typing, taskText: task)
                .background(Color(nsColor: .windowBackgroundColor)))
        }
    }
    return [
        // Prompts only keeps the Agents pane short enough to show the Skills card at the bottom.
        Scene(name: "window-settings-agents-skills", size: NSSize(width: windowSize.width, height: 1_500), configure: { model in
            MergeCuePreview.enableSkills(model, allowed: true)
            model.screen = .settings
            model.settingsTab = .agents
        }, kind: window, prepare: { $0.agentIntegration = .promptsOnly }),
        Scene(name: "sheet-prompt-editor-skills-consent", size: sheetSize, kind: sheet(false, nil)),
        Scene(name: "sheet-prompt-editor-skills", size: sheetSize, kind: sheet(true, nil)),
        Scene(name: "sheet-prompt-editor-skills-slash", size: sheetSize, kind: sheet(true, "Also /mig")),
        Scene(name: "popover-skill-detail", size: NSSize(width: 380, height: 380), kind: .view { model in
            MergeCuePreview.enableSkills(model, allowed: true)
            return AnyView(MergeCuePreview.skillDetail(model: model, name: "migration-checklist"))
        }),
        Scene(name: "sheet-skill-edit", size: NSSize(width: 720, height: 620), kind: .view { model in
            MergeCuePreview.enableSkills(model, allowed: true)
            return AnyView(MergeCuePreview.skillEditSheet(model: model, name: "migration-checklist")
                .background(Color(nsColor: .windowBackgroundColor)))
        }),
        Scene(name: "sheet-skill-edit-diff", size: NSSize(width: 720, height: 620), kind: .view { model in
            MergeCuePreview.enableSkills(model, allowed: true)
            return AnyView(MergeCuePreview.skillEditSheet(model: model, name: "migration-checklist", edited: { text in
                text.replacingOccurrences(of: "- behind a flag", with: "- behind a flag\n- a rollback plan in the PR description")
                    .replacingOccurrences(of: "- batched backfill", with: "- batched backfill (1,000 rows at a time)")
            })
            .background(Color(nsColor: .windowBackgroundColor)))
        }),
    ]
}
