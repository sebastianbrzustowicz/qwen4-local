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
  # Also stop any basalt serve process using this config
  if pgrep -f "$BASALT_DIR/bin/basalt.*basalt_config.json" >/dev/null 2>&1 || \
     pgrep -f "serve\.server.*basalt_config\.json" >/dev/null 2>&1; then
    pkill -f "$BASALT_DIR/bin/basalt.*basalt_config.json" 2>/dev/null || true
    pkill -f "serve\.server.*basalt_config\.json" 2>/dev/null || true
    stopped=1
  fi
  if [[ "$stopped" -eq 1 ]]; then
    echo "Zatrzymano serwer Basalt (zwolniono VRAM i RAM)."
  else
    echo "Serwer Basalt nie był uruchomiony."
  fi
}

show_status() {
  local h
  h="$(is_healthy)"
  if [[ -z "$h" ]]; then
    echo "Basalt: wyłączony"
  elif echo "$h" | grep -q '"loaded": *true'; then
    echo "Basalt: działa i załadowany ($BASALT_URL)"
  else
    echo "Basalt: uruchamianie/ładowanie ($h)"
  fi
}

show_help() {
  cat <<EOF
Użycie: qwen4 [opcje] [komenda]

  qwen4 [katalog|flagi]     Uruchamia Basalt (jeśli nie działa) + OpenCode TUI,
                            a po wyjściu zamyka Basalt i zwalnia RAM/VRAM.
  qwen4 --keep [...]        Jak wyżej, ale zostawia Basalt działający w tle.
  qwen4 mini [flagi]        Uruchamia OpenCode w trybie mini (-m basalt/qwen4).
  qwen4 run "prompt"        Jednorazowe zapytanie przez opencode run.
  qwen4 web                 Uruchamia Basalt w tle i wyświetla adres Web UI.
  qwen4 status              Sprawdza stan serwera Basalt.
  qwen4 stop                Zatrzymuje serwer Basalt działający w tle.
  qwen4 -h | --help         Pokazuje tę pomoc.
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
    echo "Zamykanie serwera Basalt..."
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
    echo "Basalt już działa ($BASALT_URL) — podłączam się."
    return 0
  fi

  if [[ -z "$(is_healthy)" ]]; then
    echo "Uruchamiam serwer Basalt (Qwen4-35B-A3B NVFP4)..."
    (
      cd "$BASALT_DIR"
      setsid "$BASALT_BIN" serve --config "$BASALT_CFG" </dev/null >"$BASALT_LOG" 2>&1 &
      echo $! >"$BASALT_PIDFILE"
    )
    BASALT_PID="$(cat "$BASALT_PIDFILE")"
    STARTED_BY_US=1
  else
    echo "Basalt jest w trakcie ładowania..."
  fi

  printf "Ładowanie modelu"
  for _ in $(seq 1 180); do
    if is_loaded; then
      echo " — gotowe! ($BASALT_URL)"
      return 0
    fi
    if [[ "$STARTED_BY_US" -eq 1 ]] && ! kill -0 "$BASALT_PID" 2>/dev/null; then
      echo " — BŁĄD!"
      echo "Serwer Basalt zakończył się niespodziewanie. Ostatnie linie logu ($BASALT_LOG):"
      tail -n 25 "$BASALT_LOG" 2>/dev/null || true
      exit 1
    fi
    printf "."
    sleep 1
  done

  echo " — przekroczono czas oczekiwania!"
  tail -n 25 "$BASALT_LOG" 2>/dev/null || true
  exit 1
}

if [[ "${1:-}" == "web" ]]; then
  KEEP_ALIVE=1
  ensure_basalt
  echo "Web UI: $BASALT_URL/"
  echo "Aby zatrzymać później: qwen4 stop"
  exit 0
fi

if [[ -z "$OPENCODE_BIN" || ! -x "$OPENCODE_BIN" ]]; then
  echo "Nie znaleziono opencode ($OPENCODE_BIN)." >&2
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
