# Evidence index — dogfood 2026-11-29 (tick hermes-canopy-dogfood-2026-11-29-15-38-38)

Angle: FTR-06 Phase 5 desktop shell (Wails v3), land-to-launch journey on Linux.
HEAD measured: `fb49d27b` (= `origin/master` at run time; `git rev-list --left-right --count HEAD...origin/master` = `0 0`).
Host: Ryzen 7 7840HS, 16 cores, loadavg 8.14/11.60/10.96 at measurement; go1.26.5; wails3 v3.0.0-beta.34 on PATH; GTK4/WebKitGTK-6.0 dev SDKs ABSENT (`pkg-config --exists gtk4 webkitgtk-6.0` rc=1).

## Files

| File | What it is |
|---|---|
| `probe-shell.sh` | First end-to-end run: builds nothing, launches the server-mode shell, which supervises the repo `bin/canopyd` (API-only), polls the child `/health`, probes both ports, then SIGTERMs the shell and checks the child is gone. Output captured in `shell-run.log` (child log) and in the report. Key line: child `GET /` -> 404 (65 B). |
| `shell-run.log` | canopyd child log from `probe-shell.sh` — contains `web UI not embedded — API only` and the `GET /` 404 line. |
| `probe-ab.sh` | Three-arm probe: (A) documented default resolution with canopyd absent from PATH but present next to the shell binary; (B) embedui canopyd, warm scratch DB; (C) embedui canopyd, brand-new DB (cold migrations). |
| `armA.log` | Arm A output: `wailsbridge: resolve canopyd: exec: "canopyd": executable file not found in $PATH` (rc=1). |
| `arm-warm.log` | Arm B child log (embedui canopyd, warm DB). |
| `arm-cold.log` | Arm C child log (embedui canopyd, fresh DB, 49 migrations). |
| `arm-warm-root.html` | The 941-byte SPA shell served by the embedui child at `/` — the exact body the native window would load when the child is built correctly. |
| `file_rows.py` | The boardctl filing script (argv lists, one row per finding) used for DF-HERMES-CANOPY-102..104. |

## Scratch environment (outside the repo)

`/home/kara/.hermes/cache/scratch/df29/` — isolated HOME, file root, the embedui canopyd build, and per-arm logs. Scratch DBs `canopy_scratch_df29` (warm) and `canopy_scratch_df29b` (cold) on the compose PostgreSQL at 127.0.0.1:5437. The live instance (`:8091`, commit 6598d8e7) was read only.

## Numbers

See `perf-samples.txt` in this directory for the timing table and the load stamp.
