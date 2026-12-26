# dev-osx-photos

**Local-first Apple Photos & iCloud storage triage, discovery, memory, and upload suite** built with **FastAPI + [`osxphotos`](https://github.com/RhetTbull/osxphotos)** and **Flutter Web / macOS Desktop + [`Forui`](https://forui.dev/)**.

`dev-osx-photos` surfaces Apple's hidden on-device ML quality scores (`overall`, `failure`, `noise`, `low_light`, `curation`, `behavioral`), ranks cleanup candidates by **recoverable storage ROI**, clusters near-duplicates on Apple Silicon, finds your **Best Moments** for birthdays & WhatsApp status, lets you manage **People & Faces** with an **iOS Sync Checklist**, safely **uploads local folders to iCloud Photos** with duplicate detection, and backs up your library incrementally—never mutating `Photos.sqlite`.

> **Quick Links:** [Complete Feature Guide](docs/FEATURES.md) • [API Reference](docs/API.md) • [FAQ](docs/FAQ.md) • [Architecture](docs/ARCHITECTURE.md) • [Roadmap](docs/ROADMAP.md) • [Deployment](docs/DEPLOYMENT.md)

---

## Highlights (Phases 1–11)

- **Smart Cleanup & Anti-Regret:** Read-only `osxphotos` scanner, Storage-ROI ranking, quality tiers (`best`/`average`/`bad`/`worst`), automatic protection for Favorites/faces/albums/docs, **Quick Delete** preference, **Undo (`Z`)**, **Delete Readiness Score**, **Automated Cleanup Rules (Dry-Run)**, **Screenshot Auto-Categories**, and **CSV Audit Log Export**.
- **Visual Expression & Lighting Search:** Background Apple Vision indexer (`Index 100` / `Index 500` / `Index All Cached`) with rotation-invariant eye/mouth geometry and calibrated expressions (`smiling`, `crying_or_distressed`, `one_eye_closed`, `eyes_closed`, `group_shot`, `surprised`, `very_dark`, `tilted_horizon`), plus **Smart Cleanup Recipes**.
- **Duplicates, Videos & Viewer:** Apple Vision feature-print clustering, **Duplicate Video Detection**, **Super-Winner Explainer**, **Side-by-Side Twin Compare**, **720p H.264 Video Proxy Cache**, **6-frame Storyboards**, **1080p HEVC Archive/Shrink**, **Highlight Clipper**, **Live Photo Still Export**, cursor-anchored **Trackpad Pinch Zoom**, and bounded `osascript` **Open in Photos (`O`)**.
- **Best Moments & Memories:** Person-ranked status-ready picks (`0–100`) with a **`#1 Top Pick` spotlight**, **`Then vs Now`**, **Face-Centered `9:16` / `1:1` / `4:5` Status Crops**, **Grid Collages**, **Birthday/Event Pack Export**, **ZIP Bundles**, and **Memory Storyteller**.
- **People & Faces + iOS Sync Checklist:** Cropped circular face-avatar gallery (`.cache/faces/`), `_UNKNOWN_` filtering, custom display aliases, app-level **`Hide` / `Hide Permanently`**, **`Hidden Persons`** vault with 1-click **Unhide**, and a copyable **`Done on iPhone`** checklist.
- **Upload to iCloud Photos:** Pre-upload duplicate check (`Skip`, `Import as Copy`, `Replace (Safe)`), optional target album, optional move-local-to-Trash after verified import, and **EXIF Date Check & Fixer**.
- **Discover, Backup & Studio:** **On This Day Throwbacks**, **Places & Locations**, **Storage Forecast & Monthly Trend**, **Protected Vault** (sensitive docs backup), **Incremental SSD Backup (`YYYY/MM/`)**, **Together With** multi-person timeline, **Auto-Organize Inbox**, **Smart Cache Manager**, **`⌘K` Command Palette**, and **`?` Shortcuts Cheat Sheet**.
- **Built-In Demo Mode:** Explore every feature immediately with a 26-item synthetic library—no Photos permissions required.

---

## Architecture

```text
Flutter Web / macOS Desktop (Forui System / Light / Dark)
        │  REST + Thumbnails + Video Proxy + Face Avatars (127.0.0.1:8000)
        ▼
FastAPI Backend (backend/src/backend/)
  ├── photos_adapter.py  ── Lazy osxphotos reader, PhotoKit import/delete/stage, EXIF, Open in Photos
  ├── scoring.py         ── Anti-Regret Guardrails, Storage-ROI & screenshot auto-categorization
  ├── cache.py           ── SQLite cache (metadata, triage, undo, recipes, backup_log, person_prefs, audit)
  ├── clustering.py      ── Apple Vision feature prints, dHash bursts & duplicate video grouping
  ├── ai_analyzer.py     ── Rotation-invariant Vision expressions, OCR, mlx-vlm, Ollama, Gemini & OpenAI
  ├── indexer.py         ── Daemon-threaded background visual indexer with live progress & ETA
  ├── memories.py        ── Face-centered status crops, face avatars, collages, event packs & Then-vs-Now
  ├── video_rescue.py    ── AVFoundation storyboards, 720p H.264 proxy cache, 1080p HEVC shrink & trimmer
  ├── trips.py           ── Chronological & GPS/place trip clustering
  └── nl_search.py       ── Natural-language filter & visual tag parser
```

---

## Prerequisites

- **macOS** (required for `osxphotos`, Apple Vision, `AVFoundation`, `sips`, `avconvert`, and PhotoKit integration)
- **Python 3.12+** managed by [`uv`](https://docs.astral.sh/uv/)
- **Flutter SDK (Dart `^3.14.0`)** (Web / macOS enabled) + **Google Chrome**
- **Full Disk Access** *(only needed when scanning your live Apple Photos library)*:
  Enable your Terminal app under **System Settings → Privacy & Security → Full Disk Access**. *(Demo Mode works without this.)*
- **Xcode** *(optional, only needed to compile the native macOS desktop `.app` bundle)*

---

## Quick Start

### Option 1 — One-Click Mac Launchers
- **Web App (Browser):** Double-click **`Start dev-osx-photos.command`** in the repository root.
- **Native macOS Desktop App:** Double-click **`Start Desktop App.command`**.
- **Stop:** Double-click **`Stop dev-osx-photos.command`**.

### Option 2 — Unified Process Manager (`scripts/dev_osx_photos.sh` or `Makefile`)
```bash
./scripts/dev_osx_photos.sh build        # compile Flutter Web release bundle
./scripts/dev_osx_photos.sh start        # start unified Web UI at http://127.0.0.1:8000
./scripts/dev_osx_photos.sh desktop      # build/launch native macOS app (requires Xcode)
./scripts/dev_osx_photos.sh dev          # hot-reload Flutter + FastAPI
./scripts/dev_osx_photos.sh status       # check backend/frontend health
./scripts/dev_osx_photos.sh logs         # tail logs
./scripts/dev_osx_photos.sh restart      # stop & start cleanly
./scripts/dev_osx_photos.sh stop         # stop all processes
```

### Option 3 — CLI Audits & Weekly Digest
```bash
cd backend
PYTHONPATH=src .venv/bin/python -m backend --audit --mode auto
PYTHONPATH=src .venv/bin/python -m backend --digest --mode auto --notify
```

---

## Keyboard Shortcuts

| Key | Action |
| :--- | :--- |
| `Cmd + K` | Open **Command Palette** |
| `?` | Open **Keyboard Shortcuts** cheat sheet |
| `Z` | **Undo** last triage action |
| `K` | Mark **Keep** and advance |
| `D` | Mark **Trash** and advance |
| `P` | Mark **Protect** and advance |
| `O` | Open & highlight item in **Photos.app** |
| `+` / `-` / `0` | Zoom in / out / reset image |
| `←` / `→` | Previous / Next item |
| `Esc` | Close active dialog |

---

## Testing

```bash
# Backend unit tests (19 tests)
cd backend
PYTHONPATH=src .venv/bin/python -m unittest discover -s tests -v

# Frontend analysis & widget tests (9 tests)
cd frontend
flutter analyze
flutter test
```

---

## Documentation
- **[docs/FEATURES.md](docs/FEATURES.md)** — Complete list of every feature and how it works
- **[docs/API.md](docs/API.md)** — Complete REST API reference (all 76 endpoints, headers, request & response payloads)
- **[docs/FAQ.md](docs/FAQ.md)** — Common questions & answers (privacy, iOS sync, popups, zoom, video playback, caching)
- **[docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)** — System design, modules, and REST API catalog
- **[docs/ROADMAP.md](docs/ROADMAP.md)** — Phases 1–11 implementation history
- **[docs/DEPLOYMENT.md](docs/DEPLOYMENT.md)** — Docker, Compose, Caddy & macOS `launchd`

---

## License

Released under the [MIT License](LICENSE).
