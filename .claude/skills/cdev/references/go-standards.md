# cdev Go Standards

Nine rules, ordered by measured defect frequency **in this codebase**, not generic Go advice.
Sourced from Effective Go, Go Code Review Comments, and the Google/Uber Go style guides, but
ranked and evidenced against this repo. Numbers were re-measured 2026-08-19; re-run the
snippets below before trusting them further into the future.

```bash
src() { find internal cmd app.go main.go -name '*.go' ! -name '*_test.go' ! -path '*swagger*'; }
```

## 1. Lock discipline

*Evidence: 170 of 440 lock acquisitions do not defer the unlock ([CDEV-013]); this is what
made the [CDEV-020] ABBA deadlock possible.*

```bash
src | xargs grep -ohE '\.(Lock|RLock)\(\)' | wc -l                              # 440
src | xargs grep -ohE 'defer [a-zA-Z_.]*\.(Unlock|RUnlock)\(\)' | wc -l         # 270
```

- **Smell:** `mu.Lock()` with a manual `mu.Unlock()` and any `return`/`panic` between them.
- **Prevention:** `defer mu.Unlock()` immediately after `Lock()` unless you can name why not.
  Document lock order in the type's doc comment; always acquire in that order. Never call into
  another lock-taking component while holding a lock.
- See `docs/development/go-concurrency.md` for this codebase's lock-ordering patterns.

## 2. Bounded concurrency

*Evidence: ~79 bare `go` launches, 0 uses of `errgroup` ([CDEV-001], [CDEV-014]).*

```bash
src | xargs grep -oE '(^|[^A-Za-z0-9_.])go [a-zA-Z_]' | wc -l                   # ~79, hand-verify
src | xargs grep -l errgroup | wc -l                                            # 0
```

- **Smell:** bare `go f()` inside a request or event handler, especially fanning out per item
  in a loop (the [CDEV-001] file-change → N git subprocesses pattern).
- **Prevention:** `errgroup.WithContext` + `SetLimit(n)`, or a buffered-channel semaphore.
  Every goroutine has a named owner and a stop condition.

## 3. Error wrapping

