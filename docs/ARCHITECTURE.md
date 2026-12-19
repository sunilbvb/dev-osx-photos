# Architecture

`dev-osx-photos` pairs a **macOS-native Python backend (`FastAPI` + `osxphotos`)** with a **Flutter Web (`Forui`) UI**.

---

## System Overview

```text
┌────────────────────────────────────────────────────────┐
│           Flutter Web UI (Forui Light / Dark)          │
│  Dashboard • Triage Grid • Keyboard Detail • Staging   │
└───────────────────────────┬────────────────────────────┘
                            │ HTTP JSON + JPEG Thumbnails
                            ▼
┌────────────────────────────────────────────────────────┐
│               FastAPI Server (127.0.0.1:8000)          │
│                                                        │
│  app.py ──▶ scoring.py (Anti-Regret + Storage-ROI)     │
│     │                                                  │
│     ├──▶ cache.py (SQLite: metadata + triage state)    │
│     └──▶ photos_adapter.py (lazy osxphotos + sips)     │
└──────────────┬──────────────────────────┬──────────────┘
               │ Read-Only                │ Stage Album Only
               ▼                          ▼
     Photos.sqlite + Cache       Apple Photos.app (photoscript)
```

---

## Backend (`backend/src/backend/`)

| Module | Responsibility |
| :--- | :--- |
| `models.py` | Pydantic models (`PhotoItem`, `ScoreBreakdown`, `LibrarySummary`, `ScanThresholds`, request/response schemas). |
| `scoring.py` | `classify_and_score` applies Anti-Regret Guardrails and computes quality buckets + `roi_score`. |
| `cache.py` | `LibraryCache` manages SQLite storage (`backend/.cache/dev_osx_photos.db`) and preserves triage choices across rescans. |
| `photos_adapter.py` | Lazy-imports `osxphotos` and `photoscript`; extracts EXIF camera/place/Live Photo video sizes; transcodes HEIC/RAW via `sips`; triggers `Open in Photos` or PhotoKit trash deletion. |
| `trips.py` | Groups photos into trips & events using chronological continuity, Haversine GPS distance, and place shifts. |
| `nl_search.py` | Parses natural-language library queries into structured quality, location, exclusion, and OCR filters. |
| `ai_analyzer.py` | Rotation-invariant Apple Vision eye/mouth geometry & calibrated expressions, OCR, optional `mlx-vlm` (Apple Silicon), Ollama, Gemini, OpenAI, and PII gate. |
| `indexer.py` | Daemon-threaded background visual indexer with live progress, ETA, stop control, and tag coverage stats. |
| `video_rescue.py` | `AVFoundation` 6-frame storyboard generation and `avconvert` 1080p HEVC archive shrink. |
| `demo_data.py` | Generates a 26-item demo dataset with Live Photos, places, and non-camera chat downloads for offline testing. |
| `app.py` | FastAPI app factory (`create_app`) and REST routes with localhost CORS. |
| `__init__.py` / `__main__.py` | CLI entrypoint (`--audit`, `--digest [--notify]`, `--mode`). |

### API Endpoints

