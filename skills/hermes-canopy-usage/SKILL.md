---
name: hermes-canopy-usage
description: >-
  How to actually USE Hermes Canopy (canopyd + PWA): entry points, run commands,
  working API paths, UI flows, CLI, the file-viewer subsystem, the LIVE Hermes
  gateway surface (GAP-050), and the pitfalls that waste time (stale deployed
  binary can crash-loop the service — GAP-069 outage, fresh-DB profile brick
  GAP-071, casing split, docs drift). Load this before touching the stack.
  Written from the 2026-08-17, 08-27, 09-10, 09-14, 09-16, 09-20, 09-21,
  09-22, 09-23, 09-24, 10-20, 10-23 and 11-20 deep dogfood runs.
version: 2.11.0
category: software-development
---

# Hermes Canopy — Usage Skill

Canopy OS: graph-native collaboration surface for human-agent work — and since
GAP-050/051 (2026-08-27) the **live interface of Hermes**: the Dashboard shows real
gateway runs, the chat composer starts REAL agent runs, SSE streams events, and
approvals resolve — with the gateway API key held server-side. Go backend
(`canopyd`) + React/TS PWA + PostgreSQL + live Hermes gateway (:8642).

## Cards surface (verified 2026-09-24, HEAD 3ab7e758)

Cards = structured-data nodes on a tree+node, stored in per-type SQLite
databases (`CANOPY_CARD_DATA_DIR`, default `~/.hermes/canopy/cards`). All
routes under `/api/v1/cards`, JWT required. The working pattern:

- Create: `POST /api/v1/cards {treeId,nodeId,appId,cardType,data}` (camelCase)
  → 201 bare object. **`actions` is NOT accepted at create** (`400 INVALID_JSON
  unknown field`) — declare actions with PATCH afterwards. Docs don't say this.
- Every PATCH/DELETE needs `If-Match: <revision>`; missing → 428, stale → 412
  (body carries the current card snapshot — re-read `revision` from it), empty
  body → 400 `CARD_PATCH_EMPTY`.
- Status machine: active→dismissed→active, {active,dismissed}→archived,
  archived terminal. PATCH/DELETE correctly 409 on dismissed/archived — but
  **POST /actions is NOT status-guarded (DF-57): it 200s and appends events on
  dismissed AND archived cards.** Don't treat archived as quiescent yet.
- Actions: `POST /api/v1/cards/{id}/actions {"handler":...,"payload":{...}}` —
  handler must match `actions[].handler` else 422; with no app adapter the
  action completes deterministically (event pair = the record).
- SSE: `GET /api/v1/cards/{id}/events` → `card_snapshot` frame first (no
  `id:` line), then `card_event` frames with `id:` = sequence; replay cursor =
  max(`after_sequence`, `Last-Event-ID`); idle heartbeat every 30 s.
- Export: `canopyd card export --out f.jsonl` (or `--snapshot-dir`) —
  in-process SQLite read, byte-deterministic, survives restarts. Use it as the
  git-friendly card history.

Frontend: `/cards` page (CardsPage.tsx) is a raw create/list form whose create
dialog demands a hand-pasted node UUID; CardActivityPanel (SSE) exists but
nothing mounts it (DF-59). Response JSON says `"type"` where docs/API.md says
`card_type` (DF-60).

## Topics & #references surface (verified 2026-09-23, HEAD 1fe262c5)

Six live routes are missing from docs/API.md entirely — recover shapes from
`internal/handler/reference_handler.go` / `internal/server/server.go:316-328`,
or use these (all proven against a live server):

- `GET /api/v1/trees/{tid}/references/autocomplete?prefix=q3&include=active|archived|all&limit=10`
  → `{"results":[{slug,title,match_type,status,node_count}]}`. Param is
  **`prefix`** (not q); empty prefix → 400 REFERENCE_PREFIX_TOO_SHORT.
  Archived topics are hidden unless include=archived/all.
- `POST /api/v1/trees/{tid}/references/resolve` body `{"content":"...#slug...","max_nodes":5,"with_context":true}`
  → 200 `{node_id,tree_id,references:[{reference:{raw,slug,offset,length},topic:{...}}],not_found:[...],too_many,total_nodes_in_scope}`.
  Takes RAW CONTENT (not nodeId). Archived topics resolve with `status:"archived"`.
- `POST /api/v1/trees/{tid}/references/inject` body `{"topic_ids":["uuid"],"references":["#slug"],"max_nodes":10}`
  → 200 `{context:{topics:[{topic_id,slug,nodes:[...],...}]},event_id}` + SSE
  `context_injected:<i>` per topic.
- `GET /api/v1/trees/{tid}/topics/search?q=<term>` → `{results:[{topic_id,slug,snippet:"<mark>x</mark>…",node_count,last_active_at,relevance}],total,query_time_ms}`.
- `GET /api/v1/trees/{tid}/topics/recent` → relevance-ordered recent topics.
- `GET /api/v1/trees/{tid}/topics/{topic_id}/preview` → `{snippets:[...],participant_count,node_count,last_active_rel}`.
  (Snippets strip the leading `#` — DF-53.)

Topic create: `POST /api/v1/topics {treeId,rootNodeId,title,description}`
(camelCase) → 201 bare object; the server DERIVES `slug` from title. Topic
archive: `DELETE /api/v1/topics/{id}` → **204 empty** (docs/API.md wrongly
says 200 + detail).

