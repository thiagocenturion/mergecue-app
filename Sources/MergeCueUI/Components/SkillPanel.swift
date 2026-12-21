import AgentHandoff
import SwiftUI

/// The prompt editor's skills column (D106): first a consent card, then the owner's Claude Code and Codex skills
/// grouped by source, with search, "Suggested for this task", and details. Clicking a skill writes its chip at the
/// caret; nothing is ever inserted by itself.
struct SkillPanel: View {
    @Bindable var model: AppModel
    var scenario: PromptScenario
    var context: SkillEditorContext
    var onInsert: (AgentSkill) -> Void
    var actions: SkillActions
    @State private var query = ""
    @State private var detailSkillID: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if model.skillsAllowed {
                list
            } else {
                SkillConsentCard(model: model, repositoryPath: context.repositoryPath)
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }

    // MARK: List

    private var list: some View {
        let catalog = model.visibleSkills.filtered(query)
        let suggested = query.isEmpty ? model.suggestedSkills(for: scenario, context: context) : []
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("Your skills")
                    .scaledFont(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                Text("\(model.visibleSkills.skills.count)")
                    .scaledFont(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(Theme.textTertiary)
            }
            SearchField(text: $query, prompt: "Search skills")
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if !suggested.isEmpty {
                        section("Suggested for this task", systemImage: "sparkles", skills: suggested, idPrefix: "suggested", badges: true)
                    }
                    ForEach(catalog.groups) { group in
                        section(group.title, systemImage: nil, skills: group.skills, idPrefix: group.id, badges: false)
                    }
                    if catalog.skills.isEmpty {
                        Text(query.isEmpty ? emptyText : "No skill matches “\(query)”.")
                            .scaledFont(.system(size: 12))
                            .foregroundStyle(Theme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.vertical, 4)
            }
            .scrollIndicators(.automatic)
            Text("Click a skill to add it, or type / in the prompt. MergeCue reads only SKILL.md files and never runs them.")
                .scaledFont(.system(size: 11))
                .foregroundStyle(Theme.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var emptyText: String {
        var folders = [String]()
        if model.skillAccess?.global == true { folders.append("~/.claude/skills, ~/.agents/skills, ~/.codex/skills") }
        if model.skillAccess?.repository == true { folders.append(".claude/skills and .agents/skills in your repositories") }
        return "No skills yet in " + folders.joined(separator: " or ") + "."
    }

    /// Suggestions mix sources, so their rows carry a source badge; a group's title already says it.
    private func section(_ title: String, systemImage: String?, skills: [AgentSkill], idPrefix: String, badges: Bool) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 5) {
                if let systemImage { Image(systemName: systemImage).foregroundStyle(Theme.violetText) }
                Text(title.uppercased())
            }
            .scaledFont(.system(size: 10.5, weight: .semibold))
            .foregroundStyle(Theme.textTertiary)
            .accessibilityAddTraits(.isHeader)
            ForEach(skills) { skill in
                row(skill, id: idPrefix + "|" + skill.id, badge: badges)
            }
        }
    }

    private func row(_ skill: AgentSkill, id: String, badge: Bool) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Button { onInsert(skill) } label: {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(skill.name)
                            .font(.system(size: 12, weight: .medium, design: .monospaced))
                            .foregroundStyle(Theme.textPrimary)
                            .lineLimit(1)
                        if badge { SkillSourceBadge(skill: skill) }
                        if skill.invisibleCharacters != nil {
                            Image(systemName: "eye.trianglebadge.exclamationmark")
                                .scaledFont(.system(size: 10.5))
                                .foregroundStyle(Theme.waitingText)
                                .accessibilityLabel("Hidden characters")
                        }
                    }
                    Text(skillDisplayText(skill.description))
                        .scaledFont(.system(size: 11.5))
                        .foregroundStyle(Theme.textSecondary)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Add \(skill.name) to the prompt")
            .accessibilityLabel("Add skill \(skill.name)")
            Button { detailSkillID = id } label: {
                Image(systemName: "info.circle")
                    .scaledFont(.system(size: 12.5))
                    .foregroundStyle(Theme.textTertiary)
            }
            .buttonStyle(.plain)
            .help("Details")
            .accessibilityLabel("Details of \(skill.name)")
            .popover(isPresented: Binding(get: { detailSkillID == id }, set: { if !$0 { detailSkillID = nil } }), arrowEdge: .leading) {
                SkillDetailView(skill: skill, actions: SkillActions(
                    edit: { detailSkillID = nil; actions.edit($0) },
                    reveal: { detailSkillID = nil; actions.reveal($0) }
                ), insert: { detailSkillID = nil; onInsert($0) })
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.surfaceSunken.opacity(0.6)))
    }
}

/// Asks before any skill folder is read (D106): two scopes, each a switch, and Allow.
struct SkillConsentCard: View {
    @Bindable var model: AppModel
    var repositoryPath: String?
    @State private var global = true
    @State private var repository = true

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                AgentMark(kind: .claudeCode, size: 16)
                AgentMark(kind: .codex, size: 16)
            }
            Text("Use your Claude Code and Codex skills in prompts")
                .scaledFont(.system(size: 14, weight: .semibold))
                .foregroundStyle(Theme.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            Text("Add the skills you already wrote, like your test style or a migration checklist, so every handoff says which one to use.")
                .scaledFont(.system(size: 12))
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: 8) {
                scopeToggle("Global skills", detail: "~/.claude/skills, ~/.agents/skills, ~/.codex/skills", isOn: $global)
                scopeToggle("Skills in your repositories", detail: ".claude/skills and .agents/skills in mapped checkouts", isOn: $repository)
            }
            Text("MergeCue reads only SKILL.md files in these folders, never runs them and never sends them anywhere. Change this in Settings › Agents.")
                .scaledFont(.system(size: 11))
                .foregroundStyle(Theme.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
            Button("Allow") {
                Task { await model.setSkillAccess(SkillAccess(global: global, repository: repository), repositoryPath: repositoryPath) }
            }
            .buttonStyle(GradientButtonStyle(size: .compact))
            .disabled(!global && !repository)
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.surfaceSunken))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.border, lineWidth: 1))
    }

    private func scopeToggle(_ title: String, detail: String, isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .scaledFont(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(Theme.textPrimary)
                Text(detail)
                    .font(.system(size: 10.5, design: .monospaced))
                    .foregroundStyle(Theme.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .toggleStyle(.switch)
        .controlSize(.small)
    }
}
