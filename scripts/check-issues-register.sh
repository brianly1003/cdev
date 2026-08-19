#!/usr/bin/env bash
# Validate docs/issues/known-issues.md: index table and detail sections agree,
# IDs are unique, and every detail section carries the required fields.
# Portable to macOS bash 3.2 (no mapfile/readarray).
set -uo pipefail
REG="${1:-docs/issues/known-issues.md}"
FIELDS="Severity Status Location Touches Verified Fix"
fail=0

[ -f "$REG" ] || { echo "MISSING: $REG"; exit 1; }

tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
grep -oE '^\| CDEV-[0-9]{3} \|' "$REG" | grep -oE 'CDEV-[0-9]{3}' | sort > "$tmp/idx"
grep -oE '^## CDEV-[0-9]{3}'     "$REG" | grep -oE 'CDEV-[0-9]{3}' | sort > "$tmp/det"

if ! diff -q "$tmp/idx" "$tmp/det" >/dev/null 2>&1; then
  echo "MISMATCH index table vs detail sections:"
  echo "  in index only:  $(comm -23 "$tmp/idx" "$tmp/det" | tr '\n' ' ')"
  echo "  in detail only: $(comm -13 "$tmp/idx" "$tmp/det" | tr '\n' ' ')"
  fail=1
fi

dupes=$(uniq -d "$tmp/det" | tr '\n' ' ')
[ -n "${dupes// /}" ] && { echo "DUPLICATE IDs: $dupes"; fail=1; }

while IFS= read -r id; do
  [ -z "$id" ] && continue
  body=$(awk -v id="$id" '$0 ~ "^## "id" " {f=1;next} f && /^## / {exit} f' "$REG")
  for k in $FIELDS; do
    printf '%s\n' "$body" | grep -qE "^- \*\*$k:\*\*" \
      || { echo "$id: missing required field '$k'"; fail=1; }
  done
done < "$tmp/det"

if [ "$fail" -eq 0 ]; then
  echo "OK: register valid ($(wc -l < "$tmp/det" | tr -d ' ') issues)"
fi
exit "$fail"
