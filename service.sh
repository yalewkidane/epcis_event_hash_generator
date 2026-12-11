#!/usr/bin/env bash
# Runner for the EPCIS event hash generator: a local Node process or the Docker container.
#
#   ./service.sh start|stop|restart|status|logs           # local: node index.js from src/ in the background (reads .env)
#   ./service.sh docker start|stop|restart|status|logs    # container: docker compose with the published yaledoc image
#   ./service.sh docker build                             # build the image from src/ (docker-compose-build.yml) and run it
#   ./service.sh docker down                              # stop and remove the container
#   ./service.sh check [algorithm]                        # hash one sample event through whichever instance answers
#
# Both modes bind SERVER_PORT (7085), so the script refuses to start one while the other runs.
# `restart` re-reads .env (SERVER_PORT, DEFAULT_HASH_ALGORITHM) in both modes.
# SERVICE_MODE=docker makes the plain commands act on the container.
set -euo pipefail
cd "$(dirname "$0")"
ROOT=$(pwd)
PIDFILE="$ROOT/.service.pid"
LOG="$ROOT/logs/service.log"
SERVICE=epcis-hash-generator            # compose service name (same in both compose files)
BUILD_FILE=docker-compose-build.yml
MODE=${SERVICE_MODE:-local}
if [[ "${1:-}" == "docker" ]]; then MODE=docker; shift; fi

env_value() { grep -E "^$1=" .env 2>/dev/null | head -1 | cut -d= -f2- | sed 's/[[:space:]]*#.*//; s/[[:space:]]*$//'; }
PORT=$(env_value SERVER_PORT); PORT=${PORT:-7085}

# ---- shared ----------------------------------------------------------------
compose() {
  if docker compose version >/dev/null 2>&1; then docker compose "$@"; else docker-compose "$@"; fi
}
running() { [[ -f "$PIDFILE" ]] && kill -0 "$(cat "$PIDFILE")" 2>/dev/null; }
container_id() { compose ps -q "$SERVICE" 2>/dev/null || true; }
container_running() {
  local id; id=$(container_id)
  [[ -n "$id" && "$(docker inspect -f '{{.State.Running}}' "$id" 2>/dev/null)" == "true" ]]
}
need_env() { [[ -f .env ]] || { echo ".env missing (SERVER_PORT, DEFAULT_HASH_ALGORITHM)"; exit 1; }; }

