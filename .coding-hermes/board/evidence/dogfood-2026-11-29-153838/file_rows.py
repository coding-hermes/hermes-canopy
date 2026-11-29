#!/usr/bin/env python3
"""DF run 2026-11-29 — file the desktop-shell findings as board rows.

One argv list per row; boardctl writes the row + its paired task_created event.
"""
import subprocess
import sys

BOARD = "/home/kara/hermes-canopy/.coding-hermes/board"
BOARDCTL = "boardctl"

rows = [
    dict(
        id="DF-HERMES-CANOPY-102",
        title=(
            "P1 desktop (Mode B): the documented provisioning builds an API-only canopyd, "
            "so the shell window loads a 404 — no `-tags embedui` step and no SPA preflight"
        ),
        priority="P1",
        complexity="3",
        typ="task",
        reasoning=(
            "Measured 2026-11-29 at HEAD fb49d27b in /home/kara/hermes-canopy (dogfood tick "
            "hermes-canopy-dogfood-2026-11-29-15-38-38). docs/DESKTOP-WAILS.md:116-124 "
            "(Provisioning a host) installs the SDKs, the wails3 CLI, runs `make build-wails` "
            "and `go build -tags production -o ../../bin/canopy-desktop .`, but never builds "
            "canopyd with -tags embedui, while the architecture section (line 46) states the "
            "shell wraps 'canopyd serve (same binary as Mode A, `-tags embedui`, serves the same "
            "SPA)'. `make build` (Makefile:36) produces an API-only bin/canopyd; only "
            "`make build-ui` (Makefile:77-84) produces the SPA-serving binary. The shell opens "
            "the window at exactly the child URL (cmd/canopy-desktop/main.go:167) and performs "
            "no check that the child serves a UI. A/B on the same shell binary "
            "(bin/canopy-desktop-server-check, server mode, scratch DB canopy_scratch_df29*): "
            "child canopyd built API-only -> GET / = 404 (JSON ROUTE_NOT_FOUND envelope); child "
            "canopyd built with -tags embedui -> GET / = 200 text/html, 941 bytes. So the "
            "documented Mode B path ends in a native window showing a 404 page. Evidence: "
            ".coding-hermes/board/evidence/dogfood-2026-11-29-153838/ (probe-shell.sh arm logs, "
            "arm-warm/arm-cold logs, root bodies)."
        ),
        ac=(
            "1. docs/DESKTOP-WAILS.md provisioning block adds the canopyd SPA build (make "
            "build-ui, or an explicit `go build -tags embedui -o bin/canopyd ./cmd/canopyd`) and "
            "says plainly that the desktop shell only wraps an SPA-serving canopyd.\n"
            "2. The desktop shell preflights the supervised child's GET / and, when the response "
            "is not 200 text/html, exits (or logs) an actionable message naming the -tags embedui "
            "build instead of opening a window on a 404.\n"
            "3. A committed repro (evidence dir script) reproduces both arms against the same "
            "shell binary: API-only child -> 404 on the window URL, embedui child -> 200 "
            "text/html; record the numbers in the row's completion note."
        ),
        tags="dogfood,desktop,wails,docs",
    ),
    dict(
        id="DF-HERMES-CANOPY-103",
        title=(
            "P2 desktop: `-canopyd` default resolution contradicts its own help — "
            "'next to this binary' is never checked (PATH-only), so the documented bin/ layout "
            "fails first launch"
        ),
        priority="P2",
        complexity="2",
        typ="task",
        reasoning=(
            "cmd/canopy-desktop/main.go:76 documents the flag as 'path to the canopyd backend "
            "binary (default: next to this binary, then PATH)', but "
            "internal/wailsbridge/backend.go:243 implements ResolveBackendBinary as "
            "exec.LookPath(name) only — no sibling-of-executable lookup anywhere. The documented "
            "outputs put both binaries in the same directory: README/Makefile build gives "
            "bin/canopyd and docs/DESKTOP-WAILS.md:123 builds the shell to "
            "../../bin/canopy-desktop. Repro at HEAD fb49d27b: launching "
            "bin/canopy-desktop-server-check with a PATH that lacks canopyd while bin/canopyd "
            "exists next to it answers rc=1 `canopy-desktop: wailsbridge: resolve canopyd: exec: "
            "\"canopyd\": executable file not found in $PATH (install canopyd on PATH or pass "
            "-canopyd)`. Passing -canopyd to that same file works (arm B/C of this run), so the "
            "binary is fine; the default contract is what is wrong."
        ),
        ac=(
            "1. ResolveBackendBinary checks the shell executable's own directory for canopyd "
            "(matching the documented help) before falling back to PATH, OR the help text is "
            "corrected to PATH-only and the docs tell the user to pass -canopyd or put the build "
            "dir on PATH.\n"
            "2. A unit test covers the sibling resolution (a temp dir with a fake canopyd next to "
            "the test binary) and the PATH-miss error text.\n"
            "3. Repro recorded: with bin/canopyd present next to the shell and absent from PATH, "
            "the shell starts the backend (no 'executable file not found' failure)."
        ),
        tags="dogfood,desktop,wails,cli",
    ),
    dict(
        id="DF-HERMES-CANOPY-104",
        title=(
            "P3 desktop: the documented build ships no version identity — "
            "`canopy-desktop dev (commit , built )`, and that string is the Wails updater's "
            "CurrentVersion"
        ),
        priority="P3",
        complexity="1",
        typ="task",
        reasoning=(
            "cmd/canopy-desktop/main.go:55-60 declares version/commit/buildTime 'injected via "
            "-ldflags exactly like cmd/canopyd', but the documented desktop build paths pass no "
            "ldflags: Makefile:158-167 (`go build -tags server,production -o "
            "../../bin/canopy-desktop-server-check .`) and docs/DESKTOP-WAILS.md:123 (`go build "
            "-tags production -o ../../bin/canopy-desktop .`). Measured at HEAD fb49d27b: "
            "`./bin/canopy-desktop-server-check -version` prints `canopy-desktop dev (commit , "
            "built )` — empty commit and build time. The same `version` variable is passed as "
            "wailsupdater.Config.CurrentVersion (main.go:141-146), so a packaged desktop build "
            "would compare updates against the string 'dev', not a semver release. A user cannot "
            "tell which build they run and the in-app updater cannot reason about its own "
            "version."
        ),
        ac=(
            "1. build-wails and the documented manual build inject the same version/commit/"
            "buildTime ldflags cmd/canopyd uses (or read them from debug.ReadBuildInfo).\n"
            "2. `canopy-desktop -version` on the documented build prints a real version and "
            "commit (a make target or test asserts it is not 'dev').\n"
            "3. The row note records the before/after -version output at the completion commit."
        ),
        tags="dogfood,desktop,wails,release",
    ),
]


def main() -> int:
    for r in rows:
        argv = [
            BOARDCTL, "-C", BOARD,
            "create",
            "--id", r["id"],
            "--title", r["title"],
            "--type", r["typ"],
            "--status", "pending",
            "--priority", r["priority"],
            "--complexity", r["complexity"],
            "--reasoning", r["reasoning"],
            "--acceptance-criteria", r["ac"],
            "--capability-tags", r["tags"],
        ]
        p = subprocess.run(argv, capture_output=True, text=True)
        print(r["id"], "rc=", p.returncode)
        print((p.stdout or "").strip()[:600])
        if p.returncode != 0:
            print((p.stderr or "").strip()[:800])
            return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
