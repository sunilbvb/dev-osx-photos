# dev-osx-photos

**Local-first Apple Photos & iCloud storage triage, discovery, memory, and upload suite** built with **FastAPI + [`osxphotos`](https://github.com/RhetTbull/osxphotos)** and **Flutter Web / macOS Desktop + [`Forui`](https://forui.dev/)**.

`dev-osx-photos` surfaces Apple's hidden on-device ML quality scores (`overall`, `failure`, `noise`, `low_light`, `curation`, `behavioral`), ranks cleanup candidates by **recoverable storage ROI**, clusters near-duplicates on Apple Silicon, finds your **Best Moments** for birthdays & WhatsApp status, lets you manage **People & Faces** with an **iOS Sync Checklist**, safely **uploads local folders to iCloud Photos** with duplicate detection, and backs up your library incrementally—never mutating `Photos.sqlite`.

> **Quick Links:** [All 8 Feature Video Demos](docs/DEMOS.md) • [Full Walkthrough Video](docs/assets/demo.mp4) • [Complete Feature Guide](docs/FEATURES.md) • [MCP Server Guide](docs/MCP.md) • [API Reference](docs/API.md) • [FAQ](docs/FAQ.md) • [Architecture](docs/ARCHITECTURE.md) • [Roadmap](docs/ROADMAP.md) • [Deployment](docs/DEPLOYMENT.md)

---

## Live Demo Showcase

Recorded in **Demo Mode** (synthetic library — zero personal photos):

![dev-osx-photos Demo Walkthrough](docs/assets/demo.gif)

**[▶ Watch / Download Full HD Demo Video (`docs/assets/demo.mp4`, 27.5s, 1280×800 H.264)](docs/assets/demo.mp4)**

| Library Triage & Smart Filters | Lightbox Viewer & 6-Frame Storyboard |
| :---: | :---: |
| ![Library Triage](docs/assets/screenshots/01_library_triage.png) | ![Lightbox Viewer](docs/assets/screenshots/02_photo_lightbox.png) |

| Easy Wins & Library Health | Smart Album Suggestions |
| :---: | :---: |
| ![Easy Wins](docs/assets/screenshots/03_easy_wins.png) | ![Album Suggestions](docs/assets/screenshots/05_album_suggestions.png) |

| Best Moments & Status Picks | Quick Clean Deck |
| :---: | :---: |
| ![Best Moments](docs/assets/screenshots/07_best_moments.png) | ![Quick Clean Deck](docs/assets/screenshots/04_quick_clean.png) |

| Power Hub (Wrapped, Cloud Backup, Rules & Reels) | People & Faces Gallery |
| :---: | :---: |
| ![Power Hub](docs/assets/screenshots/10_power_hub.png) | ![People & Faces](docs/assets/screenshots/08_people_faces.png) |

---

## Highlights (Phases 1–18)

- **Metadata Trust, Shrink History & Date Rescue (Phase 18):** **4-layer timestamp lock** (`avconvert --disableMetadataFilter`, `ffmpeg creation_time`, `os.utime`/`SetFile`, and post-import PhotoKit double-lock), **2-step Pre-Delete Verification** (never deletes the original unless the new asset exists with non-zero duration & matching timestamp), **Shrink History Log** (all-time GB saved + `Date ✓`/`GPS ✓`/`Albums ✓`), **1-Click Copy/Fix Date**, **WhatsApp & Filename Date Rescue**, and **Timezone Drift Detector**.

- **1-Click Storage Rescue Suite (Phase 17):** **iCloud Tier Rescue Planner** (zero-regret plan to stay under `50 GB` / `200 GB` / `2 TB`), **Batch Shrink Top Biggest Videos** queue with live progress & stop control, **Old Screen Recordings Downgrade** (720p HEVC), **Live Photo → Sharp Still** safe replace, **Heavy PNG / RAW → HEIC** conversion, **Auto-Trim Dead Intro/Outro & Pocket Footage**, and **Before vs After Frame & Spec Verification** inside `VideoShrinkDialog`.

- **1-Click Smart Video Shrink & Replace in iCloud (Phase 16):** Shrink giant multi-GB iPhone/iCloud videos (e.g., `5.73 GB` → `~0.8–1.6 GB`) in one click. Streams offloaded originals directly via native PyObjC **`PHAssetResourceManager`** with live download progress (`Downloading from iCloud: X%...`), compresses with **`ffmpeg` H.265 (`-c:a copy`)** or native **Apple Silicon `avconvert` HEVC**, preserves `creationDate`, GPS, Favorite, and album memberships, and safely moves the giant original to *Recently Deleted* (30-day recovery) with a zero-regret `< 95%` size guard.

- **Power Hub (Phase 15):** **Year Wrapped PNG**, **Cloud Backup Hub** (iCloud Drive / Google Drive / OneDrive / Dropbox / SSD) + **Backup Drift Detector**, **Auto-Organize Plan**, **Custom Rules Builder**, **Receipt Expense Extractor (CSV)**, **Family Photo Pack** (zero-duplicate share), **14-Day Quarantine**, **Exact Duplicates**, **Heavy Live Photos**, **Mood Search**, **Memories MP4 Reel**, **Ask AI (One Photo)**, **Redact Copy**, and **Switch Library**.

- **Easy Wins & Quick Clean Deck:** Friendly **0–100 Library Health Score** with plain-English action cards, **Upcoming Birthdays Reminder** strip, and a card-by-card **Quick Clean Deck** (`Keep`/`Trash`/`Protect`/`Skip`/`Undo`) with live space-freed tracking.
- **Situation-Aware Album Suggestions (Approval-Based):** Groups un-albumed photos into Trips, Event Days, People Together, Situations (*Celebrations*, *Food & Dining*, *Pets*, *Nature*), Yearly Favorites, and Docs/Screenshots. **Never auto-creates** — review the mosaic, rename, cherry-pick photos, and click **`Yes, Create Album`** to create it in Apple Photos via PhotoKit (with **Not Now** dismiss/restore).
- **Smart Cleanup & Anti-Regret:** Read-only `osxphotos` scanner, Storage-ROI ranking, quality tiers (`best`/`average`/`bad`/`worst`), automatic protection for Favorites/faces/albums/docs, **Review Trash Safety Sheet**, **What-If Space Impact Simulator**, **Quick Delete** preference, **Undo (`Z`)**, **Delete Readiness Score**, **Automated Cleanup Rules (Dry-Run)**, **Screenshot Auto-Categories**, and **CSV Audit Log Export**.
- **Photos.app-Style Browsing & Power Tools:** `MEDIA TYPES` (`Favorites`, `Videos`, `Live Photos`, `Places / GPS`), **`UTILITIES`** (`No Location`, `Un-albumed`, `No People`, `No Date`), **Saved Smart Albums**, **Interactive World Map**, **3-Mode View Switcher** (*Comfortable Grid*, *Compact Wall*, *List View* with monthly headers), **Shimmer Skeletons**, hover elevation, collapsible **More Tools**, **Load More** pagination, active filter chips, and responsive mobile drawer.
- **Visual Expression & Lighting Search:** Background Apple Vision indexer (`Index 100` / `Index 500` / `Index All Cached`) with rotation-invariant eye/mouth geometry and calibrated expressions (`smiling`, `crying_or_distressed`, `one_eye_closed`, `eyes_closed`, `group_shot`, `surprised`, `very_dark`, `tilted_horizon`), plus **Smart Cleanup Recipes** and searchable **Personal Memory Notes**.
- **Duplicates, Videos & Lightbox Viewer:** Apple Vision feature-print clustering, **Duplicate Video Detection**, **Super-Winner Explainer**, **Side-by-Side Twin Compare** & **Split Compare (2–4)** with sync zoom, **Horizontal Filmstrip Scrubber**, **Info Panel Toggle (`I`)**, **Ken Burns Slideshow**, **Non-Destructive Rotate / Auto-Enhance** copy saver, **Video Frame Grabber**, **720p H.264 Video Proxy Cache**, **6-frame Storyboards**, **1080p HEVC Archive/Shrink**, **Highlight Clipper**, **Live Photo Still Export**, **Direct Download**, **Share Clean (No GPS)**, cursor-anchored **Trackpad Pinch Zoom**, and bounded `osascript` **Open in Photos (`O`)**.
- **Best Moments & Memories:** Person-ranked status-ready picks (`0–100`) with a **`#1 Top Pick` spotlight**, **`Then vs Now`**, **Face-Centered `9:16` / `1:1` / `4:5` Status Crops**, **Grid Collages**, **Birthday/Event Pack Export**, **Bulk ZIP Bundles**, and **Memory Storyteller**.
- **People & Faces + iOS Sync Checklist:** Cropped circular face-avatar gallery (`.cache/faces/`), `_UNKNOWN_` filtering, custom display aliases, app-level **`Hide` / `Hide Permanently`**, **`Hidden Persons`** vault with 1-click **Unhide**, and a copyable **`Done on iPhone`** checklist.
- **Upload to iCloud Photos:** Native macOS Finder **Choose Files / Choose Folder** pickers + **Paste Path**, local photo/video thumbnails & clickable preview modal, duplicate check (`Skip`, `Import as Copy`, `Replace (Safe)`) backed by persistent `upload_log`, optional target album, optional move-local-to-Trash after verified import, and **EXIF Date Check & Fixer**.
- **Discover, Backup & Studio:** **On This Day Throwbacks**, **Places & Locations**, **Storage Forecast & Monthly Trend**, **Protected Vault** (sensitive docs backup), **Incremental SSD Backup (`YYYY/MM/`)**, **Together With** multi-person timeline, **Smart Cache Manager**, **`⌘K` Command Palette**, **`?` Shortcuts Cheat Sheet**, floating background **Task Tray**, and persistent **UI preferences** (SQLite WAL mode).
- **Built-In Demo Mode:** Explore every feature immediately with a 26-item synthetic library—no Photos permissions required.

---

## Architecture

```text
Flutter Web / macOS Desktop (Forui System / Light / Dark)
        │  REST + Thumbnails + Video Proxy + Face Avatars (127.0.0.1:8000)
        ▼
FastAPI Backend (backend/src/backend/)
  ├── photos_adapter.py  ── Lazy osxphotos reader, native PyObjC PhotoKit streaming/auth/import/delete/stage, EXIF, Open in Photos
  ├── scoring.py         ── Anti-Regret Guardrails, Storage-ROI & screenshot auto-categorization
  ├── cache.py           ── SQLite cache (metadata, triage, undo, recipes, backup_log, person_prefs, audit)
  ├── clustering.py      ── Apple Vision feature prints, dHash bursts & duplicate video grouping
  ├── ai_analyzer.py     ── Rotation-invariant Vision expressions, OCR, mlx-vlm, Ollama, Gemini & OpenAI
  ├── indexer.py         ── Daemon-threaded background visual indexer with live progress & ETA
  ├── memories.py        ── Face-centered status crops, face avatars, collages, event packs & Then-vs-Now
  ├── video_rescue.py    ── AVFoundation storyboards, 720p H.264 proxy cache, 1080p HEVC shrink & trimmer
  ├── video_shrink.py    ── 1-Click iCloud video shrink, Before/After frame verification & safe replace pipeline
  ├── storage_rescue.py  ── Phase 17 Storage Rescue Suite (batch shrink, screen recs, Live→Still, PNG/RAW→HEIC, auto-trim, tier planner)
  ├── metadata_trust.py  ── Phase 18 Shrink History log, set-date repair, WhatsApp filename date rescue & timezone drift detector
  ├── phase15.py         ── Wrapped PNG, Cloud Backup Hub, Auto-Organize, Custom Rules, Quarantine & Mood Search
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
- **`ffmpeg`** *(optional, `brew install ffmpeg` — enables lossless `-c:a copy` audio passthrough in Video Shrink, highlight trimming, and 1080p MP4 Memories Reels; otherwise native `avconvert` is used)*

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
| `S` | **Download** original photo or video |
| `F` | Toggle **HD Original** image in viewer |
| `I` | Show / hide **Info** inspector panel |
| `Space` / `V` | Play / close **video player** (or Skip in Quick Clean) |
| `+` / `-` / `0` | Zoom in / out / reset image |
| `←` / `→` | Previous / Next item |
| `Esc` | Close active dialog |

---

## Testing

```bash
# Backend unit tests (32 tests)
cd backend
PYTHONPATH=src .venv/bin/python -m unittest discover -s tests -v

# Frontend analysis & widget tests (18 tests)
cd frontend
flutter analyze
flutter test
```

---

## Documentation
- **[docs/FEATURES.md](docs/FEATURES.md)** — Complete list of every feature and how it works (Phases 1–18)
- **[docs/API.md](docs/API.md)** — Complete REST API reference (**148 endpoints**, headers, request & response payloads)
- **[docs/FAQ.md](docs/FAQ.md)** — Common questions & answers (privacy, iOS sync, popups, Video Shrink, Storage Rescue, Metadata Trust, native PhotoKit streaming, Album Suggestions, permissions)
- **[docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)** — System design, modules, SQLite schema, and REST API catalog
- **[docs/ROADMAP.md](docs/ROADMAP.md)** — Phases 1–18 implementation history
- **[docs/DEPLOYMENT.md](docs/DEPLOYMENT.md)** — Docker, Compose, Caddy & macOS `launchd`

---

## License

Released under the [MIT License](LICENSE).

<!-- dev-mcp:start -->
## MCP Server Integration

This project exposes **165 enabled capabilities** over the **Model Context Protocol (MCP)** via [`dev-mcp-server`](https://github.com/sunilbvb/dev-mcp-server) using 3 lazy discovery tools (`search_tools`, `get_tool_schema`, `invoke_tool`).

- **Full guide, tool catalog & IDE configs:** [docs/MCP.md](docs/MCP.md)
- **Regenerate & verify:** `dev-mcp generate . --enable-all-http --lazy-tools --write-docs`
<!-- dev-mcp:end -->
