# Dogfood integration report — desktop shell (FTR-06 Phase 5), 2026-11-29
Tick `hermes-canopy-dogfood-2026-11-29-15-38-38` · HEAD `fb49d27b` (= `origin/master`) ·
lane workdir `/home/kara/.hermes/stand-in/dogfood/hermes-canopy` (board symlink → `/home/kara/hermes-canopy/.coding-hermes/board`).

## Promise

`docs/DESKTOP-WAILS.md` (SPEC-FTR-06 Phase 5) promises an **additive Mode B
distribution**: a Wails v3 native desktop shell that supervises a regular
`canopyd serve` child, opens a native window on the child's SPA, and shares the
signed `latest.json` update feed with the embed/PWA mode — with a **fail-loud,
documented build surface** (`make validate-wails-desktop` /
`test-wails-desktop-contract` / `build-wails`) that never silently falls back
to the embed build.

The testable claim for a Linux user: *follow the docs, build the shell, launch
it, and the window shows the app.*

## What I did (real use, not tests)

Host: Ryzen 7 7840HS, 16 cores, loadavg 8.14 at measurement; go1.26.5;
`wails3 v3.0.0-beta.34` present on PATH; GTK4/WebKitGTK-6.0 **absent** (as the
doc says for fleet Linux hosts).

1. `make validate-wails-desktop` → `OK: wails desktop packaging contract
   consistent` (0.04 s).
2. `make test-wails-desktop-contract` → `ok ... 0.008 s` in-test, 4.29 s wall /
   14.74 s user including the nested-module compile (CGO off).
3. `make build-wails` → rc=2 with the documented fail-loud message
   (`FAIL: Linux WebView SDKs missing … sudo apt install libgtk-4-dev
   libwebkitgtk-6.0-dev`). The documented apt command itself resolves on this
   host (Ubuntu 26.04/resolute) in an `apt-get -s install` dry run.
4. Built the host-independent cell myself exactly as the doc states
   (`CGO_ENABLED=0 go build -tags server,production .`, 0.50 s warm) and **ran
   it** — the closest a Linux host without the WebView SDKs can get to using
   Mode B. It is a real supervisor: it resolved a canopyd binary, started
   `canopyd serve` as a child on a loopback port, health-polled it to 200, and
   opened the Wails application surface with the window URL pointed at the
   child (`cmd/canopy-desktop/main.go:167`).
5. Drove three arms against isolated scratch DBs (`canopy_scratch_df29`,
   `…_df29b`) and a scratch HOME/file-root:
   - **A** default resolution with `bin/canopyd` sitting next to the shell but
     not on PATH;
   - **B** an `-tags embedui` canopyd, warm DB;
   - **C** the same embedui canopyd, brand-new DB (cold, 49 migrations).
6. Shutdown: SIGTERM to the shell → child terminated, listening sockets gone
   (checked 2/2 arms).

Numbers and the load stamp: `.coding-hermes/board/evidence/dogfood-2026-11-29-153838/perf-samples.txt`.

## What actually happened

| Arm | Result |
|---|---|
| A — documented default resolution | **rc=1** `wailsbridge: resolve canopyd: exec: "canopyd": executable file not found in $PATH` although `bin/canopyd` is next to the shell. |
| B — embedui canopyd, warm DB | child ready **131 ms**; window URL `GET /` → **200 text/html, 941 bytes** (the SPA shell); Wails server 200; clean stop. |
| C — embedui canopyd, fresh DB | child ready **3485 ms** (49 migrations); window URL → **200 text/html, 941 bytes**; clean stop. |
| repo `bin/canopyd` (what `make build` ships and what the live host runs) | child boots, logs `web UI not embedded — API only`, window URL `GET /` → **404** (65 B JSON envelope). |

So the supervisor, the health gate, the up-to-date SPA child and the graceful
teardown all work. The documented *user* path does not: it builds a canopyd
that serves no UI, and the shell's default binary lookup cannot even find the
binary the docs put next to it. (The native window itself could not be opened
on this host — no WebView SDKs — but it is pointed at exactly the child URL
measured above, so what it would load is the 404/200 pair reported here.)

## Findings (filed as rows)

### DF-HERMES-CANOPY-102 — P1: documented provisioning yields a 404 window

`docs/DESKTOP-WAILS.md:116-124` installs the SDKs, the CLI, runs `make
build-wails` and `go build -tags production -o ../../bin/canopy-desktop .` —
and never builds canopyd with `-tags embedui`, although the architecture
section (line 46) says the shell wraps exactly that binary. `make build`
(Makefile:36) is API-only; only `make build-ui` (Makefile:77-84) embeds the
SPA. The shell opens the window at the child URL (main.go:167) and never
checks that the child serves a UI. Fix: add the embedui step to the
provisioning block and preflight `GET /` on the supervised child.

### DF-HERMES-CANOPY-103 — P2: `-canopyd` default resolution contradicts its help

`cmd/canopy-desktop/main.go:76` documents "default: next to this binary, then
PATH"; `internal/wailsbridge/backend.go:243` is `exec.LookPath` only. The
documented build puts both binaries in `bin/`, so a first launch fails with
"executable file not found in $PATH" even though the sibling is right there.
Fix: check the executable's directory first (or correct the help and docs).

### DF-HERMES-CANOPY-104 — P3: the documented build carries no version identity

`./bin/canopy-desktop-server-check -version` prints `canopy-desktop dev
(commit , built )`. `build-wails` (Makefile:158-167) and the docs' manual
`go build` pass no ldflags, and the same `version` variable is handed to the
Wails updater as `CurrentVersion` (main.go:141-146). Fix: inject the same
ldflags as `cmd/canopyd` (or read `debug.ReadBuildInfo`).

## Install leg (fresh machine)

Launched on `bunker-mvp`, agent `12414c35`, TTL 4h, bound to head
`fb49d27bb4fc4c0c85a740d8725a6b8f565ba265`; evidence
`/tmp/bunker-qa-evidence-20261129T160335Z-367000.jsonl`. Battery cells (clone,
build, tests, teardown) are recorded in the run's completion note in
`.coding-hermes/dogfood-log.md`; the harness caveats already on the board
(QA-45/50/52/53/57/62/63) are not re-filed.

## Not verified (and why)

- **The native window itself.** GTK4 + WebKitGTK 6.0 dev SDKs are absent here
  and installing host packages is out of scope for this lane; the doc states
  the same boundary. The window URL's payload was measured directly instead.
- **`.dmg`/`.msi` packaging and the updater restart-swap** — host-gated by the
  doc (macOS/Windows toolchains + signing secrets).
- **The Wails-side updater loop** — the default manifest host
  (`releases.canopy.app`) is parked and the run deliberately keeps
  `-update-interval 0`; only the provider shim is exercised by the contract cell.

## Verdict

**PROMISING-BUT-ROUGH** for the desktop surface (product verdict unchanged:
PROMISING-BUT-ROUGH). The scaffold is honest and its contract cells are fast
and real; the user journey the docs describe dead-ends twice before a window
could ever appear, and the one runnable arm on a fleet Linux host shows a 404
when the repo's own `bin/canopyd` is used. The fixes are small and local
(docs step, resolution order, ldflags) — nothing in this angle needs a
redesign.

## Artifacts

- Evidence (scripts, arm logs, SPA body, perf table): `.coding-hermes/board/evidence/dogfood-2026-11-29-153838/`
- Usage skill update: `skills/hermes-canopy-usage/SKILL.md` § "Desktop shell (Wails v3, Mode B)"
- Run record: `.coding-hermes/dogfood-log.md`
