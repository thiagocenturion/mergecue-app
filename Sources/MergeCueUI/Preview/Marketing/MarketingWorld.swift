import Foundation
import MergeCueCore

/// Fixed task ids of the marketing variant.
nonisolated enum MarketingTaskIDs {
    static let promo = "mc_pr0m07"
    static let settlement = "mc_c1jpy4"
    static let savedCard = "mc_rep1y5"
    static let fxBackfill = "mc_fx2091"
    static let payouts = "mc_f1xa11"
}

/// Attention item ids of the marketing variant (derived from their dedupe keys, like Sync does).
nonisolated struct MarketingAttentionIDs {
    var promo = ""
    var settlementCI = ""
    var savedCardQuestion = ""
    var fxComment = ""
    var payoutsThreads: [String] = []
    var payoutsCI = ""
    var offlineReview = ""
    var hapticsReady = ""
}

nonisolated extension PreviewWorld {
    /// The `marketing` variant: one fictional payments team on three providers, every story at its opening frame
    /// (a fresh blocking comment, a red pipeline, an agent result waiting for approval, an agent at work).
    func makeMarketingState() -> AppState {
        let catalog = makeMarketingCatalog()
        let (attention, ids) = makeMarketingAttention(catalog)
        let tasks = [
            marketingSavedCardTask(catalog, ids, stage: .ready),
            marketingFXTask(catalog, ids),
        ]
        var state = AppState(
            accounts: makeMarketingAccounts(),
            attention: attention,
            tasks: tasks,
            changeRequests: catalog.all,
            rules: RuleTemplates.all,
            mappings: makeMarketingMappings(catalog),
            agents: makeMarketingAgents(),
            instructionFiles: [
                "~/Code/checkout-api": ["CLAUDE.md", "AGENTS.md"], "~/Code/ledger": ["AGENTS.md"],
                "~/Code/mobile-app": ["CLAUDE.md"], "~/Code/web-dashboard": ["CLAUDE.md", "AGENTS.md"],
            ],
            notificationsPausedUntil: nil,
            quietHours: QuietHours(start: (22, 0), end: (7, 0), timeZone: .current),
            lastRefreshAt: ago(minutes: 1)
        )
        linkTasks(&state)
        return state
    }

    /// Points each task's inbox items at it (like the engine does when a task is created from an item).
    func linkTasks(_ state: inout AppState) {
        for record in state.tasks where !record.task.isTerminal {
            let covered = Set([record.task.origin.attentionItemID].compactMap(\.self) + record.task.attachments.map(\.attentionItemID))
            for index in state.attention.indices where covered.contains(state.attention[index].id) {
                state.attention[index].linkedTaskID = record.id
                state.attention[index].isUnread = false
            }
        }
    }

    // MARK: Attention

    func makeMarketingAttention(_ catalog: MarketingCatalog) -> ([AttentionItem], MarketingAttentionIDs) {
        var ids = MarketingAttentionIDs()
        var items: [AttentionItem] = []

        func add(_ snapshot: ChangeRequestSnapshot, dedupe: String, reason: AttentionReason, summary: String,
                 thread: ThreadKey? = nil, check: CheckKey? = nil, at date: Date, unread: Bool,
                 disposition: AttentionDisposition = .open) -> String {
            let item = AttentionItem(
                dedupeKey: dedupe, changeRequest: snapshot.key, repoFullPath: snapshot.summary.repository.fullPath,
                title: snapshot.summary.title, reason: reason, summary: summary, thread: thread, check: check,
                eventIDs: ["evt_marketing_" + String(AttentionItem.makeID(dedupeKey: dedupe).dropFirst(4))],
                createdAt: date, updatedAt: date, isUnread: unread, disposition: disposition
            )
            items.append(item)
            return item.id
        }

        let promo = catalog.promo
        ids.promo = add(promo, dedupe: AttentionItem.dedupeKey(thread: promo.threads[0].key), reason: .changesRequested,
                        summary: "Changes requested", thread: promo.threads[0].key, at: ago(minutes: 3), unread: true)
        let settlement = catalog.settlement
        let unit = settlement.failingCheck
        ids.settlementCI = add(settlement, dedupe: AttentionItem.dedupeKey(changeRequest: settlement.key, checkName: unit.name), reason: .ciFailed,
                               summary: "test:unit failed · 1 of 34 tests", check: unit.key, at: ago(minutes: 6), unread: true)
        let offline = catalog.offlineReceipts
        ids.offlineReview = add(offline, dedupe: AttentionItem.dedupeKey(changeRequest: offline.key, reason: .reapprovalNeeded),
                                reason: .reapprovalNeeded, summary: "New commits reset your approval", at: ago(minutes: 14), unread: true)
        let payouts = catalog.payouts
        let threadSummaries = ["New comment from @isolberg", "New comment from @rverma", "New comment from @amara-ok", "New comment from @isolberg"]
        for (offset, thread) in payouts.threads.enumerated() {
            // The two older threads were already read; the newest two are fresh.
            ids.payoutsThreads.append(add(payouts, dedupe: AttentionItem.dedupeKey(thread: thread.key), reason: .reviewComment,
                                          summary: threadSummaries[offset], thread: thread.key, at: thread.lastActivityAt,
                                          unread: offset >= 2, disposition: offset >= 2 ? .open : .acknowledged))
        }
        let e2e = payouts.failingCheck
        ids.payoutsCI = add(payouts, dedupe: AttentionItem.dedupeKey(changeRequest: payouts.key, checkName: e2e.name), reason: .ciFailed,
                            summary: "ci / e2e (chromium) failed · 1 of 42", check: e2e.key, at: ago(minutes: 24), unread: false)
        let saved = catalog.savedCard
        ids.savedCardQuestion = add(saved, dedupe: AttentionItem.dedupeKey(thread: saved.threads[0].key), reason: .reviewerQuestion,
                                    summary: "Question from @aiko.t", thread: saved.threads[0].key, at: ago(minutes: 41), unread: false)
        let fx = catalog.fxBackfill
        ids.fxComment = add(fx, dedupe: AttentionItem.dedupeKey(thread: fx.threads[0].key), reason: .reviewComment,
                            summary: "New comment from @joonho.lee", thread: fx.threads[0].key, at: ago(minutes: 48), unread: false)
        let haptics = catalog.haptics
        ids.hapticsReady = add(haptics, dedupe: AttentionItem.dedupeKey(changeRequest: haptics.key, reason: .readyToMerge), reason: .readyToMerge,
                               summary: "Approved by @aiko.t · checks green", at: ago(minutes: 55), unread: false)
        return (items, ids)
    }

    // MARK: Accounts, mappings

    func makeMarketingAccounts() -> [AccountState] {
        let me = [ProviderKind.github, .gitlab, .bitbucketCloud].map(sofia)
        let github = Account(id: gh, instance: .githubCom, username: me[0].username, displayName: "Sofia Marques", avatarURL: me[0].avatarURL,
                             authMethod: .githubCLIImport, grantedScopes: ["repo", "read:org"], writesEnabled: true,
                             connectedAt: ago(hours: 20), isDemo: true)
        let gitlab = Account(id: gl, instance: .gitlabCom, username: me[1].username, displayName: "Sofia Marques", avatarURL: me[1].avatarURL,
                             authMethod: .personalAccessToken, grantedScopes: ["api"], writesEnabled: true,
                             connectedAt: ago(hours: 20), isDemo: true)
        let bitbucket = Account(id: bb, instance: .bitbucketCloud, username: me[2].username, displayName: "Sofia Marques", avatarURL: me[2].avatarURL,
                                authMethod: .bitbucketAPIToken,
                                grantedScopes: ["read:pullrequest:bitbucket", "write:pullrequest:bitbucket", "read:repository:bitbucket",
                                                "read:pipeline:bitbucket"],
                                writesEnabled: true, connectedAt: ago(hours: 20), isDemo: true)
        let everything = { (kind: ProviderKind) in
            CapabilityManifest(provider: kind, entries: Dictionary(uniqueKeysWithValues: Capability.allCases.map { ($0, CapabilitySupport.supported) }))
        }
        return [
            AccountState(account: github, status: AccountSyncStatus(account: gh, state: .ok, lastAttemptAt: ago(minutes: 1), lastSuccessAt: ago(minutes: 1),
                                                                     nextRunAt: later(minutes: 1), requestsLastHour: 96, requestBudget: 1_500),
                         capabilities: everything(.github)),
            AccountState(account: gitlab, status: AccountSyncStatus(account: gl, state: .ok, lastAttemptAt: ago(minutes: 1), lastSuccessAt: ago(minutes: 1),
                                                                     nextRunAt: later(minutes: 1), requestsLastHour: 210, requestBudget: 1_000),
                         capabilities: everything(.gitlab)),
            AccountState(account: bitbucket, status: AccountSyncStatus(account: bb, state: .ok, lastAttemptAt: ago(minutes: 2), lastSuccessAt: ago(minutes: 2),
                                                                        nextRunAt: later(minutes: 1), requestsLastHour: 41, requestBudget: 500),
                         capabilities: everything(.bitbucketCloud)),
        ]
    }

    func makeMarketingMappings(_ catalog: MarketingCatalog) -> [RepoMapping] {
        let pairs: [(ChangeRequestSnapshot, String, String)] = [
            (catalog.promo, "map_mkt_checkout", "~/Code/checkout-api"),
            (catalog.settlement, "map_mkt_ledger", "~/Code/ledger"),
            (catalog.savedCard, "map_mkt_mobile", "~/Code/mobile-app"),
            (catalog.payouts, "map_mkt_dashboard", "~/Code/web-dashboard"),
        ]
        return pairs.map { snapshot, id, path in
            let repo = snapshot.summary.repository
            return RepoMapping(id: id, repo: repo.key, repoFullPath: repo.fullPath, checkoutPath: path, confidence: .exact,
                               matchedRemote: repo.cloneURLs.last ?? repo.fullPath, confirmedAt: ago(hours: 20), createdAt: ago(hours: 20))
        }
    }
}

nonisolated extension PreviewWorld {
    /// The CI log excerpts of a variant keyed by `CheckKey.id`.
    func logs(variant: PreviewVariant) -> [String: LogExcerpt] {
        switch variant {
        case .noAccounts: [:]
        case .marketing: makeMarketingCatalog().logs
        case .standard, .authExpired, .allCaughtUp, .large: makeCatalog().logs
        }
    }
}

nonisolated extension ChangeRequestSnapshot {
    /// The one failing check of a marketing story (each story has exactly one).
    var failingCheck: CheckRun {
        checks.first { $0.status == .failure } ?? checks[0]
    }
}

nonisolated extension PreviewWorld {
    /// Both agents installed and registered with MergeCue MCP, so every handoff reads ready.
    func makeMarketingAgents() -> [AgentStatus] {
        makeAgents().map { status in
            var status = status
            status.mcpRegistration = .registered(verifiedAt: ago(hours: 20))
            return status
        }
    }
}
