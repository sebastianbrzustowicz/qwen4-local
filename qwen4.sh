#!/usr/bin/env bash
set -euo pipefail

BASALT_DIR="$(cd "$(dirname "$(readlink -f "$0")")" && pwd)"
BASALT_BIN="$BASALT_DIR/bin/basalt"
BASALT_CFG="$BASALT_DIR/basalt_config.json"
BASALT_LOG="$BASALT_DIR/basalt.log"
BASALT_PIDFILE="$BASALT_DIR/.basalt.pid"
BASALT_URL="http://127.0.0.1:8080"
OPENCODE_BIN="${OPENCODE_BIN:-$HOME/.opencode/bin/opencode}"

if [[ ! -x "$OPENCODE_BIN" ]]; then
  OPENCODE_BIN="$(command -v opencode || true)"
fi

is_healthy() {
  curl -fsS --max-time 2 "$BASALT_URL/health" 2>/dev/null || true
}

is_loaded() {
  is_healthy | grep -q '"loaded": *true'
}

stop_basalt() {
  local stopped=0
  if [[ -f "$BASALT_PIDFILE" ]]; then
    local pid
    pid="$(cat "$BASALT_PIDFILE" 2>/dev/null || true)"
    if [[ -n "$pid" ]] && kill -0 "$pid" 2>/dev/null; then
      kill -TERM "$pid" 2>/dev/null || true
      for _ in $(seq 1 20); do
        kill -0 "$pid" 2>/dev/null || break
        sleep 0.25
      done
      kill -TERM -"$pid" 2>/dev/null || true
      sleep 0.5
      kill -KILL -"$pid" 2>/dev/null || kill -KILL "$pid" 2>/dev/null || true
      stopped=1
    fi
    rm -f "$BASALT_PIDFILE"
  fi
  if pgrep -f "$BASALT_DIR/bin/basalt.*basalt_config.json" >/dev/null 2>&1 || \
     pgrep -f "serve\.server.*basalt_config\.json" >/dev/null 2>&1; then
    pkill -f "$BASALT_DIR/bin/basalt.*basalt_config.json" 2>/dev/null || true
    pkill -f "serve\.server.*basalt_config\.json" 2>/dev/null || true
    stopped=1
  fi
  if [[ "$stopped" -eq 1 ]]; then
    echo "Stopped Basalt server (VRAM and RAM freed)."
  else
    echo "Basalt server is not running."
  fi
}

show_status() {
  local h
  h="$(is_healthy)"
  if [[ -z "$h" ]]; then
    echo "Basalt: stopped"
  elif echo "$h" | grep -q '"loaded": *true'; then
    echo "Basalt: running and loaded ($BASALT_URL)"
  else
    echo "Basalt: starting/loading ($h)"
  fi
}

show_help() {
  cat <<EOF
Usage: qwen4 [options] [command]

  qwen4 [dir|flags]         Start Basalt (if not running) + OpenCode TUI,
                            then stop Basalt on exit to free VRAM/RAM.
  qwen4 --keep [...]        Same as above, but leave Basalt running in background.
  qwen4 mini [flags]        Launch OpenCode in mini mode (-m basalt/qwen4).
  qwen4 run "prompt"        Run a one-shot prompt via opencode run.
  qwen4 web                 Start Basalt in the background and print Web UI URL.
  qwen4 status              Show Basalt server status.
  qwen4 stop                Stop a running background Basalt server.
  qwen4 -h | --help         Show this help message.
EOF
}

KEEP_ALIVE=0
while [[ $# -gt 0 ]]; do
  case "$1" in
    --keep)
      KEEP_ALIVE=1
      shift
      ;;
    -h|--help)
      show_help
      exit 0
      ;;
    status)
      show_status
      exit 0
      ;;
    stop)
      stop_basalt
      exit 0
      ;;
    *)
      break
      ;;
  esac
done

STARTED_BY_US=0
BASALT_PID=""

cleanup() {
  if [[ "$STARTED_BY_US" -eq 1 && "$KEEP_ALIVE" -eq 0 && -n "$BASALT_PID" ]]; then
    echo ""
    echo "Stopping Basalt server..."
    kill -TERM "$BASALT_PID" 2>/dev/null || true
    for _ in $(seq 1 20); do
      kill -0 "$BASALT_PID" 2>/dev/null || break
      sleep 0.25
    done
    kill -TERM -"$BASALT_PID" 2>/dev/null || true
    sleep 0.5
    kill -KILL -"$BASALT_PID" 2>/dev/null || kill -KILL "$BASALT_PID" 2>/dev/null || true
    rm -f "$BASALT_PIDFILE"
  fi
}
trap cleanup EXIT INT TERM

ensure_basalt() {
  if is_loaded; then
    echo "Basalt is already running ($BASALT_URL) — attaching."
    return 0
  fi

  if [[ -z "$(is_healthy)" ]]; then
    echo "Starting Basalt server (Qwen4-35B-A3B NVFP4)..."
    (
      cd "$BASALT_DIR"
      setsid "$BASALT_BIN" serve --config "$BASALT_CFG" </dev/null >"$BASALT_LOG" 2>&1 &
      echo $! >"$BASALT_PIDFILE"
    )
    BASALT_PID="$(cat "$BASALT_PIDFILE")"
    STARTED_BY_US=1
  else
    echo "Basalt is currently loading..."
  fi

  printf "Loading model"
  for _ in $(seq 1 180); do
    if is_loaded; then
      echo " — ready! ($BASALT_URL)"
      return 0
    fi
    if [[ "$STARTED_BY_US" -eq 1 ]] && ! kill -0 "$BASALT_PID" 2>/dev/null; then
      echo " — FAILED!"
      echo "Basalt exited unexpectedly. Last log lines ($BASALT_LOG):"
      tail -n 25 "$BASALT_LOG" 2>/dev/null || true
      exit 1
    fi
    printf "."
    sleep 1
  done

  echo " — timed out!"
  tail -n 25 "$BASALT_LOG" 2>/dev/null || true
  exit 1
}

if [[ "${1:-}" == "web" ]]; then
  KEEP_ALIVE=1
  ensure_basalt
  echo "Web UI: $BASALT_URL/"
  echo "To stop later: qwen4 stop"
  exit 0
fi

if [[ -z "$OPENCODE_BIN" || ! -x "$OPENCODE_BIN" ]]; then
  echo "OpenCode binary not found ($OPENCODE_BIN)." >&2
  exit 1
fi

ensure_basalt

case "${1:-}" in
  mini)
    shift
    "$OPENCODE_BIN" mini -m basalt/qwen4 "$@"
    ;;
  run)
    shift
    "$OPENCODE_BIN" run -m basalt/qwen4 "$@"
    ;;
  *)
    "$OPENCODE_BIN" "$@"
    ;;
esac
