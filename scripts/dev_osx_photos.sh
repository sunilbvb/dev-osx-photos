#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BACKEND_DIR="$ROOT_DIR/backend"
FRONTEND_DIR="$ROOT_DIR/frontend"
RUN_DIR="$ROOT_DIR/.run"
BACKEND_PID_FILE="$RUN_DIR/backend.pid"
FRONTEND_PID_FILE="$RUN_DIR/frontend.pid"
BACKEND_LOG="$RUN_DIR/backend.log"
FRONTEND_LOG="$RUN_DIR/frontend.log"

HOST="${HOST:-127.0.0.1}"
PORT="${PORT:-8000}"
WEB_PORT="${WEB_PORT:-5173}"
OPEN_BROWSER="${OPEN_BROWSER:-1}"

mkdir -p "$RUN_DIR"

find_uv() {
  if command -v uv >/dev/null 2>&1; then
    command -v uv
  elif [[ -x "$HOME/.local/bin/uv" ]]; then
    echo "$HOME/.local/bin/uv"
  elif [[ -x "/opt/homebrew/bin/uv" ]]; then
    echo "/opt/homebrew/bin/uv"
  else
    echo ""
  fi
}

find_flutter() {
  if [[ -n "${FLUTTER_BIN:-}" && -x "${FLUTTER_BIN:-}" ]]; then
    echo "$FLUTTER_BIN"
  elif [[ -x "$HOME/Development/flutter/bin/flutter" ]]; then
    echo "$HOME/Development/flutter/bin/flutter"
  elif command -v flutter >/dev/null 2>&1; then
    command -v flutter
  elif [[ -x "/opt/homebrew/bin/flutter" ]]; then
    echo "/opt/homebrew/bin/flutter"
  else
    echo ""
  fi
}

is_pid_running() {
  local pid_file="$1"
  if [[ -f "$pid_file" ]]; then
    local pid
    pid="$(cat "$pid_file" 2>/dev/null || true)"
    if [[ -n "$pid" ]] && kill -0 "$pid" 2>/dev/null; then
      return 0
    fi
    rm -f "$pid_file"
  fi
  return 1
}

stop_pid_file() {
  local label="$1"
  local pid_file="$2"
  if ! is_pid_running "$pid_file"; then
    return 1
  fi

  local pid
  pid="$(cat "$pid_file")"
  echo "Stopping $label (PID $pid)..."
  kill "$pid" 2>/dev/null || true

  for _ in {1..20}; do
    if ! kill -0 "$pid" 2>/dev/null; then
      rm -f "$pid_file"
      echo "$label: stopped"
      return 0
    fi
    sleep 0.25
  done

  echo "$label did not exit gracefully; sending SIGKILL..."
  kill -9 "$pid" 2>/dev/null || true
  rm -f "$pid_file"
  echo "$label: stopped"
  return 0
}

stop_port_listeners() {
  local port="$1"
  if ! command -v lsof >/dev/null 2>&1; then
    return 0
  fi
  local pids
  pids="$(lsof -tiTCP:"$port" -sTCP:LISTEN 2>/dev/null || true)"
  if [[ -z "$pids" ]]; then
    return 0
  fi

  for pid in $pids; do
    local cmd
    cmd="$(ps -p "$pid" -o command= 2>/dev/null || true)"
    if [[ "$cmd" == *"uvicorn"* || "$cmd" == *"backend"* ]]; then
      echo "Stopping lingering backend process on port $port (PID $pid)..."
      kill "$pid" 2>/dev/null || true
      for _ in {1..20}; do
        if ! kill -0 "$pid" 2>/dev/null; then
          break
        fi
        sleep 0.25
      done
      if kill -0 "$pid" 2>/dev/null; then
        kill -9 "$pid" 2>/dev/null || true
      fi
    else
      echo "Error: Port $port is already in use by PID $pid ($cmd)." >&2
      echo "Stop that process or run with PORT=8001 ./scripts/dev_osx_photos.sh start" >&2
      exit 1
    fi
  done
}

ensure_backend_deps() {
  local uv_bin
  uv_bin="$(find_uv)"
  if [[ ! -x "$BACKEND_DIR/.venv/bin/uvicorn" ]]; then
    if [[ -z "$uv_bin" ]]; then
      echo "Error: 'uv' not found and backend/.venv is missing." >&2
      echo "Install uv: curl -LsSf https://astral.sh/uv/install.sh | sh" >&2
      exit 1
    fi
    echo "Installing backend dependencies via uv..."
    (cd "$BACKEND_DIR" && "$uv_bin" sync)
  fi
}

