# MergeCue website

Static landing page. No framework, no build step, no external scripts, fonts, CDNs or trackers.

```
website/
  index.html      landing page (hero demo in demo/, animated sections in sections/)
  press/          press kit page and its downloads (window frames, icon, glyphs, demo video)
  legal/          privacy, terms, refund, EULA, acknowledgements (Legal lane)
  privacy.html    old URL, redirects to legal/privacy.html
  styles.css      shared styles; tokens mirror the app's design system (Palette, Theme, Controls, CardView, AuroraGlow);
                  light by default, the app's "midnight" theme via prefers-color-scheme: dark
  site.js         optional enhancements: copy buttons, parallax, one-time reveals, the phone hero's task replay;
                  all motion is skipped under prefers-reduced-motion
  sitemap.xml     extensionless URLs (Cloudflare Pages serves /x.html as /x); robots.txt points to it
  rename.sh       swaps the product name and the placeholder site URL (HTML, sitemap, robots)
  assets/         screenshots (WebP, light + dark), app icon, favicons, og-image.jpg
  tools/          not deployed: make-social.mjs (og-image, PH/X/square stills, press images), make-clips.sh
```

Deploy config lives outside this folder: `docs/launch/release/site/_headers` (CSP and security headers) and
`_redirects` (download links and the channel short paths `/hn`, `/ph`, `/r`, `/x`, `/li`, `/mcp`), staged by
`scripts/release-deploy.sh site`.

## Social images and launch captures

- `node website/tools/make-social.mjs` renders the hero at fixed `?t=` frames in headless Chrome and writes
  `assets/og-image.jpg` (1200x630), the press page images, and Product Hunt gallery bases, an X still and a square
  still to `dist/launch-assets/stills/` (not committed). `--og-only` rewrites just the og-image; `--domain` sets the
  domain printed on the card. Re-run it when the hero changes.
- `node docs/launch/gtm/capture-loops.mjs` records every animated section as MP4 (1080p60 and square), GIF and stills
  into `dist/launch-assets/captures/<scheme>/`. `press/mergecue-demo.mp4` and `press/hero-demo-poster.jpg` come
  from its `hero-demo` shot (re-encoded smaller, see the commit that added them).

Preview locally: open `index.html` in a browser, or `python3 -m http.server -d website 8000`.

## Placeholders to fill before launch

Search the HTML for these comments:

| Marker | What to do |
| --- | --- |
| `PRICING: launch pricing` | Free; Pro $6/month or $48/year; 14-day trial; Founder lifetime $99 for the first 30 days. Add the checkout link. |
| `DOWNLOAD_URL` | Every download button points at `download/MergeCue.dmg`. Put the notarized DMG from `scripts/release.sh` there, or change the links. |
| `SITE_URL` | Filled in when staging from `config/site.local.conf` (see `config/site.example.conf`), like every owner detail. `https://example.com` is used for canonical and Open Graph URLs. `./rename.sh MergeCue https://your.domain` swaps it. |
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

From the "marketing" render set (fictional company Harborline, user Sofia Marques; files `marketing-<scene>-{light,dark}.png`),
resized and converted with Pillow + `cwebp -q 82`:

| Asset | Source render |
| --- | --- |
| `inbox-{light,dark}.webp` | `marketing-1b-inbox-comment`, full window, 1800 px wide |
| `inbox-list-{light,dark}.webp` | the list column of the same render (x 520 to 1640, y 400 to the bottom), 760 px wide |
| `popover-{light,dark}.webp` | `marketing-1a-popover-comment`, 613 px wide |
| `handoff-{light,dark}.webp` | `marketing-1c-handoff`, 1400 px wide |
| `review-{light,dark}.webp` | `marketing-1e-ready`, 1400 px wide |
| `menubar-icon.png` | icon, signal dot and count from `menubar-icon-dark.png` (snapshot set), background removed |
| `og-image.jpg` | `tools/make-social.mjs`: the hero at `?t=22` (Claude Code working over MCP, dark) with the title |

Page copy that describes the screenshots follows the same story (Tomás' comment on harborline/checkout-api #1287).
Never ship a render that greets the real Mac user by name.

## Hero demo (live HTML)

- The hero plays a scripted "screen recording" of the app built from live HTML replicas, not video: `demo/views.js`
  (popover, window, inbox, PR detail, handoff, AI working, ready, result review, reply, Fix all list and reply sheets, toast;
  Harborline sample data), `demo/timeline.js` (cursor, clicks, typing, camera, four use cases, about 141 s per loop)
  and `demo/demo.css` (the app's tokens at its own point sizes on a 1600x900 screen, scaled to the desk).
- Desktop only (901 px and wider). Phones keep the still desk scene. Paused off-screen and in hidden tabs; a still
  frame under reduced motion. The `.demo-host` is `aria-hidden`, with a text description next to it.
- Debug: `index.html?t=12.5` seeks the timeline to 12.5 s and holds that frame (no transitions);
  `index.html?view=inbox|handoff|working|result|popover` shows one replica at 1:1, for side-by-side comparison with
  the app renders.
- `demo/img/` holds avatars and provider and agent marks cropped from the marketing renders.
- `tools/make-clips.sh` still builds MP4 clips from renders if video is ever wanted again; the site no longer uses them.

- Popover and window: `assets/popover-*.webp` and `assets/inbox-*.webp`. Replace the files to update the hero.
- The floating pieces beside sections (`.float-piece`) are small live HTML cards; remove one by deleting its markup.
- To restore the version before clips and floating pieces: `git checkout 8a2def3 -- website/`.

## Design rules

- Use the app's tokens and type (SF Pro, SF Mono). No serif, no gradient headline text, no eyebrow labels over
  every section, no identical icon-card grids. One gradient primary button per area, the rest secondary.
- Copy is concrete: real shortcuts, the real MCP commands, named sample data (`checkout-api #1287`), what each
  feature saves the developer.
- Motion is transform/opacity only and stays off under prefers-reduced-motion.

## Copy rules

- Never use the em dash in site copy. Use a period, comma, colon or parentheses.
- Never add testimonials, user counts, customer logos or press quotes that are not real.
- Screenshots show sample data; keep the captions that say so.
- Provider names are text only; do not add GitHub, GitLab or Atlassian logos.