**⚠️ KNOWN P0 (DF-50): send-time persistence of #references is broken —
`node_resolved_refs` stays EMPTY because `resolved_by` FKs profiles(id) but
handlers pass the users.id JWT sub (FK 23503, WARN-only), and reply/fork
skip resolution entirely. Nodes carrying `#ref` still save fine (201), and
the compile path (`GET /api/v1/context/{node}`) re-scans content so topic
injection WORKS — it's only the resolved-link store + reference_* SSE events
that never fire. Don't build on resolved-refs queries until DF-50 lands.**

**⚠️ KNOWN P1 (DF-51): tree import 503s for any tree WITH edges** —
`POST /trees/import` of a real export dies on `edges.sequence_num NOT NULL`
(labelled "database unavailable"). Edgeless trees import fine (201).
Export/import round-trips are NOT a backup strategy until this lands; export
also omits topics (DF-54).

## Synthesis / merge, sync-snapshot, plugins, context compiler (verified 2026-09-24b, HEAD 76022a98, run 8)

- **Synthesis**: only via `POST /trees/{id}/merge` (node-create with
  `node_type:"synthesis"` → 400 sentinel). One txn: node + 1 reply edge +
  N synthesis edges; `merged_source_ids` echoes sources. Chained merges legal
  (a synthesis node can source another merge). Named errors:
  `SOURCE_TARGET_OVERLAP`, `MIN_SOURCE_NODES`, `TREE_MISMATCH`,
  `SOURCE_NODE_DELETED`. Create-tree REQUIRES `rootMessage.content` — a title-only
  body 400s `tree service: root message content is required`.
- **Context compiler**: `GET /context/{node_id}?budget=N` → `{content, manifest}`;
  the manifest (tokenBudget, tokensUsed, ancestry, manifestHash) is INSIDE
  `.manifest`, not top-level. `manifestHash` is stable across identical requests.
  `budget=0` → 400 INVALID_BUDGET; deleted node → 404.
- **Sync**: `GET /trees/{id}/sync?sinceHash=<64hex>` → 200 delta, 204 when
  current. **POST /trees/{id}/sync/snapshot 500s whenever the tree-state hash
  already exists** (DF-62: plain INSERT vs unique idx_snapshots_tree_hash;
  auto-snapshots after mutations usually win the race). Treat any
  non-mutated-tree snapshot as likely-500; re-snapshot after the next write.
- **Plugins**: the documented dev JWT (sub = USER uuid) 500s on
  `POST /plugins/` — FK `author_profile_id` needs a PROFILES id (DF-63).
  Working pattern: mint the same HS256 token with sub = the dev profile UUID
  (find via psql `profiles`, no route returns it). Lifecycle works as the docs
  table says: `{name}` = manifest name verbatim in `/versions`, `/activate`,
  `/disable`, `/archive`; `{name}` = SLUG in `/update`, `/rollback`; `{id}` =
  row UUID but **GET /plugins/{id} 404s any non-active row** (observed;
  undocumented opposite of the docs' "any status" claim). Rollback body needs
  `target_version` + `actor_profile_id`. GET /plugins/{name}/versions returns a
  BARE ARRAY despite docs' `{plugins:[...]}` (DF-64a).
- **Export/import**: clean trees round-trip (import → 201 flat summary
  `{treeId,nodeCount,edgeCount,topicCount,resolvedRefCount}`); ANY tree with a
  soft-deleted node exports edges to nowhere and import rejects the whole
  payload (DF-61). Don't rely on export→import for real trees yet.
- Approvals list routes answer `{"approvals":[],"limit":50,"offset":0,"total":0}`
  when empty — safe to poll.
- **Perf (hyperfine 20 runs, warm)**: merge 7.0ms, context compile 7.5ms,
  sync delta 6.9ms, graph stats 7.0ms — nothing user-noticeable.
- **Fresh-box install truth (bunker, 2026-09-24b)**: compose path real — build+up
  232s, health 200, full tree→merge smoke inside the container. Bunker
  specifics: DOCKER_HOST=unix:///run/bunker/<agent>/docker.sock (systemd unit
  may bounce); published :8092 RSTs from the agent user — smoke INSIDE
  canopy-server with busybox `wget --header "k: v"` (space, not `=`).

## Entry points

| Entry | How | Notes |
|---|---|---|
| PWA (dev) | `cd frontend && npm run dev` → http://localhost:5173 | Vite proxy → `:8091`, auto-injects dev JWT — zero auth |
| PWA (single binary) | `make build-ui` → `./bin/canopyd serve` → open `http://localhost:8091/` | the SPA is embedded (`-tags embedui`); needs Node 22+ at BUILD time only; see the next section |
| API | `curl :8091/api/v1/...` with `Authorization: Bearer <dev-jwt>| JWT: HS256, secret `dev-secret-change-me`, sub `00000000-0000-0000-0000-000000000001` (README one-liner)|
| CLI | `CANOPY_SERVER_URL=http://localhost:8091 CANOPY_TOKEN=<jwt> ./bin/canopyd tree list` | server default :8080 — set the env vars! |
| MCP | `POST /api/v1/mcp` JSON-RPC 2.0 | `tools/list` → list_trees, get_tree, create_node, list_topics, get_graph_stats, list_approvals, list_cards — **see the MCP section below before wiring a real client** |
| Gateway | `GET /api/v1/gateway/status` etc. | canopyd proxies the live Hermes gateway; key held server-side |

## Desktop shell — Wails v3, Mode B (verified 2026-11-29, HEAD fb49d27b, run 20)

