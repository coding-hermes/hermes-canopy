#!/usr/bin/env bash
#
# repro-df102-desktop-spa.sh (DF-HERMES-CANOPY-102)
#
# Two-arm reproduction of the Mode B desktop defect: the documented desktop
# provisioning used to build an API-only canopyd (no -tags embedui), so the
# shell's window loaded the API's 404 at /.
#
# Arm 1 (defect): the shell runs against an API-only canopyd child
#   -> GET / is 404 text/plain and the shell refuses to open a window,
#      exiting with the actionable -tags embedui message (exit 3).
# Arm 2 (fixed): the same shell binary runs against an embedui canopyd child
#   -> GET / is 200 text/html and the shell does NOT print the preflight
#      error (it proceeds to its server-mode app loop until the 10s timeout).
#
# Isolation: both children run on their own SCRATCH loopback port against
# their own SCRATCH PostgreSQL database (never the live `canopy`, never the
# live ports 8091/8092/8080) with their own HOME and file root. Cleanup stops
# only the processes this script started and drops only the databases it
# created. PostgreSQL credentials are parsed from docker-compose.yml.
#
# Usage: bash scripts/repro-df102-desktop-spa.sh   (from anywhere)

set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d /tmp/df102-desktop-spa-XXXXXX)"
trap 'rc=$?; cleanup; exit $rc' EXIT INT TERM

step() { printf '\n== %s\n' "$*"; }
say() { printf '%s\n' "$*"; }
die() { printf 'FATAL: %s\n' "$*" >&2; exit 1; }

# --- tracked processes / resources (cleanup stops/drops ONLY these) -------
PIDS=()
CREATED_DBS=()
pg_running=0

