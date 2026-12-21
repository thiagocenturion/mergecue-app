import Foundation
import MergeCueCore

/// Use case 5: one task for four review threads and a failing check on harborline/web-dashboard #912.
nonisolated extension PreviewWorld {
    func marketingPayoutsTask(_ catalog: MarketingCatalog, _ ids: MarketingAttentionIDs, stage: MarketingStage) -> TaskRecord {
        let snapshot = catalog.payouts
        let targets = FixAllFeedback.targets(snapshot, viewerRemoteID: snapshot.key.account.remoteUserID)
        let threads = targets.threads
        let itemIDs = Dictionary(uniqueKeysWithValues: zip(snapshot.threads.map(\.key), ids.payoutsThreads))
        let attachedAt = ago(minutes: stage == .handoff ? 0.3 : (stage == .working ? 5 : 7.5))
        let attachments = threads.dropFirst().map {
            TaskAttachment(attentionItemID: itemIDs[$0.key] ?? FixAllFeedback.attachmentID(thread: $0.key), reason: .reviewComment,
                           thread: $0.key, attachedAt: attachedAt)
        } + targets.checks.map {
            TaskAttachment(attentionItemID: ids.payoutsCI, reason: .ciFailed, check: $0.key, attachedAt: attachedAt)
        }
        let replies: [String: String] = [
            "PRRT_kwDOMhc9184Cc0a1": "Clamped `pageSize` to 200 on the server and in the hook, so a crafted URL can't pull 50k rows anymore.",
            "PRRT_kwDOMhc9184Cc0b7": "Search now goes through the shared `useDebouncedValue` hook at 300 ms: one request per pause, not per keystroke.",
            "PRRT_kwDOMhc9184Cc0c3": "Amounts are now exported as fixed two-decimal strings built from the minor units (2450.10). That also fixes the e2e export test.",
            "PRRT_kwDOMhc9184Cc0d9": "Page and search now live in the URL (`?page=3&q=refund`), so shared links and refreshes keep their place.",
        ]
        return marketingTask(MarketingTaskSpec(
            id: MarketingTaskIDs.payouts, type: .fixReview, snapshot: snapshot, attentionID: itemIDs[threads[0].key] ?? "",
            thread: threads[0], createdFrom: "Fix all feedback task created by you", mapped: "~/Code/web-dashboard",
            agent: "Claude Code", runID: "run_91d7f3",
            investigating: "4 review threads and the failing CSV e2e test",
            editing: "page size cap, debounced search, CSV amounts, URL state",
            changedPaths: "src/payouts/PayoutsTable.tsx, src/payouts/exportCsv.ts, server/routes/payouts.ts",
            testCommand: "npm run test:payouts", testsPassed: 27,
            testOutput: Self.payoutsTests, diff: Self.payoutsDiff, additions: 8, deletions: 5, files: 3,
            summary: "Capped the page size on the server, debounced search, exported amounts as fixed decimals and kept page and "
                + "search in the URL. The failing e2e export test passes again.",
            reply: nil, workingFor: 5, readyAfter: 6, readyAgo: 1.5,
            attachments: attachments, coversAllFeedback: true,
            threadReplies: stage == .ready || stage == .done
                ? threads.map { ThreadReplyProposal(thread: $0.key, outcome: .addressed, reply: replies[$0.key.remoteID]) } : []
        ), stage: stage)
    }

    static let payoutsDiff = """
    diff --git a/src/payouts/PayoutsTable.tsx b/src/payouts/PayoutsTable.tsx
    index 8e21c0f..3fa7d94 100644
    --- a/src/payouts/PayoutsTable.tsx
    +++ b/src/payouts/PayoutsTable.tsx
    @@ -84,3 +84,5 @@ export function PayoutsTable({ query }: Props) {
    -  const page = Number(query.page ?? 1);
    -  const pageSize = Number(query.pageSize ?? 50);
    -  const { data, isLoading } = usePayouts({ page, pageSize, search });
    +  const [params, setParams] = useSearchParams();
    +  const page = Number(params.get("page") ?? 1);
    +  const pageSize = clamp(Number(params.get("pageSize") ?? 50), 1, MAX_PAGE_SIZE);
    +  const debounced = useDebouncedValue(search, 300);
    +  const { data, isLoading } = usePayouts({ page, pageSize, search: debounced });
    diff --git a/src/payouts/exportCsv.ts b/src/payouts/exportCsv.ts
    index 1b0d6e2..c94a3f8 100644
    --- a/src/payouts/exportCsv.ts
    +++ b/src/payouts/exportCsv.ts
    @@ -16,4 +16,4 @@ export function toCsv(rows: Payout[]): string {
       const lines = rows.map((row) => [
         row.id,
    -    row.amount / 100,
    +    formatMinorUnits(row.amountMinor, row.currency), // "2450.10", never a float
         row.currency,
    diff --git a/server/routes/payouts.ts b/server/routes/payouts.ts
    index 40c7a1e..9d2e5b6 100644
    --- a/server/routes/payouts.ts
    +++ b/server/routes/payouts.ts
    @@ -22,2 +22,3 @@ router.get("/payouts", async (req, res) => {
    -  const pageSize = Number(req.query.pageSize ?? 50);
    +  // Never trust the client: cap pages at 200 rows.
    +  const pageSize = Math.min(Number(req.query.pageSize ?? 50), MAX_PAGE_SIZE);
       const page = Number(req.query.page ?? 1);
    """

    static let payoutsTests = """
    $ npm run test:payouts
    > vitest run src/payouts && playwright test e2e/payouts.spec.ts --project=chromium
     ✓ src/payouts/exportCsv.test.ts (6 tests) 14ms
     ✓ src/payouts/usePayouts.test.ts (9 tests) 41ms
     Test Files  2 passed (2)
          Tests  15 passed (15)
    Running 12 tests using 4 workers
      12 passed (14.2s)
    """
}
