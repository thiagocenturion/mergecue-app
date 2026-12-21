import Foundation
import MergeCueCore

/// The change requests of the `marketing` preview variant: one small, believable product team ("Harborline", a
/// fictional payments company) on GitHub, GitLab and Bitbucket. Crafted for the website's clips and screenshots;
/// still **preview data**, labeled as such everywhere it is shown.
nonisolated struct MarketingCatalog {
    /// Use case 1: a sharp blocking review comment, fixed by Claude Code.
    var promo: ChangeRequestSnapshot
    /// Use case 2: a red GitLab pipeline turned into a task.
    var settlement: ChangeRequestSnapshot
    /// Use case 3: a reviewer question answered by the agent, reply approved by the owner.
    var savedCard: ChangeRequestSnapshot
    /// Use case 5: four open threads and a failing check, all handled by one Fix all task.
    var payouts: ChangeRequestSnapshot
    /// Inbox breadth: an agent at work, a review request, a pull request ready to merge.
    var fxBackfill: ChangeRequestSnapshot
    var offlineReceipts: ChangeRequestSnapshot
    var haptics: ChangeRequestSnapshot
    var logs: [String: LogExcerpt]

    var all: [ChangeRequestSnapshot] { [promo, settlement, savedCard, payouts, fxBackfill, offlineReceipts, haptics] }
}

