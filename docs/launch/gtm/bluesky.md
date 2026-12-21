# Bluesky

Bluesky's dev crowd is smaller and more skeptical of AI hype than X; plain and technical wins. Links don't cost
reach there, so the link can go in the first post. Posts ≤ 300 characters. Use `https://mergecue.app/x` (shared path
with X is fine) or add `/bsky` if the Website lane makes one.

## Launch thread (Sun Dec 27, after the Show HN)

**1/** (video: hero loop)
> I built MergeCue, a Mac menu bar app for pull requests on GitHub, GitLab and Bitbucket.
>
> When a reviewer asks for changes or CI goes red, one click hands the thread, diff and log to Claude Code or Codex.
> You approve every reply before it's posted.
>
> https://mergecue.app/x

**2/**
> It runs no AI model and asks for no API key. It ships a small local MCP server (stdio, Unix socket to the app, no
> network port), or writes a self-contained prompt for any agent if MCP isn't allowed at work.

**3/**
> Things I cared about:
> · tokens in the Keychain, no telemetry, no account
> · review text passed to the agent as untrusted data
> · no push, merge or comment tools on the MCP side at all
> · one notification per PR, not forty emails

**4/**
> Free for one account. Pro is $6/mo or $48/yr, with 14 days of Pro on every download. Demo mode runs the real app on
> sample data.
>
> Which forge should I test hardest next: GitLab or Bitbucket?

## Follow-ups

Reuse the X clip calendar (`x-thread.md`), with slightly more technical text. Good Bluesky-native topics: "how the
MCP task claim works with a handoff code and expected_version", "why the agent never gets a publish tool".
