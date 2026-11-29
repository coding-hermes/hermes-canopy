#!/usr/bin/env bash
# DF run 2026-11-29 — desktop shell (server-mode) real-use probe.
# Starts the Wails server-mode shell, which supervises a real canopyd child,
# then probes both surfaces while they run, and reports timings.
set -uo pipefail

REPO=/home/kara/hermes-canopy
SCR=/home/kara/.hermes/cache/scratch/df29
BIN=$REPO/bin/canopy-desktop-server-check
LOG=$SCR/shell-run.log
CHILD_PORT=${CHILD_PORT:-18113}
WAILS_PORT=${WAILS_PORT:-18346}

export HOME=$SCR/home
export DB_HOST=127.0.0.1 DB_PORT=5437 DB_USER=canopy DB_PASSWORD=canopy
export DB_NAME=canopy_scratch_df29 DB_SSLMODE=disable
export CANOPY_FILE_ROOT=$SCR/files
export HERMES_WEBUI_GATEWAY_BASE_URL=http://127.0.0.1:9
export METRICS_ENABLED=false LOG_LEVEL=info LOG_FORMAT=json
export WAILS_SERVER_PORT=$WAILS_PORT

t0=$(date +%s%N)
"$BIN" -addr 127.0.0.1:$CHILD_PORT >"$LOG" 2>&1 &
SHELL_PID=$!

# poll child health, record time-to-ready
ready=0
for i in $(seq 1 120); do
  code=$(curl -s -m 1 -o /dev/null -w '%{http_code}' "http://127.0.0.1:$CHILD_PORT/health" 2>/dev/null)
  if [ "$code" = "200" ]; then ready=1; break; fi
  sleep 0.1
done
t1=$(date +%s%N)
echo "child_ready=$ready ms=$(( (t1-t0)/1000000 ))"

# probe surfaces while both are live
echo "child_health=$(curl -s -m 2 -o /dev/null -w '%{http_code}' http://127.0.0.1:$CHILD_PORT/health)"
echo "child_root=$(curl -s -m 2 -o /dev/null -w '%{http_code}' http://127.0.0.1:$CHILD_PORT/)"
echo "wails_root=$(curl -s -m 2 -o /dev/null -w '%{http_code}' http://127.0.0.1:$WAILS_PORT/)"
echo "wails_root_type=$(curl -s -m 2 -D - -o /dev/null http://127.0.0.1:$WAILS_PORT/ | grep -i '^content-type' | tr -d '\r')"
echo "wails_body=$(curl -s -m 2 http://127.0.0.1:$WAILS_PORT/ | head -c 200 | tr -d '\n')"

# who is listening, and who is the parent?
echo "--- listeners"
ss -ltnp 2>/dev/null | grep -E ":($CHILD_PORT|$WAILS_PORT) " | sed 's/users:.*pid=/pid=/'
echo "--- process tree"
ps -o pid,ppid,cmd --ppid "$SHELL_PID" 2>/dev/null | sed -n 1,5p
echo "shell_pid_alive=$(kill -0 $SHELL_PID 2>/dev/null && echo yes || echo no)"

# graceful stop: SIGTERM the shell, child must go with it
kill -TERM "$SHELL_PID" 2>/dev/null
for i in $(seq 1 100); do kill -0 "$SHELL_PID" 2>/dev/null || break; sleep 0.1; done
sleep 0.5
echo "shell_alive_after_term=$(kill -0 $SHELL_PID 2>/dev/null && echo yes || echo no)"
echo "child_port_open_after_term=$(ss -ltn 2>/dev/null | grep -cE ":$CHILD_PORT ")"

echo "--- shell log"
cat "$LOG"
