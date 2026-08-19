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
| CDEV-001 | HIGH | open | app | Unbounded goroutine + git-subprocess fan-out per file-change |
| CDEV-002 | HIGH | open | architecture | God objects: 4 files over 2,000 LOC |
| CDEV-003 | MED | fixed | claude | 10MB scanner buffer can hang the process or truncate stream |
| CDEV-004 | MED | open | claude | Graceful SIGTERM undercut by context-cancel SIGKILL |
| CDEV-005 | MED | open | claude | Data race on session/workspace IDs during event publish |
| CDEV-006 | MED | open | sessioncache | Delete-vs-sync logical lost-update |
| CDEV-007 | MED | open | git | DiffAll spawns 2xN git subprocesses serially |
| CDEV-008 | MED | open | watcher | Rename coalescing drops events |
| CDEV-009 | MED | open | hub | Subscribers have no internal synchronization |
| CDEV-010 | MED | open | architecture | HTTP and RPC re-implement git operations |
| CDEV-011 | LOW | verified | project-wide | Capitalized error strings; errorlint-verified comparison/assertion sites |
| CDEV-012 | MED | fixed | tooling | gofmt backlog; lint setup broken for new contributors |
| CDEV-013 | MED | open | concurrency | CLASS: 170 of 440 lock acquisitions do not defer the unlock |
| CDEV-014 | MED | open | concurrency | CLASS: 79 goroutine launches, zero bounded fan-out |
| CDEV-015 | MED | verified | project-wide | CLASS: 33 context.Background() root calls; contextcheck flags 65 call-chain sites |
| CDEV-016 | LOW | open | project-wide | CLASS: 15 time.Sleep calls used for synchronization |
| CDEV-017 | MED | open | testing | CLASS: coverage gate set to 5%, over half of files untested |
| CDEV-018 | — | not-an-issue | git | Lockless isRepo/repoRoot reads in tracker.go |
| CDEV-019 | — | not-an-issue | claude | PTY goroutine writing to a closed ptmx |
| CDEV-020 | HIGH | fixed | session | ABBA deadlock in session manager |
| CDEV-021 | — | not-an-issue | security | Request body permission bypass (refuted) |
| CDEV-022 | MED | open | security | lazyadmin origin bypasses SSRF loopback block |
| CDEV-023 | MED | open | security | SSRF checks are prefix-based and ignore redirects |
| CDEV-024 | MED | open | security | Tunnel traffic may reach the /api/hooks/ auth exemption |
| CDEV-025 | HIGH | open | api-docs | UNIFIED-API-SPEC documents agent events that no code emits |
| CDEV-026 | MED | open | api-docs | API docs claim unimplemented features are shipped; OpenRPC sample stale |
| CDEV-027 | LOW | verified | project-wide | CLASS: gocritic — 31 findings, ifElseChain dominates (17/31) |

## Issues

## CDEV-001 — Unbounded goroutine + git-subprocess fan-out per file-change
- **Severity:** HIGH
- **Status:** open
- **Location:** `internal/app/app.go:194,203`
- **Touches:** `internal/app/**`, `internal/adapters/git/**`, `internal/adapters/watcher/**`
- **Verified:** 2026-08-19
- **Symptom:** every file-change event spawns an unbounded `go handleFileChangeForGitDiff` / `go handleFileChangeForRepoIndex`. A burst (branch switch, build output) fans out to N concurrent `git` subprocesses on one repo, causing a process storm and `index.lock` contention.
- **Fix:** route through a bounded worker pool or semaphore, plus single-flight per repo.
- **Related:** [CDEV-014] is the same defect as a class.
- **Blocks:** none