build_web() {
  local flutter_bin
  flutter_bin="$(find_flutter)"
  if [[ -z "$flutter_bin" ]]; then
    echo "Error: 'flutter' not found on PATH or in ~/Development/flutter/bin." >&2
    exit 1
  fi
  echo "Building Flutter Web release bundle..."
  (cd "$FRONTEND_DIR" && "$flutter_bin" pub get && "$flutter_bin" build web --release)
  echo "Built: $FRONTEND_DIR/build/web"
}

ensure_macos_platform() {
  local flutter_bin
  flutter_bin="$(find_flutter)"
  if [[ -z "$flutter_bin" ]]; then
    echo "Error: 'flutter' not found on PATH or in ~/Development/flutter/bin." >&2
    exit 1
  fi

  if [[ ! -d "$FRONTEND_DIR/macos" ]]; then
    echo "Adding macOS desktop runner files to frontend/..."
    (cd "$FRONTEND_DIR" && "$flutter_bin" create --platforms=macos --project-name dev_osx_photos .)
  fi

  # Release builds require com.apple.security.network.client to reach localhost:8000
  local release_entitlements="$FRONTEND_DIR/macos/Runner/Release.entitlements"
  if [[ -f "$release_entitlements" ]] && ! grep -q "com.apple.security.network.client" "$release_entitlements"; then
    /usr/bin/python3 -c '
from pathlib import Path
p = Path("'"$release_entitlements"'")
txt = p.read_text()
txt = txt.replace("</dict>", "\t<key>com.apple.security.network.client</key>\n\t<true/>\n</dict>", 1)
p.write_text(txt)
'
  fi
}

build_macos() {
  ensure_macos_platform
  local flutter_bin
  flutter_bin="$(find_flutter)"
  echo "Building native macOS desktop app..."
  (cd "$FRONTEND_DIR" && "$flutter_bin" pub get && "$flutter_bin" build macos --release)
  echo "Built: $FRONTEND_DIR/build/macos/Build/Products/Release/dev_osx_photos.app"
}

wait_for_health() {
  local pid="$1"
  local url="http://$HOST:$PORT/api/health"
  for _ in {1..40}; do
    if ! kill -0 "$pid" 2>/dev/null; then
      return 1
    fi
    if curl -fsS "$url" >/dev/null 2>&1; then
      return 0
    fi
    sleep 0.25
  done
  return 1
}

start_backend() {
  ensure_backend_deps
  if is_pid_running "$BACKEND_PID_FILE"; then
    echo "Backend already running (PID $(cat "$BACKEND_PID_FILE")) at http://$HOST:$PORT"
    return 0
  fi

  stop_port_listeners "$PORT"

  echo "Starting backend on http://$HOST:$PORT..."
  (
    cd "$BACKEND_DIR"
    nohup "$BACKEND_DIR/.venv/bin/uvicorn" backend.app:app --host "$HOST" --port "$PORT" \
      >"$BACKEND_LOG" 2>&1 &
    echo $! >"$BACKEND_PID_FILE"
  )

  local new_pid
  new_pid="$(cat "$BACKEND_PID_FILE")"
  if wait_for_health "$new_pid"; then
    echo "Backend ready (PID $new_pid)"
  else
    rm -f "$BACKEND_PID_FILE"
    echo "Backend failed to start. Check logs: $BACKEND_LOG" >&2
    tail -n 30 "$BACKEND_LOG" >&2 || true
    exit 1
  fi
}

open_url() {
  local url="$1"
  if [[ "$OPEN_BROWSER" == "1" ]] && command -v open >/dev/null 2>&1; then
    open "$url" >/dev/null 2>&1 || true
  fi
}

cmd_start() {
  if [[ ! -f "$FRONTEND_DIR/build/web/index.html" ]]; then
    build_web
  fi
  start_backend
  echo ""
  echo "dev-osx-photos is live at: http://$HOST:$PORT"
  echo "Logs: $BACKEND_LOG"
  open_url "http://$HOST:$PORT"
}

