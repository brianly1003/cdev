---
name: cdev
description: "Implement features in the cdev Go codebase. Checks the known-issues register before work, enforces cdev's Go standards and hexagonal layering, verifies build/lint/race gates, and files new issues after. Use for any code change in this repo."
argument-hint: "[task description]"
version: 1.0.0
---

# cdev Implementation Skill

Project-specific gates for the cdev Go daemon. **Owns only what is unique to this repo.**
Planning, testing, review, debugging, and commits are delegated — do not duplicate them here.

## Delegation

| Need | Skill |
|------|-------|
| Planning, phases, roadmaps | `ck:plan` |
| Running tests, coverage | `ck:test` |
| Code review | `ck:code-review` |
| Debugging, root cause | `ck:debug` |
| Commits, PRs | `ck:git` |
| Docs updates | `ck:docs` |

## Gate 0 — Check the register (before any code)

Read `docs/issues/known-issues.md`. Match the paths you are about to modify against each open
issue's `Touches:` field. See `references/issue-protocol.md`.

On overlap, state which you chose: **fix**, **work around** (say how), or **defer** (say why).
Never modify a known-broken path silently.

## Gate 1 — Place the change

Locate the work on the layer map in `references/codebase-topology.md`. Enforce the invariant:
`internal/domain/**` imports zero infrastructure.

```bash
deps=$(go list -deps ./internal/domain/... 2>&1) || { echo "CHECK DID NOT RUN: go list failed:"; echo "$deps"; exit 1; }
echo "$deps" | grep -E 'zerolog|gorilla|fsnotify|mattn|spf13|tint' \
  && echo "INVARIANT BROKEN" || echo "OK"
```

(A bare `go list ... | grep ... || echo OK` is a false-pass trap: if `go list` fails on a
broken build, `grep` sees empty input, exits 1, and the `||` prints "OK" for a check that
never ran. Capture `go list`'s own exit status first.)

## Gate 2 — Apply the standards

Follow `references/go-standards.md`. The top four, by measured defect frequency here:

1. `defer` the unlock; document and respect lock order
2. No unbounded `go f()` — `errgroup.SetLimit` or a semaphore
3. Wrap errors with `%w`; lowercase error strings
4. Thread `ctx`; no `context.Background()` outside `main`/tests

## Gate 3 — Verify

Run all five. Report real output. **Never claim a gate that did not run.**

```bash
make fmt && make build && make lint && make test-race
scripts/check-file-size-ratchet.sh
```

If the ratchet fails immediately after `make fmt`, that can be the known transient
interaction in `references/go-standards.md` rule 5 (gofmt growing an already-over-ceiling
file) — commit the `fmt` output and re-run before treating it as a new regression.

`make lint` passes clean today (golangci-lint v1.64.8 via the Makefile's GOPATH fallback). If
it fails, that is a regression — report it, do not skip the gate silently.

## Gate 4 — Update the register

Close what you fixed (`Status: fixed` + commit SHA, move under `## Closed`). File what you
found. Then:

```bash
scripts/check-issues-register.sh
```

## Constraints

- Do not commit or push unless explicitly asked (`AGENTS.md`).
- No markdown outside `docs/` and `plans/`.
- New Go files: 200 LOC target, 400 ceiling. Files over 400 LOC may not grow.
- YAGNI, KISS, DRY.