## CDEV-002 — God objects: 4 files over 2,000 LOC
- **Severity:** HIGH
- **Status:** open
- **Location:** `internal/rpc/handler/methods/session_manager.go` (3,648), `internal/session/manager.go` (3,380, 96 methods), `internal/server/http/server.go` (2,821), `internal/adapters/git/tracker.go` (2,286)
- **Touches:** `internal/session/**`, `internal/rpc/handler/methods/**`, `internal/server/http/**`, `internal/adapters/git/**`
- **Verified:** 2026-08-19
- **Symptom:** 11–18x the project's own stated file-size rule. 96-method receivers are hard to test and concentrate lock contention. 34 non-test files exceed 500 LOC.
- **Fix:** split by responsibility (lifecycle / streaming+watchers / agent adapters / runtime state). Governed by the size ratchet: files over 400 LOC may not grow.
- **Blocks:** none

## CDEV-004 — Graceful SIGTERM undercut by context-cancel SIGKILL
- **Severity:** MED
- **Status:** open
- **Location:** `internal/adapters/claude/manager.go:1107-1117`
- **Touches:** `internal/adapters/claude/**`
- **Verified:** 2026-08-19
- **Symptom:** `m.cancel()` is called first (line 1108). Because `cmd` comes from `exec.CommandContext`, cancelling the context triggers `Process.Kill()` (SIGKILL) immediately, so the subsequent `terminateProcess` SIGTERM has no grace window.
- **Fix:** either drop the SIGTERM pretense, or set `cmd.Cancel` and `cmd.WaitDelay` (Go 1.20+) for a real SIGTERM to wait to SIGKILL escalation.
- **Blocks:** none

## CDEV-005 — Data race on session/workspace IDs during event publish
- **Severity:** MED
- **Status:** open
- **Location:** `internal/adapters/claude/manager.go:164-172` (`publishEvent`, calling `events.BaseEvent.SetContext`) vs `SetSessionID`
- **Touches:** `internal/adapters/claude/**`
- **Verified:** 2026-08-19 (corrects an earlier version of this entry, which named `m.claudeSessionID` — every read of that field is locked, at `manager.go:1327-1329` (RLock) and `:1458-1460` (Lock); it is not part of this race)
- **Symptom:** `publishEvent` reads `m.sessionID` and `m.workspaceID` without holding `m.mu` (`manager.go:164-172`) while `SetSessionID` writes `m.sessionID` under `m.mu`. A genuine memory-model race on both fields, not currently caught by `-race` because no test exercises the path.
- **Fix:** snapshot both fields under `m.mu` before publishing.
- **Blocks:** none

## CDEV-006 — Delete-vs-sync logical lost-update
- **Severity:** MED
- **Status:** open
- **Location:** `internal/adapters/sessioncache/cache.go` (`DeleteSession` / `DeleteAllSessions` vs `syncFile` / `fullSync`)
- **Touches:** `internal/adapters/sessioncache/**`
- **Verified:** 2026-08-19
- **Symptom:** delete paths hold `c.mu`; the sync loops touch the DB without it. A delete can interleave with a concurrent `INSERT OR REPLACE`, resurrecting a just-deleted session. Not a Go data race (`*sql.DB` is goroutine-safe) but a lost update.
- **Fix:** serialize on a single writer, or take `c.mu` in the sync paths.
- **Blocks:** none

## CDEV-007 — DiffAll spawns 2xN git subprocesses serially
- **Severity:** MED
- **Status:** open
- **Location:** `internal/adapters/git/tracker.go:250-287`
- **Touches:** `internal/adapters/git/**`
- **Verified:** 2026-08-19
- **Symptom:** runs `git diff` and `git diff --cached` once per file, serially. Slow on large changesets.
- **Fix:** one `git diff` plus one `git diff --cached` across all paths, then parse per-file.
- **Blocks:** none

## CDEV-008 — Rename coalescing drops events
- **Severity:** MED
- **Status:** open
- **Location:** `internal/adapters/watcher/watcher.go:285`
- **Touches:** `internal/adapters/watcher/**`
- **Verified:** 2026-08-19
- **Symptom:** `pendingRenames` is keyed by directory, so rapid renames in the same directory overwrite the prior pending entry and the earlier rename's old path is never emitted.
- **Fix:** key uniquely per rename, or hold a slice per directory.
- **Blocks:** none

