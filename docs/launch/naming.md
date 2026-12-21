# Name check: keep MergeCue, or rename?

Prepared 2026-12-21. Method: the `app-naming` skill (brief, territories, taste gate, screening).
Nothing was registered, bought or signed up for. Domain status comes from the registries' own RDAP servers
(Verisign for .com, Google Registry for .app/.dev): "free" means the registry answered "not found" today, so it is
**likely** available; a registrar checkout is the final word. Trademark checks are web searches only (Justia and
USPTO pages refused automated access); **no USPTO, EUIPO, WIPO or INPI database search was possible from here.**

## Verdict

**Keep MergeCue.** It is the only candidate that is both clean (no product, company, app, package or trademark
conflict found) and available where it matters (`mergecue.app` and `mergecue.dev` free, GitHub `mergecue` free).
The parked `.com` is a nuisance, not a legal risk. The one real weakness is spoken: "MergeCue" sounds exactly like
"merge queue" (see below). That costs some word-of-mouth search traffic but no legal exposure, and no alternative
found today is strong enough to be worth the switch. If a formal trademark clearance on MergeCue fails, the
fallback is **Mergebound**.

## Brief

- **What it does:** one menu bar inbox for PR/MR work across GitHub, GitLab and Bitbucket Cloud; one click hands
  it to the user's own coding agent; the user approves every reply before it is posted.
- **Feeling:** "nothing slips, I stay in flow, and I am still in control." Personality: calm, competent, native Mac.
- **Audience:** professional engineers worldwide, English first; Portuguese and Spanish checked too.
- **Taste signal:** the owner's own choice, MergeCue, is a two-part compound of a dev word plus a short unexpected
  word, two syllables, one word. Mac dev tools people love follow the same shape (Raycast, CleanShot, Dropzone).
  Candidates were weighted toward that shape, plus evocative real words.
- **Why look at all:** `mergecue.com` was registered by someone else on 2026-06-30, before this repo's first
  commit (2026-09-27).

## #0 MergeCue: full check

