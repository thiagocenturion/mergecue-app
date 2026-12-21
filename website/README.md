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

Rendered by `swift run mergecue-snapshots` (preview data, sample user "Mona"), resized and converted with Pillow +
`cwebp -q 82`:

| Asset | Source render |
| --- | --- |
| `inbox-{light,dark}.webp` | `1-main-inbox-*.png`, full window, 1800 px wide |
| `inbox-list-{light,dark}.webp` | the list column of the same render (x 520 to 1640, y 400 to the bottom), 760 px wide |
| `popover-{light,dark}.webp` | `2-menubar-popover-*.png`, 613 px wide |
| `handoff-{light,dark}.webp` | `3-agent-handoff-*.png`, 1400 px wide |
| `review-{light,dark}.webp` | `4-result-review-*.png`, 1400 px wide |
| `menubar-icon.png` | the icon, signal dot and count from `menubar-icon-dark.png`, background removed |
| `og-image.jpg` | centred 1200x630 crop of `1-main-inbox-dark.png` |

Never ship a render that greets the real Mac user by name.

## Hero clips and swappable hero pieces

- Clips live at `assets/clips/scene-1..5.{mp4,webm,jpg}`. `site.js` checks which exist (HEAD requests to the same
  site), plays them in order with a crossfade, pauses when the hero is off-screen or the tab is hidden, shows only the
  first poster under reduced motion, and skips them on phones (the still popover and task card read better there).
  With no clips, the still desk scene is shown. The list lives in `data-clips` on `.desk-clips` in `index.html`.
- Build a clip from real renders with `tools/make-clips.sh OUT_BASE FRAME...` (ffmpeg + Pillow). Frames are
  `window:render.png`, `float:popover.png` or `sheet:sheet.png@window.png`; each gets a slow zoom and the frames
  crossfade (HOLD, FADE, ZOOM, CRF, VP9_CRF env vars). The current clips, with `R` = the renders folder:

  ```sh
  T=website/tools/make-clips.sh; C=website/assets/clips
  $T $C/scene-1 window:$R/1-main-inbox-light.png window:$R/3-agent-handoff-light.png window:$R/window-task-working-light.png window:$R/4-result-review-light.png
  $T $C/scene-2 window:$R/window-inbox-ci-light.png window:$R/window-tasks-light.png window:$R/window-task-working-light.png window:$R/window-review-tests-light.png
  $T $C/scene-3 float:$R/popover-ready-light.png window:$R/4-result-review-light.png sheet:$R/sheet-approve-patch-light.png@$R/4-result-review-light.png window:$R/window-inbox-addressed-light.png
  $T $C/scene-4 float:$R/2-menubar-popover-light.png float:$R/popover-inbox-reviews-light.png float:$R/popover-pull-requests-light.png float:$R/popover-ready-light.png
  $T $C/scene-5 window:$R/window-fixall-inbox-light.png window:$R/window-fixall-pr-board-light.png sheet:$R/sheet-fixall-replies-light.png@$R/window-fixall-inbox-light.png window:$R/window-inbox-addressed-light.png
  ```

- Popover and window: `assets/popover-*.webp` and `assets/inbox-*.webp`. Replace the files to update the hero.
- The floating pieces beside sections (`.float-piece`) are small live HTML cards; remove one by deleting its markup.
- To restore the version before clips and floating pieces: `git checkout 8a2def3 -- website/`.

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