## CDEV-009 — Subscribers have no internal synchronization
- **Severity:** MED
- **Status:** open
- **Location:** `internal/hub/subscriber.go:9-54,67-107`
- **Touches:** `internal/hub/**`
- **Verified:** 2026-08-19
- **Symptom:** in `ChannelSubscriber` and `LogSubscriber`, `closed` is read in `Send()` and written in `Close()` without a guard, and `Send` does `s.send <- event` after the check. Used outside the hub's lock serialization this panics on send-to-closed-channel. Safe today only because the hub serializes Send and Close.
- **Fix:** add a mutex, or `sync/atomic` plus recover, so the type is safe standalone.
- **Blocks:** none

## CDEV-010 — HTTP and RPC re-implement git operations
- **Severity:** MED
- **Status:** open
- **Location:** `internal/rpc/handler/methods/git.go` vs `internal/server/http/server.go`
- **Touches:** `internal/rpc/handler/methods/**`, `internal/server/http/**`, `internal/adapters/git/**`
- **Verified:** 2026-08-19
- **Symptom:** two transports re-implement git operations against two different abstractions; `git.go` declares its own `GitProvider` overlapping the domain's `ports.GitTracker`.
- **Fix:** one shared application service over `ports.GitTracker`; both transports call it.
- **Blocks:** none

## CDEV-011 — Capitalized error strings; errorlint-verified comparison/assertion sites
- **Severity:** LOW
- **Status:** verified
- **Location:** project-wide
- **Touches:** `internal/**`, `cmd/**`, `app.go`, `main.go`
- **Verified:** 2026-08-19 (re-derived independently during Task 19; corrects a prior mischaracterization)
- **Symptom:** two distinct, real findings, plus one corrected false claim from an earlier (2026-06) code review.
  1. **Corrected claim:** the prior entry read "only 181 of 411 `fmt.Errorf` calls use `%w` (44.0%); the rest flatten the chain and break `errors.Is`/`errors.As`," implying ~230 sites of broken error-chain wrapping. Re-derivation shows this is false: every one of the 230 non-`%w` `fmt.Errorf` calls is a **leaf error with no error operand to wrap** (e.g. `fmt.Errorf("path is not a directory")`, `fmt.Errorf("pending request not found")`, `fmt.Errorf("task %s is already running", taskID)`) — none formats an `error`-typed value via `%v`/`%s`. Every call that *does* have an error to wrap already uses `%w`: **181/181, 100%**. The `errorlint` linter enabled in this task corroborates this independently — its wrapping check (`errorf`) fired **zero** times project-wide, because that check only trips on `%v`/`%s`-formatted error operands, which never occurs here.
  2. **Real, verified:** `errorlint` flags **35 genuine sites** where wrapped errors can defeat comparison: 25 `err == /!= ` comparisons against sentinels (`io.EOF`, `sql.ErrNoRows`, `bufio.ErrBufferFull`, `context.DeadlineExceeded`) that should use `errors.Is`, and 10 type assertions (`err.(*exec.ExitError)`, `err.(viper.ConfigFileNotFoundError)`, etc.) that should use `errors.As`.
  3. **Real, verified:** 13 error strings across 3 files start with a capital letter, against Go convention: `internal/adapters/live/injector.go` (2), `internal/adapters/live/terminal_reader_darwin.go` (2), `internal/rpc/client/workspace.go` (8, all `"RPC error: %s"`), plus 1 more in `injector.go`.