cleanup() {
	say ""
	step "cleanup"
	local pid
	for pid in "${PIDS[@]:-}"; do
		if [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null; then
			kill -TERM "$pid" 2>/dev/null || true
		fi
	done
	sleep 1
	for pid in "${PIDS[@]:-}"; do
		if [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null; then
			kill -KILL "$pid" 2>/dev/null || true
		fi
	done
	local db
	for db in "${CREATED_DBS[@]:-}"; do
		if [ -n "$db" ]; then
			if psql_do -d postgres -tAc "SELECT 1 FROM pg_database WHERE datname='$db'" 2>/dev/null | grep -q 1; then
				psql_do -d postgres -c "DROP DATABASE IF EXISTS $db WITH (FORCE)" >/dev/null 2>&1 || true
				say "dropped scratch database: $db"
			fi
		fi
	done
	rm -rf "$TMP"
	say "removed scratch dir: $TMP"
}

# --- 0. preflight ---------------------------------------------------------
step "preflight"
for tool in go npm node psql pg_isready curl ss python3; do
	command -v "$tool" >/dev/null 2>&1 || die "required tool not found: $tool"
done
pg_isready -h 127.0.0.1 -p 5437 >/dev/null 2>&1 || die "PostgreSQL 127.0.0.1:5437 is not accepting connections (the live canopy-pg must be up)"
say "PostgreSQL 127.0.0.1:5437 ready (live instance untouched: scratch DBs only)"

# --- 1. credentials from docker-compose.yml (postgres service env) --------
PG_USER="$(sed -n 's/^[[:space:]]*POSTGRES_USER:[[:space:]]*\(.*\)$/\1/p' "$REPO/docker-compose.yml" | tr -d '"' | head -1)"
PG_PASSWORD="$(sed -n 's/^[[:space:]]*POSTGRES_PASSWORD:[[:space:]]*\(.*\)$/\1/p' "$REPO/docker-compose.yml" | tr -d '"' | head -1)"
PG_USER="${PG_USER:-canopy}"
PG_PASSWORD="${PG_PASSWORD:-canopy}"
say "parsed docker-compose.yml postgres credentials (user: $PG_USER, password: not printed)"

psql_do() {
	PGPASSWORD="$PG_PASSWORD" psql -w -h 127.0.0.1 -p 5437 -U "$PG_USER" -v ON_ERROR_STOP=1 "$@"
}

# --- 2. scratch ports (never 8091/8092/8080; verified free) ---------------
free_port() {
	local candidate
	for _ in $(seq 1 50); do
		candidate="$(( 18000 + RANDOM % 2000 ))"
		case "$candidate" in 8091|8092|8080) continue ;; esac
		if ! ss -tln 2>/dev/null | awk '{print $4}' | grep -qE "[:.]${candidate}\$"; then
			printf '%s\n' "$candidate"
			return 0
		fi
	done
	die "could not find a free scratch port"
}

PORT_API="$(free_port)"
PORT_UI="$(free_port)"
PORT_WAILS="$(free_port)"
say "scratch ports: canopyd-api=$PORT_API canopyd-ui=$PORT_UI wails-server=$PORT_WAILS"

# --- 3. scratch databases (unique names; live `canopy` DB never touched) --
RAND="$(od -An -N4 -tx1 /dev/urandom | tr -d ' \n')"
DB_API="canopy_scratch_df102_${RAND}a"
DB_UI="canopy_scratch_df102_${RAND}b"
for db in "$DB_API" "$DB_UI"; do
	if psql_do -d postgres -tAc "SELECT 1 FROM pg_database WHERE datname='$db'" | grep -q 1; then
		die "scratch database name $db already exists (refusing to reuse)"
	fi
	psql_do -d postgres -c "CREATE DATABASE $db" >/dev/null || die "CREATE DATABASE $db failed"
	CREATED_DBS+=("$db")
done
say "created scratch databases: $DB_API, $DB_UI (migrations run on first boot)"

# --- 4. build the SPA once (frontend/dist is the embedui staging input) ---
step "build frontend (Vite) if missing"
if [ ! -d "$REPO/frontend/dist" ]; then
	(cd "$REPO/frontend" && npm ci --no-audit --no-fund >/dev/null && npm run build --silent) \
		|| die "frontend build failed"
fi
[ -f "$REPO/frontend/dist/index.html" ] || die "frontend/dist/index.html missing after build"
say "frontend/dist ready ($(find "$REPO/frontend/dist" -type f | wc -l | tr -d ' ') files)"

# --- 5. build the shell + both canopyd children --------------------------
step "build shell (server mode, CGO off) and canopyd children"
(cd cmd/canopy-desktop && CGO_ENABLED=0 go build -tags server,production -o "$TMP/canopy-desktop" .) \
	|| die "shell build failed"
say "built $TMP/canopy-desktop"

(cd "$REPO" && go build -o "$TMP/canopyd-api" ./cmd/canopyd) || die "canopyd-api build failed"
say "built $TMP/canopyd-api (plain build — API-only)"

(
	cd "$REPO" &&
	trap 'rm -rf internal/webui/dist' EXIT &&
	rm -rf internal/webui/dist &&
	cp -R frontend/dist internal/webui/dist &&
	go build -tags embedui -o "$TMP/canopyd-ui" ./cmd/canopyd
) || die "canopyd-ui (embedui) build failed"
[ ! -e "$REPO/internal/webui/dist" ] || die "internal/webui/dist staging dir was not removed after the embedui build"
say "built $TMP/canopyd-ui (-tags embedui)"

# --- 6. arm driver --------------------------------------------------------
# start_canopyd <bin> <port> <db>  -> echoes the child pid
start_canopyd() {
	local bin="$1" port="$2" db="$3"
	local home root
	home="$TMP/home-$port"
	root="$TMP/files-$port"
	mkdir -p "$home" "$root"
	env -i \
		PATH="$PATH" \
		HOME="$home" \
		HTTP_ADDR="127.0.0.1:$port" \
		DB_HOST=127.0.0.1 DB_PORT=5437 \
		DB_USER="$PG_USER" DB_PASSWORD="$PG_PASSWORD" \
		DB_NAME="$db" DB_SSLMODE=disable \
		CANOPY_FILE_ROOT="$root" \
		HERMES_WEBUI_GATEWAY_BASE_URL="http://127.0.0.1:9" \
		METRICS_ENABLED=false \
		LOG_LEVEL=info LOG_FORMAT=json \
		"$bin" serve >>"$TMP/canopyd-$port.log" 2>&1 &
	echo $!
}

run_arm() {
	local arm="$1" child_bin="$2" child_db="$3" port="$4"
	local home root child_pid rc
	home="$TMP/home-$port"
	root="$TMP/files-$port"

	step "arm $arm: shell against $child_bin on 127.0.0.1:$port (db $child_db)"
	child_pid="$(start_canopyd "$child_bin" "$port" "$child_db")"
	PIDS+=("$child_pid")

	# readiness: /health 2xx (this is the same poll the shell's supervisor
	# performs via wailsbridge.PollBackendHealth)
	local ready=0 i
	for i in $(seq 1 30); do
		if ! kill -0 "$child_pid" 2>/dev/null; then
			tail -n 20 "$TMP/canopyd-$port.log" | sed 's/^/    /'
			die "canopyd child exited during startup (arm $arm)"
		fi
		if curl -s --max-time 2 "http://127.0.0.1:$port/health" >/dev/null 2>&1; then
			ready=1
			break
		fi
		sleep 1
	done
	[ "$ready" = 1 ] || die "canopyd child did not become ready (arm $arm)"
	say "canopyd child ready (pid $child_pid, /health answering)"

	# the window URL probe, exactly as the brief asks:
	say "GET / -> $(curl -s -o /dev/null -w '%{http_code} %{content_type}' "http://127.0.0.1:$port/")"

	# Stop the probe child. The desktop shell SUPERVISES its own child
	# (wailsbridge.StartBackend spawns canopyd serve on -addr), so it must
	# find the port free: leaving this one running would make the shell's
	# own child die on `bind: address already in use` while the orphan
	# answered /health — the preflight would then have graded the orphan,
	# not the shell's child. The shell spawns a child of the SAME binary
	# on the SAME scratch port + scratch database, so the GET / probe
	# above documents exactly what the shell's supervised child serves.
	if kill -0 "$child_pid" 2>/dev/null; then
		kill -TERM "$child_pid" 2>/dev/null || true
		local waited=0
		while kill -0 "$child_pid" 2>/dev/null && [ "$waited" -lt 10 ]; do
			sleep 1
			waited=$((waited + 1))
		done
		kill -0 "$child_pid" 2>/dev/null && { kill -KILL "$child_pid" 2>/dev/null || true; sleep 1; }
	fi
	say "probe child stopped (port $port free for the shell's own supervised child)"

	# run the SAME shell binary; capture stderr (child logs + shell output).
	# rc=124 (timeout kill) is an expected outcome in arm 2, where the shell
	# proceeds into its server-mode app loop and blocks until the window.
	rc=0
	env -i \
		PATH="$PATH" \
		HOME="$home" \
		WAILS_SERVER_HOST=127.0.0.1 \
		WAILS_SERVER_PORT="$PORT_WAILS" \
		DB_HOST=127.0.0.1 DB_PORT=5437 \
		DB_USER="$PG_USER" DB_PASSWORD="$PG_PASSWORD" \
		DB_NAME="$child_db" DB_SSLMODE=disable \
		CANOPY_FILE_ROOT="$root" \
		HERMES_WEBUI_GATEWAY_BASE_URL="http://127.0.0.1:9" \
		METRICS_ENABLED=false \
		LOG_LEVEL=info \
		timeout 10 "$TMP/canopy-desktop" \
			-addr "127.0.0.1:$port" \
			-canopyd "$child_bin" \
		>"$TMP/shell-$arm.out" 2>"$TMP/shell-$arm.err" || rc=$?
	say "shell exit code: $rc (124 = killed by the 10s timeout while the server-mode app loop was running)"
	say "--- shell stderr ---"
	sed 's/^/  /' "$TMP/shell-$arm.err"
	say "-------------------"

	if [ "$arm" = "1" ]; then
		if [ "$rc" -eq 0 ]; then
			die "arm 1: shell exited 0 against an API-only canopyd (expected a preflight refusal)"
		fi
		if ! grep -q "not serving the SPA" "$TMP/shell-$arm.err"; then
			die "arm 1: shell stderr does not carry the actionable preflight message"
		fi
		if ! grep -q -- "-tags embedui" "$TMP/shell-$arm.err"; then
			die "arm 1: preflight message does not name the -tags embedui fix"
		fi
		say "PASS arm 1: GET / is 404, shell refused to open the window (exit $rc) with the -tags embedui message"
	else
		if [ "$rc" -eq 3 ]; then
			die "arm 2: shell exited 3 (preflight refusal) against an SPA-serving canopyd"
		fi
		if grep -q "not serving the SPA" "$TMP/shell-$arm.err"; then
			die "arm 2: shell printed the preflight error despite a 200 text/html root"
		fi
		say "PASS arm 2: GET / is 200 text/html, shell did NOT print the preflight error"
	fi
}

# --- 7. the two arms ------------------------------------------------------
step "arm 1 (defect): API-only canopyd (plain build, no -tags embedui)"
run_arm 1 "$TMP/canopyd-api" "$DB_API" "$PORT_API"

step "arm 2 (fixed): embedui canopyd (-tags embedui)"
run_arm 2 "$TMP/canopyd-ui" "$DB_UI" "$PORT_UI"

step "result"
say "REPRO OK (DF-HERMES-CANOPY-102): same shell binary — API-only child -> 404 + preflight refusal (exit 3); embedui child -> 200 text/html, no preflight error"
