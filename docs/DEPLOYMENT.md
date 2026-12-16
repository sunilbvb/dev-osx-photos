# Running & Deployment Guide

This guide covers every way to run, manage, and deploy **`dev-osx-photos`**—from one-click local use on your MacBook to an always-on Mac home server or Docker preview server.

---

## 1. Local Process Lifecycle (Start, Stop, Restart, Status, Logs)

### One-Click Mac Launchers (Finder)
- **Start Web UI:** Double-click `Start dev-osx-photos.command` in the project root.
  - Builds `frontend/build/web` automatically on first run if missing.
  - Starts the unified FastAPI + Flutter Web server on `http://127.0.0.1:8000`.
  - Waits for `/api/health` and opens your browser automatically.
- **Start Native macOS Desktop App:** Double-click `Start Desktop App.command` in the project root.
  - Starts the backend, generates `frontend/macos` + builds `dev_osx_photos.app` automatically on first run (requires `sudo xcodebuild -runFirstLaunch` if Xcode hasn't finished first launch), and opens the native `.app` window.
- **Stop:** Double-click `Stop dev-osx-photos.command`.

*(Because Finder `.command` launchers run inside Terminal.app, they automatically inherit Terminal's **Full Disk Access** permission for reading Apple Photos.)*

### Single-Command CLI (`scripts/dev_osx_photos.sh` or `Makefile`)

| Action | Script Command | Make Shortcut |
| :--- | :--- | :--- |
| Start unified Web app (`127.0.0.1:8000`) | `./scripts/dev_osx_photos.sh start` | `make start` |
| Start native macOS Desktop app | `./scripts/dev_osx_photos.sh desktop` | `make desktop` |
| Build native macOS `.app` bundle | `./scripts/dev_osx_photos.sh build-macos` | `make build-macos` |
| Stop all processes | `./scripts/dev_osx_photos.sh stop` | `make stop` |
| Restart unified app | `./scripts/dev_osx_photos.sh restart` | `make restart` |
| Check PIDs & `/api/health` | `./scripts/dev_osx_photos.sh status` | `make status` |
| Tail live logs | `./scripts/dev_osx_photos.sh logs` | `make logs` |
| Hot-reload dev mode (Flutter + FastAPI) | `./scripts/dev_osx_photos.sh dev` | `make dev` |
| Rebuild Flutter Web release bundle | `./scripts/dev_osx_photos.sh build` | `make build` |

PID files and logs live in `.run/` (gitignored):
- `.run/backend.pid`, `.run/backend.log`
- `.run/frontend.pid`, `.run/frontend.log`

---

## 2. Production Architecture: Single-Origin Serving

When `frontend/build/web/index.html` exists (built via `make build`), FastAPI automatically mounts the compiled Flutter Web bundle at `/` alongside `/api/*`.
- In release builds (`flutter build web --release`), the Flutter client automatically sends requests to **same-origin `/api/...`** (`kReleaseMode` default), eliminating CORS issues and separate frontend ports.
- You can override paths and origins via environment variables (see `.env.example`):
  - `HOST` / `PORT`
  - `DEV_OSX_PHOTOS_DB`
  - `DEV_OSX_PHOTOS_WEB_DIR`
  - `DEV_OSX_PHOTOS_CORS_ORIGINS`

---

## 3. Server Deployment Option A — Always-On Mac Home Server (`launchd`)

> **Important:** Live Apple Photos scanning (`osxphotos` reading `Photos.sqlite`) and safe album staging (`photoscript`) **only run on macOS**. To host your real iCloud Photos library across devices on your LAN or Tailscale, deploy on a Mac (such as a Mac mini).

### Steps
1. Build the Flutter Web release bundle once:
   ```bash
   ./scripts/dev_osx_photos.sh build
   ```
2. Copy `deploy/macos/com.devosxphotos.server.plist` to `~/Library/LaunchAgents/com.devosxphotos.server.plist` and replace `YOUR_USERNAME` with your macOS username.
3. Ensure `backend/.venv/bin/python` (or the launch agent binary) has **Full Disk Access** in *System Settings → Privacy & Security → Full Disk Access*.
4. Load and manage the background service:
   ```bash
   # Load & start immediately (auto-starts on login, auto-restarts on crash)
   launchctl bootstrap gui/$(id -u) ~/Library/LaunchAgents/com.devosxphotos.server.plist

   # Check status
   launchctl list | grep devosxphotos

   # Restart
   launchctl kickstart -k gui/$(id -u)/com.devosxphotos.server

   # Stop & unload
   launchctl bootout gui/$(id -u) ~/Library/LaunchAgents/com.devosxphotos.server.plist
   ```
5. **(Recommended for LAN / Remote Access):** Put **Caddy** (`deploy/Caddyfile` with `basic_auth` enabled) or **Tailscale Serve** in front of `127.0.0.1:8000` so your library is protected by TLS and authentication. Never expose `0.0.0.0:8000` directly to the public internet without authentication.

---

## 4. Server Deployment Option B — Docker & Docker Compose (Demo / Linux Preview)

Use the container setup in `deploy/` to deploy **Demo Mode** previews, UI staging environments, or Linux cloud hosts. *(Note: Linux containers cannot read a live Apple Photos library or trigger Photos.app AppleScript album staging.)*

```bash
# Build and start in background
docker compose -f deploy/docker-compose.yml up -d --build

# Check health & logs
docker compose -f deploy/docker-compose.yml ps
docker compose -f deploy/docker-compose.yml logs -f

# Restart or stop
docker compose -f deploy/docker-compose.yml restart
docker compose -f deploy/docker-compose.yml down
```

To include the Caddy reverse proxy container:
```bash
docker compose -f deploy/docker-compose.yml --profile proxy up -d --build
```
*(Update `reverse_proxy 127.0.0.1:8000` to `reverse_proxy app:8000` inside `deploy/Caddyfile` when running Caddy inside Docker Compose.)*