- **Fix:** convert the 35 `errorlint` sites to `errors.Is`/`errors.As` opportunistically (TARGET, not a closure — enforced going forward via the `errorlint` linter added in Phase 3 Task 19, with the 20 files carrying today's findings temporarily excluded in `.golangci.yml`, each tagged `# CDEV-011`). Lowercase the 13 capitalized error strings with no trailing punctuation. The `%w` wrapping discipline itself needs no fix — it is already 100% correct where it applies.
- **Blocks:** none

## CDEV-013 — CLASS: 170 of 440 lock acquisitions do not defer the unlock
- **Severity:** MED
- **Status:** open
- **Location:** project-wide (440 `Lock`/`RLock` calls, 270 with a deferred unlock)
- **Touches:** `internal/**`
- **Verified:** 2026-08-19
- **Symptom:** 170 lock acquisitions unlock manually. Every one is a path where an early return or panic leaks the lock, and manual unlocking is what made the already-fixed ABBA deadlock ([CDEV-020]) possible.
- **Fix:** TARGET, not a closure. All new code defers the unlock unless it can name why not; existing sites are converted opportunistically when their file is touched. Track the ratio.
- **Related:** [CDEV-020] is the deadlock this class produced.
- **Blocks:** none

## CDEV-014 — CLASS: 79 goroutine launches, zero bounded fan-out
- **Severity:** MED
- **Status:** open
- **Location:** project-wide (79 `go` launches, 0 `errgroup`, 3 semaphore references)
- **Touches:** `internal/**`
- **Verified:** 2026-08-19
- **Symptom:** no goroutine launch in a request or event path is bounded. `golang.org/x/sync/errgroup` is not used anywhere. [CDEV-001] is the worst instance, not the only one.
- **Fix:** TARGET. New code uses `errgroup.WithContext` + `SetLimit`, or a semaphore; every goroutine gets a named owner and a stop condition. Existing sites converted when touched, starting with [CDEV-001].
- **Related:** [CDEV-001]
- **Blocks:** none

## CDEV-015 — CLASS: 33 context.Background() root calls; contextcheck flags 65 call-chain sites
- **Severity:** MED
- **Status:** verified
- **Location:** project-wide
- **Touches:** `internal/**`, `cmd/**`, `app.go`
- **Verified:** 2026-08-19 (re-verified against the `contextcheck` linter enabled in Phase 3 Task 19)
- **Symptom:** two different, both-correct counts measuring the same defect from different angles. The original **33** is a raw `grep -c 'context.Background()'` count of the leaf call sites in non-test code. The `contextcheck` linter's **65** findings are call-chain sites: for every leaf `context.Background()`, it also flags every intermediate function on the call path that drops context propagation (e.g. `Function GetGitDiffWithMeta->getGitTracker->GetTracker->initializeTracker->NewTracker->detectRepo should pass the context parameter`), plus a handful of "non-inherited new context" findings (`app.go`'s Wails `d.ctx`, `internal/rpc/handler/methods/agent.go:224`) that are a related but distinct pattern from a bare `context.Background()` root. 65 is the actionable enforcement surface; 33 remains the correct count of root causes.
- **Fix:** TARGET. `ctx context.Context` as the first parameter; `context.Background()` only in `main` and tests. Enforced going forward via the `contextcheck` linter added in Phase 3 Task 19, with the 15 files carrying today's 65 findings temporarily excluded in `.golangci.yml`, each tagged `# CDEV-015`.
- **Blocks:** none

## CDEV-016 — CLASS: 15 time.Sleep calls used for synchronization
- **Severity:** LOW
- **Status:** open
- **Location:** project-wide, including a 4s sleep in the PTY initial-prompt path in `internal/adapters/claude/manager.go`
- **Touches:** `internal/**`
- **Verified:** 2026-08-19
- **Symptom:** sleeping instead of synchronizing makes behavior timing-dependent: flaky under load, needlessly slow when the wait was unnecessary.
- **Fix:** TARGET. Replace with channels, `sync.Cond`, or polling with a timeout. Sleep is acceptable only in backoff/retry, and must be commented as such.
- **Blocks:** none

