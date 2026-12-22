import AgentHandoff
import MergeCueCore
import SwiftUI

/// What the owner can do with a skill from its details (D106).
struct SkillActions {
    var edit: (AgentSkill) -> Void
    var reveal: (AgentSkill) -> Void
}

/// "Claude Code · Global", with the agent's mark: where a skill comes from.
struct SkillSourceBadge: View {
    var skill: AgentSkill

    var body: some View {
        HStack(spacing: 4) {
            AgentMark(kind: skill.agent, size: 10)
            Text(skill.scope == .global ? "Global" : skill.repository?.name ?? "Repository")
                .lineLimit(1)
        }
        .scaledFont(.system(size: 10.5, weight: .medium))
        .foregroundStyle(Theme.textSecondary)
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
        .background(Capsule().fill(Theme.surfaceSunken))
        .overlay(Capsule(style: .circular).strokeBorder(Theme.border, lineWidth: 1))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(skill.agent.skillsProductName), \(skill.scope == .global ? "global" : "repository")")
    }
}

/// Text from a skill file: invisible and direction-changing characters written out (`⟦U+202E⟧`), so what the
/// owner reads is what the agent reads.
func skillDisplayText(_ text: String) -> String { InvisibleText.revealed(text) }

/// The skills matching what follows a typed `/` (D106).
struct SkillSuggestionList: View {
    var completion: PromptEditorController.SkillCompletionState
    var onPick: (AgentSkill) -> Void
    var onHover: (Int) -> Void

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(completion.suggestions.enumerated()), id: \.element.id) { index, skill in
                let selected = index == completion.selection
                Button { onPick(skill) } label: {
                    HStack(spacing: 8) {
                        AgentMark(kind: skill.agent, size: 13, monochrome: selected ? Theme.onStatusFill : nil)
                        VStack(alignment: .leading, spacing: 1) {
                            Text("/" + skill.name)
                                .font(.system(size: 12, weight: .medium, design: .monospaced))
                                .foregroundStyle(selected ? Theme.onStatusFill : Theme.violetText)
                            Text(skillDisplayText(skill.description))
                                .scaledFont(.system(size: 11))
                                .foregroundStyle(selected ? Theme.onStatusFill.opacity(0.85) : Theme.textTertiary)
                                .lineLimit(1)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 9)
                    .frame(height: 40)
                    .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(selected ? Theme.violet : .clear))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .onHover { if $0 { onHover(index) } }
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(6)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.popoverBackground))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Theme.borderStrong, lineWidth: 1))
        .shadow(color: .black.opacity(0.18), radius: 14, y: 6)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Skill suggestions")
    }
}

/// A skill's details (D106): what it does, where it lives, and Edit / Reveal. Repository skills say who wrote them.
struct SkillDetailView: View {
    var skill: AgentSkill
    var actions: SkillActions?
    /// Shown in the details' button row as the one primary action (the side list's "Insert").
    var insert: ((AgentSkill) -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text("/" + skill.name)
                    .font(.system(size: 13, weight: .semibold, design: .monospaced))
                    .foregroundStyle(Theme.violetText)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(Theme.violet.opacity(0.14)))
                SkillSourceBadge(skill: skill)
                Spacer(minLength: 0)
            }
            Text(skillDisplayText(skill.description.isEmpty ? "No description." : skill.description))
                .scaledFont(.system(size: 12.5))
                .foregroundStyle(Theme.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
            if skill.isUntrusted {
                Label("From the repository: anyone who can push to it wrote this skill. MergeCue shows it as text and only names it in prompts.",
                      systemImage: "person.2.badge.gearshape")
                    .scaledFont(.system(size: 11.5))
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let invisible = skill.invisibleCharacters {
                Label("Hidden characters in this file: \(invisible). They are shown as ⟦U+…⟧.", systemImage: "eye.trianglebadge.exclamationmark")
                    .scaledFont(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(Theme.waitingText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 4) {
                if !skill.arguments.isEmpty {
                    row("Expects", skill.arguments.joined(separator: ", "))
                }
                row("Agent", skill.agent.skillsProductName + (skill.agent == .claudeCode ? " (/\(skill.name))" : " ($\(skill.name))"))
                row("Scope", skill.scope == .global ? "Global, your own skills" : "Repository \(skill.repository?.name ?? "")")
                row("File", InvisibleText.revealed((skill.fileURL.path(percentEncoded: false) as NSString).abbreviatingWithTildeInPath), monospaced: true)
                if let modified = skill.modifiedAt {
                    row("Modified", modified.formatted(date: .abbreviated, time: .shortened))
                }
            }
            if actions != nil || insert != nil {
                HStack(spacing: 8) {
                    if let actions {
                        Button("Edit Skill…") { actions.edit(skill) }
                            .buttonStyle(SecondaryButtonStyle(size: .compact))
                        Button("Reveal in Finder") { actions.reveal(skill) }
                            .buttonStyle(SecondaryButtonStyle(size: .compact))
                    }
                    Spacer(minLength: 0)
                    if let insert {
                        Button("Insert") { insert(skill) }
                            .buttonStyle(GradientButtonStyle(size: .compact))
                    }
                }
                .padding(.top, 2)
            }
        }
        .frame(width: 340, alignment: .leading)
        .padding(16)
    }

    private func row(_ title: String, _ value: String, monospaced: Bool = false) -> some View {
        GridRow {
            Text(title)
                .scaledFont(.system(size: 11.5, weight: .medium))
                .foregroundStyle(Theme.textTertiary)
            Text(value)
                .font(monospaced ? .system(size: 11, design: .monospaced) : .system(size: 11.5))
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(2)
                .truncationMode(.middle)
                .textSelection(.enabled)
        }
    }
}

/// A chip whose skill wasn't found: sent as written.
struct MissingSkillDetail: View {
    var name: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("/" + name)
                .font(.system(size: 13, weight: .semibold, design: .monospaced))
                .foregroundStyle(Theme.waitingText)
            Text("MergeCue didn't find this skill in the folders you allowed. The prompt still asks the agent to use it by name, which works if the agent has it elsewhere (a plugin, another folder).")
                .scaledFont(.system(size: 12.5))
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(width: 300, alignment: .leading)
        .padding(14)
    }
}
