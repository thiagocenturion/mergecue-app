# X (Twitter)

What works for dev-tool launches now (research, Dec 2026, *secondhand*): native video beats screenshots; a short raw
screen recording outperforms a polished ad; X's leadership says link posts are no longer penalized (July 2026), but
link posts still tend to get less reach because people leave without engaging, so put the video in the first post
and the link in the first reply. Post the launch thread on Thu Jan 7 after the Show HN is up (never link HN with a
vote request). Use `https://mergecue.app/x` for every link.

Characters: each post ≤ 280. No hashtags beyond one or two (#ClaudeCode, #MCP). No tagging accounts that haven't
agreed to it.

## Launch thread (Thu Jan 7)

**1/** (attach the 20 to 30 s hero loop MP4, 1920x1080 or 1280x720)
> I got tired of pasting review comments into Claude Code.
>
> So I built MergeCue: a Mac menu bar app that hands PR review comments and red CI from GitHub, GitLab and Bitbucket
> to the coding agent you already use.
>
> You read the patch. You decide what ships.

**2/** (attach the handoff loop)
> One click on a comment gives your agent the thread, the file and line, the diff and the failing log.
>
> With MCP, Claude Code or Codex claims the task and its status updates live in the app.
> Without MCP, you get one self-contained prompt for any agent.

**3/** (attach the patch/approve loop)
> The agent's patch, the tests it actually ran and a drafted reply come back to MergeCue.
>
> Nothing is posted, resolved or applied until you approve the exact text. Push and merge are never offered.

**4/** (attach the Fix all feedback loop)
> Six comments overnight and a red pipeline?
>
> Fix all feedback lists every open thread and failing check on a PR. Uncheck what you don't want: the rest is one
> task, with one approval sheet for all the replies.

**5/**
> No AI model inside, no API key. Your agent, your subscription.
> No telemetry, no account, tokens in the Keychain.
> Review comments and CI logs reach the agent marked as untrusted data.

**6/**
> Free for one account. Pro $6/mo or $48/yr, 14 days of Pro with every download.
> Founder lifetime $99 until Feb 6.
>
> Demo mode runs the real app on sample data, so you can try it without a token.
>
> https://mergecue.app/x

(Free-during-launch variant for 6/: "Free during launch. Demo mode runs the real app on sample data, so you can try
it without a token.")

## Single-post version (for reposts and the PH day)

> MergeCue hands PR review comments and red CI from GitHub, GitLab and Bitbucket to Claude Code or Codex, from your
> Mac menu bar. Nothing posts until you approve it.
>
> Free for one account. https://mergecue.app/x
> (video)

## PH day (Tue Jan 26)

> MergeCue is on Product Hunt today. If you've tried it, I'd love your honest take there, good or bad.
> [PH link]
> (video)

## Follow-up clips (one every 2 to 3 days after launch, each a 10 to 20 s loop)

| Day | Clip | Text |
| --- | --- | --- |
| Jan 9 | `#feat-needs-you` | "The menu bar shows one number: what needs you. Everything else stays quiet." |
| Jan 11 | `#feat-notifications` | "One notification per pull request. Your own replies and green re-runs never ping you." |
| Jan 13 | `#feat-red-ci` | "CI went red on a GitLab pipeline. Your agent already has the failing log." |
| Jan 16 | `#feat-review-ai` | "Review with AI: findings land on the diff as draft comments. You post the ones you agree with." |
| Jan 18 | `#agents` MCP vs no-MCP | "Company bans MCP? MergeCue writes a self-contained prompt instead. Same approval at the end." |
| Jan 20 | `#behind` (Signal Gravity) | "What happens behind the menu bar icon." |

## Replies to expect

- "Does it work with Cursor?" → "Any agent that runs stdio MCP servers can use it, and the prompt mode works
  anywhere. Claude Code and Codex are set up for you."
- "Windows?" → "Mac only for now."
- "Open source?" → answer per the `plan.md` §8 decision.