## CDEV-017 — CLASS: coverage gate set to 5%, over half of files untested
- **Severity:** MED
- **Status:** open
- **Location:** `.testcoverage.yml` (`threshold.total: 5`)
- **Touches:** `.testcoverage.yml`, `internal/**`
- **Verified:** 2026-08-19
- **Symptom:** a 5% total threshold is not a gate. 80 of 147 non-test source files (54%, over half) have no matching test file, using same-basename pairing (`foo.go`/`foo_test.go` in the same directory) with a 2-file allowance for platform-suffixed variants sharing a package with their base's test file (`manager_unix.go`/`manager_windows.go` via `manager_test.go`); 82 untested under strict same-basename pairing with no allowance. See `references/go-standards.md` rule 9 for the full method. No test exercises the burst file-change fan-out ([CDEV-001]), lines over 10MB ([CDEV-003]), or Stop-during-stream ([CDEV-004]).
- **Fix:** TARGET. Raise the threshold in steps as coverage rises; add concurrent stress tests for the three paths above. The target value is undecided — see spec unresolved question 5.
- **Blocks:** none

## CDEV-018 — Lockless isRepo/repoRoot reads in tracker.go
- **Severity:** —
- **Status:** not-an-issue
- **Location:** `internal/adapters/git/tracker.go:43`
- **Touches:** `internal/adapters/git/**`
- **Verified:** 2026-08-19
- **Symptom:** initially suspected HIGH data race on `t.isRepo` / `t.repoRoot` read without a mutex.
- **Fix:** none needed. `detectRepo()` runs once in `NewTracker` (tracker.go:43) before any goroutine exists, so the fields are immutable after construction. Not an active race. LATENT: would become one if repo re-detection is ever added — if you add that, reopen this.
- **Blocks:** none

## CDEV-019 — PTY goroutine writing to a closed ptmx
- **Severity:** —
- **Status:** not-an-issue
- **Location:** `internal/adapters/claude/manager.go:686,693`
- **Touches:** `internal/adapters/claude/**`
- **Verified:** 2026-08-19
- **Symptom:** initially suspected a panic or race from the initial-prompt goroutine writing to a closed `ptmx`.
- **Fix:** none needed for the race. `*os.File` is concurrency-safe via internal poll.FD locking; a write after close returns `ErrClosed` rather than panicking. The real concerns in this code are the arbitrary 4s sleep (tracked as [CDEV-016]) and silent prompt loss if Claude exits early — robustness, not a crash.
- **Blocks:** none

## CDEV-021 — Request body permission bypass (refuted)
- **Severity:** —
- **Status:** not-an-issue
- **Location:** `internal/server/http/hooks.go:265-277`
- **Touches:** `internal/server/http/**`, `internal/permission/**`
- **Verified:** 2026-08-19
- **Symptom:** reported (by an automated commit review, and initially accepted here) as a HIGH auth bypass: `handlePermissionRequest` reads `payload.PermissionMode` from the request body and returns `{"decision":"allow","scope":"session"}` without consulting the permission manager.
- **Fix:** none needed. Two independent reasons, both verified in source. (1) **The forged decision goes nowhere.** The bypass branch returns to the caller's own HTTP connection; it never routes into a separate, already-running Claude Code `PreToolUse` invocation — contrast the real relay path at `hooks.go:317-333` with the bypass at `hooks.go:265-277`. Forging the call grants the forger nothing. (2) **The route is authenticated.** `/api/hooks/` passes through `authMiddleware` (`internal/server/http/server.go:611-635`), exempt only when `isLocalRequest(r, s.trustedProxies)` is true (`server.go:625`); default bind is `127.0.0.1` (`config.go:259`), and spoofed `X-Forwarded-For` is ignored unless `RemoteAddr` is an explicitly trusted proxy, which defaults to empty (`internal/security/network.go:64-92`). In the legitimate flow `permission_mode` mirrors Claude Code's own hook state, relayed verbatim by the generated `permission.sh` (`internal/hooks/hooks.go:207-260`, `docs/design/permission-hook-bridge.md`) — it is not a value cdev computes or trusts from a stranger.
- **Note:** taking a security-relevant flag from a request body remains fragile as defence-in-depth; if the relay path is ever refactored so hook responses are matched to pending requests by ID, re-examine this. The reachability question it raised is tracked separately as [CDEV-024].
- **Blocks:** none

