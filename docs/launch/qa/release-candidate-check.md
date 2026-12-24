# Release candidate check and help pages fact-check (QA lane, 2026-12-23)

Two questions before the freeze ends: does a release build of today's code still pass the bundle checks, and do the help
pages describe the app that ships? **Result: no blocker in the bundle. One security gap found and fixed (H1). Three help
pages corrected.**

## Release build

`git archive` of `main` (app code as of `72e4769`) in a scratch folder, full test suite, then
`SIGNING=developerid scripts/build-app.sh Release`. Not notarized, nothing uploaded, the shared `dist/` was not touched.
macOS 27.2.1, Apple silicon. **H1 was fixed after this build**, so the final build still has to go through
`scripts/release.sh`, which repeats the signature checks.

| Check | Result |
|---|---|
| Tests | 1,954 passed, 0 failed |
| Compiler warnings | 0 in the Release build (R1 from the last check is gone); 4 in test files |
| Version, minimum macOS, architectures | 1.0.0 (100), 15.0, universal |
| Signature | Developer ID, timestamp, hardened runtime, no `get-task-allow`, no helper entitlements |
| Stripped, dSYMs | Yes; UUIDs match both binaries, both architectures |
| Linked libraries | Only `/System/Library` and `/usr/lib` |
| Build paths or username | None. The only match is the GitHub releases path `/thiagocenturion/mergecue-app/releases/` |
| Third-party notices | Identical to `docs/legal/THIRD-PARTY-NOTICES.txt` |
| Guide media, size | 38 videos, 38 stills; app 68 MB |
| Demo first run (ad-hoc copy, scratch home) | Three samples over 20 s: 1 %, 0 %, 0 % CPU, about 140 MB of memory, no output, exit 0 on SIGTERM, socket removed |
| Helper to app | MCP handshake, 17 tools, `list_attention` answered |
| Isolation | Names and dates at the top level of the real Application Support folder unchanged |

`scripts/release-verify.sh 1.0.0` stops at "app has no stapled ticket", as expected without notarization, so its DMG,
checksum and `version.json` sections did not run. In a default build licensing is off and `MC_SUPPORT_EMAIL` is empty.

The Mac has three MergeCue crash reports from 2026-12-22. None is the shipping app: two are a Debug copy started without
its `MergeCue.debug.dylib`, one is the benchmark tool (`mergecue-snapshots`, `LiveBench.swift`).

## CI

The last two failed runs on `main` (51209690169, 51212112766) did not fail on code: in both, GitHub never
assigned a macOS runner ("The job was not acquired by Runner of type hosted"). The macOS job of 51212112766 was
started again during this check.

## Help pages

Method: the text of the nine articles read against the source. All 292 marked button names and paths were looked up in
the source by script, and the ones built from variables by hand. That finds a wrong name, not a right name in the wrong
place. Numbers checked in code: trial, license checks, digest, history, worktree and sync intervals, the 21-item limit.
Provider pages (GitHub, GitLab, Atlassian screens and scopes) were **not** opened.

| # | Page | It said | True | State |
|---|---|---|---|---|
| H1 | Agents, Privacy and security | Review with AI runs the agent read-only | Only from the side panel. The same review opened from **Tasks or the popover** started the agent with its normal permissions, so the fix for security audit M3 had a gap since D101 | **App fixed** (D140), with a test for which tasks open read-only |
| H2 | Agents, Privacy and security | The same, with no exception | MergeCue can't enforce it in the agent's desktop app (the link carries only the prompt) or for pasted text | Pages corrected |
| H3 | Agents | "Open in Claude Code" starts Terminal | It can also open the agent's desktop app (D71) | Page corrected |
| H4 | Notifications | Each kind is a switch, no defaults given | "PRs/MRs I reviewed get merged" is off until turned on; the first switch also covers code suggestions and merge conflicts | Page corrected |

Known and still open: the notification picture has the MergeCue icon in its corner only once the owner adds the
provisioning profile (D133, "Owner only" in the backlog). Until then the picture is attached instead.

H1's test covers the decision, not a real launch: the last step opens Terminal, which tests don't do. Worth one look by a
person: start Review with AI, open that task from Tasks in Claude Code, and check that it says plan mode.

## Still to do by a person

The fresh-install checks on macOS 15 and 26 (`bundle-audit.md`, last section) and the H1 look above.
