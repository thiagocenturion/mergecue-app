# Review of D140 to D143 (QA lane, 2026-12-23)

Code review of the changes made on 2026-12-23: read-only review tasks (D140), damaged database recovery (D141), one file for
the owner's details (D142) and the free launch texts (3f460b4). **Result: three defects found and fixed, no open blocker.**

| | Finding | Fix |
|---|---|---|
| V1 | `scripts/release.sh` took an unregistered domain for a registered one in two cases: without a network, because `dig` prints its timeout message where the answer goes, and for names under a two-part ending such as `mergecue.com.br`, because the check climbed to `com.br`, which always exists. This check guards S2-H2 | `scripts/release-check-domain.sh` reads the DNS status, climbs no further than `www.`, and treats no answer as a failure |
| V2 | A checkout link written as `https://…` in `config/release.local.xcconfig` is cut to `https:`, because `//` starts a comment there. The paid launch check still passed, and the app would have shipped without licensing | The release stops and says how to write it; CI covers it |
| V3 | The demo reads its accounts right after opening its database. Damage found there still ended in "couldn't start" with only Quit, on every launch | Offers a new demo database, like D141. Regression test, seen failing without the fix |

Checked for V1: a registered domain, one with `www.`, `mergecue.app` (not registered on this date), an unregistered `.com.br`,
a registered `.com.br`, a name below an unregistered domain, an `http` address, and a simulated DNS timeout.

Looked at without a finding: moving the damaged files and putting them back when a move fails, a second running copy, the
live launch (nothing after opening the database can end the launch with a database error), read-only review tasks from Tasks
and the popover, the release notes' free paragraph.

Not checked: a full `scripts/release.sh` run (it sends the app to Apple), and the alert on screen.
