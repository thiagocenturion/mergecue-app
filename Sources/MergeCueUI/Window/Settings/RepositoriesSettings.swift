import AppKit
import MergeCueCore
import MergeCueEngine
import SwiftUI

// MARK: - Repositories

struct RepositoriesSettings: View {
    let model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Map repositories from any provider to local checkouts. Agents work in an isolated worktree created from the mapped checkout; MergeCue never edits a GitButler workspace or a dirty checkout directly.")
                .scaledFont(.callout)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Card("Mapped", systemImage: "folder.badge.gearshape") {
                if model.state.mappings.isEmpty {
                    Text("No mappings yet").scaledFont(.callout).foregroundStyle(Theme.textSecondary)
                }
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(model.state.mappings.enumerated()), id: \.element.id) { index, mapping in
                        if index > 0 { Divider().padding(.vertical, 8) }
                        MappingRow(model: model, mapping: mapping)
                    }
                }
            }
            SearchFoldersCard(model: model)
            if model.state.accounts.isEmpty {
                Text("Connect an account in Settings › Accounts to list its repositories.")
                    .scaledFont(.callout).foregroundStyle(Theme.textSecondary)
            } else {
                AccountRepositoriesSection(model: model)
            }
        }
    }
}

/// A repository without a mapping: scan candidates (with confidence) or Choose Folder….
struct UnmappedRepositoryRow: View {
    let model: AppModel
    let repo: Repository
    var hasOpenPRs = false
    @State private var mapping = false
    @State private var errorMessage: String?
    @State private var mismatch: MappingPreview?

    /// Candidates from the screen-level checkout scan.
    private var suggestions: [MappingSuggestion]? {
        model.state.checkoutScan.suggestions[repo.key]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                ProviderGlyph(kind: repo.providerKind, size: 16)
                Text(repo.fullPath).scaledFont(.callout)
                Text(repo.providerKind.displayName).scaledFont(.caption).foregroundStyle(Theme.textSecondary)
                if hasOpenPRs {
                    Chip(text: "has open \(repo.providerKind.changeRequestAbbreviation)s", symbol: "arrow.triangle.pull", tone: .neutral)
                }
                Spacer()
                if mapping {
                    ProgressView().controlSize(.small)
                    Text("Checking folder…").scaledFont(.caption).foregroundStyle(Theme.textSecondary)
                }
                Button("Choose Folder…") { chooseCheckout() }
                    .disabled(mapping)
                    .accessibilityLabel("Choose the local checkout folder of \(repo.fullPath)")
            }
            if let errorMessage {
                Label(errorMessage, systemImage: "exclamationmark.triangle")
                    .scaledFont(.caption)
                    .foregroundStyle(Theme.criticalText)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.leading, 24)
            }
            if let suggestions, !suggestions.isEmpty {
                ForEach(suggestions, id: \.checkoutPath) { suggestion in
                    HStack(spacing: 8) {
                        ConfidenceChip(confidence: suggestion.confidence)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(UIFormat.abbreviatedPath(suggestion.checkoutPath)).scaledFont(.caption.monospaced())
                            Text(suggestion.matchedRemote.map { "\(suggestion.reason) · \($0)" } ?? suggestion.reason)
                                .scaledFont(.caption2)
                                .foregroundStyle(Theme.textSecondary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }
                        Spacer()
                        Button("Use This Checkout") { map(suggestion.checkoutPath) }
                            .disabled(suggestion.confidence == .mismatch || mapping)
                    }
                    .padding(.leading, 24)
                }
            }
        }
        .sheet(item: $mismatch) { preview in
            MappingMismatchSheet(preview: preview) { mapAnyway in
                mismatch = nil
                if mapAnyway { map(preview.suggestion.checkoutPath, anyway: true) }
            }
        }
    }

    private func chooseCheckout() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.prompt = "Map"
        panel.message = "Choose the local checkout of \(repo.fullPath) (\(repo.providerKind.displayName))"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        map(url.path(percentEncoded: false))
    }

    /// Inspects and saves; a mismatch or a folder that is not a checkout opens the explanation sheet, any other
    /// failure stays visible on the row (and as a banner).
    private func map(_ path: String, anyway: Bool = false) {
        mapping = true
        errorMessage = nil
        Task {
            let result = await model.send(.mapCheckoutFolder(repo: repo.key, repoFullPath: repo.fullPath, checkoutPath: path, mapAnyway: anyway))
            mapping = false
            if let result {
                if let preview = result.mappingPreview { mismatch = preview }
            } else {
                errorMessage = "Couldn't map \(UIFormat.abbreviatedPath(path)): \(model.lastCommandError ?? "unknown error")"
            }
        }
    }
}