load_env() {                       # index.js reads process.env only (no dotenv); inline comments are stripped
  local line
  while IFS= read -r line || [[ -n "$line" ]]; do
    line=${line%%#*}; line=${line%"${line##*[![:space:]]}"}
    [[ "$line" =~ ^[A-Za-z_][A-Za-z0-9_]*= ]] && export "$line"
  done < .env
}

wait_health() {
  for _ in $(seq 1 "${1:-30}"); do curl -fs "http://localhost:$PORT/" >/dev/null 2>&1 && return 0; sleep 1; done
  return 1
}

health() {
  local banner
  if banner=$(curl -fs -m 5 "http://localhost:$PORT/" 2>/dev/null); then
    echo "health: ok on port $PORT  ($banner)"
  else
    echo "health: no answer on port $PORT"
  fi
}

port_owner() {                     # pid listening on the port, if lsof is available
  command -v lsof >/dev/null 2>&1 && lsof -ti :"$PORT" -sTCP:LISTEN 2>/dev/null | head -1 || true
}

# ---- local mode ------------------------------------------------------------
start() {
  if running; then echo "already running (pid $(cat "$PIDFILE")); use restart"; return; fi
  if container_running; then
    echo "the hash generator container is running on port $PORT: ./service.sh docker stop first"; exit 1
  fi
  need_env
  [[ -d src/node_modules ]] || (cd src && npm install --no-audit --no-fund)
  mkdir -p "$ROOT/logs"
  (load_env; cd "$ROOT/src" && exec nohup node index.js) >> "$LOG" 2>&1 &
  echo $! > "$PIDFILE"
  wait_health || true
  status
}

stop() {
  if running; then
    kill "$(cat "$PIDFILE")" 2>/dev/null || true
    for _ in $(seq 1 10); do running || break; sleep 1; done
    running && kill -9 "$(cat "$PIDFILE")" 2>/dev/null || true
    echo "stopped"
  else
    echo "not running"
  fi
  rm -f "$PIDFILE"
}

status() {
  if running; then echo "running (pid $(cat "$PIDFILE")), port $PORT"; else echo "not running"; fi
  container_running && echo "note: the hash generator container is also up (./service.sh docker status)"
  health
  local owner; owner=$(port_owner)
  if [[ -n "$owner" ]] && ! running && ! container_running; then
    echo "port $PORT is held by pid $owner, which this script did not start"
  fi
  echo "default algorithm: $(env_value DEFAULT_HASH_ALGORITHM)  (request header 'hashalg' overrides it)"
}

logs() { mkdir -p "$ROOT/logs"; touch "$LOG"; tail -f "$LOG"; }

# ---- docker mode -----------------------------------------------------------
refuse_if_local() {
  if running; then
    echo "a local instance is running (pid $(cat "$PIDFILE")) on port $PORT: ./service.sh stop first"; exit 1
  fi
}

docker_start() {
  if container_running; then echo "container already running; use docker restart"; docker_status; return; fi
  refuse_if_local; need_env
  compose up -d
  wait_health || true
  docker_status
}

docker_stop() {
  if container_running; then compose stop; echo "stopped (container kept; ./service.sh docker start brings it back)"
  else echo "container not running"; fi
}

docker_restart() {                 # recreate so a changed .env is read again
  refuse_if_local; need_env
  compose up -d --force-recreate
  wait_health || true
  docker_status
}

docker_build() {                   # local image from src/ instead of the published one
  refuse_if_local; need_env
  compose -f "$BUILD_FILE" up -d --build
  wait_health || true
  docker_status
}

docker_down() { compose down --remove-orphans; echo "container removed"; }

docker_status() {
  compose ps --format 'table {{.Name}}\t{{.Image}}\t{{.Status}}\t{{.Ports}}' 2>/dev/null || docker ps --filter "name=$SERVICE"
  running && echo "note: a local instance is also running (pid $(cat "$PIDFILE"))"
  health
  echo "default algorithm: $(env_value DEFAULT_HASH_ALGORITHM)  (request header 'hashalg' overrides it)"
}

docker_logs() { compose logs -f --tail=200; }

# ---- check: one ObjectEvent through the service ----------------------------
check() {
  local alg=${1:-sha256}
  local body='{"@context":["https://ref.gs1.org/standards/epcis/2.0.0/epcis-context.jsonld"],"type":"EPCISDocument","schemaVersion":"2.0","creationDate":"2025-01-01T00:00:00.000Z","epcisBody":{"eventList":[{"type":"ObjectEvent","action":"OBSERVE","bizStep":"shipping","disposition":"in_transit","epcList":["https://id.gs1.org/01/09520123456788/21/1"],"eventTime":"2025-01-01T00:00:00.000Z","eventTimeZoneOffset":"+00:00"}]}}'
  echo "POST http://localhost:$PORT/epcis/hash/events  (hashalg: $alg)"
  local out
  out=$(curl -fs -m 15 -X POST "http://localhost:$PORT/epcis/hash/events" \
        -H 'content-type: application/json' -H "hashalg: $alg" -d "$body") \
    || { echo "no answer on port $PORT (is the service running? ./service.sh status)"; exit 1; }
  echo "got:      $out"
  if [[ "$alg" == "sha256" ]]; then
    local expected='ni:///sha-256;bf1b6258347ea65b578e4d3c2c2159b81efcca6a31e4348de6338872f5a074ef?ver=CBV2.0'
    echo "expected: [\"$expected\"]"
    [[ "$out" == "[\"$expected\"]" ]] && echo "check: ok" || { echo "check: MISMATCH"; exit 1; }
  fi
}

usage() { sed -n '2,12p' "$0" | sed 's/^# \{0,1\}//'; exit 1; }

cmd=${1:-}; shift || true
if [[ "$cmd" == "check" ]]; then check "$@"; exit 0; fi
if [[ "$MODE" == "docker" ]]; then
  case "$cmd" in
    start) docker_start ;;
    stop) docker_stop ;;
    restart) docker_restart ;;
    build) docker_build ;;
    down) docker_down ;;
    status) docker_status ;;
    logs) docker_logs ;;
    *) usage ;;
  esac
else
  case "$cmd" in
    start) start ;;
    stop) stop ;;
    restart) stop; start ;;
    status) status ;;
    logs) logs ;;
    *) usage ;;
  esac
fi