The Phase 5 scaffold is now IN the tree (landed `7bc72a06`, 2026-11-23):
`cmd/canopy-desktop/` (nested Go module, `go 1.26.0`, `replace ../..`),
`wails.json`, `internal/wailsbridge/` (backend supervisor + signed release-feed
adapter + `DesktopService` IPC), generated `frontend/wailsjs/` bindings,
`scripts/validate-wails-desktop.py`, and the `validate-wails-desktop` /
`test-wails-desktop-contract` / `build-wails` Make targets. Read
`docs/DESKTOP-WAILS.md` first; it is honest about what is host-gated.

What was measured on a 16-core Ryzen host (go1.26.5, `wails3 v3.0.0-beta.34`,
NO GTK4/WebKitGTK SDKs):

- `make validate-wails-desktop` → OK in 0.04 s.
- `make test-wails-desktop-contract` → ok, 4.29 s wall (compile included).
- `make build-wails` → rc=2 with the intended fail-loud prerequisite message
  (Linux needs `pkg-config gtk4 webkitgtk-6.0`); the documented
  `sudo apt install libgtk-4-dev libwebkitgtk-6.0-dev libsoup-3.0-dev` resolves
  on Ubuntu 26.04.
- The server-mode shell (`CGO_ENABLED=0 go build -tags server,production`) is a
  REAL supervisor: it resolves canopyd, starts `canopyd serve` on a loopback
  port, health-polls it, and points the window URL at the child
  (`cmd/canopy-desktop/main.go:167`). Child ready = 131 ms warm, 3.5 s on a
  brand-new DB (49 migrations); SIGTERM stops the child cleanly.
- With an `-tags embedui` canopyd the window URL serves the SPA (200
  text/html, 941 B). With the repo's shipped `bin/canopyd` (`make build`,
  API-only) it is a 404 — see pitfalls.

Pitfalls (rows filed, all three measured not guessed):

- **DF-102 (P1):** `docs/DESKTOP-WAILS.md` provisioning never builds canopyd
  with `-tags embedui`, so the documented Mode B path opens a window on a 404.
  The shell does not preflight the child's `/`. Fix your run: `make build-ui`
  first, then build the shell, then pass `-canopyd bin/canopyd`.
- **DF-103 (P2):** the `-canopyd` flag help says "next to this binary, then
  PATH" but `ResolveBackendBinary` (internal/wailsbridge/backend.go:243) is
  PATH-only. Launching `bin/canopy-desktop` with the sibling `bin/canopyd`
  present still fails `exec: "canopyd": executable file not found in $PATH`
  unless the dir is on PATH or you pass `-canopyd`.
- **DF-104 (P3):** the documented build injects no ldflags —
  `canopy-desktop -version` prints `dev (commit , built )`, and that same
  string is the Wails updater's `CurrentVersion`.

Working recipe for a Linux host without the WebView SDKs (what actually ran
here; the native window itself still needs the SDKs and is NOT verified):

```bash
make build-ui                                   # bin/canopyd WITH the SPA
cd cmd/canopy-desktop
CGO_ENABLED=0 go build -tags server,production -o ../../bin/canopy-desktop .
cd ../..
DB_HOST=127.0.0.1 DB_PORT=5437 DB_USER=canopy DB_PASSWORD=canopy DB_NAME=<scratch> \
  ./bin/canopy-desktop -canopyd "$PWD/bin/canopyd" -addr 127.0.0.1:18111
```

Server mode starts a Wails HTTP server (default :8080, `WAILS_SERVER_PORT`
overrides) whose assets are empty by design — the app content is the child's
SPA on `-addr`. Native `.dmg`/`.msi` packaging, code signing, and the updater
restart-swap remain host-gated per the doc.

## Embedded single-binary SPA (verified 2026-10-20, HEAD 7eecdfac, run 17)

`make build-ui` (Makefile:65-71) builds the Vite SPA, stages it at
`internal/webui/dist`, and compiles it in with `-tags embedui`
(`internal/webui/spa_embed.go`). Result: ONE process serves the app and the API
on the same port — no Vite dev server, no reverse proxy, no second static host.
Build cost measured: 14.5 s wall on a load-15 box (frontend 1.38 s).

```
make build-ui && DB_* HTTP_ADDR=127.0.0.1:8093 ./bin/canopyd serve
# boot log says it plainly:
#   INF embedded web UI enabled: serving the built SPA on the API port
```

- **Plain `make build` is still API-only** — `spa.go` returns the API-only
  fallback when the embed is absent, so a binary without `-tags embedui`
  answers `404 ROUTE_NOT_FOUND` on `/`. If the UI 404s, you built the wrong target.
- **What it serves on the API port** (all verified live): `/` `/trees`
  `/tree/<uuid>` → the 688 B index shell (history fallback, so a deep link
  survives a refresh); `/assets/index-*.js` (1.03 MB single bundle) +
  `/assets/index-*.css` + `/sw.js` + `/manifest.webmanifest`; `/health`
  `/healthz` `/version` are never shadowed; `/metrics` 404s unless
  `METRICS_ENABLED=true` (unchanged); `/ws` and `/mcp` are reserved prefixes;
  unknown `/api/*` → JSON 404 envelope (never HTML); traversal paths
  (`/../../etc/passwd`, `/assets/../..`) return the shell, never a file, and
  there is no directory listing.
- **Auth in the embedded SPA:** the production bundle reads
  `localStorage['canopy.token']` (or a build-time `VITE_API_TOKEN`);
  there is no dev-proxy injector in this path. Paste a minted dev JWT into
  `localStorage['canopy.token']` and reload — that is the whole login.
