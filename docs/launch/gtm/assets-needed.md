# Assets needed per channel

Every image and video the launch needs, what exists already, and how to make the rest. All visuals use Harborline
demo data and carry "Sample data" where a viewer could mistake them for live data. Never a render that greets the
real Mac user by name.

## What exists today

| Asset | Path | Size | Good for |
| --- | --- | --- | --- |
| App icon source | `Design/MergeCue-AppIcon.png` | 1254x1254 | Every listing icon (downscale) |
| App icon web | `mergecue-web/site/assets/icon-256.png` | 256x256 | MCP registry icon, PH thumbnail (resize to 240) |
| Favicons, touch icon | `mergecue-web/site/assets/favicon-32.png`, `favicon-64.png`, `apple-touch-icon.png` | small | Site |
| Menu bar glyphs | `Design/menubar/*.svg` | vector | Press kit |
| Screenshots light/dark | `mergecue-web/site/assets/{inbox,inbox-list,popover,handoff,review}-{light,dark}.webp` | 613 to 1800 wide | Press kit, r/macapps, AlternativeTo, MacUpdate |
| Social card | `mergecue-web/site/assets/og-image.jpg` | 1200x630 | Link previews everywhere |
| Full-res app renders | `swift run mergecue-snapshots --only marketing` → `marketing-1a..5d-{light,dark}.png` | window size @2x | Stills for PH gallery, press, directories |
| Owner mockups | `Design/mockups/*.png` | | Not for publishing (early concepts) |
| Animated website sections | `mergecue-web/site/index.html` hero (`mergecue-web/site/demo/`) and sections `#feat-*`, `#features`, `#agents`, `#behind` (`mergecue-web/site/sections/`) | live HTML | **Record these** with `capture-loops.mjs` (below) |

## What each channel needs

| Channel | Asset | Spec | Source | Status |
| --- | --- | --- | --- | --- |
| **Product Hunt** | Thumbnail | 240x240 PNG/JPG/GIF ≤ 2 MB; GIF animates only on hover, so frame 1 must work alone | `ph-thumb-240.png` | Made 2026-12-23 |
| | Gallery x6 | 1270x760 PNG, headline text on each (see `product-hunt.md`) | `*-ph-1270x760.png` from the capture script, then a headline added | Record, then design pass |
| | Demo video | 45 to 60 s, 1920x1080 MP4, YouTube or Loom link | `hero-demo.mp4` + `feat-handoff` + `feat-patch` + `feat-fix-all` cut together, captions burned in | To edit |
| **Show HN** | none (text post; the site does the showing) | | | |
| **X** | Launch video | 1920x1080 or 1280x720 MP4 H.264, ≤ 2:20, 20 to 30 s ideal | `hero-demo.mp4` | Record |
| | Thread clips 2/ to 4/ | 1920x1080 MP4, 10 to 20 s | `feat-handoff`, `feat-patch`, `feat-fix-all` `.mp4` | Record |
| | Follow-up clips | 1920x1080 or 1080x1080 MP4 | `feat-needs-you`, `feat-notifications`, `feat-red-ci`, `feat-review-ai`, `agents-no-mcp`, `behind` | Record |
| **Bluesky** | Video | MP4 ≤ 3 min, ≤ 100 MB; images ≤ 2000 px | same as X | Record |
| **LinkedIn** | Video | 1920x1080 (16:9) or 1080x1080 (1:1) MP4, 30 s; square plays bigger in the feed | `hero-demo-square.mp4` | Record |
| | Link preview | 1200x627 | `og-image.jpg` works | Exists |
| **Reddit** | Video or GIF in post | MP4 preferred (Reddit converts GIFs); 16:9 | `hero-demo.mp4` (r/macapps, r/SideProject), `agents-mcp.mp4` (r/mcp), `feat-prompts.mp4` (r/ClaudeAI), `feat-red-ci.mp4` (r/codex) | Record |
| | Screenshots for r/macapps | 2 to 4 PNG | `marketing-*` renders or `*-still@2x.jpg` | Exists / record |
| **MCP registry** | Icon | https URL, PNG, `sizes` declared | `https://mergecue.app/assets/icon-256.png` once live | Exists |
| **mcpservers.org, AlternativeTo, MacUpdate** | Icon + 3 to 5 screenshots | Icon 512x512 PNG; screenshots 1280x800 or larger | Icon from source; screenshots from renders | `icon-512.png` made 2026-12-23 |
| **Claude "Submit your build"** | Video + 1 to 3 images | 30 to 60 s MP4 | `hero-demo.mp4`, `agents-mcp.mp4` | Record |
| **Newsletters / press** | Press kit page | Icon, 4 screenshots light+dark, 30 s video, fact sheet | `press-kit.md` | Website lane builds `/press` |
| **YouTube (own channel, optional)** | Demo video + thumbnail | 1920x1080 MP4; thumbnail 1280x720 JPG | PH video; thumbnail from `hero-still@2x.jpg` + headline | To edit |
| **Public GitHub repo** (if created) | Social preview | 1280x640 PNG | `og-image.jpg` recropped | To make |
| **Blog post** | Header image | 1200x630 | `og-image.jpg` or `behind-still@2x.jpg` | Record |

