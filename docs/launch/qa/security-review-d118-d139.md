# Security review of D118 to D139

Date: 2026-12-22 · Commit: c3cee3b · Method: source review, read-only on code. Nothing here was reproduced in a running
app or with a test: each finding is what the code does when read. Follows `security-audit.md` and `security-audit-2.md`.

**No High or Medium finding, no launch blocker.** Three Low findings and two Info notes.

| # | Severity | Title |
| --- | --- | --- |
| S3-L1 | Low | A sign-in renewal in flight can write a token back after Disconnect, or over a newer sign-in |
| S3-L2 | Low | Replacing an outdated worktree compares only the first 256 KiB of its changes |
| S3-L3 | Low | Notification text keeps invisible and text-direction characters from commenters |
| S3-I1 | Info | An avatar is downloaded whole before its 2 MB limit is checked |
| S3-I2 | Info | Disconnect deletes the browser sign-in token locally but doesn't revoke it at the provider |

## Findings

### S3-L1. Renewal can undo a Disconnect or a new sign-in
**Where:** `Sources/MergeCueRuntime/Accounts/OAuthTokenRefresher.swift`, `performRefresh`.
It loads the credential, waits for the provider's answer, then saves the new pair without checking that the account and
its credential are still the ones it started from. The actor doesn't help: Disconnect (`Accounts.swift`,
`disconnectAccount`) and Delete all data write to the credential store directly.
- Disconnect during the request: the token is deleted, then the renewed one is saved. A working token stays in the
  Keychain for an account that no longer exists in the app, and the renewal loop never looks at it again.
- Signing in again during the request (for example to allow replies on GitLab): the older sign-in replaces the new one.

The window is one request, and browser sign-in stays hidden until the owner sets the client IDs.
**Fix:** before saving, read the account and credential again and save only if the account exists and its refresh token
is the one that was sent. Cover both cases with a transport that pauses mid-request.

### S3-L2. Unreported edits past 256 KiB are not noticed
**Where:** `Sources/MergeCueEngine/Checkout/Checkout.swift`, `renewCheckout` (D129).
After a push, Send back and Unblock replace the worktree unless it has edits the agent never reported. The check compares
both diffs cut to `maxDiffArtifactBytes` (256 KiB). When the reported diff is at least that long, later edits beyond the
cut look identical, and the worktree is removed with `--force`.
**Fix:** treat a diff that reaches the limit as "has unreported edits" and keep the worktree, or store a digest of the
full diff with the report.

### S3-L3. Invisible characters in notifications
**Where:** `Sources/MergeCueSync/Derivation/EventDeriver.swift`, `excerpt`; `NotificationText.names` and `quote` (D133).
Excerpts are redacted and shortened, but `InvisibleText` is not applied, so a comment or display name with
text-direction characters can reorder what the notification appears to say. It can't run anything, and the title is
always MergeCue's own words.
**Fix:** pass the excerpt and the names through `InvisibleText.sanitized`.

### S3-I1. Avatar size limit
`AvatarHTTPLoader.imageData` uses `session.data(for:)` and checks the size afterwards. The address comes from the provider,
so this needs a hostile or broken image host. The bounded download in `URLSessionTransport` would solve it.
**Fixed 2026-12-22:** the loader stops at the limit, whatever length the host announced (`AvatarDownloadLimitTests`).

### S3-I2. Disconnect and the provider
The token is gone from the Mac, but the authorization stays listed at the provider until the owner removes it there. A line
in the help center would be enough.

## Checked, no finding
- **Reply editing (D136):** only while the result is ready, only on a thread the task covers, never after posting. An edit
  drops open previews, and posting compares the content digest again.
- **Stale replies and short commit ids (D127):** nothing is written when the head or thread changed; prefixes need at
  least 7 characters.
- **Fix all and pasted answers (D128):** a pasted reply must belong to a covered thread and still needs its own approval.
- **Full prompt (D130):** the quoted code and logs are fenced with a fence their text can't close.
- **Browser sign-in (D118):** codes and tokens are redacted when printed, the page must be https on the provider's host,
  provider error text is never shown, new accounts start with writes off.
- **Links:** web links from providers go through `WebLinkPolicy`.
- **Avatars:** https only, no token or cookie sent, none in demo mode; the privacy page describes this.

## Not covered
A live browser sign-in (needs the owner's client IDs), real notifications on macOS 15 and 26, and the website's code.
