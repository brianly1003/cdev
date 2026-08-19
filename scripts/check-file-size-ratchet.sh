#!/usr/bin/env bash
# Enforce the cdev file-size ratchet:
#   - a new Go file must be at or under the 400 LOC ceiling
#   - a Go file already over 400 LOC may not gain lines
# Compares the working tree against HEAD. Covers untracked files too.
set -uo pipefail
CEIL=400
viol=$(
  { git diff --name-only HEAD -- '*.go'
    git ls-files --others --exclude-standard -- '*.go'
  } | sort -u | while IFS= read -r f; do
    [ -f "$f" ] || continue
    before=$(git show "HEAD:$f" 2>/dev/null | wc -l | tr -d ' ')
    after=$(wc -l < "$f" | tr -d ' ')
    before=${before:-0}
    if [ "$before" -eq 0 ] && [ "$after" -gt "$CEIL" ]; then
      printf 'NEW FILE over ceiling: %s (%s LOC > %s)\n' "$f" "$after" "$CEIL"
    elif [ "$before" -gt "$CEIL" ] && [ "$after" -gt "$before" ]; then
      printf 'RATCHET: %s grew %s -> %s (files over %s LOC may not grow)\n' \
        "$f" "$before" "$after" "$CEIL"
    fi
  done
)
if [ -n "$viol" ]; then printf '%s\n' "$viol"; exit 1; fi
echo "OK: file-size ratchet respected"
