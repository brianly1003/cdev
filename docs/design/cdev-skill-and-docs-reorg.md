# Design — `cdev` Skill, Known-Issues Register, and Docs Reorganization

**Date:** 2026-08-19
**Status:** approved design, awaiting implementation plan
**Scope:** three sequenced phases in one spec

---

## Problem

Three related gaps, in dependency order:

1. **Docs are unmaintainable.** 68 markdown files, ~41k lines, against 86k lines of Go. Four
   different categories (engineering, vendored third-party CLI docs, business strategy,
   overlapping API specs) share one tree. Some content is stale by verified fact.
2. **Known issues have no home.** A June 2026 code review found 12 issues; the file is
   **untracked** and would vanish on clone. `docs/issues/CONCURRENCY-GUIDE.md` holds one more
   in narrative form. Nothing checks either before work starts.
3. **No cdev-specific engineering discipline.** ~70 generic `ck:*` skills exist
   (`ck:plan`, `ck:test`, `ck:code-review`, `ck:debug`, `ck:git`, `ck:docs`) and
   `ck:backend-development` covers Go generically. None encode this repo's topology, its
   concurrency discipline, or its build gates.

## Environment constraints (verified 2026-08-19)

These shaped every placement decision and must not be re-litigated without re-verification.

| Constraint | Verification |
|---|---|
| `.claude/` is entirely untracked | `git ls-files .claude` → 0 files. Global gitignore (`~/.gitignore_global:55`) excludes `.claude`. |
| `CLAUDE.md` is untracked | Listed in this repo's `.gitignore`. |
| `AGENTS.md` **is** tracked | Only agent-instruction file that survives a clone. |
| `docs/` is tracked | `docs/issues/CONCURRENCY-GUIDE.md` confirmed tracked. |
| Repo-level gitignore negation **does** override the global ignore | Tested in a scratch repo with `core.excludesFile` set; requires the stepwise re-include pattern. |

Consequence: anything that must survive a clone lives in `docs/` or under an explicitly
un-ignored `.claude/skills/cdev/`.

## Measured baseline (2026-08-19, against HEAD `8a8a4d1`)

146 non-test, non-generated Go source files at this baseline commit (now 147 as of
2026-08-19 — `internal/adapters/claude/stream_scanner.go` was added afterward by the
CDEV-003 fix; see `references/go-standards.md` rule 9 for the current count and method).
Every June review finding was re-verified as still open.

| Metric | Value | Relevance |
|---|---:|---|
| `Lock()`/`RLock()` calls | 440 | |
| …using `defer` to unlock | 270 | **170 manual unlocks** — same defect family as the ABBA deadlock already fixed |
| Goroutine launches (`go f()`) | 79 | |
| `errgroup` / semaphore usage | 0 / 3 | Unbounded fan-out is systemic, not one site |
| Non-test source files > 500 LOC | 34 | Stated <200 LOC rule is unenforceable |
| Largest file | 3,648 LOC | 18× the stated rule |
| `context.Background()` in non-test code | 33 | Cancellation does not propagate |
| `time.Sleep()` in production paths | 15 | Review flagged one; there are 15 |
| `fmt.Errorf` using `%w` | 181 / 411 (44.0%) | **Not a defect** — the other 230 are leaf errors with nothing to wrap; every call with an error to wrap already uses `%w` (181/181) |
| Capitalized error strings | 13 | Violates Go convention |
| `errorlint`-verified comparison/assertion sites | 35 | 25 `err ==`/`!=`, 10 type assertions — should use `errors.Is`/`errors.As` |
| Sentinel `Err*` vars / custom error types | 47 / 5 | Vocabulary exists; comparison/assertion discipline is the gap, not wrapping |
| Lines with `interface{}`/`any` | 796 (comment-stripped; 804 `interface{}` + 13 `any` occurrences, same method — see `references/go-standards.md` rule 7) | |
| gofmt-unclean files | 29 | Project's own pre-commit rule not enforced |
| `golangci-lint` | **v1.64.8 installed** (`~/go/bin`); `make lint` exits 0 clean | Gate works today; `which` misses it, only the Makefile's GOPATH fallback finds it |
| Coverage threshold (`.testcoverage.yml`) | 5% | Effectively no gate |
| Files with tests | 67 / 147 (46%) — 80 untested (54%, over half); 82 untested under strict same-basename pairing before the 2-file platform-suffix allowance — see `references/go-standards.md` rule 9 | |

