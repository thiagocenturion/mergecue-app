# Staged website audit (QA + Website lanes, 2026-12-23)

Is the site ready to publish, as a paid and as a free launch? **Result: two defects found, both fixed. Nothing else
blocks publishing except the owner's details and domain.**

Method: `scripts/release-deploy.sh site` in a scratch copy of `b5d9dff`, once per launch, with invented owner details. Each
of the 20 pages opened in headless Chrome from a local server that sends the headers in `_headers`. Paid: 320, 390, 768
and 1440 px wide; free: 390 and 1440; 390 and 1440 in light and dark. That is 200 page renders.

## Fixed

| # | What | Effect | Fix |
|---|---|---|---|
| W1 | The site had no `404.html` | Cloudflare Pages answers every wrong address with the homepage and status 200 ([its docs](https://developers.cloudflare.com/pages/configuration/serving-pages/)). Mistyped and old links would look like they work, and search engines would index them | `website/404.html`, with paths from the root because it is shown at any depth. Staging fails without it |
| W2 | With `launch = free`, three help pages still sold Pro: "Fix all feedback is part of Pro", "On Free you can connect one account", "Handing tasks over MCP is part of Pro" | Wrong in a free 1.0, where every feature is on | Swapped at staging like the other pages (`scripts/release-fill-site.py`). Staging fails if that text changes without the swap |

Also: staging now leaves out every hidden file or folder in `website/`, not only `.DS_Store`.

## Checked and right

| Check | Result |
|---|---|
| Console errors, blocked scripts (CSP), failed requests | None |
| Requests to other sites | None |
| Internal links, anchors and redirect paths | 886 (paid) and 882 (free), none broken |
| Sideways scrolling | None, down to 320 px |
| Text contrast | At least 4.5:1 (3:1 for large text) in light and dark, except one animated chip on the homepage while the demo pointer is on it ("review-reply-tone", 4.3 light, 4.4 dark) |
| Names, alt text, one `h1`, `main`, skip link, language, description | Present on every page |
| Layout shift, homepage at 390 px | 0.04 to 0.08 over the whole page in three scroll speeds (good is under 0.1); 0 with the page left alone |
| Homepage weight | About 1.0 to 1.2 MB, uncompressed |

Left as they are: a few small targets are exactly 24 px high (the minimum); the demo repeats some icon ids and skips
heading levels once.

## Not checked

- Contrast on gradients, blurred surfaces and half-transparent text (167 to 170 texts on the homepage, 6 to 8 elsewhere):
  the script can't measure them.
- Loading speed: everything ran locally. Safari and Firefox, real phones, and a screen reader.
- HTTPS-only behaviour (`upgrade-insecure-requests`, HSTS) and Cloudflare itself. After publishing, open
  `/help/nope`: it must show "This page doesn't exist" with status 404.

## App and CI, same day

`scripts/test.sh` on `b5d9dff`: 1,955 tests passed, none failed. CI run 51249640313 on that commit is red only because
GitHub never assigned a macOS runner; its website job passed.