*Evidence (re-measured 2026-08-19; corrects the register's 416 total to 411, and corrects an
earlier 2026-06 review's framing of the residual as a wrapping defect): 181 of 411 `fmt.Errorf`
calls use `%w`; the other 230 are leaf errors with no error operand to wrap (e.g.
`fmt.Errorf("path is not a directory")`) — every call that has an error to wrap already uses
`%w`, 181/181, 100%. The real, verified defects are 13 capitalized error strings and 35
`errorlint`-flagged sites (25 `err ==`/`!=` comparisons, 10 type assertions on error) that
should use `errors.Is`/`errors.As` ([CDEV-011]).*

```bash
echo "errorf total: $(src | xargs grep -c 'fmt.Errorf' | awk -F: '{s+=$2} END {print s}')"   # 411
echo "with %w:      $(src | xargs grep 'fmt.Errorf' | grep -c '%w')"                          # 181
# of the 230 without %w, none format an error-typed operand (verified via errorlint's
# wrapping check, which fires 0 times project-wide):
golangci-lint run 2>&1 | grep -c 'non-wrapping format verb'                                   # 0
```

- **Smell:** `fmt.Errorf("doing x: %v", err)`; `errors.New("Failed to ...")`; `err == io.EOF`
  or `err.(*T)` on an error that may be wrapped upstream.
- **Prevention:** `%w` always when wrapping an error (already 100% compliant where it
  applies — don't "fix" a leaf error by inventing something to wrap). `errors.Is`/`errors.As`
  instead of `==`/`!=`/type-assertion on an error. Lowercase, no trailing punctuation.
  Sentinel `Err*` vars for expected conditions (47 sentinel `Err*` declarations exist, 35 of
  them `= errors.New`); a typed error when callers need structured data.

## 4. Context propagation

*Evidence: 33 `context.Background()` calls outside `main`/tests ([CDEV-015]).*

```bash
src | xargs grep -c 'context.Background()' | awk -F: '{s+=$2} END {print s}'   # 33
```

- **Smell:** `context.Background()` outside `main`/tests; a function doing I/O with no `ctx`
  parameter; cancellation that cannot reach in-flight work at shutdown.
- **Prevention:** `ctx context.Context` as the first parameter, threaded through every call.
  Never store a context in a struct field.

## 5. File size ratchet

*Evidence: 34 non-test files over 500 LOC, largest 3,648 ([CDEV-002]). Full list in
`references/codebase-topology.md`.*

- **New files:** 200 LOC target, 400 hard ceiling.
- **Existing files over 400 LOC:** may not grow.
- Enforced by `scripts/check-file-size-ratchet.sh` (added Task 17).
- **Known interaction (Task 18):** the ratchet script compares the working tree against
  `HEAD`, so running `make fmt` on an already-over-ceiling file that gofmt happens to grow
  (e.g. by expanding an aligned comment block) will transiently fail the ratchet until that
  formatting change is committed. This is correct behavior, not a bug — commit the `fmt`
  output and the check passes again.

## 6. Naming

*Evidence (measured 2026-08-19): type stutter (`pkg.PkgThing` shape) — **0** instances, already
compliant (e.g. `internal/session/manager.go:55` is correctly `session.Manager`, not
`session.SessionManager`). Underscored non-test Go identifiers — **0**, already compliant.
Vague grab-bag package names (`util`/`common`/`helper`/`misc`/`shared`) — **1**:
`internal/server/common`.*

```bash
find internal -type d | grep -Ei '/(util|utils|common|helper|helpers|misc|shared)$'
# -> internal/server/common
find internal cmd -name '*.go' ! -name '*_test.go' | xargs grep -hoE '^func [a-z][a-zA-Z0-9]*_[a-zA-Z0-9_]+' | wc -l
# -> 0
```

- **Smell:** a new type or package that reintroduces stutter or underscores (none exist
  today — hold the line); adding anything to `internal/server/common`, the one existing
  grab-bag package, instead of naming it for what it actually provides.
- **Prevention:** keep doing what's already done — name the type for what it does, not what
  package it's already in; name packages for what they provide, never `util`/`common`/
  `helper`; `MixedCaps`; a consistent 1–2 character receiver across every method of a type.
  When touching `internal/server/common`, prefer moving its contents into a named package over
  adding to it.

## 7. Interfaces and untyped data

*Evidence (re-measured 2026-08-19, corrects the original brief's conflated "95"): counting
non-test, non-generated sources under `internal/`, `cmd/`, `app.go`, and `main.go` — **95
lines** contain `interface{}` or bare `any` (a line-count, not an occurrence-count), while the
raw occurrence totals are **807 of `interface{}`** and **70 of bare `any`**, almost entirely
`map[string]interface{}` in OpenRPC/JSON-RPC schema construction. `session_manager.go` alone
accounts for a large share of them. `internal/server/http/server.go` mixes both spellings
(`interface{}` and `any`) in the same file.*

```bash
for f in $(src); do sed -E 's#//.*$##' "$f" | grep -oE '\binterface\{\}'; done | wc -l    # 807 occurrences
for f in $(src); do sed -E 's#//.*$##' "$f" | grep -oE '\bany\b'; done | wc -l            # 70 occurrences (bare `any`, the type)
for f in $(src); do sed -E 's#//.*$##' "$f" | grep -cE '\binterface\{\}|\bany\b'; done \
  | paste -sd+ | bc                                                                       # 95 lines (sum of per-file matching-line counts)
```

- **Smell:** a large interface declared next to its single implementation; `map[string]any`
  or `map[string]interface{}` used where a typed struct would do; `any`/`interface{}` mixed
  within one file with no reason; either spelling used with no comment justifying it.
- **Prevention:** interfaces defined by the consumer and kept small — `internal/domain/ports`
  is the model to imitate. Prefer `any` (not `interface{}`) for new code as a stylistic
  minimum, but prefer a typed struct or `json.RawMessage` over either when the shape is
  actually known, which it usually is for RPC method params/results.

## 8. Determinism

*Evidence: 15 `time.Sleep` calls in production paths, including a hardcoded 4s sleep in the
PTY initial-prompt path ([CDEV-016]).*

```bash
src | xargs grep -c 'time.Sleep' | awk -F: '{s+=$2} END {print s}'   # 15
```

- **Smell:** `time.Sleep` used to wait for another goroutine, process, or event instead of
  synchronizing on it directly.
- **Prevention:** channels, `sync.Cond`, or polling with a timeout. Sleep is acceptable only
  in backoff/retry, and must be commented as such.

## 9. Testing

*Evidence: 5% total coverage threshold (`.testcoverage.yml`); ~80 of 146 non-test files have
no matching `_test.go` file — over half ([CDEV-017]; the register's own 73 figure is close but
methodology-sensitive to platform-suffixed files like `manager_windows.go`).*

```bash
find internal cmd app.go main.go -name '*.go' ! -name '*_test.go' ! -path '*swagger*' | wc -l   # 146
```

- **Smell:** a new concurrent code path with no test; a test asserting on wall-clock timing;
  a test that only exercises the happy path.
- **Prevention:** table-driven tests with named cases; `make test-race` for anything
  concurrent; `t.Parallel()` where safe; no sleeps in tests — see rule 8.

Register entries cited above (full detail in `docs/issues/known-issues.md`): [CDEV-001],
[CDEV-002], [CDEV-011], [CDEV-013], [CDEV-014], [CDEV-015], [CDEV-016], [CDEV-017],
[CDEV-020].
