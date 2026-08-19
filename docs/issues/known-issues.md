# cdev Known Issues

Tracked register of known defects and systemic issues. **Read this before starting work**:
match the paths you are about to modify against the `Touches:` field of each open issue.

Validated by `scripts/check-issues-register.sh`.

## Conventions

**ID:** `CDEV-NNN`, zero-padded, never reused.

**Severity**

| Sev | Means |
|-----|-------|
| HIGH | Can hang, crash, corrupt, or lose data in normal operation |
| MED | Wrong behavior under load or edge conditions; or architectural debt actively slowing work |
| LOW | Hygiene, consistency, ergonomics |

**Status:** `open` → `verified` (re-confirmed against HEAD) → `in-progress` →
`fixed` (with commit SHA). Plus `not-an-issue` for findings investigated and rejected —
kept so they are not re-reported.

**Class issues** are systemic counts, not single defects. They carry a target instead of a
closure: new code complies, existing code is reduced opportunistically, the count is tracked.

**Required fields** (one per line): `Severity`, `Status`, `Location`, `Touches`,
`Verified`, `Fix`.

## Index

| ID | Sev | Status | Area | Title |
|----|-----|--------|------|-------|

## Issues

## Closed