## Recording the website loops: `capture-loops.mjs`

`docs/launch/gtm/capture-loops.mjs` serves `mergecue-web/site/` on 127.0.0.1, drives headless Chrome over the DevTools
protocol (Node's built-in WebSocket, no npm packages), records each section with real timing, and uses ffmpeg to
write, per shot:

| File | Format | For |
| --- | --- | --- |
| `<shot>.mp4` | 1920x1080 H.264, 30 fps, faststart | X, Bluesky, LinkedIn, Reddit, PH video edits |
| `<shot>-square.mp4` | 1080x1080 center crop | LinkedIn, Instagram-style feeds |
| `<shot>.gif` | 960 wide, 15 fps, palette-optimized | Reddit fallback, README, PH thumbnail source |
| `<shot>-still@2x.jpg` | last frame at 3200x1800 | Press, blog header, design source |
| `<shot>-ph-1270x760.png` | last frame cover-cropped to PH gallery size | PH gallery base (add headline text) |

```sh
node docs/launch/gtm/capture-loops.mjs --list                   # shots, lengths, selectors, intended use
node docs/launch/gtm/capture-loops.mjs                          # all shots, light; output in dist/launch-assets/captures/light
node docs/launch/gtm/capture-loops.mjs --scheme dark            # dark versions
node docs/launch/gtm/capture-loops.mjs --only feat- --out ~/Desktop/mergecue-captures
node docs/launch/gtm/capture-loops.mjs --only hero --seconds 4  # quick smoke test
```

Needs Node 22+ (tested with 26), Google Chrome and ffmpeg with libx264 (all present on the build Mac). Chrome runs
with a throwaway profile and background networking off; nothing leaves the machine. **Use the clips recorded on 2026-12-23**
(`dist/launch-assets/captures-2026-12-23/`, light and dark); the ones in `captures/` (2026-12-21) show the design before D137.
**In a free launch** take `hero`, `feat-review-ai`, `feat-fix-all` and `day` from its `free-launch/` folder: the normal ones
say Pro. They were recorded with `--site` from a site staged with `launch = free`.
The folder also has `ph-thumb-240.png` and `icon-512.png`. **Re-run after any change to a scene**: shot selectors are the section ids in
`mergecue-web/site/index.html` (`#top`, `#feat-needs-you` ... `#feat-red-ci`, `#features`, `#ag-mcp-title`, `#ag-nomcp-title`,
`#privacy`, `#behind`); a missing id is skipped with a warning, so update `SHOTS` at the top of the script if the
Website lane renames one. Outputs are build artifacts; don't commit them (put the chosen finals in the press kit
location the Website lane picks).

Tips:
- The site's loops start on scroll-in; the script scrolls to the section and waits 1.2 s before recording, so the
  first frame is already "in". Trim the start in the editor if a reveal animation still shows.
- For the `day-cards` shot the script scrolls 1,800 px over 20 s to drive the scroll-linked card animation; adjust
  `scroll` if the section's length changes.
- Loops look best when the clip length is a whole number of loop cycles; set each shot's `seconds` to the section's
  cycle once the Website lane fixes the timings.

## Still to make by hand (design pass, Jan 18 to 20)

1. PH gallery headlines on the six `*-ph-1270x760.png` bases (2 to 6 words each, large, same font as the site).
2. PH thumbnail: done (`ph-thumb-240.png`); optionally a GIF whose first frame is the icon.
3. Icon 512 for directories: done (`icon-512.png`).
4. 45 to 60 s demo video (script in `product-hunt.md`): concatenate `hero-demo`, `feat-handoff`, `feat-patch`,
   `feat-fix-all`, end card; burn in captions; first frame says "Sample data from MergeCue's demo mode".
