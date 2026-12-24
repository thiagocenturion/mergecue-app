import Foundation
import MergeCueCore

nonisolated extension PreviewWorld {
    // MARK: GitHub harborline/web-dashboard #912 (use case 5)

    func marketingPayouts(logs: inout [String: LogExcerpt]) -> ChangeRequestSnapshot {
        let repo = repository(gh, id: "812004988", path: "harborline/web-dashboard")
        let head = "f07c2b19e4d83a6c5b0e1f7a9d2c4b6e8a0f3d51"
        let summary = summary(repo, remoteID: "2318911912", number: 912, title: "Paginate and export payouts",
                              author: sofia(.github), involvement: [.authored], source: "sofia/payouts-pagination", head: head,
                              created: ago(hours: 7), updated: ago(minutes: 22))
        func anchor(_ path: String, _ line: Int, _ hunk: String) -> DiffAnchor {
            DiffAnchor(path: path, line: line, side: .new, commitSHA: head, diffHunk: hunk, nativePosition: ["line": "\(line)", "side": "RIGHT"])
        }
        let pageSize = thread(summary, id: "PRRT_kwDOMhc9184Cc0a1", anchor: anchor("src/payouts/PayoutsTable.tsx", 87, """
            @@ -84,2 +84,3 @@ export function PayoutsTable({ query }: Props) {
               const page = Number(query.page ?? 1);
            +  const pageSize = Number(query.pageSize ?? 50);
               const { data, isLoading } = usePayouts({ page, pageSize, search });
            """), resolved: false, comments: [
            comment("2093402101", ingrid, "`pageSize` comes straight from the query string. Clamp it (max 200) or anyone can ask for 50k rows in one call.",
                    at: ago(hours: 2)),
        ])
        let debounce = thread(summary, id: "PRRT_kwDOMhc9184Cc0b7", anchor: anchor("src/payouts/usePayouts.ts", 34, """
            @@ -31,1 +31,3 @@ export function usePayouts({ page, pageSize, search }: PayoutQuery) {
               return useQuery({
            +    queryKey: ["payouts", page, pageSize, search],
            +    queryFn: () => api.payouts.list({ page, pageSize, search }),
            """), resolved: false, comments: [
            comment("2093402288", rahul, "This refetches on every keystroke in the search box. Debounce it, 300 ms like the other tables.",
                    at: ago(minutes: 95)),
        ])
        let floats = thread(summary, id: "PRRT_kwDOMhc9184Cc0c3", anchor: anchor("src/payouts/exportCsv.ts", 19, """
            @@ -16,2 +16,4 @@ export function toCsv(rows: Payout[]): string {
               const lines = rows.map((row) => [
                 row.id,
            +    row.amount / 100,
            +    row.currency,
            """), resolved: false, comments: [
            comment("2093402455", amara, "Amounts go out as floats, so finance gets 2450.1 instead of 2450.10. Export a fixed two-decimal string from the minor units.",
                    at: ago(minutes: 58)),
        ])
        let urlState = thread(summary, id: "PRRT_kwDOMhc9184Cc0d9", anchor: anchor("src/payouts/PayoutsTable.tsx", 142, """
            @@ -139,1 +139,3 @@ export function PayoutsTable({ query }: Props) {
               <Pagination
            +    page={page}
            +    onChange={setPage}
            """), resolved: false, comments: [
            comment("2093402610", ingrid, "Keep the page and search in the URL, please. Support shares links to filtered views and they all reset to page 1.",
                    at: ago(minutes: 22)),
        ])
        let e2e = check(summary, .githubCheckRun, id: "41120998104", name: "ci / e2e (chromium)", status: .failure, required: true,
                        started: ago(minutes: 30), completed: ago(minutes: 24), summaryText: "1 of 42 tests failed",
                        detailsPath: "actions/runs/15200519920/job/41120998104")
        logs[e2e.key.id] = LogExcerpt.make(rawLog: """
        Running 42 tests using 4 workers
          ✘  17 [chromium] › payouts.spec.ts:64:5 › payouts › exports the filtered page as CSV (6.2s)

          1) [chromium] › payouts.spec.ts:64:5 › payouts › exports the filtered page as CSV

            Error: expect(received).toBe(expected)

            Expected: "2450.10"
            Received: "2450.1"

              70 |     const row = await readCsvRow(download, 3);
            > 71 |     expect(row.amount).toBe("2450.10");
                 |                        ^

          1 failed
            [chromium] › payouts.spec.ts:64:5 › payouts › exports the filtered page as CSV
          41 passed (48.7s)
        Error: Process completed with exit code 1.
        """, maxBytes: 16_384, fullLogURL: e2e.detailsURL)
        return ChangeRequestSnapshot(
            summary: summary,
            description: """
            The payouts table now pages on the server and exports the filtered view as CSV.

            - `GET /payouts` takes `page`, `pageSize` and `q`
            - CSV export of the current filter
            - Skeleton rows while loading
            """,
            source: SourceRepositoryInfo(fullPath: repo.fullPath, cloneURLs: repo.cloneURLs, remoteID: repo.key.remoteRepoID),
            baseSHA: "3c5e7a9b1d2f4a6c8e0b2d4f6a8c0e1f3b5d7a9c",
            reviewers: [Reviewer(person: ingrid, state: .commented, isRequired: true),
                        Reviewer(person: rahul, state: .commented, isRequired: false),
                        Reviewer(person: amara, state: .commented, isRequired: false)],
            reviews: [Review(remoteID: "2612007120", author: ingrid, state: .commented, submittedAt: ago(minutes: 22), commitSHA: head)],
            approvals: ApprovalStatus(approvedBy: [], requiredCount: 1, isSatisfied: false),
            threads: [pageSize, debounce, floats, urlState],
            checks: [
                check(summary, .githubCheckRun, id: "41120998101", name: "ci / lint", status: .success, required: true,
                      completed: ago(minutes: 28), detailsPath: "actions/runs/15200519920/job/41120998101"),
                check(summary, .githubCheckRun, id: "41120998102", name: "ci / unit", status: .success, required: true,
                      completed: ago(minutes: 27), detailsPath: "actions/runs/15200519920/job/41120998102"),
                e2e,
            ],
            commits: [
                CommitInfo(sha: "9a1c3e5", title: "Server-side pagination for payouts", author: "sofiamarques", authoredAt: ago(hours: 7)),
                CommitInfo(sha: "f07c2b1", title: "Export the filtered payouts as CSV", author: "sofiamarques", authoredAt: ago(minutes: 35)),
            ],
            changedFiles: [
                ChangedFile(path: "src/payouts/PayoutsTable.tsx", status: .modified, additions: 74, deletions: 31),
                ChangedFile(path: "src/payouts/usePayouts.ts", status: .modified, additions: 19, deletions: 6),
                ChangedFile(path: "src/payouts/exportCsv.ts", status: .added, additions: 38, deletions: 0),
                ChangedFile(path: "e2e/payouts.spec.ts", status: .modified, additions: 46, deletions: 3),
            ],
            readiness: .blocked(reasons: ["1 failing required check", "Review required"]),
            fetchedAt: ago(minutes: 1)
        )
    }

    // MARK: GitLab harborline/ledger !209 (an agent at work)

    func marketingFXBackfill() -> ChangeRequestSnapshot {
        let repo = repository(gl, id: "60311842", path: "harborline/ledger")
        let head = "2e8b4d0f6a1c3e5b7d9f0a2c4e6b8d0f1a3c5e7b"
        let summary = summary(repo, remoteID: "387120209", number: 209, title: "Backfill weekend FX rates",
                              author: sofia(.gitlab), involvement: [.authored], source: "sofia/fx-weekend-backfill", head: head,
                              created: ago(hours: 9), updated: ago(minutes: 4))
        let review = thread(summary, id: "a41c9e2f7b3d5a8c0e6f1b4d9a2c7e5f3b8d0a61", anchor: DiffAnchor(
            path: "ledger/fx/backfill.py", line: 73, side: .new, commitSHA: head,
            diffHunk: """
            @@ -70,2 +70,3 @@ def backfill(day: date) -> int:
                 for pair, rate in fetch_rates(day).items():
            -        pass
            +        db.execute(INSERT_RATE, (pair, day, rate))
            +        inserted += 1
            """
        ), resolved: false, comments: [
            comment("2201745012", joonho, "If the backfill runs twice we insert duplicate rates. Make the insert idempotent on `(currency_pair, rate_date)`.",
                    at: ago(minutes: 48)),
        ])
        return ChangeRequestSnapshot(
            summary: summary,
            description: "Fills in FX rates for Saturdays and Sundays so weekend settlements stop falling back to Friday's rate.",
            baseSHA: "8f0a2c4e6b8d0f1a3c5e7b9d2f4a6c8e0b1d3f5a",
            reviewers: [Reviewer(person: joonho, state: .commented, isRequired: nil)],
            approvals: ApprovalStatus(approvedBy: [], requiredCount: 1, isSatisfied: false),
            threads: [review],
            checks: [
                check(summary, .gitlabPipeline, id: "88397", name: "pipeline #88397", status: .success, completed: ago(hours: 1),
                      detailsPath: "-/pipelines/88397"),
            ],
            commits: [CommitInfo(sha: "2e8b4d0", title: "Backfill weekend FX rates", author: "sofia.marques", authoredAt: ago(hours: 9))],
            changedFiles: [
                ChangedFile(path: "ledger/fx/backfill.py", status: .added, additions: 64, deletions: 0),
                ChangedFile(path: "tests/fx/test_backfill.py", status: .added, additions: 52, deletions: 0),
            ],
            readiness: .blocked(reasons: ["Approval required"]),
            fetchedAt: ago(minutes: 1),
            nativeRefs: ["project_id": "60311842", "mr_iid": "209", "mr_id": "387120209"]
        )
    }

    // MARK: Bitbucket harborline/mobile-app #358 (approval reset by new commits) and #352 (ready to merge)

    func marketingOfflineReceipts() -> ChangeRequestSnapshot {
        let repo = repository(bb, id: "{4f1c2a77-90de-4b3a-a8c5-6e2d1f0b9a34}", path: "harborline/mobile-app")
        let summary = summary(repo, remoteID: "358", number: 358, title: "Queue receipts while offline",
                              author: youssef, involvement: [.reviewRequested], source: "feature/offline-receipts", target: "develop",
                              head: "c3e5a7b9d1f2a4c6e8b0d2f4a6c8e1b3d5f7a9c2", created: ago(hours: 5), updated: ago(minutes: 14))
        return ChangeRequestSnapshot(
            summary: summary,
            description: "Receipts emailed from the app are queued when there is no connection and sent once it comes back.",
            reviewers: [Reviewer(person: sofia(.bitbucketCloud), state: .pending, isRequired: true)],
            approvals: ApprovalStatus(approvedBy: [], requiredCount: 1, isSatisfied: false),
            checks: [check(summary, .bitbucketPipelineStep, id: "{a0d6c3f1-7e42-4b9a-8c15-3f9e2b6d0a47}", name: "Pipeline #2297 · unit tests",
                           status: .success, completed: ago(minutes: 12), detailsPath: "pipelines/results/2297")],
            commits: [
                CommitInfo(sha: "7d9f1b3", title: "Offline receipt queue", author: "ybenali", authoredAt: ago(hours: 5)),
                CommitInfo(sha: "c3e5a7b", title: "Retry queued receipts with backoff", author: "ybenali", authoredAt: ago(minutes: 14)),
            ],
            changedFiles: [
                ChangedFile(path: "Receipts/ReceiptQueue.swift", status: .added, additions: 96, deletions: 0),
                ChangedFile(path: "ReceiptsTests/ReceiptQueueTests.swift", status: .added, additions: 71, deletions: 0),
            ],
            readiness: .unknown,
            fetchedAt: ago(minutes: 2)
        )
    }

    func marketingHaptics() -> ChangeRequestSnapshot {
        let repo = repository(bb, id: "{4f1c2a77-90de-4b3a-a8c5-6e2d1f0b9a34}", path: "harborline/mobile-app")
        let summary = summary(repo, remoteID: "352", number: 352, title: "Payment success haptic",
                              author: sofia(.bitbucketCloud), involvement: [.authored], source: "feature/payment-haptics", target: "develop",
                              head: "e1a3c5b7d9f0b2d4a6c8e0f1a3b5c7d9e2f4a6b8", created: ago(hours: 20), updated: ago(minutes: 55))
        return ChangeRequestSnapshot(
            summary: summary,
            description: "Plays a success haptic when a payment is confirmed. Respects the system setting.",
            reviewers: [Reviewer(person: aiko, state: .approved, isRequired: true)],
            reviews: [Review(remoteID: "bb-review-352-1", author: aiko, state: .approved, submittedAt: ago(minutes: 55))],
            approvals: ApprovalStatus(approvedBy: [aiko], requiredCount: 1, isSatisfied: true),
            checks: [check(summary, .bitbucketPipelineStep, id: "{5e8b2d90-1c47-4a3f-b6e2-9d0c7a4f1e85}", name: "Pipeline #2284 · unit tests",
                           status: .success, completed: ago(hours: 1), detailsPath: "pipelines/results/2284")],
            commits: [CommitInfo(sha: "e1a3c5b", title: "Success haptic on payment confirmation", author: "sofia-marques", authoredAt: ago(hours: 20))],
            changedFiles: [ChangedFile(path: "Checkout/PaymentConfirmationView.swift", status: .modified, additions: 9, deletions: 1)],
            readiness: .readyToMerge,
            fetchedAt: ago(minutes: 2)
        )
    }
}
