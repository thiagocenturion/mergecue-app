# Release & payments lane

| File | What |
| --- | --- |
| `payments.md` | Paddle + RevenueCat architecture, owner steps, sandbox end-to-end test, free-launch fallback, code gaps |
| `distribution.md` | Hosting (Cloudflare Pages), downloads (GitHub Releases behind mergecue.app redirects), support e-mail |
| `updates.md` | `version.json` feed and the "Check for Updates" spec for the App lane |
| `checklist.md` | Release day, step by step, with the 2026-12-21 dry-run results and the rollback plan |
| `notes/<version>.md` | Release notes (GitHub release body) |
| `site/_headers`, `site/_redirects` | Cloudflare Pages config, staged into the deploy by `scripts/release-deploy.sh` |

Scripts: `scripts/release.sh` (build + notarize + verify), `scripts/release-verify.sh` (read-only checks),
`scripts/release-version-json.sh` (writes `website/version.json`), `scripts/release-deploy.sh site|dmg <v>`
(dry run by default; `--publish` only on the owner's word).
