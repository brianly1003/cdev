# cdev Known-Issues Protocol

`docs/issues/known-issues.md` is the register of known defects and systemic issues, validated
by `scripts/check-issues-register.sh`. This file is the read/write protocol around it — Gate 0
(read before work) and Gate 4 (write after work).

## Reading (Gate 0)

Before touching a package, find open issues that overlap the paths you are about to modify.
Every register entry has a `Touches:` field using globs for exactly this check.

```bash
# For each package you are about to touch, check the Touches: fields.
grep -n 'Touches:' docs/issues/known-issues.md | grep 'internal/adapters/claude'
```

Then read the full section for any hit — this awk one-liner prints exactly one `## CDEV-NNN`
section and stops at the next `## `:

```bash
awk '/^## CDEV-003 /{f=1} f&&/^## /&&!/^## CDEV-003 /{exit} f' docs/issues/known-issues.md
```

(Verified 2026-08-19: prints the CDEV-003 section and nothing else — swap the ID to read any
other entry.)

## Deciding

On overlap with an open issue, choose explicitly and say which in your work summary:

| Choice | Means |
|---|---|
| **Fix** | Resolve it as part of this task. |
| **Work around** | Leave it, but note explicitly how the new code avoids triggering it. |
| **Defer** | Leave it and state why (out of scope, needs its own task, etc.). |

Never modify a known-broken path silently — the register exists so the next task doesn't
re-discover the same bug from scratch.

## Writing (Gate 4)

After work, file anything newly found (or close what you fixed).

- **Next ID** = highest existing `CDEV-NNN` + 1. IDs are never reused, even for entries later
  marked `not-an-issue`.
- Add **both** the index table row and the full `## CDEV-NNN` detail section — the validator
  fails if they disagree.
- All six required fields, one per line, in the detail section: `Severity`, `Status`,
  `Location`, `Touches`, `Verified`, `Fix`.
- `Touches:` uses glob patterns (e.g. `internal/adapters/claude/**`) — this is the field every
  future Gate 0 check depends on. Get it right or the next task's read step misses your entry.

## Closing

1. Set `Status: fixed`.
2. Add the commit SHA to the `Fix` field.
3. Move the `## CDEV-NNN` section under `## Closed`.
4. Update the index row's `Status` column to match.

## Classes

Some entries are `CLASS` issues — systemic counts, not single defects (e.g. [CDEV-013]'s
170-of-440 non-deferred unlocks). They carry a `TARGET`, not a closure:

- Never mark a class `fixed`.
- Update its count when re-measured.
- Keep the `TARGET` wording — new code complies, existing code is reduced opportunistically.

## Validation

Run after every edit to the register:

```bash
scripts/check-issues-register.sh
```

Must exit 0. It checks: index table and detail sections agree on the ID set, no duplicate
IDs, and every detail section carries all six required fields.

## New-issue quality bar

A new entry needs a **reproducible symptom** and a **specific location** (file:line, not just
a package name). "Code could be cleaner" is not an issue.

If you investigated a suspected issue and concluded it isn't one, record it anyway — as
`not-an-issue` with the reasoning — so it doesn't get re-reported by the next pass. See
[CDEV-018] and [CDEV-019] as models: both explain what was suspected, what was actually found
in source, and why it's safe.
