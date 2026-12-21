# MergeCue website

Static landing page. No framework, no build step, no external scripts, fonts, CDNs or trackers.

```
website/
  index.html      landing page
  privacy.html    privacy policy draft (no data collected, no telemetry)
  styles.css      all styles; tokens mirror the app's design system (Palette, Theme, Controls, CardView, AuroraGlow);
                  light by default, the app's "midnight" theme via prefers-color-scheme: dark
  site.js         optional enhancements: copy buttons, hero parallax, one-time reveals, the task replay and the
                  terminal tool calls; all motion is skipped under prefers-reduced-motion
  rename.sh       swaps the product name and the placeholder site URL
  assets/         screenshots (WebP, light + dark), app icon, favicons, og-image.jpg
```

Preview locally: open `index.html` in a browser, or `python3 -m http.server -d website 8000`.

## Placeholders to fill before launch

Search the HTML for these comments:

| Marker | What to do |
| --- | --- |
| `PRICING: launch pricing` | Free; Pro $6/month or $48/year; 14-day trial; Founder lifetime $99 for the first 30 days. Add the checkout link. |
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
| `inbox-{light,dark}.webp` | `1-main-inbox-*.png` (preview sample data), cropped below the greeting (rows 314 to 1720 of 2720x1720) |
| `inbox-list-{light,dark}.webp` | the inbox list column of the same crop (x 505 to 1625), used on phones and in step 1 |
| `handoff-{light,dark}.webp` | `3-agent-handoff-*.png` |
| `review-{light,dark}.webp` | `4-result-review-*.png` |
| `popover-{light,dark}.webp` | `engine-demo-popover-*.png` (demo data) |
| `og-image.jpg` | centered 1200x630 crop of `1-main-inbox-dark.png` (no greeting) |

The source inbox screenshot greets the Mac user by first name; the site crops that line off. If you re-export,
crop it again (or render under a generic user name) so no personal name reaches the public site.

## Design rules

- Use the app's tokens and type (SF Pro, SF Mono). No serif, no gradient headline text, no eyebrow labels over
  every section, no identical icon-card grids. One gradient primary button per area, the rest secondary.
- Copy is concrete: real shortcuts, the real MCP commands, named sample data (`payments-api #42`), what each
  feature saves the developer.
- Motion is transform/opacity only and stays off under prefers-reduced-motion.

## Copy rules

- Never use the em dash in site copy. Use a period, comma, colon or parentheses.
- Never add testimonials, user counts, customer logos or press quotes that are not real.
- Screenshots show sample data; keep the captions that say so.
- Provider names are text only; do not add GitHub, GitLab or Atlassian logos.