## CDEV-022 — lazyadmin origin bypasses SSRF loopback block
- **Severity:** MED
- **Status:** open
- **Location:** `internal/agent/plan_executor.go:322-327`
- **Touches:** `internal/agent/**`
- **Verified:** 2026-08-19
- **Symptom:** `validateCallbackURLForOrigin` blocks loopback hosts, then re-allows them when `strings.EqualFold(originSystem, "lazyadmin")`. If `t.Origin.System` arrives from the webhook payload it is attacker-controllable, making the loopback block opt-out by a caller-supplied string.
- **Fix:** gate the exception on server-side configuration (the same env flag `allowLocalCallbacksEnabled` uses) rather than on a value from the payload.
- **Related:** [CDEV-023]
- **Blocks:** none

## CDEV-023 — SSRF checks are prefix-based and ignore redirects
- **Severity:** MED
- **Status:** open
- **Location:** `internal/agent/plan_executor.go:303-348` (validation), `:278` (client)
- **Touches:** `internal/agent/**`
- **Verified:** 2026-08-19
- **Symptom:** three gaps. (1) Private ranges are matched with `strings.HasPrefix` on `"10."`, `"192.168."`, `"172."`, so IPv6 ULA (`fd00::/8`), link-local beyond the single hardcoded metadata IP, and alternate encodings (`2130706433`, `0x7f000001`, `010.0.0.1`) all pass. (2) A hostname resolving to a private address passes, since only the literal string is checked. (3) Validation runs pre-request only, and `&http.Client{Timeout: ...}` follows redirects by default — a public URL can `302` to `169.254.169.254`.
- **Fix:** resolve the host and check the resulting `net.IP` with `IsPrivate()`, `IsLoopback()`, `IsLinkLocalUnicast()`, and `IsUnspecified()` instead of string prefixes; set `CheckRedirect` to re-validate every hop or refuse redirects outright.
- **Related:** [CDEV-022]
- **Blocks:** none

## CDEV-024 — Tunnel traffic may reach the /api/hooks/ auth exemption
- **Severity:** MED
- **Status:** open
- **Location:** `internal/server/http/server.go:625` (`isLocalRequest && /api/hooks/` exemption); `configs/config.yaml` (tunnel/port-forward pattern)
- **Touches:** `internal/server/http/**`, `internal/security/**`, `configs/**`
- **Verified:** 2026-08-19 (partially — see below)
- **Symptom:** `/api/hooks/` skips authentication whenever `isLocalRequest()` is true. That is sound for a genuine loopback caller. Undetermined: this repo's own configs describe a devtunnel / port-forward deployment, and a port-forwarding client typically connects to the local listener from `127.0.0.1` — so remote traffic arriving through the tunnel may present to the Go process as loopback and inherit the exemption. If so, the exemption is remotely reachable, which is not what it was written to mean.
- **Fix:** determine the actual `RemoteAddr` the tunnel client presents. If it is loopback, the exemption needs a stronger signal than source address — a shared secret issued to the hook script at spawn time is the natural fix, and would also retire the defence-in-depth concern noted on [CDEV-021].
- **Related:** [CDEV-021]
- **Blocks:** none

## CDEV-025 — UNIFIED-API-SPEC documents agent events that no code emits
- **Severity:** HIGH
- **Status:** open
- **Location:** `docs/api/UNIFIED-API-SPEC.md` (agent event catalogue) vs `internal/rpc/handler/methods/lifecycle.go:322-337`
- **Touches:** `docs/api/**`, `internal/rpc/handler/methods/**`
- **Verified:** 2026-08-19
- **Symptom:** the spec documents `event/agent_started`, `event/agent_output`, and `event/agent_stopped`, none of which any code emits. Conversely the code emits `event/agent_permission` and `event/agent_waiting`, which the spec does not document. A client implemented from this spec waits indefinitely for three events that never arrive and silently ignores two that do. This is the integration contract the iOS app is written against.
- **Fix:** reconcile the spec against `lifecycle.go`'s emitted event names. Decide which side is authoritative per event before editing — a documented-but-missing event may indicate an unimplemented feature rather than a doc error.
- **Related:** [CDEV-026]
- **Blocks:** none

