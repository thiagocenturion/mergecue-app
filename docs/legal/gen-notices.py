#!/usr/bin/env python3
"""Writes docs/legal/THIRD-PARTY-NOTICES.txt from the license files SwiftPM checked out.

Run from the repository root after `swift build` (so .build/checkouts exists):

    python3 -I docs/legal/gen-notices.py

Only the packages linked into the shipped binaries are listed (the MCP product's dependencies). swift-nio,
swift-atomics and swift-collections are resolved by SwiftPM but not linked (they serve the SDK's conformance
executables and EventSource's optional AsyncHTTPClient trait); re-check with `nm` if Package.resolved changes.
Keep mergecue-web/site/legal/acknowledgements.html in step with this list.
"""
import pathlib
import sys

ROOT = pathlib.Path(__file__).resolve().parents[2]
CHECKOUTS = ROOT / ".build" / "checkouts"
OUT = ROOT / "docs" / "legal" / "THIRD-PARTY-NOTICES.txt"

# (name, version, source, license summary, files to include verbatim)
COMPONENTS = [
    ("MCP Swift SDK", "0.12.1", "https://github.com/modelcontextprotocol/swift-sdk",
     "Apache-2.0 and MIT (license transition)", ["swift-sdk/LICENSE"]),
    ("Swift System", "1.8.1", "https://github.com/apple/swift-system",
     "Apache-2.0 with Runtime Library Exception", ["swift-system/LICENSE.txt"]),
    ("SwiftLog", "1.15.1", "https://github.com/apple/swift-log",
     "Apache-2.0", ["swift-log/NOTICE.txt", "swift-log/LICENSE.txt"]),
    ("EventSource", "1.5.1", "https://github.com/mattt/eventsource",
     "MIT", ["eventsource/LICENSE.md"]),
]

SIMPLE_ICONS = """Simple Icons 16.33.0 (vector path data of the GitHub, GitLab, Bitbucket, Claude and OpenAI marks)
https://simpleicons.org
CC0-1.0 (public domain dedication). The marks themselves belong to their owners and are used only to
identify the services MergeCue works with."""


def main() -> int:
    if not CHECKOUTS.is_dir():
        print("Run `swift build` first: .build/checkouts is missing.", file=sys.stderr)
        return 1
    rule = "=" * 78
    parts = [
        "MergeCue: third-party notices",
        "",
        "MergeCue includes the open-source software listed below. Each component is licensed under its own",
        "license, reproduced in full. Nothing in the MergeCue license agreement limits your rights under them.",
        "",
    ]
    for name, version, source, summary, files in COMPONENTS:
        parts += [rule, f"{name} {version}", source, f"License: {summary}", rule, ""]
        for rel in files:
            # Verbatim: license texts are reproduced exactly as distributed.
            parts += [(CHECKOUTS / rel).read_text(encoding="utf-8").strip("\n"), ""]
    parts += [rule, SIMPLE_ICONS, rule, ""]
    OUT.write_text("\n".join(parts), encoding="utf-8")
    print(f"Wrote {OUT.relative_to(ROOT)}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