**Architecture verdict (unchanged from June):** the hexagonal core is genuinely clean.
`internal/domain` imports zero infrastructure; ports are properly defined; the event hub
fan-out is a clean seam. All problems are in the adapter/server layers.

---

## Phase 1 — Docs reorganization

### Method (binding)

Every deletion is verified against the code before it happens. No file is deleted on a
filename skim. Anything ambiguous stays and is filed in the register instead.

### Actions

**Delete — vendored upstream CLI docs (8 files, ~4,800 lines).**
`docs/guides/gemini-cli/**` (6 files, 4,032 lines), `docs/guides/codex/COMMAND-LINE-OPTIONS.md`
(617), `docs/guides/claude-code/CLAUDE-CLI.md` (151). These are copies of third-party
documentation, untouched since Dec 2025. `docs-seeker`/context7 fetches current versions on
demand; a stale snapshot is worse than none.

**Move — business/strategy content to `docs/strategy/` (5 files, ~2,000 lines).**
`architecture/ACQUISITION-READY-ARCHITECTURE.md`, `planning/POSITIONING-GTM-SOLO-DEV.md`,
`planning/MARKET-READINESS-EXECUTION-PLAN-2026.md`,
`planning/AUTO-CLAUDE-COMPARISON-SUMMARY.md`,
`planning/READINESS-ROADMAP-SOURCE-OF-TRUTH.md`. Retained, quarantined out of the
engineering tree.

**Audit and report — overlapping API specs (4 files, 6,884 lines).**
`api/API-REFERENCE.md` (2,444), `api/UNIFIED-API-SPEC.md` (1,787), `api/PROTOCOL.md` (1,560),
`api/ELEMENTS-API.md` (1,093). Swagger/OpenRPC are generated from code and cannot drift;
hand-written duplicates can. **Phase 1 produces an overlap report only.** The merge itself
requires explicit sign-off, because these documents are the iOS app's integration contract.

**Fix — stale-by-verified-fact.**
- `AGENTS.md` documents `frontend/` npm commands and Wails build wiring. `frontend/` was
  deleted in commit `aa1793c`. Highest priority: it is the only agent-instruction file that
  survives a clone.
- `wails.json` is orphaned at repo root (frontend gone). Confirm before removing.
- Two planning docs still reference `frontend/`.
- Two dead links in files being kept: `docs/README.md` → `./guides/CLAUDE-CLI.md`, and `docs/api/PROTOCOL.md` → `./ARCHITECTURE.md` (file lives in `docs/architecture/`). A further 41 dead links exist inside the vendored docs and are removed by their deletion
(re-measured by running `scripts/check-docs-links.sh` against the pre-deletion tree, commit
`0ffb782~1`: 56 dead links total, 41 confined to `docs/guides/gemini-cli/**`,
`docs/guides/codex/COMMAND-LINE-OPTIONS.md`, and `docs/guides/claude-code/CLAUDE-CLI.md`).
- `docs/.cdev/` is an empty stray directory — remove.
- `docs/samples/` contains a tracked file despite being gitignored — resolve intent.
  **Resolved:** the file now lives at `docs/api/samples/openrpc-discover.json`;
  `docs/samples/` itself is fully untracked (`git ls-files docs/samples/` returns nothing).

**Preserve.** `docs/README.md` is a genuinely maintained index (last updated Mar 2026).
Regenerate its links; do not replace the document.

### Target structure

```
docs/
  README.md            index, regenerated, no dead links
  architecture/        engineering only
  api/                 consolidated; generated artifacts authoritative
  design/              per-feature design docs (this file)
  guides/              cdev's own guides only
  mobile/              iOS integration
  security/
  testing/
  issues/              known-issues.md          <- Phase 2
  strategy/            business/GTM, quarantined
  development/         go-standards.md, codebase-topology.md, go-concurrency.md  <- Phase 3
```

### Success criteria

