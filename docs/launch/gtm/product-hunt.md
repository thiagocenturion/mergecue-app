# Product Hunt

**Recommended date: Tuesday Jan 26, 2027, 12:01am PT (08:01 UTC)**, 19 days after the Jan 7 launch. Fallbacks: Thursday
Jan 21 (normal traffic), Saturday Jan 23 (easiest rank, lowest reach). Why not before Jan 7: the holiday fortnight is the
easiest time to rank and the hardest time to be seen (vote ceilings around 600 to 700, dips on Dec 24 and Dec 30-31,
per a [Databar analysis](https://databar.ai/blog/article/should-you-launch-on-product-hunt-during-the-holidays),
*secondhand*), and a relaunch within two months needs a relaunch request. Launching on HN first gives us real quotes,
fixes and numbers for this page.

How PH works now ([official launch guide](https://help.producthunt.com/en/articles/17734306-1-how-product-hunt-works)):

- Launches run 12:01am to midnight PT. Schedule up to 30 days ahead; save a draft first.
- **Featuring** is an editorial decision made before launch (useful, novel, well-crafted, creative). Unfeatured
  launches are only on "See all of today's products". The draft must look finished: real gallery, clear tagline,
  working download, no waitlist.
- Votes from established accounts count more than new ones. Never ask for upvotes (launch can be removed); ask people
  to try it and leave feedback. No vote-for-reward giveaways, no mass DMs, no extra accounts.
- The launch is posted from a **personal maker account** (brand accounts can't launch or comment). The maker can
  hunt their own product; a famous hunter doesn't change ranking.

## Listing fields

| Field (limit) | Value |
| --- | --- |
| Name (40) | `MergeCue` |
| Tagline (60) | **`PR review comments and red CI, handed to your coding agent`** (58) |
| Tagline alternatives | `GitHub, GitLab and Bitbucket PRs, one click from your agent` (59) · `The menu bar PR inbox for the agent you already pay for` (55) · `Stop pasting review comments into your coding agent` (51) |
| Description (500) | A Mac menu bar inbox for your pull requests on GitHub, GitLab and Bitbucket Cloud. When a reviewer asks for changes or CI goes red, one click hands the thread, the diff and the failing log to Claude Code or Codex over a local MCP server, or as a prompt for any agent. Your agent's patch and reply come back for review; nothing posts until you approve. No telemetry, tokens in the Keychain. Free for one account. (411) |
| Links | Website `https://mergecue.app/ph`; download (same page) |
| Topics (3) | Developer Tools, Mac, Artificial Intelligence (alternatives: GitHub, Productivity) |
| Pricing | Free options (Free tier + paid Pro). If Paddle isn't live yet: Free. |
| Promo (offer 25 / code 15) | Offer: `25% off Pro, first year` (25). Code: `PRODUCTHUNT` (11). Valid to Feb 14. |
| Thumbnail | 240x240 PNG of the app icon, or a GIF whose **first frame** is the icon (GIFs only animate on hover). |
| Gallery | 1270x760, 6 images + 1 video (list below) |
| Video | 45 to 60 s demo (YouTube or Loom link), script below |
| Makers | The owner's personal PH account. |
| "I made this" shoutouts | Optional. Shout out tools genuinely used to build it (for example Claude Code and the MCP Swift SDK), 20 to 2,000 chars each. |

## Maker comment (pinned, ≤ 5,000 chars; owner should personalize)

> Hi Product Hunt 👋
>
> I built MergeCue because the slowest part of fixing review feedback wasn't the fix. It was getting the comment,
> the file, the line, the branch and the CI log into my coding agent, then going back to GitHub, GitLab or
> Bitbucket to reply.
>
> **What it does**
> MergeCue sits in your Mac menu bar and keeps one list of what needs you across GitHub.com, GitLab.com and
> Bitbucket Cloud (one account free, as many as you have with Pro). When a reviewer asks for changes or a pipeline fails:
>
> 1. **Fix now** hands the exact thread, diff and failing log to Claude Code or Codex. With MCP, your agent claims
>    the task and its status updates live. Without MCP (some companies don't allow it), you get one self-contained
>    prompt and paste the answer back.
> 2. **Read the patch, then decide.** The agent's patch, the tests it actually ran and a drafted reply come back to
>    MergeCue. Nothing is posted, resolved or applied until you approve an exact preview. Push and merge are never
>    offered.
> 3. **Fix all feedback** lists every open comment and failing check on a PR. Uncheck what you don't want; the rest is
>    one task and one approval sheet.
>
> **What's different**
> - Any of the three forges with any agent. Most PR-to-agent tools today are GitHub-only or tied to one agent.
> - It runs no AI model and never asks for an AI key. Your agent, your subscription, your limits.
> - Local-first: tokens in the Keychain, no telemetry, no account, no server of ours. Review comments and CI logs
>   are passed to the agent as untrusted data.
>
> **Pricing**
> Free for one account, forever. Pro is $6/month or $48/year for unlimited accounts, the live MCP task loop, rules
> and Fix all feedback. Every download gets 14 days of Pro, no card. Founder lifetime: $99 once, until Feb 6.
> Code PRODUCTHUNT takes 25% off the first year of Pro.
>
> **Try it without connecting anything:** demo mode opens the real app on sample pull requests from all three
> providers.
>
> One question for you: which part of your review loop would you hand to an agent first, the CI failures or the
> review comments? I read every reply today.

(Free-during-launch variant: replace the Pricing paragraph with "Everything is free during the launch. Pro arrives in
an update in January: $6 a month or $48 a year, with a 14-day trial. One account stays free." If Pro is already on by
Jan 26, use the paid paragraph, with the Founder end date recounted from the day Pro turned on.)

## Gallery shot list (1270x760 each, in order)

All images use the Harborline demo data and carry a small "Sample data" label. Source: the website's animated
sections recorded with `capture-loops.mjs` (stills are the last frame of each loop), or the app's `marketing-*`
renders composed on a gradient background. Headline text on each image, 2 to 6 words, large.

| # | Headline on image | Shows | Source |
| --- | --- | --- | --- |
| 1 | PR feedback, handed to your agent | Hero: menu bar popover over the window, Tomás's change request on harborline/checkout-api #1287 moving Needs you → AI working → Ready | hero loop (`#top`) last frame, or `marketing-1a` + `1b` |
| 2 | GitHub, GitLab and Bitbucket. One list. | Inbox with all three providers' items | `marketing-4b-inbox` |
| 3 | One click to Claude Code or Codex | The handoff card: one short MCP command, or the full prompt | `#feat-handoff` loop, or `marketing-1c-handoff` |
| 4 | Read the patch, then decide | Ready for review: diff, 63 passing tests, drafted reply | `#feat-patch` loop, or `marketing-1e-ready` |
| 5 | Every comment, one task | Fix all feedback on harborline/web-dashboard #912, four replies approved together | `#feat-fix-all` loop, or `marketing-5c/5d` |
| 6 | Nothing leaves without you | Approve-reply sheet + the "What leaves your Mac" table | `marketing-3c-approve-reply` + `#privacy` |
| Video | (none) | 45 to 60 s demo, script below | screen recording of demo mode |

Optional 7th: "Works without MCP too" showing the Prompts-only flow (`#agents` second sub-section).

## Demo video script (45 to 60 s, no voice needed, captions burned in)

1. 0 to 5 s: menu bar, the MergeCue icon shows a count. Caption: "Review comments and red CI, from GitHub, GitLab and
   Bitbucket."
2. 5 to 15 s: popover opens; Tomás's comment on checkout-api #1287 ("This discounts the tax too"). Press ⌘↩ Fix
   now. Caption: "One click hands it to your agent."
3. 15 to 30 s: Claude Code terminal calls `get_task`, `claim_task`, `get_thread`, `get_diff`; the task card goes to
   AI working with live phases. Caption: "Your agent claims it over a local MCP server."
4. 30 to 42 s: Ready for review: patch, 63 tests passed, drafted reply. Approve. Caption: "Read the patch. Approve the
   reply. Nothing posts without you."
5. 42 to 52 s: Fix all feedback on web-dashboard #912. Caption: "Or fix every comment on a PR in one pass."
6. 52 to 60 s: logo, "MergeCue. PRs move forward. You stay in flow." and `mergecue.app`.

Label the first frame "Sample data from MergeCue's demo mode".

## First-day replies (templates to personalize)

- **"How is this different from Codex / Claude's PR features?"** "They're great if you're on GitHub with one agent.
  MergeCue covers GitLab and Bitbucket too, works with whichever agent you use, runs locally, and waits for your
  approval before anything is posted."
- **"Windows/Linux?"** "Mac only for now. It's a native menu bar app and leans on the Keychain and notarization. I'll
  note your vote."
- **"Self-hosted GitLab / GitHub Enterprise?"** "GitHub Enterprise isn't supported yet. A self-managed
  GitLab can be added by its https address, but I haven't tested one. Which do you use? It decides what comes next."
- **"Why subscription?"** "Three forge APIs and two agent CLIs change every month, so the work never stops. Free
  stays useful forever, and the Founder lifetime is there until Feb 6 if you'd rather pay once."
- **"Does it send my code anywhere?"** "MergeCue doesn't: it talks to the forges you connect, and there's no
  telemetry and no server of ours in between. The agent you hand a task to sends what it reads to its own provider, the
  same as when you use it in the terminal."
- **"Congrats on the launch!"** "Thank you! If you try it, I'd love to know where the handoff felt slow."
- **Bug report:** "Thank you, that's exactly what I needed. Can you tell me the provider and macOS version? Fix
  coming in the next update." Then fix it and reply again with the version.

## Day-of checklist

- [ ] Draft created and scheduled by Jan 18; preview checked on desktop and mobile.
- [ ] Gallery and thumbnail uploaded; first gallery image readable at thumbnail size.
- [ ] `PRODUCTHUNT` code live in Paddle; `/ph` path live.
- [ ] Maker comment posted within the first minute.
- [ ] Owner online 08:00 to 20:00 UTC at minimum; every comment answered.
- [ ] X / Bluesky / LinkedIn posts link the PH page with "try it, tell me what you think" (never "upvote").
- [ ] PH badge added to the site the next day (Website lane).
