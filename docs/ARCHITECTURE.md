# Architecture

`dev-osx-photos` pairs a **macOS-native Python backend (`FastAPI` + `osxphotos`)** with a **Flutter Web / macOS Desktop (`Forui`) UI**.

---

## System Overview

```text
┌────────────────────────────────────────────────────────┐
│     Flutter Web / macOS Desktop (Forui Light / Dark)   │
│ Triage • Best Moments • People & Faces • Upload • Hub  │
└───────────────────────────┬────────────────────────────┘
                            │ HTTP JSON + Thumbnails + Proxies + Avatars
                            ▼
┌────────────────────────────────────────────────────────┐
│               FastAPI Server (127.0.0.1:8000)          │
│                                                        │
│  app.py ──▶ scoring.py (Anti-Regret + ROI + Categories)│
│     ├──▶ cache.py (SQLite: state, undo, prefs, backup) │
│     ├──▶ indexer.py (background Vision indexing)       │
│     ├──▶ memories.py (crops, avatars, collages, packs) │
│     ├──▶ video_rescue.py (storyboards, 720p proxy)     │
│     └──▶ photos_adapter.py (lazy osxphotos + PhotoKit) │
└──────────────┬──────────────────────────┬──────────────┘
               │ Read-Only                │ PhotoKit Only
               ▼                          ▼
     Photos.sqlite + .cache/       Apple Photos.app / iCloud
```

---

## Backend Modules (`backend/src/backend/`)

| Module | Responsibility |
| :--- | :--- |
| `models.py` | Pydantic schemas for all API requests/responses (`PhotoItem`, `BestPhotoPick`, `PersonProfile`, `UploadCandidate`, `StorageForecastResponse`, etc.). |
| `scoring.py` | `classify_and_score` (Anti-Regret Guardrails, ROI, tiers) and `classify_screenshot_category`. |
| `cache.py` | SQLite storage (`dev_osx_photos.db`): `photos`, `clusters`, `deletion_audit`, `recipes`, `app_settings`, `triage_history`, `backup_log`, `person_prefs`. |
| `photos_adapter.py` | Lazy `osxphotos` reader, EXIF read/stamp, `sips` transcoding, PhotoKit import/delete/stage, `osascript` spotlight Open-in-Photos, `.photoslibrary` discovery. |
| `ai_analyzer.py` | Rotation-invariant Apple Vision eye/mouth geometry & expressions, OCR, `mlx-vlm`, Ollama, Gemini, OpenAI, PII gate. |
| `indexer.py` | Daemon-threaded background visual indexer with live progress, ETA, stop control, and tag counts. |
| `clustering.py` | Apple Vision feature-print & dHash photo clustering plus duplicate video detection. |
| `memories.py` | Face-centered status crops (`9:16`/`1:1`/`4:5`), face avatar crops, collages, event packs, and `Then vs Now`. |
| `video_rescue.py` | `AVFoundation` 6-frame storyboards (with full-frame iCloud poster fallback), 720p H.264 MP4 proxy cache, 1080p HEVC shrink, and `ffmpeg` clip trimmer. |
| `trips.py` | Chronological + GPS/place trip clustering. |
| `nl_search.py` | Natural-language query parser over expressions, lighting, people, albums, dates, situations, and OCR text. |
| `demo_data.py` | 26-item synthetic library for permission-free offline testing. |
| `app.py` | FastAPI factory (`create_app`), REST routes, and static SPA mounting for `frontend/build/web`. |

---

## REST API Catalog

### Core Library & Triage
| Method | Path | Purpose |
| :--- | :--- | :--- |
| `GET` | `/api/health` | Server health, `source_mode`, and `web_ui` status. |
| `GET` | `/api/summary` | Aggregate sizes, recoverable bytes, buckets, tiers, Live Photo & No-EXIF stats. |
| `POST` | `/api/scan` | Scans Apple Photos (`auto`, `photos`, `demo`) with custom `ScanThresholds`. |
| `GET` | `/api/libraries` | Lists discovered `.photoslibrary` bundles in `~/Pictures/`. |
| `GET` | `/api/photos` | Filtered, sorted, paginated library query. |
| `GET` | `/api/albums` / `/api/facets` / `/api/trips` | Albums, people/situation/place facets, and trip clusters. |
| `POST` | `/api/triage` / `/api/triage/undo` | Update triage status and undo the most recent triage batch. |
| `POST` | `/api/stage` / `/api/delete` | Stage to review album or delete to Photos *Recently Deleted* via PhotoKit. |
| `POST` | `/api/delete/readiness` | 0–100 deletion batch safety score & guardrail warnings. |
| `GET` / `POST` | `/api/settings` | Persistent `skip_delete_confirm` preference. |
| `GET` | `/api/audit-log` / `/api/audit-log/export` | Deletion history and CSV download. |

