# MergeCue website

Static landing page. No framework, no build step, no external scripts, fonts, CDNs or trackers.

```
website/
  index.html      landing page
  privacy.html    privacy policy draft (no data collected, no telemetry)
  styles.css      all styles; light by default, dark via prefers-color-scheme
  rename.sh       swaps the product name and the placeholder site URL
  assets/         screenshots (WebP, light + dark), app icon, favicons, og-image.jpg
```

Preview locally: open `index.html` in a browser, or `python3 -m http.server -d website 8000`.

## Placeholders to fill before launch

Search the HTML for these comments:

| Marker | What to do |
| --- | --- |
| `PRICING: filled after business decision` | Replace the TBD Free trial / Pro cards with real prices and the checkout link. |
| `DOWNLOAD_URL` | Every download button points at `download/MergeCue.dmg`. Put the notarized DMG from `scripts/release.sh` there, or change the links. |
| `SITE_URL` | `https://example.com` is used for canonical and Open Graph URLs. `./rename.sh MergeCue https://your.domain` swaps it. |
| `CONTACT` | `hello@example.com` is a placeholder support address (footer and privacy page). |
| `LEGAL_ENTITY`, `PAYMENT_PROVIDER`, `HOSTING`, `EFFECTIVE_DATE` | In `privacy.html`. Fill in, then have the policy reviewed. |

## Renaming the product

The name appears as literal text (so it works without JavaScript and in link previews). If the trademark or
domain check fails, run from the repository root:

```sh
website/rename.sh NewName                      # MergeCue -> NewName, mergecue -> newname
website/rename.sh NewName https://newname.app  # also sets the site URL
```

Then re-export the screenshots and app icon if the in-app name changes, and review `git diff website/`.

## Screenshots

Copied from `docs/evidence/snapshots/` (rendered by `swift run mergecue-snapshots`), resized and converted with
`sips` + `cwebp -q 82`:

| Asset | Source |
| --- | --- |
| `inbox-{light,dark}.webp` | `1-main-inbox-*.png` (preview sample data) |
| `handoff-{light,dark}.webp` | `3-agent-handoff-*.png` |
| `review-{light,dark}.webp` | `4-result-review-*.png` |
| `popover-{light,dark}.webp` | `engine-demo-popover-*.png` (demo data) |
| `og-image.jpg` | centered 1200x630 crop of `1-main-inbox-dark.png` (no greeting) |

The inbox screenshot greets the Mac user by first name. Re-render it under a generic user name before launch if you
do not want that name on the public site.

## Copy rules

- Never use the em dash in site copy. Use a period, comma, colon or parentheses.
- Never add testimonials, user counts, customer logos or press quotes that are not real.
- Screenshots show sample data; keep the captions that say so.
- Provider names are text only; do not add GitHub, GitLab or Atlassian logos.