- 68 → 59 files (8 vendored deleted in Phase 1, 1 review doc in Phase 2); ~41k → ~36k lines. Moves do not reduce the count; the API consolidation that would is deferred.
- Zero dead links repo-wide under `docs/` (`scripts/check-docs-links.sh` exits 0)
- `AGENTS.md` contains no reference to deleted subsystems
- API overlap report produced; no API doc merged without sign-off
- Every deletion has a recorded code-level justification

---

## Phase 2 — Known-issues register

### Location and format

`docs/issues/known-issues.md` — tracked, greppable, reviewable in PRs.

An index table plus one detail section per issue:

```markdown
| ID | Sev | Status | Area | Title |
|----|-----|--------|------|-------|
| CDEV-001 | HIGH | open | app | Unbounded goroutine fan-out per file-change |

## CDEV-001 — Unbounded goroutine fan-out per file-change
- **Severity:** HIGH
- **Status:** open
- **Location:** `internal/app/app.go:194,203`
- **Touches:** `internal/app/**`, `internal/adapters/git/**`
- **Verified:** 2026-08-19 (re-confirmed against HEAD)
- **Symptom:** burst of file changes → N concurrent `git` subprocesses → `index.lock` contention
- **Fix:** bounded worker pool + single-flight
- **Blocks:** none
```

**`Touches:` is the load-bearing field.** It is the mechanism for "check known issues before
a task": the skill greps the register for the paths about to be modified. Without it, the
check degrades into reading every issue on every task.

### Severity, defined by consequence

| Sev | Means |
|---|---|
| HIGH | Can hang, crash, corrupt, or lose data in normal operation |
| MED | Wrong behavior under load or edge conditions; or architectural debt actively slowing work |
| LOW | Hygiene, consistency, ergonomics |

### Status lifecycle

`open` → `verified` (re-confirmed against HEAD) → `in-progress` → `fixed` (with commit SHA)
→ moved to a **Closed** section.

Plus `not-an-issue`: findings investigated and correctly rejected. The June review contains
two (the `tracker.go` lockless reads, the PTY closed-`ptmx` write). Recording them with their
reasoning prevents re-litigating them at every audit.

### Issue classes

The register holds both **specific defects** (closeable: `app.go:194`) and **systemic
classes** (not closeable — carry a target instead). Classes use the form:
*"all new code complies; existing reduced opportunistically; count tracked."*

### Seed content (20 entries)

- **12 from the June 2026 review**, all re-verified open against HEAD: unbounded fan-out;
  god objects; 10MB scanner buffer hang; SIGTERM undercut by context-cancel SIGKILL;
  session-ID data race; sessioncache lost-update; `DiffAll` 2×N subprocesses; rename
  coalescing drops events; hub subscribers lack internal synchronization; HTTP/RPC git
  duplication; inconsistent error wrapping; lint gate not enforced.
- **2 as `not-an-issue`**, with reasoning.
- **1 as `fixed`** — the ABBA deadlock from `CONCURRENCY-GUIDE.md`, with its lock-ordering
  lesson retained.
- **5 new systemic classes** from the 2026-08-19 measurements: non-deferred unlocks
  (170/440); unbounded goroutine launches as a class (79 launches, 0 `errgroup`);
  `context.Background()` in non-test code (33); `time.Sleep` for synchronization (15);
  coverage gate set to 5% while half of files are untested.

### Source-document resolution

- `docs/code-review-260610-concurrency-architecture.md` (untracked) → findings become the
  seed, then the file is deleted. Keeping both creates two truths.
- `docs/issues/CONCURRENCY-GUIDE.md` splits: the issue → register as `fixed`; the
  lock-ordering **patterns** → `docs/development/go-concurrency.md`, referenced by Phase 3.

### Success criteria

- Register exists, tracked, 20 seeded entries
- Every seeded issue has `Location`, `Touches`, `Verified`, and a proposed fix
- No content lost from either source document
- Both source documents resolved (deleted or split), leaving one source of truth

---

## Phase 3 — The `cdev` skill

### Storage

`.claude/skills/cdev/`, un-ignored by appending to the repo `.gitignore`:

```gitignore
# Track only the project-owned cdev skill
!.claude/
.claude/*
!.claude/skills/
.claude/skills/*
!.claude/skills/cdev/
```

Verified working against a global `.claude` ignore. Other local skills, `.claude/rules/`, and
settings remain ignored.

### Structure

```
.claude/skills/cdev/
  SKILL.md                    ~120 lines — gates + delegation only
  references/
    codebase-topology.md      package map, layer rules, the 34 oversized files
    issue-protocol.md         register read/write rules
    go-standards.md           cdev's Go rules
```

Deliberately thin. Planning, testing, review, debugging, and commits are delegated to the
existing `ck:*` skills; duplicating them would create two sources of truth per concern.

### Gates

| Gate | When | What |
|---|---|---|
| **0. Register check** | Before any code | Grep `docs/issues/known-issues.md` for in-scope packages via `Touches:`. On overlap, state it and choose: fix, work around, or defer. Never modify a known-broken path silently. |
| **1. Topology placement** | Before writing | Locate the change on the layer map. Enforce the invariant that currently holds: `internal/domain/**` imports zero infrastructure. |
| **2. Standards** | While writing | Apply `references/go-standards.md`. |
| **3. Verify** | Before claiming done | `make fmt && make build && make lint && make test-race`. Report actual output; never claim a passing gate that did not run. |
| **4. Register update** | After | Close what was fixed (with SHA). File newly discovered issues. |

### Delegation map

| Need | Skill |
|---|---|
| Planning / phases | `ck:plan` |
| Tests, coverage | `ck:test` |
| Code review | `ck:code-review` |
| Debugging, root cause | `ck:debug` |
| Commits, PRs | `ck:git` |
| Docs updates | `ck:docs` |

### `go-standards.md` — ordered by measured defect frequency

Sourced from Effective Go, Go Code Review Comments, and the Google and Uber Go style guides;
**ordered and weighted by what this codebase actually gets wrong.**

1. **Lock discipline.** `defer` the unlock unless you can name why not. Document lock order in
   the type comment and always acquire in that order. Never call into another lock-taking
   component while holding a lock. *(170/440 non-deferred; one ABBA deadlock already
   survived.)*
2. **Bounded concurrency.** No bare `go f()` in a request or event path. Use
   `errgroup.WithContext` + `SetLimit`, or a semaphore. Every goroutine has a named owner and
   a stop condition. *(79 launches, 0 `errgroup`.)*
3. **Errors.** Always wrap with `%w` (already 100% compliant where an error is actually being
   wrapped). Use `errors.Is`/`errors.As`, not `==`/`!=`/type-assertion, on an error. Lowercase,
   no trailing punctuation. Sentinels for expected conditions; typed errors when structured
   data is needed. *(13 capitalized strings; 35 `errorlint`-verified comparison/assertion
   sites — see [CDEV-011].)*
4. **Context.** `ctx context.Context` as the first parameter; `context.Background()` only in
   `main` and tests. *(33 in non-test code.)*
5. **Size ratchet.** See below. *(34 files > 500 LOC.)*
6. **Naming.** Short receivers; no stutter (`session.Manager`, not `session.SessionManager`);
   no `util`/`common`/`helper` packages; `MixedCaps` not underscores.
7. **Interfaces.** Defined by the consumer, kept small. `any` requires a comment justifying
   it. *(796 lines, comment-stripped method — see `references/go-standards.md` rule 7.)*
8. **Determinism.** No `time.Sleep` for synchronization — use channels, `sync.Cond`, or
   polling with a timeout. *(15 in production paths.)*
9. **Testing.** Table-driven; `-race` in CI; concurrent paths get a stress test.
   *(80/147 files untested, 54% — over half.)*

Each rule carries a **smell → prevention** pair so the reference is usable as a review
checklist, not just prose.

### Decision: the <200 LOC rule is replaced by a ratchet

`.claude/rules/development-rules.md` mandates <200-line files. 34 files exceed 500; the
largest is 3,648 (18×). A rule violated everywhere trains readers to ignore it. Replacement:

- **New files:** 200 target, 400 hard ceiling.
- **Existing files > 400 LOC:** may not grow within a change.

This is measurable, enforceable, and makes the god objects shrink monotonically without
demanding a 3,648-line rewrite before any feature can ship. It does not weaken the intent; it
makes the intent achievable.

### Decision: standards are encoded as lint rules where possible

Prose standards drift; lint rules do not. `.golangci.yml` currently enables six linters
(`errcheck`, `gosimple`, `govet`, `ineffassign`, `staticcheck`, `unused`) — **none** of which
catch the top defects above. Adding at minimum `errorlint` (catches non-`%w` wrapping) and
`contextcheck` (catches `context.Background()` misuse), plus `bodyclose` and `gocritic`,
converts register issue #11 from unenforced prose into a failing gate.

Verified state (2026-08-19), correcting an earlier assumption in this spec:
golangci-lint **v1.64.8 is installed** at `~/go/bin/golangci-lint`, the v1 config is valid,
and `make lint` exits 0 clean. `which golangci-lint` fails — only the Makefile's
`go env GOPATH` fallback resolves it — which is why the gate was initially believed dead.
All four linters below (`errorlint`, `contextcheck`, `bodyclose`, `gocritic`) are available
in v1.64.8, so **no v2 migration is required.**

The real, narrower defect: the Makefile's install hint says `@latest`, which today yields
golangci-lint 2.x. v2 rejects this repo's v1-schema config and its enabled `gosimple`
(merged into `staticcheck`), so a new contributor following the documented setup gets a
broken lint gate. The installed version is also unpinned and undocumented.

Expected consequence: enabling these linters will surface a large number of pre-existing
failures across the codebase. This is accepted and in scope. The failures are triaged into the
register as classes rather than fixed in one sweep; the gate is enabled only once the
codebase passes or the remaining failures are explicitly excluded with recorded reasons.

### Success criteria

- `.claude/skills/cdev/` tracked and loadable; `/cdev` invokes it
- Other local skills and `.claude/rules/` remain untracked
- SKILL.md ≤ ~150 lines, delegating rather than duplicating `ck:*` skills
- `go-standards.md` rules each cite the measured defect motivating them
- golangci-lint version pinned and documented; install hint cannot yield an incompatible v2; `make lint` still green (or with recorded exclusions)
- A trial task exercises all five gates end to end

---

## Risks

| Risk | Mitigation |
|---|---|
| Deleting a doc that was still authoritative | Every deletion verified against code; ambiguous files retained and filed in the register |
| API doc consolidation breaks the iOS integration contract | Phase 1 produces an overlap report only; merge requires explicit sign-off |
| Lint upgrade produces an unpassable wall of failures | Triage into register classes; enable the gate only when green or explicitly excluded |
| Skill duplicates `ck:*` skills and drifts | Thin-orchestrator constraint; SKILL.md line budget |
| Register rots like the previous review doc did | Gates 0 and 4 make reading and writing it part of every task |
| `.gitignore` negation accidentally tracks all of `.claude/` | Pattern tested; verify with `git status` and `git check-ignore` after applying |

## Sequencing

Phase 1 → Phase 2 → Phase 3. Phase 1 establishes the paths Phases 2 and 3 reference. Phase 2
seeds the register that Phase 3's Gate 0 reads.

## Unresolved questions

1. **API doc consolidation** — deferred by design. Requires reading all 6,884 lines to
   determine true overlap before any merge; needs sign-off.
2. **`wails.json`** — orphaned now that `frontend/` is deleted, but confirm no build path
   still consumes it before removing.
3. ~~**`docs/samples/`**~~ — resolved on this branch: `git ls-files docs/samples/` returns
   nothing (fully untracked, as the gitignore intends), and the one file previously in
   question now lives at `docs/api/samples/openrpc-discover.json`, outside the ignored path.
4. **Gemini support status** — RPC methods and spawner reference Gemini, but
   `internal/adapters/` has no Gemini adapter. Half-built. Affects whether Gemini docs are
   stale or aspirational; the vendored *upstream* CLI docs are being deleted regardless.
5. **Coverage threshold** — 5% is effectively no gate. Raising it is filed as a register
   issue; the target value is not decided here.
6. Two carried over from the June review: is `sessioncache.Start()`/`Stop()` ever called
   concurrently in practice? Does any caller rely on `Stop()` killing the process
   synchronously?