/// People of the marketing data: fictional names from several cultures, none of them real public figures.
nonisolated extension PreviewWorld {
    /// The owner persona of the marketing variant (one handle per provider, like real accounts).
    func sofia(_ kind: ProviderKind) -> Person {
        switch kind {
        case .github: Person(remoteID: Self.githubUserID, username: "sofiamarques", displayName: "Sofia Marques",
                             avatarURL: MergeCuePreview.avatarURL("gh-sofiamarques"))
        case .gitlab: Person(remoteID: Self.gitlabUserID, username: "sofia.marques", displayName: "Sofia Marques",
                             avatarURL: MergeCuePreview.avatarURL("gl-sofia.marques"))
        case .bitbucketCloud: Person(remoteID: Self.bitbucketUserID, username: "sofia-marques", displayName: "Sofia Marques",
                                     avatarURL: MergeCuePreview.avatarURL("bb-sofia-marques"))
        }
    }

    var tomas: Person { person("tomasherrera", "Tomás Herrera", .github) }
    var amara: Person { person("amara-ok", "Amara Okafor", .github) }
    var ingrid: Person { person("isolberg", "Ingrid Solberg", .github) }
    var rahul: Person { person("rverma", "Rahul Verma", .github) }
    var joonho: Person { person("joonho.lee", "Joon-ho Lee", .gitlab) }
    var lucas: Person { person("lucas.ferreira", "Lucas Ferreira", .gitlab) }
    var aiko: Person { person("aiko.t", "Aiko Tanaka", .bitbucketCloud) }
    var youssef: Person { person("ybenali", "Youssef Benali", .bitbucketCloud) }

    func makeMarketingCatalog() -> MarketingCatalog {
        var logs: [String: LogExcerpt] = [:]
        let settlement = marketingSettlement(logs: &logs)
        let payouts = marketingPayouts(logs: &logs)
        return MarketingCatalog(promo: marketingPromo(), settlement: settlement, savedCard: marketingSavedCard(), payouts: payouts,
                                fxBackfill: marketingFXBackfill(), offlineReceipts: marketingOfflineReceipts(),
                                haptics: marketingHaptics(), logs: logs)
    }

    // MARK: GitHub harborline/checkout-api #1287 (use case 1)

    func marketingPromo() -> ChangeRequestSnapshot {
        let repo = repository(gh, id: "812004417", path: "harborline/checkout-api")
        let head = "b41e7c09d2a85f3e61c7a90d4e2b8f15c6a3d702"
        let summary = summary(repo, remoteID: "2318870412", number: 1287, title: "Apply promo codes before tax",
                              author: sofia(.github), involvement: [.authored], source: "sofia/promo-before-tax", head: head,
                              created: ago(hours: 5), updated: ago(minutes: 3))
        let blocking = thread(summary, id: "PRRT_kwDOMhb1c84Bq7Xe", anchor: DiffAnchor(
            path: "internal/pricing/discount.go", line: 139, startLine: 136, side: .new, commitSHA: head,
            diffHunk: """
            @@ -134,5 +134,9 @@ func (p *Pricer) Quote(ctx context.Context, cart Cart) (Quote, error) {
             \tfor _, shipment := range cart.Shipments {
             \t\tsubtotal := shipment.Subtotal()
            -\t\ttotal := tax.Compute(subtotal, shipment.Region)
            +\t\ttaxed := tax.Compute(subtotal, shipment.Region)
            +\t\ttotal := taxed
            +\t\tif cart.Promo != nil {
            +\t\t\ttotal = cart.Promo.Apply(taxed)
            +\t\t}
             \t\tq.Shipments = append(q.Shipments, ShipmentQuote{ID: shipment.ID, Total: total})
             \t}
            """,
            nativePosition: ["line": "139", "side": "RIGHT"]
        ), resolved: false, comments: [
            comment("2093318840", tomas, """
            This discounts the tax too: `Promo.Apply` runs on the taxed amount, so a 20% code also takes 20% off the VAT. \
            Apply it to the line subtotal before `tax.Compute`, and round per line, not per shipment, or a 3-item split \
            order drifts a cent from the invoice.
            """, at: ago(minutes: 3), kind: .comment),
        ])
        return ChangeRequestSnapshot(
            summary: summary,
            description: """
            Promo codes now apply to each shipment of a split order instead of only the first one.

            - Quotes every shipment separately
            - Keeps the promo on reshipments
            - Adds split-order fixtures
            """,
            source: SourceRepositoryInfo(fullPath: repo.fullPath, cloneURLs: repo.cloneURLs, remoteID: repo.key.remoteRepoID),
            baseSHA: "5a0c3e8f1b7d29e4c6a8f0b2d4e6a8c0e2f4a6b8",
            reviewers: [Reviewer(person: tomas, state: .changesRequested, isRequired: true),
                        Reviewer(person: amara, state: .pending, isRequired: false)],
            reviews: [Review(remoteID: "2611904417", author: tomas, state: .changesRequested, submittedAt: ago(minutes: 3),
                             body: "One blocker on how the promo meets tax. Rest looks good.", commitSHA: head)],
            approvals: ApprovalStatus(approvedBy: [], requiredCount: 1, isSatisfied: false),
            threads: [blocking],
            checks: [
                check(summary, .githubCheckRun, id: "41120775301", name: "ci / test", status: .success, required: true,
                      started: ago(minutes: 31), completed: ago(minutes: 26), detailsPath: "actions/runs/15200411873/job/41120775301"),
                check(summary, .githubCheckRun, id: "41120775302", name: "ci / lint", status: .success, required: true,
                      started: ago(minutes: 31), completed: ago(minutes: 29), detailsPath: "actions/runs/15200411873/job/41120775302"),
                check(summary, .githubCheckRun, id: "41120775303", name: "ci / build", status: .success, required: true,
                      started: ago(minutes: 31), completed: ago(minutes: 28), detailsPath: "actions/runs/15200411873/job/41120775303"),
            ],
            commits: [
                CommitInfo(sha: "e7f2a91", title: "Quote each shipment of a split order", author: "sofiamarques", authoredAt: ago(hours: 5)),
                CommitInfo(sha: "b41e7c0", title: "Keep promo codes on reshipments", author: "sofiamarques", authoredAt: ago(minutes: 34)),
            ],
            changedFiles: [
                ChangedFile(path: "internal/pricing/discount.go", status: .modified, additions: 14, deletions: 3),
                ChangedFile(path: "internal/pricing/quote.go", status: .modified, additions: 22, deletions: 9),
                ChangedFile(path: "internal/pricing/testdata/split_cart.json", status: .added, additions: 41, deletions: 0),
            ],
            readiness: .blocked(reasons: ["Changes requested by @tomasherrera"]),
            fetchedAt: ago(minutes: 1)
        )
    }

    // MARK: GitLab harborline/ledger !214 (use case 2)

    func marketingSettlement(logs: inout [String: LogExcerpt]) -> ChangeRequestSnapshot {
        let repo = repository(gl, id: "60311842", path: "harborline/ledger")
        let head = "d93a1f6c08e2b47a5c19e3f7a2d6b0c48e1f5a93"
        let summary = summary(repo, remoteID: "387120214", number: 214, title: "Batch multi-currency payouts",
                              author: sofia(.gitlab), involvement: [.authored], source: "sofia/multi-currency-settlement", head: head,
                              created: ago(hours: 3), updated: ago(minutes: 6))
        let unit = check(summary, .gitlabJob, id: "9024417765", name: "test:unit", status: .failure, required: true,
                         started: ago(minutes: 9), completed: ago(minutes: 6), summaryText: "1 of 34 tests failed",
                         detailsPath: "-/jobs/9024417765")
        logs[unit.key.id] = LogExcerpt.make(rawLog: """
        $ pytest tests/settlement -q --tb=short
        .......................F..........
        ____ test_jpy_payout_has_no_minor_units ____
            assert payout.to_wire()["amount"] == "125000"
        E   AssertionError: assert '125000.00' == '125000'
        E     - 125000
        E     + 125000.00
        tests/settlement/test_batch.py:58: AssertionError
        FAILED tests/settlement/test_batch.py::test_jpy_payout_has_no_minor_units
        1 failed, 33 passed in 4.21s
        ERROR: Job failed: exit code 1
        """, maxBytes: 16_384, fullLogURL: unit.detailsURL)
        return ChangeRequestSnapshot(
            summary: summary,
            description: "Settles EUR, USD and JPY payouts in a single batch per merchant instead of one batch per currency.",
            source: SourceRepositoryInfo(fullPath: repo.fullPath, cloneURLs: repo.cloneURLs, remoteID: repo.key.remoteRepoID),
            baseSHA: "7e1b3d5f9a2c4e6b8d0f1a3c5e7b9d1f3a5c7e9b",
            reviewers: [Reviewer(person: lucas, state: .pending, isRequired: nil)],
            approvals: ApprovalStatus(approvedBy: [], requiredCount: 1, isSatisfied: false),
            checks: [
                check(summary, .gitlabJob, id: "9024417761", name: "lint", status: .success, completed: ago(minutes: 10),
                      detailsPath: "-/jobs/9024417761"),
                check(summary, .gitlabJob, id: "9024417763", name: "typecheck", status: .success, completed: ago(minutes: 9),
                      detailsPath: "-/jobs/9024417763"),
                unit,
            ],
            commits: [
                CommitInfo(sha: "4c8e0a2", title: "Group payouts by merchant, not currency", author: "sofia.marques", authoredAt: ago(hours: 3)),
                CommitInfo(sha: "d93a1f6", title: "Serialize payouts for the bank file", author: "sofia.marques", authoredAt: ago(minutes: 12)),
            ],
            changedFiles: [
                ChangedFile(path: "ledger/settlement/batch.py", status: .modified, additions: 58, deletions: 31),
                ChangedFile(path: "ledger/settlement/payout.py", status: .modified, additions: 12, deletions: 4),
                ChangedFile(path: "tests/settlement/test_batch.py", status: .modified, additions: 44, deletions: 2),
            ],
            readiness: .blocked(reasons: ["Pipeline failed", "Approval required"]),
            fetchedAt: ago(minutes: 1),
            nativeRefs: ["project_id": "60311842", "mr_iid": "214", "mr_id": "387120214"]
        )
    }

    // MARK: Bitbucket harborline/mobile-app #356 (use case 3)

    func marketingSavedCard() -> ChangeRequestSnapshot {
        let repo = repository(bb, id: "{4f1c2a77-90de-4b3a-a8c5-6e2d1f0b9a34}", path: "harborline/mobile-app")
        let head = "a6c2e80f4b1d93a7e5c0f2b8d4a6c1e3f5b7d9a0"
        let summary = summary(repo, remoteID: "356", number: 356, title: "Remember last payment method",
                              author: sofia(.bitbucketCloud), involvement: [.authored], source: "feature/remember-payment-method",
                              target: "develop", head: head, created: ago(hours: 6), updated: ago(minutes: 18))
        let question = thread(summary, id: "512887340", anchor: DiffAnchor(
            path: "Checkout/PaymentMethodStore.swift", line: 48, side: .new, commitSHA: head,
            diffHunk: """
            @@ -42,3 +42,6 @@ final class PaymentMethodStore {
                 func preferredMethod() -> PaymentMethod? {
            -        wallet.defaultMethod
            +        if let id = defaults.string(forKey: Keys.lastMethodID) {
            +            return PaymentMethod(savedID: id)
            +        }
            +        return wallet.defaultMethod
                 }
            """
        ), resolved: false, comments: [
            comment("512887340", aiko, """
            What happens if the saved card was removed on another device?

            We'd preselect a method that no longer exists and only fail when they tap Pay.
            """, at: ago(minutes: 41)),
        ])
        return ChangeRequestSnapshot(
            summary: summary,
            description: "Preselects the payment method used on the last order, so repeat customers can pay in one tap.",
            baseSHA: "0e2c4a6b8d1f3e5a7c9b0d2f4e6a8c1b3d5f7e9a",
            reviewers: [Reviewer(person: aiko, state: .commented, isRequired: true)],
            approvals: ApprovalStatus(approvedBy: [], requiredCount: 1, isSatisfied: false),
            threads: [question],
            checks: [
                check(summary, .bitbucketPipelineStep, id: "{2b9e41c7-5d3a-4f08-9c61-7e2a0d4b8f13}", name: "Pipeline #2291 · unit tests", status: .success,
                      started: ago(minutes: 40), completed: ago(minutes: 31), detailsPath: "pipelines/results/2291"),
            ],
            commits: [CommitInfo(sha: "a6c2e80", title: "Remember the last payment method", author: "sofia-marques", authoredAt: ago(hours: 6))],
            changedFiles: [
                ChangedFile(path: "Checkout/PaymentMethodStore.swift", status: .modified, additions: 18, deletions: 2),
                ChangedFile(path: "Checkout/CheckoutViewModel.swift", status: .modified, additions: 6, deletions: 1),
                ChangedFile(path: "CheckoutTests/PaymentMethodStoreTests.swift", status: .modified, additions: 27, deletions: 0),
            ],
            readiness: .blocked(reasons: ["Approval required"]),
            fetchedAt: ago(minutes: 2)
        )
    }
}