cmd_dev() {
  start_backend
  local flutter_bin
  flutter_bin="$(find_flutter)"
  if [[ -z "$flutter_bin" ]]; then
    echo "Error: 'flutter' not found on PATH or in ~/Development/flutter/bin." >&2
    exit 1
  fi

  if is_pid_running "$FRONTEND_PID_FILE"; then
    echo "Flutter dev server already running (PID $(cat "$FRONTEND_PID_FILE"))"
    return 0
  fi

  echo "Starting Flutter Web hot-reload dev server on http://127.0.0.1:$WEB_PORT..."
  (
    cd "$FRONTEND_DIR"
    nohup "$flutter_bin" run -d web-server --web-hostname 127.0.0.1 --web-port "$WEB_PORT" \
      >"$FRONTEND_LOG" 2>&1 &
    echo $! >"$FRONTEND_PID_FILE"
  )
  sleep 2
  echo "Dev UI starting at: http://127.0.0.1:$WEB_PORT (logs: $FRONTEND_LOG)"
  open_url "http://127.0.0.1:$WEB_PORT"
}

cmd_desktop() {
  start_backend
  local app_bundle="$FRONTEND_DIR/build/macos/Build/Products/Release/dev_osx_photos.app"
  if [[ "${DEV_DESKTOP:-0}" == "1" ]]; then
    ensure_macos_platform
    local flutter_bin
    flutter_bin="$(find_flutter)"
    echo "Launching native macOS desktop app (debug)..."
    (cd "$FRONTEND_DIR" && "$flutter_bin" run -d macos)
    return 0
  fi

  if [[ ! -d "$app_bundle" ]]; then
    build_macos
  fi
  echo "Launching native macOS app: $app_bundle"
  open "$app_bundle"
}

cmd_stop() {
  stop_pid_file "Frontend" "$FRONTEND_PID_FILE" || echo "Frontend: not running"
  stop_pid_file "Backend" "$BACKEND_PID_FILE" || echo "Backend: not running (checking port $PORT)"
  stop_port_listeners "$PORT"
}

cmd_restart() {
  cmd_stop
  cmd_start
}

cmd_status() {
  if is_pid_running "$BACKEND_PID_FILE"; then
    echo "Backend: RUNNING (PID $(cat "$BACKEND_PID_FILE")) -> http://$HOST:$PORT"
    if command -v curl >/dev/null 2>&1; then
      curl -fsS "http://$HOST:$PORT/api/health" 2>/dev/null && echo "" || echo "  (health endpoint unreachable)"
    fi
  else
    echo "Backend: STOPPED"
  fi

  if is_pid_running "$FRONTEND_PID_FILE"; then
    echo "Frontend Dev Server: RUNNING (PID $(cat "$FRONTEND_PID_FILE")) -> http://127.0.0.1:$WEB_PORT"
  elif [[ -f "$FRONTEND_DIR/build/web/index.html" ]]; then
    echo "Frontend Bundle: BUILT (served directly by Backend at http://$HOST:$PORT)"
  else
    echo "Frontend: NOT BUILT (run './scripts/dev_osx_photos.sh build' or 'dev')"
  fi
}

cmd_logs() {
  local target="${1:-all}"
  case "$target" in
    backend)
      touch "$BACKEND_LOG"
      tail -n 60 -f "$BACKEND_LOG"
      ;;
    frontend)
      touch "$FRONTEND_LOG"
      tail -n 60 -f "$FRONTEND_LOG"
      ;;
    all)
      touch "$BACKEND_LOG" "$FRONTEND_LOG"
      tail -n 40 -f "$BACKEND_LOG" "$FRONTEND_LOG"
      ;;
    *)
      echo "Usage: $0 logs [backend|frontend|all]" >&2
      exit 1
      ;;
  esac
}

usage() {
  cat <<EOF
Usage: $0 <command>

Commands:
  start        Build web bundle if missing, start unified server on http://$HOST:$PORT, open browser
  stop         Stop backend and dev frontend processes cleanly
  restart      Stop and restart unified server
  dev          Start backend + Flutter Web hot-reload dev server
  desktop      Start backend + launch native macOS Desktop app (builds .app if missing)
  build        Rebuild Flutter Web release bundle (frontend/build/web)
  build-macos  Build native macOS Desktop .app bundle
  status       Show running PIDs and /api/health output
  logs         Tail backend/frontend logs (logs [backend|frontend|all])
EOF
}

case "${1:-}" in
  start) cmd_start ;;
  stop) cmd_stop ;;
  restart) cmd_restart ;;
  dev) cmd_dev ;;
  desktop) cmd_desktop ;;
  build) build_web ;;
  build-macos) build_macos ;;
  status) cmd_status ;;
  logs) cmd_logs "${2:-all}" ;;
  *) usage; exit 1 ;;
esac