### Media, Zoom, Video & Twins
| Method | Path | Purpose |
| :--- | :--- | :--- |
| `GET` | `/api/photos/{uuid}/thumbnail` | Cached 480px JPEG thumbnail. |
| `GET` | `/api/photos/{uuid}/full` | Full preview or original JPEG. |
| `POST` | `/api/photos/{uuid}/open` | Bounded 5s `osascript` spotlight in Photos.app (with Finder fallback). |
| `GET` | `/api/photos/{uuid}/storyboard` | 6-frame storyboard or full-frame centered iCloud poster. |
| `GET` | `/api/photos/{uuid}/video` / `/api/photos/{uuid}/video-proxy` | Original video stream or cached 720p H.264 MP4 proxy. |
| `POST` | `/api/photos/{uuid}/rescue` / `/api/photos/{uuid}/trim` | Archive/compress 1080p HEVC or trim 1–60s highlight clip. |
| `POST` | `/api/photos/{uuid}/export-still` | Safe Live Photo still frame export. |
| `GET` | `/api/photos/{uuid}/twins` | Same-window twin photos + `recommended_keep_uuid`. |
| `GET` | `/api/photos/{uuid}/status-crop` | Face-centered `9:16` / `1:1` / `4:5` JPEG crop. |

### Visual AI, Search, Recipes & Clusters
| Method | Path | Purpose |
| :--- | :--- | :--- |
| `POST` | `/api/search/nl` / `/api/ai/ask-photos` | Natural-language and live visual concept search. |
| `GET` | `/api/visual-stats` | Live visual indexing coverage & tag counts. |
| `POST` | `/api/ai/index-job/start` / `stop`, `GET` `status` | Background visual indexer lifecycle. |
| `GET` / `POST` / `DELETE` | `/api/recipes` (`/{recipe_id}`) | Saved smart cleanup recipes. |
| `GET` / `POST` | `/api/clusters` / `/api/clusters/build` | Photo similarity & burst clustering. |
| `GET` | `/api/videos/duplicates` | Duplicate video detection. |
| `POST` | `/api/photos/super-winner` | Best-of-N winner selector with explanation. |

### Best Moments, People & Faces, Upload, Backup & Studio
| Method | Path | Purpose |
| :--- | :--- | :--- |
| `GET` | `/api/people/best` / `/api/people/then-now` | Status-ready person ranking & multi-year comparison. |
| `GET` | `/api/people/together` | Shared photos for 2+ people + yearly timeline. |
| `GET` | `/api/people/gallery` / `/api/people/face/{uuid}` | People gallery & cached cropped face avatars. |
| `POST` | `/api/people/visibility` / `/api/people/alias` / `/api/people/ios-sync` | Hide/permanent-hide, alias, and iOS checklist sync tracking. |
| `POST` | `/api/memories/collage` / `event-pack` / `story` | Collages, local folder event packs, and chronological recaps. |
| `GET` | `/api/memories/on-this-day` / `/api/places/summary` | Throwbacks and place aggregations. |
| `POST` | `/api/upload/check` / `commit` / `exif-check` / `exif-fix` | Duplicate-checked iCloud import via PhotoKit + EXIF date tools. |
| `GET` | `/api/analytics/storage-breakdown` / `forecast` | Disk breakdown & monthly iCloud tier forecast. |
| `GET` | `/api/cleanup/rules/dry-run` / `/api/screenshots/categories` | Automated cleanup rules & screenshot categories. |
| `GET` | `/api/albums/suggestions` | Auto-Organize Inbox suggestions for un-albumed items. |
| `GET` / `POST` | `/api/vault/docs` / `/api/vault/backup` | Protected sensitive docs review & backup. |
| `POST` | `/api/backup/plan` / `/api/backup/run` / `/api/export/zip` | Incremental `YYYY/MM/` backup & album/person ZIP export. |
| `GET` / `POST` | `/api/cache/stats` / `/api/cache/clear` | Inspect & reclaim local `.cache/` storage. |

---

## Frontend Views (`frontend/lib/`)

| Module | Responsibility |
| :--- | :--- |
| `dashboard_page.dart` | Main `FScaffold` shell, sidebar navigation, header tools (`⌘K`, Undo, `?`, Quick Delete pill), photo grid, and modals. |
| `photo_detail_dialog.dart` | Cursor/center-anchored zoom, video proxy playback, storyboard toggle, twins, status crop, still export, keyboard triage. |
| `best_moments_view.dart` | `#1 Top Pick` spotlight, ranked grid, live people filtering, `Photos + Videos` toggle, `Then vs Now`, Event Pack export. |
| `people_faces_view.dart` | Circular face avatars, `Visible`/`Hidden` tabs, `Hide`/`Perm.`/`Unhide`, and **iOS Sync Checklist**. |
| `upload_photos_view.dart` | Folder scan, duplicate summary strip, bulk/per-file `Skip`/`Copy`/`Replace`, target album, auto-trash local source. |
| `discover_backup_view.dart` | Storage forecast, On This Day throwbacks, Places explorer, Incremental SSD Backup, Protected Vault. |
| `studio_view.dart` | Together With, Memory Storyteller, Auto-Organize Inbox, Delete Readiness, Local Cache Manager. |
| `analytics_goal_view.dart` | Visual Indexer card, Disk Usage Breakdown, Cleanup Rules Dry-Run, Screenshot Categories, Recipes, Goal Mode, Timeline, Trips, Audit Log. |
| `clusters_view.dart` | Duplicate photo & video cluster cards with AI Pick & Trash Extras. |
| `command_palette_dialog.dart` / `shortcuts_dialog.dart` | `⌘K` quick launcher & `?` cheat sheet. |
