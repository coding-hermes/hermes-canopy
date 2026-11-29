#!/usr/bin/env bash
# DF run 2026-11-29 — desktop shell A/B probe.
# Arms:
#   A  documented default resolution ("next to this binary, then PATH") with canopyd NOT on PATH
#   B  embedui canopyd, warm scratch DB  -> does the shell's window URL serve the SPA?
#   C  embedui canopyd, brand-new DB     -> cold boot (49 migrations) through the supervisor
set -uo pipefail

REPO=/home/kara/hermes-canopy
SCR=/home/kara/.hermes/cache/scratch/df29
BIN=$REPO/bin/canopy-desktop-server-check
EMB=$SCR/canopyd-embedui

base_env() {
  env -i PATH="/usr/local/bin:/usr/bin:/bin" HOME="$SCR/home" \
    DB_HOST=127.0.0.1 DB_PORT=5437 DB_USER=canopy DB_PASSWORD=canopy \
    DB_NAME="$1" DB_SSLMODE=disable CANOPY_FILE_ROOT="$SCR/files" \
    HERMES_WEBUI_GATEWAY_BASE_URL=http://127.0.0.1:9 METRICS_ENABLED=false \
    LOG_LEVEL=info LOG_FORMAT=json WAILS_SERVER_PORT="$2" \
    "${@:3}"
}

wait_health() { # port -> prints ms
  local port=$1 t0 t1
  t0=$(date +%s%N)
  for i in $(seq 1 300); do
    [ "$(curl -s -m 1 -o /dev/null -w '%{http_code}' "http://127.0.0.1:$port/health" 2>/dev/null)" = 200 ] && break
    sleep 0.1
  done
  t1=$(date +%s%N); echo $(( (t1-t0)/1000000 ))
}

echo "== ARM A: default resolution, canopyd absent from PATH"
mkdir -p "$SCR/pathless"
base_env canopy_scratch_df29 18350 "$BIN" -addr 127.0.0.1:18120 >"$SCR/armA.log" 2>&1
echo "armA_rc=$?"
cat "$SCR/armA.log"

echo
echo "== build embedui canopyd"
cp -R "$REPO/frontend/dist" "$REPO/internal/webui/dist"
( cd "$REPO" && CGO_ENABLED=0 go build -o "$EMB" -tags embedui ./cmd/canopyd )
echo "build_rc=$? size=$(stat -c %s "$EMB" 2>/dev/null)"
rm -rf "$REPO/internal/webui/dist"

run_arm() { # name db childport wailsport
  local name=$1 db=$2 cp=$3 wp=$4 ms
  if [ "$name" = cold ]; then
    PGPASSWORD=canopy psql -w -h 127.0.0.1 -p 5437 -U canopy -d canopy -c "create database $db" >/dev/null 2>&1
  fi
  base_env "$db" "$wp" stdbuf -oL -eL "$BIN" -canopyd "$EMB" -addr 127.0.0.1:$cp >"$SCR/arm-$name.log" 2>&1 &
  local pid=$!
  ms=$(wait_health $cp)
  echo "arm_$name child_ready_ms=$ms"
  echo "arm_$name child_root=$(curl -s -m 2 -D - -o "$SCR/arm-$name-root.bin" http://127.0.0.1:$cp/ | grep -i '^content-type' | tr -d '\r') bytes=$(stat -c %s "$SCR/arm-$name-root.bin")"
  echo "arm_$name child_health=$(curl -s -m 2 -o /dev/null -w '%{http_code}' http://127.0.0.1:$cp/health)"
  echo "arm_$name wails_root=$(curl -s -m 2 -o /dev/null -w '%{http_code}' http://127.0.0.1:$wp/)"
  kill -TERM "$pid" 2>/dev/null
  for i in $(seq 1 100); do kill -0 "$pid" 2>/dev/null || break; sleep 0.1; done
  sleep 0.3
  echo "arm_$name child_port_open_after_stop=$(ss -ltn 2>/dev/null | grep -cE ":$cp ")"
  tail -3 "$SCR/arm-$name.log"
  echo
}

echo "== ARM B: embedui canopyd, warm DB"
run_arm warm canopy_scratch_df29 18121 18351

echo "== ARM C: embedui canopyd, brand-new DB (cold migrations)"
run_arm cold canopy_scratch_df29b 18122 18352

echo "== notes"
grep -c '"message":"dev JWT user provisioned"' "$SCR/arm-cold.log" 2>/dev/null
