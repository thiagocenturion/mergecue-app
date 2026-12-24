# Fact-check of the launch kit

Date: 2026-12-23 · Checked against: 5d793cb · Method: every factual claim in `docs/launch/gtm/`, `FEATURES.md` and the
1.0.0 release notes compared with the source, `DECISIONS.md`, `docs/TESTING.md` and the website; the rivals' claims
compared with their public READMEs on GitHub, read the same day. Nothing was posted or sent.

The kit was written on 2026-12-21, before D118 to D139, so parts of it described an older app. **Everything in the
first table is corrected in the drafts.** The second table needs the owner or a decision.

## Corrected

| # | Where | It said | True today |
| --- | --- | --- | --- |
| K1 | reddit.md (r/macapps), seo.md, plan.md | Gitify is GitHub only | Its README lists GitLab, Bitbucket Cloud, Gitea and GitHub Enterprise. The r/macapps template requires this comparison, so readers would have caught it in the first comments |
| K2 | show-hn.md, reddit.md, plan.md | "Native" and "multi-forge" set MergeCue apart from PullYard | PullYard is native too and covers GitLab and Bitbucket on macOS. The real differences: menu bar inbox, any agent, CI logs handed over, exact preview before posting |
| K3 | show-hn.md, product-hunt.md | What leaves the Mac: the forges and a license check with "minimal device info", "nothing else" | Also profile pictures from image hosts and a weekly version check. The license request carries a random code and no device info. A free launch build makes no license request |
| K4 | product-hunt.md | "Does it send my code anywhere?" "No." | MergeCue doesn't, but the coding agent sends what it reads to its own provider. The answer says so now |
| K5 | show-hn.md | "The agent can't publish anything" | The MCP server has no publish tools. The agent keeps any other tool or login the user gave it, such as `gh` |
| K6 | show-hn.md, press-kit.md | The agent works in a separate worktree | Only over MCP. With a pasted prompt it works wherever it was started, usually the user's checkout (help page "Worktrees") |
| K7 | show-hn.md, product-hunt.md, plan.md | Free launch: whoever installs now "gets the launch price" | The site promises no such thing. The texts now match its free-launch copy |
| K8 | all drafts, release notes | A "Fix with AI" button | The button is "Fix now"; on a red check, "Investigate with AI" (D126) |
| K9 | x-thread.md, product-hunt.md, release notes | Fix all feedback turns every open thread into a task | It is a list you choose from (D128) |
| K10 | reddit.md, product-hunt.md, press-kit.md, mcp-directories.md | "Any number of accounts" with no plan named | One account on Free, any number with Pro |
| K11 | show-hn.md, product-hunt.md, press kit and page | Self-managed GitLab: not supported | It can be added by its https address, but isn't officially supported or tested |
| K12 | reddit.md, mcp-directories.md | ~230 commits, ~87k lines, ~1,700 tests, 16 MCP tools | ~340 commits, ~95k lines, ~1,950 tests, 17 tools (`submit_review_findings` was missing) |
| K13 | seo.md (blog post), FEATURES.md | The morning digest, setup assistant and update check are coming next | They are in 1.0. Browser sign-in is built but hidden until the OAuth apps exist |
| K14 | FEATURES.md | AI review findings are Pro | Free too, by pasting the findings back; Pro brings them over MCP |
| K15 | website: FAQ, GitLab help page | "Tested with GitLab.com" | GitLab.com has only run against fixtures, never a live account (`docs/TESTING.md`). The sentences no longer claim a test |

## Open

| # | What | Who |
| --- | --- | --- |
| K16 | **Making `thiagocenturion/mergecue-app` private breaks every download.** The site's redirects, `version.json` and `scripts/release-*.sh` point at that repository's releases, and a private repository answers 404. Update links to any other GitHub repository are refused by the app (`UpdateFeed.githubReleasesPath`, D120). If the owner picks the private repository, before the release build: create the public one, set `GH_REPO`, and change `docs/launch/release/site/_redirects`, `UpdateFeed.githubReleasesPath` and its tests. Links on the site's own host are always accepted, so pointing `version.json` at `https://mergecue.app/download/…` would keep 1.0 working whatever happens to the repository later | Owner decides, then Release + App |
| K17 | GitLab.com and Bitbucket Cloud have never run on a live account. If that is still so on launch day, the Show HN comment must carry the "GitHub is what I use daily" line that `show-hn.md` has ready | Owner |
| K18 | The `?` shortcut list calls F "Fix with AI", a name no button has since D126. One row covers four actions, so it isn't wrong, just a different word (`Triage.swift`) | Fixed 2026-12-23: "Fix with your agent", like Settings and the help page |

## Checked and right

Prices, trial and Founder window; the sync schedule; one notification per pull request, with own replies and green
re-runs silent; no push, merge or comment tool on the MCP side; the claim with a handoff code and `expected_version`;
the Unix socket with a same-user check; the `mcp add` commands; the demo numbers (#1287, 63 tests, 1 of 34); macOS 15,
universal, notarized; no em dash in any post; the X and Bluesky posts within their length limits.

Not checked: subreddit rules, directory forms and prices (`reddit.md` and `mcp-directories.md` already say to re-read them
on the day), and the claims about GitHub's dashboard, Graphite and CodeRabbit.

Claude Code and Codex, from their docs on 2026-12-23: auto-fix runs in the cloud, needs the Claude GitHub App and may reply
under your account; Codex review covers GitHub, with GitLab in beta, and Bitbucket isn't mentioned. All as the drafts say.
They left out Claude Code's beta GitLab CI integration (`@claude` in a merge request); added to the prepared answer. That
auto-fix can't push back to GitLab or Bitbucket comes from a summary of the page, so look once more on the day.
