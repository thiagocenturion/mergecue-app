#!/usr/bin/env bash
# Keeps built apps and large files out of git: git stores every version forever, so each one makes every clone bigger.
# Run by .githooks/pre-commit (turn it on once per clone: git config core.hooksPath .githooks) and by CI.
#
# Fails for apps, disk images and archives, and for files over 3 MB that .large-files doesn't list.
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"
limit=$((3 * 1024 * 1024))
bad="$(git ls-files -s | awk -F'\t' '{split($1, a, " "); print a[2] " " $2}' \
    | git cat-file --batch-check='%(objectsize) %(rest)' \
    | awk -v limit="$limit" '
        BEGIN { while ((getline line < ".large-files") > 0) if (line !~ /^#/ && line != "") allowed[line] = 1 }
        { size = $1; path = $0; sub(/^[^ ]+ /, "", path) }
        path in allowed { next }
        path ~ /\.(app|dSYM|xcarchive)\// || path ~ /\.(dmg|zip|pkg|ipa|tar|gz)$/ { print "  " path " (a build or an archive)"; next }
        size + 0 > limit { printf "  %s (%.1f MB)\n", path, size / 1048576 }')"
[[ -z "$bad" ]] && exit 0
echo "error: these don't belong in git, which keeps every version of them forever:" >&2
echo "$bad" >&2
echo "Test builds go to the draft release (scripts/test-build.sh). If a file really belongs here, add its path to .large-files." >&2
exit 1
