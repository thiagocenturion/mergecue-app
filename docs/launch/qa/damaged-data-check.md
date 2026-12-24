# Damaged local data check (QA + App lanes, 2026-12-23)

What happens when MergeCue's database can't be used at launch? **Result: one defect found and fixed (D141). Before, a damaged
database left the app unable to open, with only a Quit button, on every launch, and no help page said what to do.**

Method: the real `MergeCueAppDelegate` and `EngineBackend` in a scratch harness that reads the alert's text and buttons and
presses one. Temporary homes, in-memory credentials, no network monitoring, no accounts. macOS 27.2, Apple silicon, Debug.

| Case | Result |
|---|---|
| New home | Opens |
| Random bytes as the database, with a `-wal` file | Alert, Start with a New Database, second launch opens the window. Old files kept in a 0700 folder |
| Database cut off after 20,000 bytes | The same |
| The demo's database damaged | The same, and the text says the owner's own data is not affected |
| Schema version 999 (a newer MergeCue) | "This version of MergeCue is too old for your data", Quit only. Version 999 still in the file afterwards |
| Data folder set to read-only | MergeCue sets its own folder's permissions back and opens |
| Disk full (a small disk image) | Said "Database error 13" or, with no space at all, "Database error 14". Both now say there's no free space; the second was run again after the fix |
| 80 KB overwritten with random bytes in the middle of the file | **Opens without a word** (K1) |

## Open

- **K1.** Damage away from the start of the file isn't noticed at launch. In this run the inbox was simply empty; with real
  data, some of it could be missing. Settings › Data › Reset Local Data… recovers. A `PRAGMA quick_check` at launch would
  find it, but its cost on a large database has to be measured first. After launch.
- **K2.** After starting over, tokens of accounts that are never connected again stay in the Keychain, because the list of
  accounts was in the damaged database. After launch.

## Not checked

The alert's look (macOS draws it; only its text and buttons were read), a signed release build, a database with real
accounts in it, and Show in Finder.
