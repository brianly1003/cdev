# cdev Codebase Topology

Package layout and the one architectural invariant this repo actually enforces. Derived
directly from the tree, not from memory — re-run the commands below if this drifts.

## Layer map

| Layer | Packages | Notes |
|---|---|---|
| Domain | `internal/domain/{events,commands via task,ports}` | Zero infra imports (see Invariant below). `events/` (claude, file, git, pty, session, types), `ports/` (claude, git, hub, watcher), `task/` (task, state). |
| Adapters | `internal/adapters/{claude,codex,git,jsonl,live,repository,sessioncache,taskstore,watcher}` | Implements domain ports against real processes/filesystem/OS. |
| Servers | `internal/server/{http,websocket,unified,workspacehttp,common}` | HTTP+WS transports; `unified` combines both on one port. |
| RPC | `internal/rpc/{transport,message,handler,handler/methods,client}` | JSON-RPC 2.0 layer; `handler/methods/*.go` holds one file per method group. |
| Hub | `internal/hub/` | Fan-out event dispatcher (`hub.go`, `filter.go`, `subscriber.go`). |
| Session | `internal/session/` | Multi-session orchestration (`manager.go`, `session.go`). |
| App | `internal/app/` | Wiring/lifecycle (`app.go`, `adapters.go`, `auth_cleanup.go`). |
| Workspace | `internal/workspace/` | Workspace discovery/config (`discovery.go`, `config_manager.go`, `git_tracker_manager.go`). |
| Agent | `internal/agent/` | Worktree-spawned agent runs (`spawner.go`, `plan_executor.go`, `worktree.go`). |
| Pairing | `internal/pairing/` | QR code pairing (`qrcode.go`). |
| Support | `internal/{config,security,permission,gitutil,pathutil,terminal,hooks,sync,services,testutil}` | Cross-cutting: config, auth/security, permission engine, git/path helpers, hook install, image storage. |

Derive this yourself with:

```bash
ls internal/
ls internal/adapters/
```

## The invariant

Dependency arrows point inward: adapters, servers, rpc, and app depend on `internal/domain`;
`internal/domain` depends on nothing infra-flavored (no `zerolog`, `gorilla`, `fsnotify`,
`mattn`, `spf13`, `tint`). This is Gate 1 in the cdev skill and the one architectural rule the
codebase genuinely maintains.

Verify before and after any change that touches `internal/domain/`:

```bash
deps=$(go list -deps ./internal/domain/... 2>&1) || { echo "CHECK DID NOT RUN: go list failed:"; echo "$deps"; exit 1; }
echo "$deps" | grep -E 'zerolog|gorilla|fsnotify|mattn|spf13|tint' \
  && echo "INVARIANT BROKEN" || echo "INVARIANT HOLDS: domain imports no infra"
```

(Capture `go list`'s own exit status before piping to `grep` — `go list ... | grep ... ||
echo OK` false-passes when `go list` itself fails, since `grep` then sees empty input and
the `||` branch fires for a check that never ran.)

Measured 2026-08-19: **INVARIANT HOLDS**.

## Event flow

```
external input (WS command, file change, git change, hook)
  -> adapter converts to a domain event (internal/domain/events)
  -> adapter publishes to EventHub (internal/hub)
  -> hub fans out to every subscriber
  -> each subscriber receives it via Send()
```

Subscribers implement `ports.Subscriber`; the hub does not know what a subscriber is (WS
client, file logger, session cache stream) — it only calls `Send()`.

## Oversized files (>500 LOC)

34 non-test files exceed 500 LOC as of 2026-08-19 (see [CDEV-002] for the four worst as a
filed HIGH; the full 34 are the [CDEV-002] territory the size ratchet targets). Regenerate:

```bash
find internal cmd app.go main.go -name '*.go' ! -name '*_test.go' ! -path '*swagger*' \
  | xargs wc -l | sort -rn | awk '$2!="total" && $1>500'
```

| LOC | File |
|---|---|
| 3648 | `internal/rpc/handler/methods/session_manager.go` |
| 3380 | `internal/session/manager.go` |
| 2821 | `internal/server/http/server.go` |
| 2286 | `internal/adapters/git/tracker.go` |
| 1948 | `internal/adapters/claude/manager.go` |
| 1446 | `internal/app/adapters.go` |
| 1412 | `internal/app/app.go` |
| 1209 | `internal/server/http/pairing.go` |
| 988 | `internal/server/unified/server.go` |
| 924 | `internal/adapters/sessioncache/cache.go` |
| 885 | `internal/workspace/discovery.go` |
| 825 | `internal/rpc/handler/methods/workspace_config.go` |
| 825 | `internal/adapters/codex/streamer.go` |
| 794 | `internal/adapters/sessioncache/elements.go` |
| 780 | `internal/adapters/repository/indexer.go` |
| 770 | `internal/adapters/taskstore/store.go` |
| 755 | `internal/server/http/tasks.go` |
| 722 | `internal/adapters/codex/conversation.go` |
| 701 | `internal/rpc/handler/methods/session.go` |
| 677 | `internal/adapters/codex/index.go` |
| 669 | `internal/adapters/claude/pty_parser.go` |
| 659 | `internal/adapters/claude/sessions.go` |
| 656 | `cmd/cdev/cmd/doctor.go` |
| 626 | `internal/server/workspacehttp/server.go` |
| 619 | `internal/adapters/repository/queries.go` |
| 612 | `internal/services/imagestorage/storage.go` |
| 610 | `internal/hooks/hooks.go` |
| 592 | `internal/adapters/sessioncache/streamer.go` |
| 589 | `internal/adapters/sessioncache/messages.go` |
| 575 | `internal/agent/spawner.go` |
| 572 | `internal/security/token.go` |
| 557 | `internal/server/http/images.go` |
| 525 | `internal/workspace/git_tracker_manager.go` |
| 505 | `internal/adapters/codex/sessions.go` |

Rule: new files target 200 LOC / 400 hard ceiling; files already over 400 LOC may not grow
(the ratchet). See [CDEV-002], `references/go-standards.md` rule 5.

## Where things go

| Adding | Goes in |
|---|---|
| New agent adapter (a third CLI runtime) | `internal/adapters/<name>/` |
| New RPC method | `internal/rpc/handler/methods/<group>.go` |
| New domain event | `internal/domain/events/` |
| New port interface | `internal/domain/ports/` |
| New HTTP-only endpoint | `internal/server/http/` — but check [CDEV-010] first; it may belong in a shared service instead |

## Known-fragile areas

Cross-referenced to the known-issues register (`docs/issues/known-issues.md`). Check these
before touching the listed packages — see `references/issue-protocol.md` for the Gate 0 read
workflow.

| Package | Register IDs |
|---|---|
| `internal/session/` | [CDEV-002], [CDEV-020] |
| `internal/adapters/claude/` | [CDEV-003], [CDEV-004], [CDEV-005] |
| `internal/hub/` | [CDEV-009] |
| `internal/adapters/sessioncache/` | [CDEV-006] |
| `internal/app/` | [CDEV-001] |