| Method | Path | Purpose |
| :--- | :--- | :--- |
| `GET` | `/api/health` | Health check and current `source_mode` (`unscanned`, `photos`, `demo`). |
| `GET` | `/api/summary` | Aggregate library size, recoverable bytes, Live Photo overhead, non-camera count, buckets, and tiers. |
| `POST` | `/api/scan` | Scans Apple Photos (`mode`: `auto`, `photos`, `demo`) with custom `ScanThresholds`. |
| `GET` | `/api/photos` | Filtered, sorted, paginated list (`bucket`, `quality_tier`, `media_type`, `album`, `year`, `live_only`, `non_camera_only`, `start_date`, `end_date`, `place`, `triage_status`, `search`, `sort`). |
| `GET` | `/api/trips` | Chronological and location-grouped trips and multi-day events. |
| `GET` | `/api/facets` | Returns distinct albums, recognized people (`PersonSummary`), situations/labels, places, and years. |
| `POST` | `/api/search/nl` | Natural-language search across visual tags, persons, albums, dates/ranges, situations, and OCR text. |
| `POST` | `/api/ai/ask-photos` | Evaluates any open-ended visual question (`smile photos`, `crying photos`, `dark photos`, `one eye closed`, etc.) via Vision/PIL or active VLM. |
| `POST` | `/api/ai/index-library` | Batch-indexes facial expressions, lighting/exposure, scenes, OCR text, and optional VLM captions (`ai_caption`) for instant library queries. |
| `GET` | `/api/visual-stats` | Live visual indexing coverage (`indexed_photos` / `total_photos`) and tag counts. |
| `POST` | `/api/ai/index-job/start` | Starts a background daemon visual indexing job over local thumbnails. |
| `GET` | `/api/ai/index-job/status` | Live progress, ETA, errors, and updated `visual_stats` for the indexing job. |
| `POST` | `/api/ai/index-job/stop` | Signals the active background visual indexing job to stop gracefully. |
| `GET` / `POST` | `/api/recipes` | Lists seeded/saved smart cleanup recipes or creates a new saved NL query recipe. |
| `DELETE` | `/api/recipes/{recipe_id}` | Deletes a saved smart cleanup recipe. |
| `GET` | `/api/photos/{uuid}/twins` | Returns closest same-window twin photos and computes `recommended_keep_uuid`. |
| `GET` | `/api/audit-log` | Deletion batch history and cumulative reclaimed bytes. |
| `GET` | `/api/audit-log/export` | Streams the deletion audit log as downloadable CSV. |
| `GET` | `/api/photos/{uuid}/thumbnail` | Returns a 480px JPEG thumbnail from local derivatives, `sips` transcode, or iCloud/demo placeholder. |
| `POST` | `/api/triage` | Sets `pending`, `keep`, `trash`, or `protect` for one or more UUIDs. |
| `POST` | `/api/stage` | Stages trash-marked (or explicit) UUIDs into an Apple Photos album. |
| `POST` | `/api/delete` | Moves selected or trash-marked items to Photos `Recently Deleted` and logs to `deletion_audit`. |

---

## Frontend (`frontend/lib/`)

| Module | Responsibility |
| :--- | :--- |
| `main.dart` | Unified `MaterialApp` + `FTheme` (`FTheme.neutral.light.desktop` / `FTheme.neutral.dark.desktop`) + `toApproximateMaterialTheme()` + `FToaster`. |
| `models/photo_models.dart` | Immutable Dart models and size/date/bucket formatters. |
| `services/http_transport*.dart` | Conditional transport using `dart:js_interop` `fetch()` on Web and a VM stub so `flutter test` runs cleanly. |
| `services/api_client.dart` | Typed REST client targeting `API_BASE` (default `http://127.0.0.1:8000`). |
| `pages/dashboard_page.dart` | `FScaffold` + `FSidebar` + `FHeader` workspace, KPI cards, search/sort bar, and responsive photo grid. |
| `widgets/photo_card.dart` | Card view with status badge, file size, Apple `overall` score, top reason, and quick triage actions. |
| `widgets/photo_detail_dialog.dart` | Large preview + full `ScoreBreakdown` + keyboard triage (`K`, `D`, `P`, `←`, `→`, `Esc`). |
| `widgets/stage_album_dialog.dart` | Safe album-staging confirmation modal. |
| `widgets/thresholds_dialog.dart` | Interactive sliders and switches for tuning `ScanThresholds`. |

---

## Planned 3-Tier Hybrid AI Pipeline (Phases 2–4)

1. **Tier 0 (Implemented):** `osxphotos` SQLite metadata (`photo.score.*`, `labels`, `persons`, `albums`, `original_filesize`).
2. **Tier 1 (Local AI on Apple Silicon):** Apple Vision (`VNGenerateImageFeaturePrintRequest`, `VNRecognizeTextRequest`) and `mlx-vlm` / Ollama over cached thumbnails for near-duplicate clustering, receipt/document OCR, and blink/blur checks.
3. **Tier 2 (Opt-In Frontier VLMs):** Send stitched 3×3 thumbnail contact sheets for "Best-of-N" burst tie-breaking and `ffmpeg` keyframe strips for large video triage—behind a local PII/face privacy filter.
