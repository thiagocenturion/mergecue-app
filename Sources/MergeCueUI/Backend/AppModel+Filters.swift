import Foundation
import MergeCueCore
import SwiftUI

/// One choice in the filter panel.
struct FilterChoice: Identifiable {
    var id: String
    var title: String
    var symbol: String?
    /// What picking it would show; nil where it isn't counted.
    var count: Int?
    var isOn: Bool
    var toggle: @MainActor () -> Void

    /// Nothing to show and not picked: dimmed, so the panel keeps its layout.
    var isUnavailable: Bool { count == 0 && !isOn }
}

struct FilterSection: Identifiable {
    var title: String
    var choices: [FilterChoice]
    var id: String { title }
}

/// A filter in use, shown as a chip that removes it.
struct AppliedFilter: Identifiable {
    var id: String
    var title: String
    var symbol: String?
    var remove: @MainActor () -> Void
}

/// The filter panels and chips of Reviews, Pull requests and the Inbox (D152).
extension AppModel {
    /// The account filter shows with two or more accounts, or while one is picked.
    func offersAccountFilter(picked: AccountKey?) -> Bool { state.accounts.count > 1 || picked != nil }

    // MARK: Reviews and Pull requests

    /// The filter of a board screen.
    func filterPath(_ key: BoardKey) -> ReferenceWritableKeyPath<AppModel, ChangeRequestFilter> {
        switch key {
        case .reviews: \.reviewFilter
        case .pullRequests: \.changeRequestFilter
        }
    }

    /// The filter panel's sections for a board screen. Counts run over the whole list, so call it only while the panel
    /// is open.
    func filterSections(_ key: BoardKey) -> [FilterSection] {
        let picked = self[keyPath: filterPath(key)].options
        let subjects = filterSubjects(key)
        let repositories = filterRepositories(subjects, picked: picked)
        var options = ChangeRequestFilterGroup.allCases.flatMap { ChangeRequestFilterOption.fixed($0) }
        options.removeAll { key == .reviews ? $0 == .status(.merged) || $0 == .status(.closed) : $0.group == .review }
        options += repositories.map { .repository($0) }
        let counts = picked.counts(of: options, in: subjects, now: now)
        return ChangeRequestFilterGroup.allCases.compactMap { group in
            let members = options.filter { $0.group == group }
            // One repository is no choice.
            guard members.count > (group == .repository && picked.allSatisfy({ $0.group != .repository }) ? 1 : 0) else { return nil }
            return FilterSection(title: group.title, choices: members.map { option in
                FilterChoice(id: "\(option)", title: filterTitle(option), symbol: option.symbol, count: counts[option] ?? 0,
                             isOn: picked.contains(option)) { [weak self] in self?.toggleFilter(option, in: key) }
            })
        }
    }

    /// The filters in use on a board screen, in the panel's order. The account and the authors show their own choice.
    func appliedFilters(_ key: BoardKey) -> [AppliedFilter] {
        let filter = self[keyPath: filterPath(key)]
        var applied = filter.options
            .map { (option: $0, title: filterTitle($0)) }
            .sorted { ($0.option.group, $0.option.order, $0.title) < ($1.option.group, $1.option.order, $1.title) }
            .map { option, title in
                AppliedFilter(id: "\(option)", title: title, symbol: option.symbol) { [weak self] in self?.toggleFilter(option, in: key) }
            }
        if key == .pullRequests, filter.includeArchived {
            applied.append(AppliedFilter(id: "archived", title: "Archived shown", symbol: "archivebox") { [weak self] in
                self?.changeRequestFilter.includeArchived = false
            })
        }
        return applied
    }

    func toggleFilter(_ option: ChangeRequestFilterOption, in key: BoardKey) {
        let path = filterPath(key)
        if self[keyPath: path].options.remove(option) == nil { self[keyPath: path].options.insert(option) }
    }

    /// Removes what the chips show; the search, account and authors stay.
    func clearAppliedFilters(_ key: BoardKey) {
        self[keyPath: filterPath(key)].options = []
        self[keyPath: filterPath(key)].includeArchived = false
    }

    /// Shows everything again: search, account and authors too.
    func resetFilter(_ key: BoardKey) {
        let path = filterPath(key)
        self[keyPath: path] = ChangeRequestFilter(scope: self[keyPath: path].scope, includeArchived: self[keyPath: path].includeArchived)
    }

