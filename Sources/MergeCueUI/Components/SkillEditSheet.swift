import AgentHandoff
import MergeCueCore
import SwiftUI

/// Edits one `SKILL.md` inside MergeCue (D106). Save first shows the exact change, line by line; the file is
/// written only when the owner confirms, and nothing else is ever written.
struct SkillEditSheet: View {
    @Bindable var model: AppModel
    var skill: AgentSkill
    /// Snapshots only: open on the review step with this text.
    var previewEdit: String?
    @Environment(\.dismiss) private var dismiss
    @State private var original: String?
    @State private var edited = ""
    @State private var reviewing = false
    /// The change, computed once when the review step opens (S2-L1), not on every body evaluation.
    @State private var diffLines: [LineDiff.Line] = []
    @State private var error: String?
    @State private var saving = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header
            if original != nil {
                if reviewing {
                    SkillDiffView(lines: diffLines)
                } else {
                    TextEditor(text: $edited)
                        .font(.system(size: 12.5, design: .monospaced))
                        .scrollContentBackground(.hidden)
                        .padding(8)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.surfaceSunken))
                        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.border, lineWidth: 1))
                        .accessibilityLabel("Skill file")
                }
            } else {
                Text("MergeCue couldn't read this file. It may have moved, or it is larger than MergeCue edits.")
                    .scaledFont(.system(size: 12.5))
                    .foregroundStyle(Theme.textSecondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
            if let error {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .scaledFont(.system(size: 12))
                    .foregroundStyle(Theme.criticalText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            buttons
        }
        .padding(24)
        .frame(width: 720, height: 620)
        .onAppear(perform: load)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Text(reviewing ? "Review your change" : "Edit skill")
                    .scaledFont(.system(size: 19, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                Text("/" + skill.name)
                    .font(.system(size: 13, weight: .semibold, design: .monospaced))
                    .foregroundStyle(Theme.violetText)
                SkillSourceBadge(skill: skill)
            }
            Text(InvisibleText.revealed((skill.fileURL.path(percentEncoded: false) as NSString).abbreviatingWithTildeInPath))
                .font(.system(size: 11.5, design: .monospaced))
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(1)
                .truncationMode(.middle)
                .textSelection(.enabled)
            Text(note)
                .scaledFont(.system(size: 12))
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var note: String {
        if reviewing {
            return "Saving writes only this file. Lines in green are added, lines in red are removed."
                + (skill.isUntrusted ? " The file is part of the repository: commit it like any other change." : "")
        }
        return skill.isUntrusted
            ? "This file is part of the repository, so your change shows up in git. You see the exact change before anything is saved."
            : "Your own skill, used by \(skill.agent.skillsProductName) everywhere. You see the exact change before anything is saved."
    }

    private var buttons: some View {
        HStack(spacing: 10) {
            Spacer(minLength: 0)
            if reviewing {
                Button("Back to Editing") { reviewing = false; error = nil }
                    .buttonStyle(SecondaryButtonStyle())
                Button("Save SKILL.md") { save() }
                    .buttonStyle(GradientButtonStyle())
                    .keyboardShortcut(.defaultAction)
                    .disabled(saving)
            } else {
                Button("Cancel") { dismiss() }
                    .buttonStyle(SecondaryButtonStyle())
                    .keyboardShortcut(.cancelAction)
                Button("Review Changes…") { startReview() }
                    .buttonStyle(GradientButtonStyle())
                    .keyboardShortcut(.defaultAction)
                    .disabled(original == nil || original == edited)
            }
        }
    }

    private func load() {
        guard original == nil else { return }
        original = model.skillFileText(skill)
        edited = previewEdit ?? original ?? ""
        if previewEdit != nil, let original { diffLines = LineDiff.lines(old: original, new: edited) }
        reviewing = previewEdit != nil
    }

    private func startReview() {
        guard let original else { return }
        let old = original, new = edited
        Task {
            diffLines = await Task.detached(priority: .userInitiated) { LineDiff.lines(old: old, new: new) }.value
            reviewing = true
        }
    }

    private func save() {
        guard let original else { return }
        saving = true
        Task {
            do {
                try await model.saveSkill(skill, original: original, edited: edited)
                dismiss()
            } catch {
                self.error = (error as? SkillWriteError)?.errorDescription ?? error.localizedDescription
            }
            saving = false
        }
    }
}

/// The change saving makes, one line per row: added in green, removed in red, unchanged lines around them.
struct SkillDiffView: View {
    var lines: [LineDiff.Line]

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                ForEach(Array(visible.enumerated()), id: \.offset) { _, line in
                    if let line {
                        HStack(alignment: .top, spacing: 8) {
                            Text(symbol(line.kind))
                                .foregroundStyle(color(line.kind))
                                .frame(width: 10)
                            Text(skillDisplayText(line.text.isEmpty ? " " : line.text))
                                .foregroundStyle(line.kind == .same ? Theme.textSecondary : color(line.kind))
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .font(.system(size: 12, design: .monospaced))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 1.5)
                        .background(background(line.kind))
                    } else {
                        Text("⋯")
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundStyle(Theme.textTertiary)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 3)
                    }
                }
            }
            .padding(.vertical, 6)
            .textSelection(.enabled)
        }
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.surfaceSunken))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.border, lineWidth: 1))
        .accessibilityLabel("Changes: \(lines.filter { $0.kind == .added }.count) lines added, \(lines.filter { $0.kind == .removed }.count) removed")
    }

    /// Changed lines with 3 lines of context; nil marks skipped unchanged lines.
    private var visible: [LineDiff.Line?] {
        let changed = lines.indices.filter { lines[$0].kind != .same }
        guard !changed.isEmpty else { return lines.map { $0 } }
        var keep = Set<Int>()
        for index in changed { keep.formUnion(max(0, index - 3)...min(lines.count - 1, index + 3)) }
        var result: [LineDiff.Line?] = []
        var previous = -1
        for index in keep.sorted() {
            if index > previous + 1 { result.append(nil) }
            result.append(lines[index])
            previous = index
        }
        if previous < lines.count - 1 { result.append(nil) }
        return result
    }

    private func symbol(_ kind: LineDiff.Kind) -> String {
        switch kind {
        case .same: " "
        case .added: "+"
        case .removed: "-"
        }
    }

    private func color(_ kind: LineDiff.Kind) -> Color {
        switch kind {
        case .same: Theme.textSecondary
        case .added: Theme.diffAddedText
        case .removed: Theme.diffRemovedText
        }
    }

    private func background(_ kind: LineDiff.Kind) -> Color {
        switch kind {
        case .same: .clear
        case .added: Theme.diffAddedBackground
        case .removed: Theme.diffRemovedBackground
        }
    }
}
