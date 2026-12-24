import Foundation
import MergeCueCore

/// Preview change requests built on top of others (stacked branches, D74). Preview data only.
nonisolated extension PreviewWorld {
    /// GitHub: Mona's refund webhooks, stacked on #42 (`feature/refund-idempotency`).
    func githubPayments63() -> ChangeRequestSnapshot {
        let repo = repository(gh, id: "701122334", path: "acme/payments-api")
        let jpark = person("jpark", "Jin Park", .github)
        let head = "63a1b2c3d4e5f60718293a4b5c6d7e8f90123456"
        let summary = summary(repo, remoteID: "2109500163", number: 63, title: "Send refund webhooks for partial refunds",
                              author: mona(.github), involvement: [.authored], source: "feature/refund-webhooks",
                              target: "feature/refund-idempotency", head: head, created: ago(hours: 30), updated: ago(minutes: 32))
        return ChangeRequestSnapshot(
            summary: summary,
            description: "Emits `refund.partial` and `refund.completed` webhooks once a refund settles. Builds on #42.",
            baseSHA: "9f2c4e1a7b3d5f60812c9e4a1b2c3d4e5f607182",
            reviewers: [Reviewer(person: jpark, state: .pending, isRequired: true)],
            approvals: ApprovalStatus(approvedBy: [], requiredCount: 1, isSatisfied: false),
            checks: [
                check(summary, .githubCheckRun, id: "28113600301", name: "ci / unit-tests", status: .inProgress, required: true,
                      started: ago(minutes: 4), detailsPath: "actions/runs/11873200003/job/28113600301"),
                check(summary, .githubCheckRun, id: "28113600302", name: "ci / lint", status: .success, required: true,
                      completed: ago(minutes: 6), detailsPath: "actions/runs/11873200003/job/28113600302"),
            ],
            commits: [
                CommitInfo(sha: "63a0f1e2d3c4b5a69788796a5b4c3d2e1f0a9b8c", title: "Refund webhook payloads", author: "mona-dev", authoredAt: ago(hours: 30)),
                CommitInfo(sha: "63b9e8d7c6b5a4f3e2d1c0b9a8f7e6d5c4b3a291", title: "Sign webhook bodies with the merchant secret", author: "mona-dev", authoredAt: ago(hours: 7)),
                CommitInfo(sha: head, title: "Retry failed deliveries from the outbox", author: "mona-dev", authoredAt: ago(minutes: 34)),
            ],
            changedFiles: [
                ChangedFile(path: "Sources/Refunds/RefundWebhooks.swift", status: .added, additions: 142, deletions: 0),
                ChangedFile(path: "Sources/Refunds/RefundController.swift", status: .modified, additions: 18, deletions: 4),
                ChangedFile(path: "Tests/RefundsTests/RefundWebhookTests.swift", status: .added, additions: 96, deletions: 0),
            ],
            readiness: .unknown,
            fetchedAt: ago(minutes: 4)
        )
    }

    /// GitHub: Mona's refund audit trail, a draft on top of #63 (`feature/refund-webhooks`).
    func githubPayments66() -> ChangeRequestSnapshot {
        let repo = repository(gh, id: "701122334", path: "acme/payments-api")
        let head = "66c1d2e3f4a5b6c7d8e9f0a1b2c3d4e5f6a7b8c9"
        let summary = summary(repo, remoteID: "2109500166", number: 66, title: "Audit trail for refund decisions",
                              author: mona(.github), involvement: [.authored], source: "feature/refund-audit",
                              target: "feature/refund-webhooks", head: head, created: ago(hours: 5), updated: ago(hours: 2), isDraft: true)
        return ChangeRequestSnapshot(
            summary: summary,
            description: "Records who approved each refund and why, for the finance export. Builds on #63.",
            baseSHA: "63a1b2c3d4e5f60718293a4b5c6d7e8f90123456",
            approvals: ApprovalStatus(approvedBy: [], requiredCount: 1, isSatisfied: false),
            checks: [check(summary, .githubCheckRun, id: "28113600601", name: "ci / unit-tests", status: .success, required: true,
                           completed: ago(hours: 2), detailsPath: "actions/runs/11873200006/job/28113600601")],
            commits: [
                CommitInfo(sha: "66a9b8c7d6e5f4a3b2c1d0e9f8a7b6c5d4e3f2a1", title: "Refund decision log table", author: "mona-dev", authoredAt: ago(hours: 5)),
                CommitInfo(sha: head, title: "Write decisions from the approval flow", author: "mona-dev", authoredAt: ago(hours: 2)),
            ],
            changedFiles: [
                ChangedFile(path: "Sources/Refunds/RefundAudit.swift", status: .added, additions: 64, deletions: 0),
                ChangedFile(path: "Migrations/0042_refund_audit.sql", status: .added, additions: 12, deletions: 0),
            ],
            readiness: .blocked(reasons: ["Draft"]),
            fetchedAt: ago(minutes: 4)
        )
    }

    /// GitLab: Oscar's export scheduling, stacked on his !322 (`oscar/paginate-exports`); Mona's review is requested.
    func gitlabLedger325() -> ChangeRequestSnapshot {
        let repo = repository(gl, id: "48120773", path: "acme/ledger-service")
        let oscar = person("oscar.b", "Oscar Brandt", .gitlab)
        let head = "325f60718293a4b5c6d7e8f901234567890abcde"
        let summary = summary(repo, remoteID: "325", number: 325, title: "Schedule nightly ledger exports",
                              author: oscar, involvement: [.reviewRequested], source: "oscar/nightly-exports",
                              target: "oscar/paginate-exports", head: head, created: ago(hours: 20), updated: ago(minutes: 25))
        return ChangeRequestSnapshot(
            summary: summary,
            description: "Runs the paginated export every night at 02:00 UTC and keeps the last 14 files.",
            reviewers: [Reviewer(person: mona(.gitlab), state: .pending, isRequired: true)],
            approvals: ApprovalStatus(approvedBy: [], requiredCount: 1, isSatisfied: false),
            checks: [check(summary, .gitlabPipeline, id: "1403325", name: "pipeline", status: .success, completed: ago(minutes: 20),
                           detailsPath: "-/pipelines/1403325")],
            commits: [
                CommitInfo(sha: "325a0b1c2d3e4f5a6b7c8d9e0f1a2b3c4d5e6f70", title: "Nightly export job", author: "oscar.b", authoredAt: ago(hours: 20)),
                CommitInfo(sha: head, title: "Keep the last 14 export files", author: "oscar.b", authoredAt: ago(minutes: 26)),
            ],
            changedFiles: [
                ChangedFile(path: "jobs/nightly_export.go", status: .added, additions: 58, deletions: 0),
                ChangedFile(path: "deploy/cron.yaml", status: .modified, additions: 6, deletions: 1),
            ],
            readiness: .unknown,
            fetchedAt: ago(minutes: 4)
        )
    }
}
