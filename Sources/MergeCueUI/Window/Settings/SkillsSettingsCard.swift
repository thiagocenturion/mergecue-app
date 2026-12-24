import AgentHandoff
import SwiftUI

/// Settings › Agents › Skills (D106): which skill folders MergeCue may read for the prompt editor, revocable at
/// any time. Turning a scope off forgets its skills at once.
struct SkillsSettingsCard: View {
    @Bindable var model: AppModel

    var body: some View {
        let access = model.skillAccess ?? .none
        Card("Skills", systemImage: "wand.and.stars") {
            VStack(alignment: .leading, spacing: 10) {
                Text("Add your Claude Code and Codex skills to prompts. MergeCue reads only SKILL.md files in the skill folders you allow, "
                    + "never runs them and never sends them anywhere.")
                    .scaledFont(.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                toggle("Global skills", detail: "~/.claude/skills, ~/.agents/skills, ~/.codex/skills", isOn: access.global) {
                    SkillAccess(global: $0, repository: access.repository)
                }
                toggle("Skills in your repositories", detail: ".claude/skills and .agents/skills in mapped checkouts", isOn: access.repository) {
                    SkillAccess(global: access.global, repository: $0)
                }
                if access.allowsAny {
                    Text(summary)
                        .scaledFont(.caption)
                        .foregroundStyle(Theme.textSecondary)
                }
            }
        }
        .task { await model.refreshSkills() }
    }

    private var summary: String {
        let skills = model.visibleSkills.skills
        let claude = skills.filter { $0.agent == .claudeCode }.count, codex = skills.filter { $0.agent == .codex }.count
        return skills.isEmpty ? "No skills found yet." : "Found \(claude) Claude Code and \(codex) Codex skill\(skills.count == 1 ? "" : "s")."
    }

    private func toggle(_ title: String, detail: String, isOn: Bool, change: @escaping (Bool) -> SkillAccess) -> some View {
        Toggle(isOn: Binding(get: { isOn }, set: { value in Task { await model.setSkillAccess(change(value)) } })) {
            VStack(alignment: .leading, spacing: 1) {
                Text(title).scaledFont(.callout)
                Text(detail)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(Theme.textSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .toggleStyle(.switch)
    }
}
