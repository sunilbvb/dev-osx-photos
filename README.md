# dev-osx-photos

**AI-assisted Apple Photos & iCloud storage triage suite** built with **FastAPI + [`osxphotos`](https://github.com/RhetTbull/osxphotos)** and **Flutter Web / macOS Desktop + [`Forui`](https://forui.dev/)**.

`dev-osx-photos` surfaces Apple's hidden on-device ML quality scores (`overall`, `failure`, `noise`, `low_light`, `curation`, `behavioral`), ranks cleanup candidates by **recoverable storage ROI**, clusters near-duplicates on Apple Silicon, reads notes/receipts via Apple Vision OCR, and lets you safely stage or delete approved clutter—never mutating `Photos.sqlite`.

---

## Key Features

- **Read-Only `osxphotos` Scanner:** Reads Apple Photos metadata, faces, albums, labels, GPS places, Live Photo video pairs, EXIF camera tags, and ML scores without mutating `Photos.sqlite` or forcing bulk iCloud downloads under *Optimize Mac Storage*.
- **Storage-ROI & Quality Tier Ranking:** Classifies candidates into `large_video`, `blurry`, `screenshot`, `downloaded_junk` (`No EXIF` chat/web forwards), `burst_extra`, and `keeper` alongside `best` / `average` / `bad` / `worst` quality tiers.
- **Anti-Regret Guardrails:** Automatically protects Favorites, recognized faces, curated albums, high-engagement shots, and OCR-detected receipts/IDs.
- **Existing Album & Media-Type Browsing:** Inspect any existing Apple Photos album with per-tier counts (`Worst`, `Bad`, `Average`, `Best`) plus instant `Photos Only`, `Videos Only`, `Live`, and `No EXIF` filters.
- **Near-Duplicate & Burst Clustering:** Apple Vision (`VNGenerateImageFeaturePrintRequest`) & perceptual dHash clustering picks the sharpest winner and stages extras in one click.
- **Live Photo Storage Analyzer:** Measures paired `.MOV` byte overhead across all Live Photos so you can spot Live Photo bloat immediately.
- **Trip & Event Mode:** Groups photos chronologically and geographically (`GET /api/trips`) so you can clean up individual trips in context.
- **Natural-Language & "Ask Anything" Visual Search (`Ask Library` + `Visual Scan` + `Index Visual Tags`):** Query photos directly by **people** (`"Maya"`), **albums** (`"Goa Trip album"`), **specific dates or ranges** (`"2025-01-14"`, `"Jan 2025"`, `"last 30 days"`), **situations** (`"food & dinner"`, `"concert"`, `"beach"`), **expressions** (`"smile photos"`, `"crying photos"`, `"one eye closed"`, `"eyes closed"`, `"looking away"`), and **lighting/defects** (`"dark photos"`, `"overexposed"`, `"tilted horizon"`). Fast local luminance/exposure metrics, Apple Vision (`VNDetectFaceLandmarksRequest`, `VNDetectFaceExpressionsRequest`, `VNDetectFaceCaptureQualityRequest`, `VNDetectHorizonRequest`, `VNClassifyImageRequest`), and active VLMs (`Ollama` / `mlx-vlm` / `Gemini` / `OpenAI`) index expressions, tags, and captions (`ai_caption`) so searching any concept or finding ugly shots takes seconds.
- **Local & Opt-In Frontier AI:**
  - **Tier 1 (Offline on Mac):** Apple Vision OCR (`VNRecognizeTextRequest`), **Ollama**, or optional in-process **`mlx-vlm`** on Apple Silicon.
  - **Tier 2 (Opt-In Cloud):** **Gemini** & **OpenAI** with 3x3 contact-sheet "Best-of-N" cluster tie-breaking behind a local PII/face privacy gate.
- **Video Rescue Tools:** 6-frame `AVFoundation` storyboard previews + 1080p HEVC archive compression via `avconvert`.
- **Background Visual Indexer & Live Tag Coverage:** Index cached thumbnails in the background (`Index 100` / `Index 500` / `Index All Cached`) with live progress, ETA, and clickable tag counts (`Smile`, `Crying`, `1 Eye Closed`, `Eyes Closed`, `Dark`, `Group`). Rotation-invariant eye/mouth geometry and calibrated Apple Vision expression parsing ensure accurate detection on tilted and portrait faces.
- **Smart Cleanup Recipes:** Seeded and custom one-click saved NL cleanup queries (`POST /api/recipes`, `Save Recipe` from Smart Search).
- **Side-by-Side Twin Compare:** From any photo detail modal, click **Compare Twins** to compare same-moment shots with a `Recommended Keep` badge and 1-click Keep / Trash / Delete actions.
- **Safe Stage, Direct Delete & Audit Log (with CSV Export):** Stage `Trash` items to an Apple Photos review album, move selected items directly to Apple Photos **Recently Deleted** via PhotoKit, inspect history or export CSV (`/api/audit-log/export`), and receive optional weekly CLI/Notification Center digests (`--digest --notify`).
- **Built-In Demo Mode:** Explore the complete UI and workflow immediately with a 26-item synthetic library—no Photos permissions required.

---

## Architecture

```text
Flutter Web / macOS Desktop (Forui System / Light / Dark)
        │  REST + Thumbnails + Video Stream (127.0.0.1:8000)
        ▼
FastAPI Backend (backend/src/backend/)
  ├── photos_adapter.py  ── Lazy osxphotos reader, sips transcode & PhotoKit actions
  ├── scoring.py         ── Anti-Regret Guardrails, downloaded_junk & Storage-ROI
  ├── cache.py           ── SQLite cache (triage, AI/OCR, clusters & deletion_audit)
  ├── clustering.py      ── Apple Vision feature prints & dHash burst grouping
  ├── ai_analyzer.py     ── Apple Vision OCR, mlx-vlm, Ollama, Gemini & OpenAI
  ├── video_rescue.py    ── AVFoundation storyboards & avconvert 1080p HEVC shrink
  ├── trips.py           ── Chronological & GPS/place trip clustering
  └── nl_search.py       ── Natural-language filter & relevance parser
```

See [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md), [docs/DEPLOYMENT.md](docs/DEPLOYMENT.md), and [docs/ROADMAP.md](docs/ROADMAP.md) for deep dives.

---

## Prerequisites

- **macOS** (required for `osxphotos`, Apple Vision, `AVFoundation`, `sips`, `avconvert`, and PhotoKit integration)
- **Python 3.12+** managed by [`uv`](https://docs.astral.sh/uv/)
- **Flutter SDK 3.50+** (Web / macOS enabled) + **Google Chrome**
- **Full Disk Access** *(only needed when scanning your live Apple Photos library)*:
  Enable your Terminal app under **System Settings → Privacy & Security → Full Disk Access** so `osxphotos` can read `~/Pictures/Photos Library.photoslibrary/database/Photos.sqlite`. *(Demo Mode works without this.)*

---

## Quick Start

### Option 1 — One-Click Mac Launchers
- **Web App (Browser):** Double-click **`Start dev-osx-photos.command`** in the repository root.
- **Native macOS Desktop App:** Double-click **`Start Desktop App.command`**.
- **Stop:** Double-click **`Stop dev-osx-photos.command`**.

### Option 2 — Unified Process Manager (`scripts/dev_osx_photos.sh` or `Makefile`)
```bash
./scripts/dev_osx_photos.sh build        # or: make build (compile Flutter Web bundle)
./scripts/dev_osx_photos.sh start        # or: make start (unified Web UI at 127.0.0.1:8000)
./scripts/dev_osx_photos.sh desktop      # or: make desktop (Native macOS App)
./scripts/dev_osx_photos.sh dev          # or: make dev (hot-reload Flutter + FastAPI)
./scripts/dev_osx_photos.sh status       # or: make status
./scripts/dev_osx_photos.sh logs         # or: make logs
./scripts/dev_osx_photos.sh restart      # or: make restart
./scripts/dev_osx_photos.sh stop         # or: make stop
```

### Option 3 — CLI Audits & Weekly Digest
```bash
cd backend
PYTHONPATH=src .venv/bin/python -m backend --audit --mode auto
PYTHONPATH=src .venv/bin/python -m backend --digest --mode auto --notify
```

---

## Keyboard Shortcuts (Detail Modal)

| Key | Action |
| :--- | :--- |
| `K` | Mark **Keep** and advance |
| `D` | Mark **Trash** and advance |
| `P` | Mark **Protect** and advance |
| `O` | Open item directly in **Photos.app** |
| `+` / `-` / `0` | Zoom in / out / reset image |
| `←` / `→` | Previous / Next item |
| `Esc` | Close dialog |

---

## Project Layout

```text
dev-osx-photos/
├── backend/                 # Python 3.12+ FastAPI + osxphotos + Vision/AVFoundation service
│   ├── src/backend/         # API routes, scoring, cache, clustering, trips, NL search, AI
│   ├── tests/               # Unit tests
│   └── pyproject.toml
├── frontend/                # Flutter Web / macOS Desktop + Forui UI client
│   ├── lib/                 # Models, REST client, dashboard, detail viewer & analytics views
│   ├── test/                # Widget tests
│   └── pubspec.yaml
├── deploy/                  # Docker, Compose, Caddy reverse proxy & macOS launchd plists
├── docs/                    # Architecture, deployment, and roadmap guides
├── scripts/                 # Unified dev_osx_photos.sh lifecycle manager
├── .github/                 # Issue and PR templates
├── LICENSE                  # MIT License
├── CONTRIBUTING.md          # Branch workflow, safety rules & coding conventions
├── SECURITY.md              # Privacy guarantees & vulnerability reporting
└── CODE_OF_CONDUCT.md
```

---

## Testing

```bash
# Backend tests
cd backend
PYTHONPATH=src .venv/bin/python -m unittest discover -s tests -v

# Frontend analysis & widget tests
cd frontend
flutter analyze
flutter test
```

---

## Contributing

Contributions are welcome! Please read [CONTRIBUTING.md](CONTRIBUTING.md) before opening a pull request.

## License

Released under the [MIT License](LICENSE).
