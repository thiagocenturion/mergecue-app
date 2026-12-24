# Fresh install on clean Macs (QA lane, 2026-12-23 and 24)

The notarized test build on GitHub's Macs, which never had MergeCue: `.github/workflows/fresh-install.yml`, started by
hand, runs `scripts/fresh-install-check.sh`. No account is connected and no agent is registered.

| Mac | Build | Result |
|---|---|---|
| macOS 26.7.3, Apple silicon (virtual) | `1a2d378` (17:05) | **All passed** (run 51403921170) |
| macOS 26, Apple silicon (virtual) | `b3025d9` (18:43): split views, Approve, Apple silicon only, header fix | **All passed** (run 51410081953) |
| macOS 15.8.3, Apple silicon (virtual) | `aece04c` (20:01): the new filters | **All passed** (run 51410081953, second try: it downloaded the build after the 20:01 upload) |
| macOS 15.8.3 and 26.7.3 (virtual) | `aece04c`: Prompts only and No AI added to the check | **All passed** (run 51474698352, 2026-12-24) |
| macOS 15 and 26 (virtual) | `f02fa8a`: merge conflicts show Blocked (D153) | **All passed** (run 51490412029, 2026-12-24) |
| macOS 15 and 26 (virtual) | `b7f0da1`: a grid no longer slides sideways with visible scroll bars. The current test build | **All passed** (run 51525360582, 2026-12-24) |

## What passed on macOS 26 and 15

- Disk image, signature, notarization ticket and Gatekeeper; the standard "downloaded from the Internet" question, once.
- Opens from the mounted disk image, and from Applications after a copy by the Finder. The first-run guide shows, with the
  "Move MergeCue to Applications" banner while macOS runs it from a temporary copy.
- Makes its data folder and listens for agents. The helper starts while still quarantined, answers an agent's first
  message, lists its tools and reaches the open app.
- Second launch without a question. Sample data shows; 109 to 121 MB of memory, 0% CPU at rest. No crash reports.
- Prompts only and No AI (sample data): an agent's call is refused with "agent integration is set to ..." and the app
  stays open; back on MCP, agents are served again. The Inbox shows Open instead of Fix now under No AI, and no Tasks
  screen; Prompts only keeps both. The script saves the setting while the app is closed: nobody clicked the choice in
  Settings or the setup assistant on a clean Mac.

## Found

- **"In progress 0" under No AI**: the Inbox keeps the tile that counts agent tasks, so it always says 0. Harmless; queued
  for after the launch.
- **Grey header with Reduce Transparency** (GitHub's Macs have it on): macOS blurs nothing then, and the header covered the
  list with a grey block. Fixed in D151. With the setting off the blur has no colour on macOS 26.7.3 either
  (`scripts/blur-check.sh`, run 51407697326).

## Earlier runs that failed, and why

- 51389737764: the script looked for the app where it was opened, but macOS runs a downloaded app from a random folder; it
  then removed the disk image under the running app, which crashed it. The script's fault.
- 51397387607 (Intel): the script took the process macOS starts before its question for an open app and never clicked
  Open. A plain SwiftUI window without MergeCue's code stops on that virtual Mac too. Intel is no longer supported (D150).

## Not covered

- A real person dragging the app to Applications, connecting a live account, or registering an agent on a clean Mac.
- Choosing Prompts only or No AI by hand, the Documents prompt text, and the guide videos on macOS 15.