- **Orphan-root trap (DF-HERMES-CANOPY-93):** with a node SELECTED, the
  composer's **Send** still creates a NEW ROOT (`parentId: null`) — selection
  only feeds "Run with context" and the context panel. Branching happens only
  through the canvas ghost slot labelled **Add reply** (placeholder flips from
  `Message…` to `Reply…`). Three Sends with a node selected = three roots, no
  edges. Check the header (`N nodes · M edges`) or `GET …/nodes` before trusting
  what you typed where.
- **Share-by-email is a dead end on a fresh instance (DF-HERMES-CANOPY-89):**
  the dialog only sends `email`; dev-mode provisioning
  (`internal/db/user_repo.go:101-113`) inserts users with `email = NULL` and
  nothing in the repo ever sets it, so every invitee 404s
  `INVITEE_NOT_REGISTERED` — even after they "sign in once" as the message
  instructs. The working path is API-only:
  `POST /api/v1/trees/{id}/share -d '{"user_id":"<uuid>","permission":"viewer"}'`
  → 201. Use that to build a real viewer for permission tests (a viewer is
  blocked with `403 VIEWER_READ_ONLY` on flat `/nodes` PATCH/DELETE/reply/fork —
  DF-84 holds).
- **An invitee can be created without any register/login route:** mint a JWT
  with a new `sub`, make one authenticated call, and the user row appears
  (display_name `Hermes user <uuid>`). Useful for multi-user probes.
- **The README contradicts this** (twice: Quick Start note + Production note
  say "API-only … does not serve the PWA" and send you to
  `deploy/reference-proxy.py`). `grep -rn 'build-ui' --include=*.md .` finds
  nothing — the docs leg of UI-SPA-1 was never written (DF-HERMES-CANOPY-90).
  Trust the binary and this section over README §Production for the local case.

## MCP surface (verified 2026-09-22, HEAD 027f3b1b)

- Transport is plain JSON-RPC 2.0 over HTTP POST (stateless): every call is
  independent, `initialize` negotiates 2025-06-18 (also echoes legacy
  2024-11-05), notifications get `202 Accepted` + empty body.
- 7 tools: `list_trees`, `get_tree`, `create_node`, `list_topics`,
  `get_graph_stats`, `list_approvals`, `list_cards`. There is NO
  create_tree/card-write via MCP — seed those over REST first.
- **KNOWN BREAK (DF-45, open at time of writing): `tools/call` results omit
  the spec-mandated `content` array, so the OFFICIAL MCP SDK (python `mcp`
  2.2.0 streamable-HTTP client) rejects every call client-side with
  `CallToolResult: content Field required`.** Raw curl works and writes land.
  Check the board row before wiring a real SDK client; use raw JSON-RPC if the
  row is still open.
- MCP has no membership precheck on `create_node`: a bogus `tree_id` returns
  `-32000 "database unavailable: … fk_nodes_tree"` (DF-48) — read it as
  "tree not found / not a member", NOT as a server outage.
- Real-client snippet that WORKS once DF-45 is fixed (streamable HTTP, auth
  via an auth-aware httpx client — the SDK client does not take headers
  directly):
  ```python
  import httpx
  from mcp import ClientSession
  from mcp.client.streamable_http import streamable_http_client
  client = httpx.AsyncClient(headers={'Authorization': 'Bearer <jwt>'}, timeout=30)
  async with streamable_http_client(url, http_client=client) as streams:
      read, write = streams
      async with ClientSession(read, write) as s:
          await s.initialize()
          tools = await s.list_tools()
  ```

## Production deploy path (verified 2026-09-22)

- `cd frontend && npm run build` → `frontend/dist/` (build exit 0, ~1 min);
  `deploy/reference-proxy.py --dist frontend/dist --port 3000 --api
  http://127.0.0.1:8096` serves the SPA + same-origin API + streaming SSE
  (verified `node_added` events through it). No-creds → 401 with Basic gate.
- **KNOWN BREAK (DF-46, open at time of writing): the documented
  `--token` + `--require-auth-user/password` combo never injects** — the
  validated Basic header counts as "client sent Authorization", so canopyd
  401s every API call. Until fixed: put the token in the CLIENT (localStorage
  or build-time), or run the proxy gate-less on loopback.
- Node `metadata` in API responses is a BASE64 STRING (`"e30="` = `{}`) even
  though the docs' node examples show an object (DF-47). Decode before use —
  the frontend does this in `frontend/src/lib/nodeMeta.ts`.

## Live Hermes gateway surface (verified 2026-08-27)

- `GET  /api/v1/gateway/status` — connectivity + run counts
- `GET  /api/v1/gateway/runs` — run registry (newest first)
- `POST /api/v1/gateway/runs` — `{"message", "session_id"?}` → starts a REAL
  Hermes run (202 + run_id). **Real tokens — keep prompts tiny.**
- `GET  /api/v1/gateway/runs/{run_id}` — record with event history
- `GET  /api/v1/gateway/runs/{run_id}/events` — SSE (history replay + live fan-out)
- `POST /api/v1/gateway/runs/{run_id}/stop` — interrupt a RUNNING run
  (→ `{"status":"stopping"}`, record becomes `cancelled`)
- `POST /api/v1/gateway/runs/{run_id}/approval` — `{choice, approval_id?}`

Browser path: `http://localhost:5173/api/v1/gateway/...` proxies identically.
Dashboard flow: type in the chat composer → real run starts → SSE streams →
output appears. Zero console errors in the 2026-08-27 probe.

### Gateway round re-verification (2026-09-26, live gateway)