## CDEV-026 — API docs claim unimplemented features are shipped; OpenRPC sample stale
- **Severity:** MED
- **Status:** open
- **Location:** `docs/api/PROTOCOL.md` (header claims "Status: Implemented"), `docs/api/ELEMENTS-API.md` (implementation checklist), `docs/api/samples/openrpc-discover.json`
- **Touches:** `docs/api/**`
- **Verified:** 2026-08-19
- **Symptom:** three separate accuracy defects. (1) `PROTOCOL.md` presents `agent/task/*` JSON-RPC methods and `GET /api/events/stream` as implemented — 19 mentions — with no backing code, contradicted by the document's own TODO section. (2) `ELEMENTS-API.md`'s checklist marks `GET /api/claude/sessions/elements` as not done, though it ships in both swagger and RPC as `session/elements`. (3) The captured `openrpc-discover.json` is itself stale: 11 methods it lists no longer exist and 23 current methods are missing, so it cannot be used as ground truth.
- **Fix:** correct the two status claims; regenerate the OpenRPC capture via `make openrpc` against a running server, or mark the file explicitly as a dated snapshot rather than a reference.
- **Related:** [CDEV-025]. Full analysis in plans/reports/researcher-260819-1611-api-doc-overlap.md.
- **Blocks:** none

## CDEV-027 — CLASS: gocritic — 31 findings, ifElseChain dominates (17/31)
- **Severity:** LOW
- **Status:** verified
- **Location:** project-wide (14 files)
- **Touches:** `cmd/cdev/cmd/config.go`, `internal/adapters/claude/manager.go`, `internal/adapters/claude/pty_parser.go`, `internal/adapters/git/tracker.go`, `internal/adapters/repository/queries.go`, `internal/adapters/sessioncache/elements.go`, `internal/adapters/sessioncache/streamer.go`, `internal/app/app.go`, `internal/pairing/qrcode.go`, `internal/rpc/handler/methods/agent.go`, `internal/rpc/handler/methods/lifecycle.go`, `internal/server/http/server.go`, `internal/server/http/tasks.go`, `internal/server/workspacehttp/server.go`, `internal/terminal/runner.go`
- **Verified:** 2026-08-19 (`gocritic` linter enabled in Phase 3 Task 19)
- **Symptom:** one dominant pattern plus a small tail, all hygiene rather than defects. `ifElseChain` (rewrite if/else-if chains to a `switch`) accounts for 17 of 31 findings (55%). The remainder: 7 `singleCaseSwitch` (a `switch` with one case should be an `if`), 3 `assignOp` (`x = x + y` instead of `x += y`), 2 `appendAssign` (`append` result not assigned to the same slice — worth a second look per-site since this *can* be a real bug if the original slice is read afterward, but both instances here are used immediately, not read stale), 2 `deprecatedComment` (`DEPRECATED:` instead of Go's `Deprecated:` convention, which means tooling like `go vet`/IDEs won't surface the deprecation).
- **Fix:** TARGET, not a closure. New code should not introduce `ifElseChain`/`singleCaseSwitch` shapes; existing sites converted opportunistically when their file is touched. The 2 `deprecatedComment` sites are cheap, isolated one-line fixes worth doing on next touch of `internal/rpc/handler/methods/agent.go:67` and `internal/server/http/server.go:534`. Enforced going forward via the `gocritic` linter added in Phase 3 Task 19, with the 14 files carrying today's findings temporarily excluded in `.golangci.yml`, each tagged `# CDEV-027`.
- **Blocks:** none

## Closed

