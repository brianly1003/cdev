# API Doc Overlap & Contradiction Report

Scope: `docs/api/{API-REFERENCE,UNIFIED-API-SPEC,PROTOCOL,ELEMENTS-API}.md` (6,884 lines) vs generated
ground truth (`api/swagger/docs.go`, `internal/rpc/handler/methods/*.go`,
`docs/api/samples/openrpc-discover.json`). Report-only per Task 7 brief. No docs modified.

Legend: AR=API-REFERENCE, UAS=UNIFIED-API-SPEC, PROTO=PROTOCOL, ELEM=ELEMENTS-API.

---

## 3. Contradictions (ranked first — highest iOS risk)

Ranked by blast radius: silent client failure > confusing-but-harmless > stale checkbox.

| # | Severity | What | Evidence |
|---|---|---|---|
| C1 | **Critical** | UAS's documented agent WS events (`event/agent_started`, `event/agent_output`, `event/agent_stopped`, UAS:1526-1568) **do not exist in code**. The server's real capability-advertised event names are `event/agent_log`, `event/agent_status`, `event/agent_message`, `event/agent_waiting`, `event/agent_permission` (`internal/rpc/handler/methods/lifecycle.go:322-337`). An iOS client coded strictly to UAS will never receive an agent event. | UAS:1506-1625 vs lifecycle.go:300-337 |
| C2 | **Critical** | UAS's Events section is also missing `event/git_diff` and `event/session_end` entirely — both are in the real capability list (lifecycle.go:329-337) but absent from UAS's 7-event catalog. | lifecycle.go:329,337 vs UAS:1506-1625 |
| C3 | **High** | PROTOCOL.md documents `agent/task/*` as live JSON-RPC methods (PROTO:824-889, realistic request/response examples, no "planned" marker) and an `/api/tasks` HTTP table (PROTO:1265-1296) as already implemented (doc header says "**Status:** Implemented", PROTO:3). **Neither `agent/task/*` JSON-RPC methods nor `GET /api/events/stream` (SSE) exist anywhere in code** — zero hits in `internal/rpc/handler/methods/*.go` or any `.go` file. PROTOCOL.md's own "Protocol Gaps & TODOs" section (PROTO:1396-1519, "Week 4-5: Agent Task Protocol Implementation") lists these as **not yet built**, contradicting the earlier body text and the top-of-doc "Implemented" status. | PROTO:824-889, 1265-1312 vs PROTO:1396-1519 vs code grep (no matches) |
| C4 | **High** | The `/api/tasks/*` **HTTP** endpoints PROTOCOL.md documents (PROTO:1265-1296) genuinely exist (`internal/server/http/tasks.go:58-61`) — but are absent from swagger (`api/swagger/docs.go` has zero `/api/tasks` or `/api/events` paths). So within the same doc, the HTTP task table is accurate-but-undocumented-elsewhere, while the adjoining JSON-RPC task methods are fictional. Readers cannot tell which half of "Agent Task Protocol" is real from the doc alone. | tasks.go:58-61 vs docs.go grep (0 matches) |
| C5 | **Medium** | ELEMENTS-API.md's own "Implementation Status" checklist (ELEM:1081-1087) marks `GET /api/claude/sessions/elements` as **unimplemented** (`[ ]`). It is implemented: present in swagger (`api/swagger/docs.go` has `"/api/claude/sessions/elements"`) and registered as RPC `session/elements` (`internal/rpc/handler/methods/session.go:273`). The adjacent checklist items for `claude_element`/`claude_element_update` WS events are correctly marked undone (no code hits) — so the doc is internally inconsistent, not uniformly stale. | ELEM:1081-1087 vs docs.go, session.go:273 |
| C6 | **Medium** | `docs/api/samples/openrpc-discover.json` (the brief's provided "ground truth") is itself stale vs. current code: it lists 9 `workspace/git/*` methods that no longer exist anywhere in the codebase (renamed to flat `git/*`), plus `session/delete` (now `workspace/session/delete`) — 11 ghost methods. It is simultaneously **missing 23 methods** that exist in code today, incl. `git/fetch`, `git/log`, `git/stash*` (5), `git/merge*` (2), `git/init`, `git/remote/*` (3), `git/upstream/set`, `git/branch/delete`, `git/get_status`, `permission/*` (4), `agent/input`, `session/input`, `workspace/file/get`. UAS's extended git/* catalog (UAS:430-780: stash, merge, remote, upstream, branch/delete, fetch, log, init) matches **current code**, not the provided discover sample — so UAS is more current than the "generated ground truth" sample on this axis. Recommend regenerating the sample from a live server before using it to arbitrate any merge. | diff of registered method names vs `openrpc-discover.json` (see command below) |
| C7 | **Low** | AR documents WS events as flat `{"event": "claude_log", ...}` payloads (AR §WebSocket Events, e.g. AR:1622) as the primary/current format. PROTOCOL.md documents the same flat format but explicitly labels the sibling `claude_message` **"STATUS: DEPRECATED... will be removed in v2.0"** (PROTO:260-264) and separately documents the JSON-RPC `event/*` wrapper as the "recommended" format (PROTO:91-143). AR never mentions the flat format is legacy/being superseded by `event/*`, nor cross-references PROTOCOL.md's deprecation note. A reader of AR alone would not know `claude_message` is dying or that `event/*` is the forward path. | AR §WebSocket Events (1484-2187) vs PROTO:91-143, 260-264 |

Reproduce C6 diff:
```bash
comm -23 <(python3 -c "import json;print('\n'.join(sorted(m['name'] for m in json.load(open('docs/api/samples/openrpc-discover.json'))['methods'])))") <(grep -ohE '\.Register(WithMeta)?\("[a-zA-Z_/]+"' internal/rpc/handler/methods/*.go | grep -v _test | grep -oE '"[a-zA-Z_/]+"' | tr -d '"' | sort -u)
```

---

## 1. Surface inventory

| Doc | Lines | Primary surface documented |
|---|---|---|
| API-REFERENCE.md | 2,444 | Full HTTP API (auth, claude, file, git ×10, repository ×6) with curl examples; WebSocket connection + legacy flat WS events (session_start, claude_status, claude_log, pty_permission, pty_state, claude_permission, claude_waiting, file_changed, git_*, error, heartbeat); mobile integration guide, iOS reconnection strategy |
| UNIFIED-API-SPEC.md | 1,787 | JSON-RPC 2.0 method catalog (agent/*, status/*, git/* incl. stash/merge/remote/upstream, file/*, session/*, one workspace method, repository/*, lifecycle); `event/*` notification catalog (7 events, incomplete — see C2); Swift request/response types |
| PROTOCOL.md | 1,560 | Protocol-level spec: message format, WS events (legacy flat **and** JSON-RPC), WS commands, HTTP API tables (mirrors AR git/repo tables), **Agent Task Protocol** (state machine, revision loop, autonomy modes, webhook trigger types, authorization roles) — the only doc covering tasks; Protocol Gaps/TODO log; version history |
| ELEMENTS-API.md | 1,093 | `claude_element`/`claude_element_update` events + `GET /api/claude/sessions/elements`; 8 structured "element type" schemas (user_input, assistant_text, tool_call, tool_result ×2, diff, thinking, interrupted); full SwiftUI view code + iOS Codable models + ChatManager |

Ground truth sizes: swagger HTTP paths = 38; RPC methods currently registered in code = 84 (name-deduped; note C-code-collision below); `openrpc-discover.json` sample = 71 (stale, see C6).

**Code-level aside (not a doc issue, flagging for awareness):** `internal/app/app.go` registers both `GitService.RegisterMethods` (git.go, ~line 449) and `SessionManagerService.RegisterMethods` (session_manager.go, ~line 483) onto the **same** `rpcRegistry`, and both register the identical 10 names (`git/status`, `git/diff`, `git/stage`, `git/unstage`, `git/discard`, `git/commit`, `git/push`, `git/pull`, `git/branches`, `git/checkout`). Whichever registers last wins silently (session_manager.go, since it runs after git.go in app.go). Not a doc-consolidation concern but worth a separate ticket — it means the two implementations diverging would be invisible until runtime.

---

## 2. Overlap matrix (documented in 2+ files)

| Surface | AR | UAS | PROTO | ELEM | Consistent? |
|---|---|---|---|---|---|
| `POST/GET /api/git/{status,diff,stage,unstage,discard,commit,push,pull,checkout,branches}` | ✅ full detail (603-906) | JSON-RPC only (`git/*`, 220-826) | ✅ table (916-926) | — | Yes — names/methods agree across all three, plus swagger |
| `/api/auth/{exchange,refresh,revoke}` + `/api/auth/pairing/{pending,approve,reject}` | ✅ full detail (24-57) | — | ✅ summary (41-74) | — | Yes, consistent; swagger covers exchange/refresh/revoke but **not** the pairing/* trio (hand-written-only surface, see §4) |
| `/api/repository/*` (6 endpoints) | ✅ full detail (907-1085) | JSON-RPC only (`repository/*`, 1199-1416) | ✅ table (931-941) | — | Yes |
| `agent/run`, `agent/stop`, `agent/respond` | via HTTP equivalents (384-576) | ✅ full JSON-RPC detail (108-193) | ✅ table + examples (159-166, 784-823) | — | Yes |
| `session/list`, `session/get`, `session/messages`, `session/watch`, `session/unwatch` | via HTTP (133-383) | ✅ (871-1064) | ✅ table (774-783) | — | Yes |
| WS agent-status/output events | flat legacy names (1514-1697) | `event/agent_started/output/stopped` (1526-1568) | flat legacy **and** `event/agent_status` example (216-364) | — | **No — see C1/C2/C7** |
| `GET /api/claude/sessions/elements` | listed in HTTP table (implicitly via claude section) | — | ✅ table (909-915) | ✅ primary subject (361-411) | Partial — see C5 (ELEM's own status checklist disagrees with reality) |
| `claude_permission` / `claude_waiting` events | ✅ (1776-1866) | — (not in event catalog) | ✅ (313-347) | — | Consistent between AR/PROTO; UAS omits entirely |
| Task feature (`/api/tasks/*`, `agent/task/*`) | — | — | ✅ sole coverage (824-1312) | — | N/A (unique to PROTO — see §5) |

Non-overlapping HTTP surfaces confirmed by direct grep of each file for `METHOD /api/...` patterns (see brief's Step 1 command); AR and PROTO are the only two with HTTP tables and they agree on every shared row except the task endpoints PROTO adds and AR lacks.

---

## 4. Generated-vs-hand-written (drift risk)

| Hand-written content | Duplicates | Drift risk |
|---|---|---|
| AR's full git/repository/claude HTTP endpoint tables + payload examples (600+ lines) | swagger (`api/swagger/docs.go`, 38 paths, `@Router` annotations already exist per `internal/server/http/*.go`) | **High** — this is exactly the kind of hand-maintained duplicate of a `swag`-generated surface the brief warns about. Every new/changed swagger annotation requires a manual edit in AR to stay correct. |
| PROTO's HTTP API tables (§HTTP API, 889-958) | Same swagger surface, condensed | Medium — shorter/table-only, less to keep in sync than AR, but still a second hand copy of the same 38 paths |
| UAS's JSON-RPC method catalog (106-1505) | `openrpc-discover.json` / live `/api/rpc/discover` | Medium-high, but **currently more accurate than the checked-in sample** (see C6) — UAS should be treated as ahead of the sample, not behind it, until the sample is regenerated |
| AR's `permission/*`, `agent/input`, `session/input` — **absent from all 4 docs** | n/a (undocumented, not duplicated) | Not a drift risk today but a coverage gap: `permission/request`, `permission/respond`, `permission/stats`, `permission/pending` (`internal/rpc/handler/methods/permission.go:85-125`) have zero mentions in AR/UAS/PROTO/ELEM |
| Swagger itself is incomplete | `/api/tasks/*`, `/api/events/stream`, `/api/auth/pairing/*` exist in code (`tasks.go`, `server.go:188-190`) but have no swagger annotations | Swagger is not a fully reliable "cannot drift" source for these three surfaces — PROTOCOL.md (auth/pairing) and PROTOCOL.md's HTTP table (tasks, though task JSON-RPC half is fiction) are currently the **only** documentation of these, hand-written or not |

---

## 5. Unique content (must survive any merge)

| File | Unique material | Est. lines |
|---|---|---|
| PROTOCOL.md | Agent Task Protocol: AgentTask model, state machine, revision loop, autonomy modes, webhook trigger types (replay/error/ci_failure/issue/alert/task_yaml/manual), authorization roles, Protocol Gaps & TODO log, full version history | ~450 (959-1519), though the `agent/task/*` JSON-RPC examples specifically are aspirational (C3) and should be marked as such, not deleted — they're the design record for unshipped work |
| PROTOCOL.md | Auth/pairing flow narrative (steps 1-8, unauthenticated allowlist) — most complete pairing-flow explanation of the 4 | ~35 (41-74) |
| ELEMENTS-API.md | 8 structured "element type" JSON schemas (user_input, assistant_text, tool_call, tool_result success/error, diff, thinking, interrupted) | ~285 (52-337) |
| ELEMENTS-API.md | Full SwiftUI view implementations + Swift Codable models + ChatManager reference code | ~490 (466-956) |
| API-REFERENCE.md | Mobile integration end-to-end example, iOS-specific connection stability / reconnection strategy | ~245 (2188-2444) |
| UNIFIED-API-SPEC.md | Swift request/response wrapper types (JSONRPCRequest/Response/Error) | ~140 (1644-1787) |
| UNIFIED-API-SPEC.md | Extended git/* JSON-RPC catalog (stash, merge, remote, upstream, branch/delete, fetch, log, init) — currently the only doc with these, and matches live code (unlike the sample) | ~360 (430-780) |

---

## 6. Recommendation

**Proposed target structure** (do not execute without sign-off — this is the deferred consolidation the brief calls out):

1. One **Protocol Reference** (message format, transport, auth, error codes, connection lifecycle) — merge from PROTO + AR's overlapping sections, PROTO wins on structure since it already separates legacy-vs-JSON-RPC.
2. One **HTTP API Reference**, ideally swagger-generated only, with AR's curl examples kept as a thin hand-written appendix, not a duplicate table.
3. One **JSON-RPC Method Reference**, generated from a **freshly captured** `openrpc-discover.json` (not the current stale sample), with UAS's Swift types and worked examples layered on top per-method.
4. **Agent Task Protocol** stays a standalone doc/section, explicitly split into "Implemented today" (HTTP `/api/tasks/*`) vs "Planned" (`agent/task/*` JSON-RPC, SSE stream) — resolves C3/C4 by construction.
5. **Elements/UI Rendering Guide** (ELEM) stays mostly standalone — its Swift/SwiftUI content doesn't belong in a protocol reference; only its wire-schema section (element types) should cross-link into the JSON-RPC/event reference.
6. Fix the event-name contradictions (C1, C2) as a **content correction**, independent of any restructuring — this is the one item with active client-breaking risk today and doesn't require the merge to happen first.

**Risk note:** iOS is presumably already coded against **one** of these conflicting event catalogs (most likely the flat legacy names, since PROTO calls `event/*` "recommended" but not yet mandatory, and lifecycle.go's actual capability list uses `event/agent_log` etc., not UAS's `event/agent_started` etc. — meaning even the "recommended" JSON-RPC surface disagrees with itself across docs). Any merge that silently "picks a winner" between C1's three competing event vocabularies risks locking in the wrong one for a shipped client. Recommend confirming against actual iOS source (not available in this repo) before finalizing which event names are canonical, rather than trusting any one doc.

---

## 7. Unresolved questions

- Which event vocabulary does the shipped iOS client actually listen for today — flat (`claude_log`), UAS's `event/agent_started/output/stopped`, or the real `event/agent_log` etc. from lifecycle.go? Cannot determine from this repo; iOS source needed.
- Is `agent/task/*` JSON-RPC + SSE `/api/events/stream` genuinely planned (per PROTO's TODO list) or already abandoned in favor of HTTP-only `/api/tasks/*`? The recent commit (`8a8a4d1`, worktree-based agent spawning/task store/plan executor) only shipped the HTTP half — worth confirming with whoever owns the task feature roadmap before PROTOCOL.md's task section is trusted as forward-looking.
- Should `docs/api/samples/openrpc-discover.json` be regenerated now (cheap, `curl .../api/rpc/discover`) so any future consolidation has a non-stale baseline? It's 11 methods stale in one direction and 23 in the other.
- Is the `git.go`/`session_manager.go` double-registration of 10 identical `git/*` method names (both onto `rpcRegistry` in `app.go`) intentional (session_manager.go superseding git.go) or a latent bug/leftover from a migration? Affects whether `git.go`'s `GitService` should be deleted as dead code — separate from this doc task but discovered during it.
- Does swagger's annotation gap for `/api/auth/pairing/*`, `/api/tasks/*`, `/api/events/stream` reflect a deliberate choice (internal/ops-only endpoints not meant for public API docs) or an oversight? Determines whether PROTOCOL.md's hand-written coverage of these should be preserved long-term or whether swagger annotations should be added instead.

---

**Verification:** `git status --porcelain docs/` run at report completion — confirmed empty except the pre-existing untracked `docs/code-review-260610-concurrency-architecture.md` (unrelated, Task 12 scope).