- **P0 live caveat: any tool-using run dies canopy-side** (DF-HERMES-CANOPY-66).
  The gateway emits `"error": false` (bool) on `tool.completed`; `RunEvent.Error`
  string in internal/gateway/sse.go can't decode it → run.observe_error → status
  `disconnected`. Only tool-less prompts ("Reply with exactly: ok") complete
  end-to-end. Check DF-66's status before trusting chat in the UI.
- `node_id` on POST runs opts into the context compiler — the 202 response
  carries the full compiled manifest + `manifestHash`. The tree UI's
  "Run with context" (GAP-084/096) opens an audit dialog with the same
  manifest (budget, hash, included sources) before sending. Verified good.
- Run output is NOT persisted into the tree (DF-HERMES-CANOPY-67): user
  messages become nodes, agent answers live only in the run registry. Poll
  `GET /api/v1/gateway/runs/{run_id}` for the output.
- Raw gateway calls need `{"input": ...}` — canopyd's docs say `message`
  (P1, DF-HERMES-CANOPY-68). Model catalog reports no window → budget
  derivation inert unless `CONTEXT_MODEL_WINDOWS` is set.
- Perf: runs list 7.3 ms ± 0.5 ms warm (hyperfine 20), compile POST 4–101 ms,
  SSE first event ~2 s. Nothing slow.

### 2026-11-20 round (HEAD c605da2d, schema 49, live gateway)

- **NEVER send `includeCards=true` to `GET /api/v1/context/{node_id}` until
  DF-HERMES-CANOPY-98 closes.** One request deadlocks the compile (no timeout,
  no log, /health stays 200) and permanently wedges the WHOLE cards store for
  the process lifetime — card GET/PATCH/LIST/CREATE hang on every tree
  afterward, even card-less ones. Only a restart clears it; the duration
  histogram never sees the hung request. Attribution recipe: plain compile
  (healthy) → includeCards with an 8s client cap (000) → card GET with a 5s
  cap (000) → trees list (200) ⇒ wedge; restart before testing anything else.
- **Node-linked gateway runs (POST /api/v1/gateway/runs with node_id) fail at
  ~30s canopy-side while the gateway completes** (DF-HERMES-CANOPY-99;
  internal/gateway/client.go:65 Timeout: 30s on the SSE read). Attribution:
  compare canopyd's run record with the gateway's own /v1/runs/{id} — when
  canopyd says failed/deadline and the gateway says completed with output, it
  is this cap. Plain (18s) and tool runs (14s) fit; DF-66's fix is confirmed
  live (tool run completes with output).
- **POST /api/v1/gateway/runs answers two 202 shapes** (DF-100): bare run
  object without node_id, `{"run": {...}}` with it. Parse `.run.run_id`
  defensively; docs show neither shape.
- **Profiles POST /api/v1/profiles (DOC-16) verified**: 201 bare snake_case
  row, duplicate name → 409 DUPLICATE_PROFILE_NAME, unknown field → 400
  INVALID_BODY naming the field. `GET /api/v1/profiles` answers 405 — the
  list surface lives elsewhere; do not trust a docs-only route.
- **Budget transparency verified real**: budget=32 on a 92-token context
  omits 1 node with omittedReason="budget" + truncationMarkers + warnings
  populated; manifestHash stable across identical compiles.
- **Resume instrument (OBS-4) is live but burst-invisible**: windows open on
  the first tree-scoped read after a 5-minute idle gap (hardcoded
  DefaultResumeIdleGap) and complete on the next context compile. In a
  bursty probe session count=0 is correct, not broken. First observation
  measured: 1.017s wall including a deliberate 1s dwell; server part ~25ms.
- **Deploy staleness recurred** (DEPLOY-STALE-1-R2): the auto-deploy gate
  allowlists 3 bookkeeping files but untracked fleet debris (foreman wave
  manifests, stray lane dumps) keeps STALE_BLOCKED alive — live :8091 ran
  52h behind master. Check `systemctl --user status canopy-deploy-check`
  before trusting the deployed surface to have a feature the board says
  shipped.

## Verified working flows (2026-08-17 + 2026-08-27)

- **Create tree (API):** `POST /api/v1/trees` body
  `{"title","description","rootMessage":{"content","contentFormat":"markdown","nodeType":"message"}}`
  → 201 with `root_node_id`. **rootMessage is REQUIRED and must include nodeType.**
  **camelCase here.**
- **Create node (this is ALSO the reply path):** `POST /api/v1/trees/{id}/nodes`
  body `{"parent_id","content","node_type":"message","edge_type":"reply"}`
  → 201 `{node, edge}`. **snake_case here.** NOTE: `parent_id: ""` (empty
  string) is accepted as absent → silently creates a ROOT-level node
  (GAP-072: should 400). Don't pass empty strings.
- **Fork (tree-scoped):** `POST /api/v1/trees/{tree_id}/nodes/{node_id}/fork`.
  Fork only works on nodes that already have ≥1 child (leaf fork → 400
  VALIDATION_ERROR, documented).
- ✅ **`POST .../nodes/{node_id}/reply` (tree-scoped) is REAL since tick 429
  (GAP-065 FIXED, commit cc581a4):** mounted on the production router and
  guarded by `route_parity_test.go`. The 2026-09-10 phantom-route finding is
  historical. Node-create with `parent_id` remains the PWA composer path.