| Check | Result |
| --- | --- |
| Web | No product, company or app named MergeCue. Search engines autocorrect it to **MergeQueue**, the former name of YC S21 company Aviator, whose "MergeQueue" survives as an Aviator product ([YC](https://www.ycombinator.com/companies/mergequeue), [Aviator rebrand](https://changelog.aviator.co/p/announcing-aviator-), [Aviator MergeQueue page](https://www.aviator.co/aviator-github-mergequeue)). Only code identifiers otherwise (noted in `market-and-business.md` §7). |
| Mac App Store / iOS App Store | No exact or near match (iTunes Search API, `macSoftware` and `software`, US; plus the skill's `store_check.py` on US, GB, BR, DE, ES: clear). |
| Product Hunt | No listing surfaced in web search; Product Hunt itself was not queried directly (it blocks automated clients). |
| GitHub | User/org `mergecue`: **free** (API 404). `gh search repos mergecue`: only this project. |
| Homebrew / npm | No `mergecue` formula or cask (`brew search`); npm package name free (registry 404). |
| Hacker News | No mention (Algolia; its top hits are MergeQueue, again the homophone). |
| Trademark (web) | No MERGECUE filing found; nearby marks are "MERGE…" for unrelated goods ([Justia via search](https://trademarks.justia.com/757/07/merge-75707908.html)). No MERGEQUEUE / MERGE QUEUE mark found either: "merge queue" is a generic feature name (GitHub, GitLab, Mergify, Trunk, Graphite all use it). **Not verified in USPTO, EUIPO or INPI.** |
| `mergecue.com` | Registered 2026-06-30 at Squarespace Domains, expires 2027-06-30, statuses clientDelete/TransferProhibited (registrar defaults), Squarespace DNS with DNSSEC, A record 212.2.251.42, **no MX, no TXT, no HTTP/HTTPS response** (timed out). Registrant hidden. A personal or speculative registration with nothing live. |
| `mergecue.app` / `mergecue.dev` | **Free** (registry RDAP 404 today). |
| English | "Merge" + "cue" (a signal to act). Written, a neat double meaning. **Spoken, identical to "merge queue"**: a different, well-known product category in the same market. Even the owner's own voice-call transcript rendered it "merge queue". |
| Portuguese / Spanish | No meaning in either. Developers read "cue" the English way ("kiú"). A Brazilian reading it as Portuguese could say "cu-e" ("cu" is vulgar in PT); low risk for an English-speaking dev audience, worth knowing. |
| Menu bar / CLI | "MergeCue" reads cleanly; `mergecue-mcp` is a clear, unique server id. |

**Is the unrelated `.com` owner a real risk?** Low.
- Dev tools routinely live on `.app`/`.dev` (Linear on linear.app, Warp on warp.dev, Zed on zed.dev).
- A domain alone gives its holder no trademark rights. Trademark rights come from use in commerce and registration,
  so filing MERGECUE (US classes 9 and 42, plus INPI Brasil) protects the brand even against a later site on the .com.
- Residual risks: people typing `.com` out of habit; email sent to `@mergecue.com` reaching a stranger (so never
  publish any `@mergecue.com` address); the holder asking a high price once the product is visible. Because the .com
  predates the project, a UDRP complaint would likely fail; buy it only if it is offered cheaply.

**The homophone, honestly:** word of mouth ("try MergeCue") will send some people to "merge queue" results (GitHub
docs, Mergify, Aviator). Most dev-tool discovery is written (HN, X, Reddit, GitHub links), where the name is
unambiguous. Mitigate: always write it as one word with a capital C, show the domain in every visual, and say "Merge
Cue, like a cue" once in the launch video.

## Alternatives (ranked)

Domain columns: registry RDAP today. All five: no Mac/iOS App Store app with the name (US, GB, BR, DE, ES), no
Homebrew formula or cask, no npm package, no HN mention, no trademark filing found in web search (not verified in
USPTO, EUIPO, INPI).

| # | Name | Territory | .com | .app | .dev | Conflicts found | Verdict |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 1 | **Mergebound** | Suggestive compound ("bound for merge") | Taken: for sale at Afternic (registered 2026-04-23, NS1.AFTERNIC.COM) | free | free | GitHub user free; two hobby repos for a merge-puzzle game "MergeBound: The Lost Worlds" ([search](https://github.com/search?q=mergebound&type=repositories)). No software product. | **Yellow.** Phone-safe (no homophone), calm, forward motion matches the slogan. Risk: "Merge…bound" reads a bit like a mobile merge-puzzle game title. `mergebound-mcp`. PT/ES: no meaning, no bad sound. |
| 2 | **Shipbound** | Suggestive compound ("bound to ship") | Taken | free | free | GitHub user free; two hobby game repos named Shipbound ([search](https://github.com/search?q=shipbound&type=repositories)); web search found no software product. | **Yellow.** Broader than merging, dev slang "ship". Could also read "stuck on a ship"; also game-like. |
| 3 | **PRCue** | Compound, closest to current | **free** | **free** | **free** | GitHub user `PRCue` exists (empty, 2023). A Slack bot named PullQueue ([repo](https://github.com/sidkaria/PullQueue)). | **Yellow.** All three domains free, minimal brand change, but it keeps the same homophone ("PR queue"), and "Prcue" looks like a typo in lowercase. |
| 4 | **Flowhand** | Compound ("a hand that keeps you in flow") | Taken | free | free | Only a small Go repo "flowhand" (0 stars). | **Yellow.** Clean, but the meaning is vague and it sounds like a hand dryer. |
| 5 | **Mergelamp** | Compound (a lamp that lights when work needs you) | **free** | **free** | **free** | None found. | **Yellow.** Fully available, weakest feeling of the five. |

None of the five beats MergeCue on availability plus meaning, which is why the verdict is to keep it.

## Killed (do not re-suggest)

- **Pitwall** (race engineer metaphor, the best image found): two open-source coding-agent tools already use it,
  [quanticstudios/pitwall](https://github.com/quanticstudios/pitwall) ("desktop terminal for coding agents") and
  [aenzenith/pitwall](https://github.com/aenzenith/pitwall) ("mission control for local dev ... Claude Code
  sessions"); five iOS apps named Pitwall/Pit Wall; .com/.app/.dev all taken.
- **Pronto** (PT "ready", ES "soon"): [prontolabs/pronto](https://github.com/prontolabs/pronto), a ~2.6k-star
  automated PR code review gem, same category.
- **Every plain real word tried** has .com, .app and .dev taken: Baton, Handoff, Tandem, Crowsnest, Greenwave,
  Allgreen, Underway, Handled, Shep, Pitboard, Cuelight, Greenflag, Callsheet, Intray, Greenlit.
- **Existing dev tools** (from prior knowledge, not re-checked today): Prow (Kubernetes CI), Kingfisher (Swift
  library), Hopper (Mac disassembler), Valet (Laravel), Butler (GitButler), Stagehand (Browserbase), Sweep (PR bot),
  Mergeable (GitHub app), Mergo (Go library), Caddie/Caddy, Harbor, Helm, Semaphore, Tugboat, Backstop, Mend.
- **Merge-/cue- compounds with every domain taken**: Mergeloop, Mergeward, Mergeflow, Mergedesk, Mergelane, Reviewcue,
  Pullcue, Flowcue, Cuebar, Cueline, Threadbell, Reviewbell.

## Not verified

- USPTO, EUIPO, WIPO and INPI databases (web search only). Run a proper clearance for MERGECUE in US classes 9 and
  42, EUIPO and INPI Brasil before paid marketing.
- Product Hunt directly (blocked); Reddit and X.
- Domain availability at a registrar checkout (registry RDAP only), and premium pricing on any `.app`/`.dev`.
- Native-speaker review in Portuguese and Spanish.

## Next steps for the owner (not done here)

1. Register `mergecue.app` (primary) and `mergecue.dev` (redirect); claim the `mergecue` GitHub org and social handles.
2. File the trademark (or at least run the clearance search) for MERGECUE.
3. Do not chase `mergecue.com`; never publish an `@mergecue.com` address.