    /// What the screen lists before the panel's options.
    private func filterSubjects(_ key: BoardKey) -> [ChangeRequestFilterSubject] {
        var filter = self[keyPath: filterPath(key)]
        filter.options = []
        let busy = ChangeRequestFilterSubject.activeTaskKeys(state)
        switch key {
        case .reviews:
            return ReviewQueue.run(state: state, filter: filter, now: now, marks: reviewMarks).all.map {
                ChangeRequestFilterSubject(snapshot: $0.snapshot, entry: $0, hasActiveTask: busy.contains($0.key))
            }
        case .pullRequests:
            let layout = boardLayout(.pullRequests)
            return ChangeRequestQueryUI.run(state: state, filter: filter, now: now).flatMap(\.items)
                .filter { filter.includeArchived || !finishedPullRequests.isHidden($0, inGroup: layout.groupID(of: $0.id) != nil, now: now) }
                .map { ChangeRequestFilterSubject(snapshot: $0, hasActiveTask: busy.contains($0.key)) }
        }
    }

    /// The listed repositories and the picked ones, by name.
    private func filterRepositories(_ subjects: [ChangeRequestFilterSubject], picked: Set<ChangeRequestFilterOption>) -> [RepoKey] {
        var repositories = Set(subjects.map(\.snapshot.key.repo))
        for case .repository(let repo) in picked { repositories.insert(repo) }
        return repositories.sorted { (repositoryTitle($0), $0.description) < (repositoryTitle($1), $1.description) }
    }

    private func filterTitle(_ option: ChangeRequestFilterOption) -> String {
        if case .repository(let repo) = option { return repositoryTitle(repo) }
        return option.title
    }

    /// "acme/payments-api", with the provider only when two providers have that path, and the account when two accounts
    /// of one provider do.
    func repositoryTitle(_ key: RepoKey) -> String {
        let known = knownRepositories
        guard let repo = known.first(where: { $0.key == key }) else { return key.kind.displayName }
        let twins = known.filter { $0.key != key && $0.fullPath == repo.fullPath }
        if twins.isEmpty { return repo.fullPath }
        let needsAccount = twins.contains { $0.key.kind == key.kind && $0.key.account != key.account }
        return "\(repo.fullPath) · \(needsAccount ? accountTitle(key.account) : key.kind.displayName)"
    }

    // MARK: Inbox

    /// The Inbox panel. The Reviews filter lists review lanes, where the item statuses mean nothing.
    func inboxFilterSections() -> [FilterSection] {
        let filter = inboxFilter
        var sections: [FilterSection] = []
        if filter.scope != .reviewing {
            sections.append(FilterSection(title: "Status", choices: InboxStatusFilter.allCases.filter { $0 != .all }.map { status in
                FilterChoice(id: status.rawValue, title: status.title, symbol: status.symbol, isOn: filter.status == status) { [weak self] in
                    self?.inboxFilter.status = filter.status == status ? .all : status
                }
            }))
        }
        if offersAccountFilter(picked: filter.account) {
            sections.append(FilterSection(title: "Account", choices: state.accounts.map { account in
                FilterChoice(id: account.id.id, title: accountTitle(account.id), isOn: filter.account == account.id) { [weak self] in
                    self?.inboxFilter.account = filter.account == account.id ? nil : account.id
                }
            }))
        }
        let repositories = knownRepositories.map(\.key)
        if repositories.count > 1 || !filter.repositories.isEmpty {
            sections.append(FilterSection(title: "Repository", choices: repositories.map { repo in
                FilterChoice(id: repo.description, title: repositoryTitle(repo), isOn: filter.repositories.contains(repo)) { [weak self] in
                    self?.toggleInboxRepository(repo)
                }
            }))
        }
        return sections
    }

    func inboxAppliedFilters() -> [AppliedFilter] {
        let filter = inboxFilter
        var applied: [AppliedFilter] = []
        if filter.scope != .reviewing, filter.status != .all {
            applied.append(AppliedFilter(id: "status", title: filter.status.title, symbol: filter.status.symbol) { [weak self] in
                self?.inboxFilter.status = .all
            })
        }
        if let account = filter.account {
            applied.append(AppliedFilter(id: "account", title: accountTitle(account), symbol: "person.crop.circle") { [weak self] in
                self?.inboxFilter.account = nil
            })
        }
        applied += filter.repositories.map { ($0, repositoryTitle($0)) }.sorted { $0.1 < $1.1 }.map { repo, title in
            AppliedFilter(id: repo.description, title: title) { [weak self] in self?.toggleInboxRepository(repo) }
        }
        return applied
    }

    func toggleInboxRepository(_ repo: RepoKey) {
        if inboxFilter.repositories.remove(repo) == nil { inboxFilter.repositories.insert(repo) }
    }

    /// Removes what the chips show; the scope, search and authors stay.
    func clearInboxAppliedFilters() {
        inboxFilter.status = .all
        inboxFilter.account = nil
        inboxFilter.repositories = []
    }
}