- **Context manifest (headline feature):** `GET /api/v1/context/{node_id}` →
  `{content, manifest:{tokenBudget, tokensUsed, ancestry:[...]}}`. In the UI: click a
  canvas node → "Context | N / 8,000 tokens" panel.
  → *Amended 2026-09-17 (GAP-080 phase 5a):* the manifest object above is
  unchanged; it now also carries `manifestHash`, a stable 64-hex sha256 over
  the content-bearing fields (excluding `requestId`/`compiledAt` and itself).
  The panel and the run indicator both render its first 12 chars, so a preview
  compile and a run record can be compared at a glance; the full value is in
  each element's `title`. See `docs/API.md` § Compile Context.
- **Topics:** list `GET /api/v1/topics?tree_id=...`; create `POST /api/v1/topics`
  camelCase `{treeId, rootNodeId, title, description}`.
- **Export:** `GET /api/v1/trees/{id}/export` (NOT `/api/v1/export`); import
  `POST /api/v1/trees/import`.
- **Browser:** trees are clickable cards on `/trees` (not `<a>` links). Create-Tree
  dialog works (GAP-040 FIXED — title + root message required, Create disabled
  until both filled). Composer = `textarea` + send button. Canvas nodes =
  `.react-flow__node`. Keys: `⌘0` fit, `j/k` move, `h/l` drill, `m` merge, `?` help.
- **CLI:** `tree create <name> --content <text>` (content mandatory), `tree list`,
  `tree navigate <id>` (hierarchy output), `tree delete <id>`, `--help` works
  (GAP-042/045 FIXED).

## File-viewer subsystem quick reference (verified 2026-09-14, HEAD 9bbe3dc)

