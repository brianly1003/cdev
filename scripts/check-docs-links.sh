#!/usr/bin/env bash
# Verify every relative markdown link under docs/ resolves to an existing path.
set -uo pipefail

dead=$(
  find docs -name '*.md' -print0 | while IFS= read -r -d '' src; do
    dir=$(dirname "$src")

    # Remove fenced code blocks (``` and ~~~ fences may be indented).
    #
    # KNOWN LIMITATION, ACTIVE TODAY (not hypothetical): this toggles on/off
    # every ``` line, so a file with an odd number of ``` lines has its tail
    # silently treated as "inside a fence" and stripped from checking.
    # docs/api/UNIFIED-API-SPEC.md currently has an odd count (143 ``` lines),
    # so its one relative link (../mobile/LIVE-SESSION-INTEGRATION.md) is
    # stripped before this script ever looks at it. That link happens to
    # resolve today, so `check-docs-links.sh` reports 0 dead links — but it
    # is not actually gated; a future edit could break it silently. Fix the
    # fence count in that file (or a real markdown parser here) before
    # relying on this check for it.
    content=$(
      sed -E '
        /^[[:space:]]*```/,/^[[:space:]]*```/ {
          /^[[:space:]]*```/!d
        }
        /^[[:space:]]*~~~/,/^[[:space:]]*~~~/ {
          /^[[:space:]]*~~~/!d
        }
      ' "$src"
    )

    # Extract inline links: ](...)  and reference-style definitions: [label]: target
    # For inline: extract targets with sed to remove leading "](" and trailing ")"
    # For reference: extract targets after "[label]: "
    {
      # Inline links
      printf '%s\n' "$content" | grep -oE '\]\([^)]+\)' 2>/dev/null | \
        sed -E 's/^\]\(//; s/\)$//; s/#.*$//' | \
        sed -E 's/^[[:space:]]+//; s/[[:space:]]+(".*"|'"'"'.*'"'"'|(.*))$//; s/[[:space:]]+$//'

      # Reference-style definitions: [label]: target
      printf '%s\n' "$content" | grep -E '^\[.+\]:[[:space:]]*' 2>/dev/null | \
        sed -E 's/^\[.+\]:[[:space:]]*//; s/#.*$//; s/[[:space:]]+(".*"|'"'"'.*'"'"'|(.*))$//; s/[[:space:]]+$//'
    } | \
    grep -vE '^(https?://|mailto:|$)' | \
    while IFS= read -r t; do
      [ -n "$t" ] && [ ! -e "$dir/$t" ] && printf '%s -> %s\n' "$src" "$t"
    done
  done
)

if [ -n "$dead" ]; then
  printf 'DEAD LINKS (%s):\n%s\n' "$(printf '%s\n' "$dead" | wc -l | tr -d ' ')" "$dead"
  exit 1
fi
echo "OK: all relative links under docs/ resolve"
