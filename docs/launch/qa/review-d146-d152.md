# Review of D146 to D152 (2026-12-23)

Read by the routine: the code of the split views (D146, D149), the sideways board (D147), the review with no findings
(D148), Apple silicon only (D150) and the filters (D152), plus the release scripts changed since a309ca6. D151 was only
read as a decision. No live provider account and no hand check in the running app.

## Fixed

1. **The "Merge conflicts" filter missed GitHub pull requests with passing CI.** `GitHubReadiness` answered "Checks
   green" before it looked at conflicts, so a pull request that can't merge showed a green label, and the filter,
   which reads the blocking reasons, left it out. Conflicts now block whatever the checks say, as GitLab's already did.
   A pull request synced before this fix changes when it is next loaded in full. Test:
   `conflictsBlockHoweverGreenTheChecksAre`.
2. **The Inbox's Reviews tab could say "all caught up" while a filter hid reviews.** D152 hid empty lanes on the
   Reviews screen only; the Inbox shows the same lanes and now follows the same rule. Test:
   `theInboxReviewLanesSayNothingWhileAFilterIsOn`.
3. **"Nothing archived." showed under a filter that hid the archived ones.** It now says nothing archived matches the
   search and filters. Test: `theArchivedSectionDoesNotClaimToBeEmptyWhileAFilterIsOn`.
4. **The website promised merge conflict alerts the app doesn't have.** `AttentionReason.mergeConflict` has texts and
   icons, but nothing creates such an item. The day section ("Merge conflicts flagged, before CI tells you") now
   describes the filter, and the notifications help page no longer lists conflicts. The alert itself is a feature, so
   it waits in the backlog under "Later".

## Checked, nothing to fix

- D148: a claim, a retry and a send-back move the review's commit to the newest synced one. Where the two can differ
  (a prompt copied without MCP, a sync that lags), the app offers Run Again, never Approve, so the error is on the
  safe side.
- D149: columns, limits and saved widths in `SplitLayout`; a drag that macOS cancels is still saved.
- D147: the board scrolls only as far as the last covered card.
- D150: build and verify scripts agree on arm64 only.
- D152: counts, chips, clearing, a picked account or repository that has since gone.

## Limits

- The size filter counts the files MergeCue loaded; a very large pull request may be counted as smaller than it is.