Source of truth `internal/fileviewer/handlers.go` (UNDOCUMENTED elsewhere — GAP-071).
All require auth AND an acting profile (fresh DBs: see pitfall #9 seed).

| Method | Path | Verified behavior |
|---|---|---|
| POST | `/api/v1/files/upload` | multipart `file` (+optional `filename`,`declaredMime`,`sourceMessageId`) → 201 `{file:{id,sha256,mimeType,viewerHint,…}, was_deduped, stream_url, expires_at}`; re-upload of identical bytes → `was_deduped:true` |
| POST | `/api/v1/files/resolve` | JSON `{hash_ref:{profile_id,sha256}}` or upload variant |
| POST | `/api/v1/files/resolve/batch` | batch of the above |
| GET | `/api/v1/files` | list (empty DB without profile seed → 404 PROFILE_NOT_FOUND) |
| GET | `/api/v1/files/recents` | ONLY populated by access-log POSTs, not uploads |
| GET | `/api/v1/files/{id}` | 200 metadata |
| GET | `/api/v1/files/{id}/stream` | 200 bytes; `Range: bytes=0-9` → 206 + `Content-Range` |
| GET/POST | `/api/v1/files/{id}/access` | POST body `{action:"open\|download\|…", viewer_slug:"code"}` → 201; GET = log |
| GET | `/api/v1/viewers` | built-in registry (audio_video, code, image, json, …) with `supportsMime`/`supportsExtensions` |
| GET | `/api/v1/viewers/{slug}` | one viewer |
| POST | `/api/v1/viewers/dispatch` | JSON `{"file_id":"…","tree_id":"…"}` → 200 `{viewerSlug, renderType, bundlePath, isBuiltIn,…}` |

## Multi-user collab / workspace / MLS surface (verified 2026-09-20)

Two-identity walkthrough recipe (Alice + Bob JWTs, distinct subs), the working
sequence and every verified shape live in `docs/dogfood/2026-09-20-integration.md`.
Short version:

- **Second+ users need hand-seeded `users` rows** on fresh DBs (bootstrap only
  provisions `…0001`): `INSERT INTO users (id, hermes_user_id, email,
  display_name, is_active) VALUES ('<sub>','<sub>','<e>','<n>',true)` — the
  `hermes_user_id = JWT sub` convention is only in `internal/db/bootstrap.go`.
  Without it: reads 200, first WRITE 500s on `workspaces_owner_id_fkey`.
- **Workspace collab (real, `/api/v1/collab`):** POST create (admin), GET
  non-member → 403 `NOT_WORKSPACE_MEMBER`, PATCH, POST `/{ws}/invite` →
  `{token,expires_at}` (7d), POST `/{ws}/join?token=` → 200, GET `/{ws}/members`
  → roles admin=2/member=1. **NOT in docs/API.md at all** (read
  `internal/handler/collab_handler.go`).
- **Tree share:** `POST /api/v1/trees/{id}/share`
  `{"email":"…","permission":"viewer|editor|admin"}` → 201. Grantee node
  WRITES work; GET tree still 403s (DF-36). SPEC-API-06's own invite/member
  endpoints are NOT mounted (404 page not found — DF-37).
- **MLS (DF-35: mechanics only, NOT real MLS):** create/join/leave/epoch and
  the `mls:welcome_message` SSE broadcast work; **cross-member decrypt is
  impossible** (sender-only; other members get 500 gcm auth failed).
  `ratchet_tree` null; NOT RFC 9420 despite the shapes. Requires `profiles`
  TABLE rows — no API creates them; seed SQL is in
  `internal/handler/mls_integration_test.go` (`ensureProfile`). The API's
  "profiles" endpoints write `profile_route` (unrelated concept;
  one-active-per-workspace). Re-verified 2026-10-02 (11th run): encrypt
  requires `plaintext_base64` (docs' `plaintext` 400s); decrypt takes the FULL
  MLSCiphertext object, not a bare base64 string; tampered ciphertext → 500
  (DF-76). Create-group failure mode is WORSE than DF-35 recorded: a failing
  create still inserts the group row (non-atomic), so error retries seed
  orphan groups and GetByWorkspace then returns one at random (DF-75) — after
  any 500 from `POST …/mls/groups`, check
  `select group_id from mls_groups where workspace_id='…'` and delete orphans
  before retrying. Working body: `{"admin_public_key":"<32B ed25519 b64>",
  "creator_profile_id":"<canopy profiles.id via psql>"}` (DF-78).
- **Channels (`/api/v1/workspace/channels`):** global `general`/`agents` for
  ANY authenticated user (not workspace-scoped); POST `/{ch}/message` → 202;
  SSE `/{ch}/feed` is LIVE-ONLY (no history replay — connect before sending).

## Known pitfalls (updated 2026-09-10)

1. **Fresh DB + first write = 503 "database unavailable" — root-caused
   (GAP-064):** the tree-create tx's `tree_members` insert hits FK
   `tree_members_user_id_fkey` because nothing provisions the dev user
   (`00000000-…-0001`) for a NEW database. `/health` stays 200, server log
   stays silent. Fix before first write on any fresh DB:
   ```sql
   INSERT INTO users (id, hermes_user_id, display_name)
   VALUES ('00000000-0000-0000-0000-000000000001','dev','Dev User')
   ON CONFLICT (id) DO NOTHING;
   ```
   (The live :5437 DB has the row — from `scripts/seed-demo-data.sql` after the
   tick-416 wipe. `make test`/integration tests seed their own users, which is
   why CI never caught this.)
2. **The deployed binary may be STALE (GAP-052 class; recurred 09-10 as
   GAP-067):** the live stack runs `/home/kara/bin/canopyd` via
   `systemctl --user canopy-canopyd` — NOT the repo binary. On 09-10 it was 7
   days old and 404'd `/health/relay` while the board said FTR-05 COMPLETE.
   Probe: `curl -s :8091/health/relay -o /dev/null -w '%{http_code}'` (404 =
   stale). Fix: `make deploy`. The skill's old advice (manual cp + restart) is
   superseded — `make deploy` does build → atomic install → restart → /health
   poll → gateway smoke.
3. **camelCase vs snake_case (GAP-053, mostly fixed):** tree-create + topics =
   camelCase; node endpoints accept BOTH casings now and unknown-field errors
   name the field (`json: unknown field "title"`). Still: check struct tags in
   `internal/handler/node_handler.go` when in doubt.
4. **contentFormat accepts only `markdown`** (default; GAP-055). `"text"` → 400.
5. **Gateway run registry is in-memory (GAP-054):** canopyd restart wipes run
   history; stop on a completed run → 404 run_not_found (misleading).
6. **`make test` times out on healthy code (GAP-037):** handler package needs
   >120s; use `go test ./internal/... -timeout 300s` or `make test-short`.
7. **E2E battery has ZERO gateway coverage** — it passed while the gateway
   surface 404'd. Don't trust E2E green as proof the gateway works; probe it
   directly.
8. **✅ compose works without `.env` since ce3e1dc (GAP-068 FIXED, verified
   09-14 on a fresh bunker clone):** `docker compose up -d --build` comes up
   clean; `cp .env.example .env` is now optional (docs still recommend it).
9. **File-viewer subsystem is UNDOCUMENTED and bricks on fresh DBs
   (GAP-071, 09-14):** the 12 `/api/v1/files` + `/api/v1/viewers` routes are
   in NO doc (source of truth: `internal/fileviewer/handlers.go`). Every
   call needs an ACTING PROFILE: JWT sub → `profiles` row +
   `profile_route` row tied to a `workspaces` row. Fresh DBs have none →
   404 PROFILE_NOT_FOUND everywhere; `POST /workspaces/{ws}/profiles`
   500s (`fk_profile_route_workspace`) because the workspaces row is never
   created. Until GAP-071 is fixed, seed by hand:
   ```sql
   INSERT INTO workspaces (id, name, slug)
     VALUES ('<uuid>','ws','ws') ON CONFLICT DO NOTHING;
   INSERT INTO profiles (id, owner_id, name, display_name)
     VALUES ('<uuid>','00000000-0000-0000-0000-000000000001','dev','Dev')
     ON CONFLICT DO NOTHING;
   INSERT INTO profile_route (workspace_id, profile_name, is_active)
     VALUES ('<uuid>','dev',true) ON CONFLICT DO NOTHING;
   ```
   Then it works: upload → 201 (sha256 dedup, viewerHint), dispatch → 200,
   stream → 200/206 Range, access-log POST → recents populates (uploads
   alone do NOT appear in /files/recents).
10. **STALE BUILD can take the service DOWN (GAP-069 outage, 09-12→09-14):**
    canopyd embeds its migrations and REFUSES to start if the DB schema is
    newer than the binary. Migrations 43–46 (file-viewer, 4ac2f15) were
    applied to the SHARED live :5437 DB by the E2E/foreman run; the deployed
    binary (embeds 42) then crash-looped ~37h, silently, ≈27k restarts.
    Diagnosis: `systemctl --user status canopy-canopyd` +
    `journalctl --user -u canopy-canopyd -n 20` (STALE BUILD names both
    versions). Fix: clean worktree → `make deploy`. NEVER roll the DB back.

## Install truth (fresh machine, verified 2026-09-23 bunker las-bunker-03)

- Bare Debian + git + Node 22 but NO Go: README Quick Start's `make build`
  fails with `make: go: No such file or directory` (Go is not a listed
  prerequisite — DF-55). The path that WORKS with zero toolchain:
  SELF_HOST Option 1 — download `canopyd_linux_amd64` from releases (5 s),
  `chmod +x`, run (skip the documented `sudo mv /usr/local/bin/` — a fresh
  user has no sudo; `~/bin` is fine).
- Release binary + `docker run postgres:16-alpine` (Quick Start block) +
  `canopyd serve` → healthy in <1 s, 48 migrations embedded, CLI create/list
  pass end-to-end.
- First-boot cosmetic: `/health` reports `schema_version:0` (embedded 48) on
  a virgin DB; settles to 48/48 on later boots.

## Stack hygiene (updated 2026-09-14 — the :5437 advice below was REVOKED)

- 🚨 **NEVER point E2E/foreman/test runs at the LIVE :5437 DB.** The old
  advice ("canonical E2E DB is the compose PG on :5437") caused the GAP-069
  outage: a test run migrated it to schema 46 and the deployed binary
  refused to start for ~37h. Stand up a throwaway postgres instead:
  `docker run -d --name canopy-test-pg -e POSTGRES_USER=canopy -e POSTGRES_PASSWORD=canopy -e POSTGRES_DB=canopy -p 127.0.0.1:5438:5432 postgres:16`
  Fresh DBs now work out of the box for the core flows (GAP-064 fixed:
  dev user auto-seeded when JWT_SECRET is the dev default). The file-viewer
  surface still needs the GAP-071 hand-seed on fresh DBs.
- After ANY change touching `internal/`, `cmd/`, `migrations/`: run
  `scripts/check-deploy-staleness.sh`; deploy with `make deploy` (clean
  worktree only — it refuses dirty trees). Check
  `systemctl --user is-active canopy-canopyd` afterward.
- Don't restart the running stack during foreman ticks; the E2E loop owns it.
- Clean up scratch trees/topics via API DELETE (204).
- The demo tree is E2E-only (GAP-051); the live DB should show real Hermes data.

## Operator verbs: docs-drift check + `db export-sqlite` (verified 2026-10-23, HEAD bcf6edd2, run 18)

Two operator surfaces a maintainer meets before any product feature. Both are real; both
have a trap that costs a full retry ladder if you trust the green.

### `make docs-check` (scripts/docs-check.py) — trust it for what it does, not for "docs are true"

Green on an unmodified tree (`PASS (14 docs pages, 12 canopyd commands, 11 Makefile
targets, 37 environment variables)`, 0.3 s). It genuinely FAILs on: a documented flag the
binary does not list, an Environment Variables row with no read site, a missing docs-index
row, and a README missing its single `docs/README.md` link. It does **not** catch
(`DF-HERMES-CANOPY-96`): a documented verb that does not exist (`canopyd tree lst` passes —
the checker resolves the longest *prefix* and then only compares flags), a variable that is
merely a substring of a real one (`CANOPY_DB` passes off `os.Getenv("CANOPY_DB_DRIVER")`),
a relative link to a docs page that does not exist, or any `canopyd` example written in a
**blockquoted fence** (`> ```bash`) — which is how the README documents `card export` and
`db export-sqlite`, the two newest CLI exceptions.

What to do: before claiming docs are verified, ALSO run the documented command itself
(`./bin/canopyd <verb> --help`, then the command with a scratch arg) — the help surface is
what the checker compares against, so a green check plus a stale `bin/canopyd` proves
nothing. Write new `canopyd` examples in a line-leading ```` ```bash ```` fence, or they
will never be validated.

### `canopyd db export-sqlite --sqlite-path <new file>` — faithful, fast, and only for a QUIET instance

- **Faithful**: independent comparison at 50,337 nodes / 337 edges — every column of every
  row equal to PostgreSQL, `sha256(content) == content_hash` for all rows, `integrity_check`
  ok, `foreign_key_check` clean, 60 KB and unicode payloads byte-intact.
- **Contract**: rc=0 success · rc=1 export failure (non-empty target, unreachable PG) ·
  rc=2 usage (missing `--sqlite-path`, unknown `db` subcommand, `--sqlite-path` vs `--dsn`
  disagreeing). `--dsn` is a working alias. A zero-byte target is accepted; a non-empty one
  is refused by name; the target directory is created; no temp files survive.
- 🚨 **It cannot run against a LIVE instance**: the exporter reads the four tables in four
  independent statements with no source-side snapshot (`internal/db/sqlite/export.go:74-93`),
  so with writes in flight it fails 24/24 in this run — `insert edges: … FOREIGN KEY
  constraint failed (787)` or `row count mismatch for nodes: PostgreSQL=N SQLite=N-1`. Those
  messages mean *the graph changed mid-export*, NOT corruption. **Quiesce writes (or stop the
  service) first**, or expect to retry forever (`DF-HERMES-CANOPY-97`). It never published a
  torn file — every failure was loud.
- **Cost**: ~51k-node graph = 2.5 s warm (4.5–4.9 s first run, cold page cache); 5.3k = 0.3 s;
  29 nodes = 0.15 s. One transaction, so the destination medium barely matters (tmpfs 2.3 s
  vs NVMe 2.5 s, same user CPU).
- The exported file is an artifact for inspection/migration, not a server: `CANOPY_DB_DRIVER=sqlite`
  still refuses full startup by design (GAP-097). Verify a backup by comparing it against the
  source per-column, never by trust in the "SQLite export complete" line.

## Docs truthfulness ranking

`docs/API.md` is accurate (routes, schemas, quirks — including the gateway surface
§14). `docs/INTEGRATION.md` §6 curl walkthrough is now correct (fork path fixed).
When in doubt, read `internal/server/server.go` mounts — it's the ground truth for
routing.
