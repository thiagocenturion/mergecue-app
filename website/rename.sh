#!/bin/sh
# Swap the product name (and optionally the site URL) across the website in one step.
#
#   ./rename.sh NewName                      # MergeCue -> NewName, mergecue -> newname
#   ./rename.sh NewName https://newname.app  # also replaces the https://example.com placeholder
#
# The brand name lives only as literal text in the HTML pages (home, press, legal, help), README.md, sitemap.xml and
# robots.txt; this script is the single place to change it. Review the result with `git diff website/` before
# committing.
set -eu

if [ $# -lt 1 ]; then
  echo "usage: $0 NewName [https://site-url]" >&2
  exit 64
fi

OLD="${OLD_NAME:-MergeCue}"
NEW="$1"
old_lower=$(printf '%s' "$OLD" | tr '[:upper:]' '[:lower:]')
new_lower=$(printf '%s' "$NEW" | tr '[:upper:]' '[:lower:]')
dir=$(cd "$(dirname "$0")" && pwd)

for f in "$dir/index.html" "$dir/404.html" "$dir/privacy.html" "$dir/README.md" "$dir"/legal/*.html "$dir"/press/*.html "$dir"/thanks/*.html "$dir"/help/*.html \
         "$dir/sitemap.xml" "$dir/robots.txt"; do
  [ -f "$f" ] || continue
  sed -i '' -e "s/$OLD/$NEW/g" -e "s/$old_lower/$new_lower/g" "$f"
  if [ $# -ge 2 ]; then
    url=$(printf '%s' "$2" | sed 's:/*$::')
    sed -i '' -e "s#https://example.com#$url#g" "$f"
  fi
done

echo "Renamed $OLD -> $NEW in index.html, 404.html, privacy.html, legal/*.html, press/*.html, help/*.html, README.md, sitemap.xml, robots.txt."
echo "Note: the app bundle path (/Applications/$NEW.app) and the mergecue-mcp command name in index.html"
echo "changed too; make sure they match the renamed app."