/// Explains why a chosen folder was not mapped: the remotes found vs the ones expected. "Map Anyway" only for a
/// real checkout (confirmed mismatches are usable but ranked last by the checkout policy).
struct MappingMismatchSheet: View {
    let preview: MappingPreview
    var done: (Bool) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(preview.isRepository ? "Remotes don't match \(preview.repository.fullPath)" : "Not a git checkout",
                  systemImage: "exclamationmark.triangle")
                .scaledFont(.headline)
                .foregroundStyle(Theme.attentionText)
            Text(UIFormat.abbreviatedPath(preview.suggestion.checkoutPath))
                .scaledFont(.callout.monospaced())
                .textSelection(.enabled)
            Text(preview.suggestion.reason)
                .scaledFont(.callout)
                .foregroundStyle(Theme.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            if preview.isRepository {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Remotes found").scaledFont(.caption.weight(.medium))
                    ForEach(preview.remotesFound.isEmpty ? ["none"] : preview.remotesFound, id: \.self) {
                        Text($0).scaledFont(.caption.monospaced()).foregroundStyle(Theme.textSecondary)
                    }
                    Text("Expected").scaledFont(.caption.weight(.medium)).padding(.top, 4)
                    ForEach(preview.remotesExpected, id: \.self) {
                        Text($0).scaledFont(.caption.monospaced()).foregroundStyle(Theme.textSecondary)
                    }
                }
                .textSelection(.enabled)
                Text("Map anyway only if this really is a clone of \(preview.repository.fullPath) (e.g. behind an unusual SSH alias). Agents still work in an isolated worktree, never in this folder.")
                    .scaledFont(.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text("Choose the folder of a git clone (or any folder inside it).")
                    .scaledFont(.caption)
                    .foregroundStyle(Theme.textSecondary)
            }
            HStack {
                Spacer()
                Button(preview.canMapAnyway ? "Cancel" : "OK") { done(false) }
                    .keyboardShortcut(.cancelAction)
                if preview.canMapAnyway {
                    Button("Map Anyway") { done(true) }
                        .accessibilityLabel("Map \(preview.repository.fullPath) to this checkout anyway")
                }
            }
        }
        .padding(20)
        .frame(width: 460)
    }
}

struct ConfidenceChip: View {
    var confidence: MappingConfidence
    var confirmed = false

    var body: some View {
        switch confidence {
        case .exact: Chip(text: confirmed ? "Exact match" : "Exact match · unconfirmed", symbol: "checkmark.seal", tone: .success)
        case .probable: Chip(text: confirmed ? "Confirmed" : "Probable · needs confirmation", symbol: "questionmark.circle",
                             tone: confirmed ? .neutral : .attention)
        case .mismatch: Chip(text: "Remote mismatch", symbol: "exclamationmark.triangle", tone: .critical)
        }
    }
}

/// Settings ▸ Repositories ▸ Search folders: where "Find Checkouts" looks (add / remove / reset).
struct SearchFoldersCard: View {
    let model: AppModel

    var body: some View {
        let folders = model.state.checkoutSearchFolders
        Card("Search folders", systemImage: "magnifyingglass") {
            VStack(alignment: .leading, spacing: 6) {
                Text("Find Checkouts walks these folders once, up to 4 levels deep, skipping hidden, build and dependency folders.")
                    .scaledFont(.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                if folders.isEmpty {
                    Text("No search folders").scaledFont(.callout).foregroundStyle(Theme.textSecondary)
                }
                ForEach(folders, id: \.self) { folder in
                    HStack(spacing: 8) {
                        Image(systemName: "folder").foregroundStyle(Theme.textSecondary)
                        Text(UIFormat.abbreviatedPath(folder)).scaledFont(.callout.monospaced())
                        if !FileManager.default.fileExists(atPath: folder) {
                            Text("not found, skipped").scaledFont(.caption).foregroundStyle(Theme.textSecondary)
                        }
                        Spacer()
                        Button("Remove") {
                            Task { await model.send(.setCheckoutSearchFolders(folders.filter { $0 != folder })) }
                        }
                        .accessibilityLabel("Remove search folder \(UIFormat.abbreviatedPath(folder))")
                    }
                }
                HStack {
                    Button("Add Folder…") { add(to: folders) }
                    Button("Restore Defaults") { Task { await model.send(.setCheckoutSearchFolders(nil)) } }
                }
                .padding(.top, 4)
            }
        }
    }

    private func add(to folders: [String]) {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = true
        panel.prompt = "Add"
        panel.message = "Choose folders that contain your git clones"
        guard panel.runModal() == .OK else { return }
        let added = panel.urls.map { $0.path(percentEncoded: false) }
        Task { await model.send(.setCheckoutSearchFolders(folders + added)) }
    }
}

/// A mapped repository: confidence, checkout, Confirm (when unconfirmed) and Remove.
struct MappingRow: View {
    let model: AppModel
    let mapping: RepoMapping

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            ProviderGlyph(kind: mapping.repo.kind, size: 18)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(mapping.repoFullPath).scaledFont(.callout.weight(.medium))
                    ConfidenceChip(confidence: mapping.confidence, confirmed: mapping.isConfirmed)
                }
                Text(UIFormat.abbreviatedPath(mapping.checkoutPath))
                    .scaledFont(.caption.monospaced())
                    .textSelection(.enabled)
                if let remote = mapping.matchedRemote {
                    Text("Matched remote \(remote)")
                        .scaledFont(.caption)
                        .foregroundStyle(Theme.textSecondary)
                }
                if let files = model.state.instructionFiles[mapping.checkoutPath], !files.isEmpty {
                    Text("Project instructions: \(files.joined(separator: ", "))")
                        .scaledFont(.caption)
                        .foregroundStyle(Theme.textSecondary)
                }
            }
            Spacer()
            if !mapping.isConfirmed {
                Button("Confirm") { Task { await model.send(.confirmMapping(id: mapping.id)) } }
                    .buttonStyle(GradientButtonStyle(size: .small))
                    .accessibilityLabel("Confirm mapping of \(mapping.repoFullPath)")
            }
            Button("Remove") { Task { await model.send(.removeMapping(id: mapping.id)) } }
                .accessibilityLabel("Remove mapping of \(mapping.repoFullPath)")
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(mapping.repoFullPath), \(mapping.repo.kind.displayName), mapped to \(UIFormat.abbreviatedPath(mapping.checkoutPath))")
    }
}