## CDEV-003 — 10MB scanner buffer can hang the process or truncate stream
- **Severity:** MED
- **Status:** fixed
- **Location:** `internal/adapters/claude/manager.go:1179` (now `internal/adapters/claude/stream_scanner.go`)
- **Touches:** `internal/adapters/claude/**`
- **Verified:** 2026-08-19
- **Symptom:** `bufio.Scanner` capped at 10MB. A single line over 10MB makes `Scan()` return false, the goroutine exits, stdout is no longer drained, and `cmd.Wait()` can block on a full pipe. Remaining stream output is silently dropped. `sessions.go` and the codex adapter correctly use `jsonl.Reader` with a too-long skip; only the live `streamOutput` path was vulnerable.
- **Fix:** FIXED in `891695f97f9ba45f2e2c83f56449159cb9e05776`. Rejected approach: recreating `bufio.Scanner` on `bufio.ErrTooLong` — verified broken, since the fresh Scanner reads the remainder of the oversized line as its next token (an 11MB line produced a spurious ~1MB fragment forwarded to the JSON parser). Used `bufio.Reader.ReadLine` instead: `isPrefix` resyncs at the real newline, dropping only the oversized line while the rest of the stream, including the very next line, is preserved intact. Extracted as `scanLines` in the new `internal/adapters/claude/stream_scanner.go` to keep `manager.go` from growing under the file-size ratchet.
- **Blocks:** none

## CDEV-012 — gofmt backlog; lint setup broken for new contributors
- **Severity:** MED
- **Status:** fixed
- **Location:** `Makefile:313,319` (install hint), `.golangci.yml` (unpinned v1 schema)
- **Touches:** `.golangci.yml`, `Makefile`, `.github/**`
- **Verified:** 2026-08-19
- **Symptom:** two separate defects. (1) 29 files are not `gofmt`-clean, violating the project's own pre-commit rule. (2) Setup is broken for anyone new: the Makefile hint says `go install .../golangci-lint@latest`, which today installs 2.x, and v2 rejects both this repo's v1-schema `.golangci.yml` and its enabled `gosimple` (merged into `staticcheck` in v2). The working v1.64.8 is unpinned and undocumented, so nothing records what version this config targets.
- **Fix:** ran `make fmt` (29 files reformatted, `gofmt -l` now reports 0); pinned golangci-lint to v1.64.8 in both Makefile install hints and added a version-targeting comment to the top of `.golangci.yml`; qualified (not removed) the `brew install` suggestion since brew ships 2.12.2, which cannot read this config.
- **Note:** an earlier draft of this issue claimed `make lint` could not run at all. That was wrong — golangci-lint v1.64.8 is installed at `~/go/bin` and `make lint` exits 0 clean. `which golangci-lint` fails (that path is not on the interactive PATH); only the Makefile's `go env GOPATH` fallback resolves it, which is what caused the misdiagnosis.
- **Blocks:** none (CDEV-011 enforcement is unblocked — the gate already runs)

## CDEV-020 — ABBA deadlock in session manager
- **Severity:** HIGH
- **Status:** fixed
- **Location:** `internal/session/manager.go` (`WatchWorkspaceSession` vs `StopSession`)
- **Touches:** `internal/session/**`
- **Verified:** 2025-12 (fixed); retained for the lesson
- **Symptom:** `session/stop` hung indefinitely when stopping a LIVE session. Inconsistent lock ordering — `WatchWorkspaceSession` took `streamerMu` then `m.mu`, while `StopSession` took `m.mu` then `streamerMu`. Concurrent execution deadlocked.
- **Fix:** FIXED in Dec 2025 by making lock order consistent. Lock-ordering rules and thread-safe patterns extracted to `docs/development/go-concurrency.md`.
- **Related:** [CDEV-013] is the class of manual-unlock sites that made this possible.
- **Blocks:** none

## Open Questions

- Is `sessioncache.Start()` / `Stop()` ever invoked concurrently in practice? Governs whether
  the cache `watcher` field access is reachable. Relates to [CDEV-006].
- Does any caller rely on `Stop()` killing the process synchronously? If so, [CDEV-004]'s
  missing grace window matters more than its MED severity suggests.
