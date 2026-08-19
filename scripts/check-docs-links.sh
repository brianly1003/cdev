#!/usr/bin/env bash
# Verify every relative markdown link under docs/ resolves to an existing path.
set -uo pipefail
dead=$(
  find docs -name '*.md' -print0 | while IFS= read -r -d '' src; do
    dir=$(dirname "$src")
    grep -oE '\]\([^)]+\)' "$src" 2>/dev/null \
      | sed -E 's/^\]\(//; s/\)$//; s/#.*$//' \
      | grep -vE '^(https?://|mailto:|$)' \
      | while IFS= read -r t; do
          [ -n "$t" ] && [ ! -e "$dir/$t" ] && printf '%s -> %s\n' "$src" "$t"
        done
  done
)
if [ -n "$dead" ]; then
  printf 'DEAD LINKS (%s):\n%s\n' "$(printf '%s\n' "$dead" | wc -l | tr -d ' ')" "$dead"
  exit 1
fi
echo "OK: all relative links under docs/ resolve"
