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
| `cache.py` | SQLite **WAL** storage (`dev_osx_photos.db`, `busy_timeout=10000`): `photos`, `clusters`, `deletion_audit`, `recipes`, `app_settings`, `triage_history`, `backup_log`, `upload_log`, `person_prefs`, `smart_albums`, `user_notes`, `person_birthdays`, `dismissed_album_suggestions`. |
| `photos_adapter.py` | Lazy `osxphotos` reader, native PyObjC PhotoKit (`ensure_photokit_authorized` + `PHAssetResourceManager` streaming to disk with live progress, atomic `.part` writes, 30-min timeout, and real error propagation — avoiding `osxphotos.photokit`/`photoscript` crashes), EXIF read/stamp, `sips` transcoding, non-destructive `adjust_photo_copy`, privacy-stripped `render_privacy_share_jpeg`, import/delete/stage, native Finder pickers, `osascript` spotlight Open-in-Photos, `.photoslibrary` discovery. |
| `ai_analyzer.py` | Rotation-invariant Apple Vision eye/mouth geometry & expressions, OCR, `mlx-vlm`, Ollama, Gemini, OpenAI, PII gate. |
| `indexer.py` | Daemon-threaded background visual indexer with live progress, ETA, stop control, and tag counts. |
| `clustering.py` | Apple Vision feature-print & dHash photo clustering plus duplicate video detection. |
| `memories.py` | Face-centered status crops (`9:16`/`1:1`/`4:5`), face avatar crops, collages, event packs, and `Then vs Now`. |
| `video_rescue.py` | `AVFoundation` 6-frame storyboards (with full-frame iCloud poster fallback), 720p H.264 MP4 proxy cache, 1080p HEVC shrink, and `ffmpeg` clip trimmer. |
| `video_shrink.py` | 1-Click Smart Video Shrink & Replace pipeline: live-progress iCloud download via `PHAssetResourceManager`, `ffmpeg` H.265 (`-c:a copy`) or Apple Silicon `avconvert` HEVC compression, optional `verify_before_replace` Before/After frame & spec comparison, `< 95%` zero-regret guard, metadata/album preservation, and safe replacement into *Recently Deleted*. |
| `storage_rescue.py` | Phase 17 Storage Rescue Suite: `BatchShrinkManager` sequential queue, old screen recordings detector, Live Photo → Still safe replace, heavy PNG/RAW → HEIC converter (`sips`), dead intro/outro frame detector & trimmer, and iCloud Tier Rescue Planner. |
| `metadata_trust.py` | Phase 18 Metadata Trust: `shrink_history` SQLite log, single-asset `set-date` / copy-metadata repair via PhotoKit, WhatsApp/filename date rescue, and timezone drift detector/shifter. |
| `phase15.py` | Year Wrapped PNG, Cloud Backup Hub & Drift Detector, Auto-Organize Plan, Custom Rules Builder, Receipt Expense Extractor, Family Photo Pack, 14-Day Quarantine, Exact Duplicates, Heavy Live Photos, Mood Search, Memories MP4 Reel, Ask One Photo, and Screenshot Redaction. |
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
| `GET` / `POST` | `/api/settings` | Persistent `skip_delete_confirm`, `view_mode`, `default_sort`, and `show_info_panel`. |
| `GET` / `POST` / `DELETE` | `/api/smart-albums` (`/{album_id}`) | Saved custom filter presets pinned to sidebar. |
| `GET` | `/api/easy-wins` | 0–100 Library Health Score & plain-English next-step cards. |
| `GET` | `/api/trash/review` | Staged trash items, safety warnings, and live Space Impact. |
| `POST` | `/api/delete/impact` | What-If space freed & iCloud tier shift simulation. |
| `GET` | `/api/places/map` | Clustered GPS pins for the interactive World Map. |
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
| `GET` / `POST` | `/api/photos/{uuid}/shrink-estimate`, `shrink-replace`, `shrink-status`, `shrink-confirm-replace`, `shrink-discard`, `shrink-compare`, `shrink-compare-frame` | 1-Click Video Shrink estimate, async download→compress→replace job, live progress, and Before/After frame verification. |
| `GET` / `POST` | `/api/shrink/history`, `/api/photos/{uuid}/set-date`, `/api/metadata/whatsapp-date-candidates`, `/api/metadata/fix-dates-batch`, `/api/metadata/timezone-drift`, `/api/metadata/shift-timezone` | Phase 18 Shrink History log, 1-click date/metadata repair, WhatsApp filename date rescue, and timezone drift shifter. |
| `POST` | `/api/photos/{uuid}/export-still` | Safe Live Photo still frame export. |
| `POST` | `/api/photos/{uuid}/adjust` | Non-destructive rotate / auto-enhance / straighten saved to a JPEG copy. |
| `GET` / `POST` | `/api/photos/{uuid}/frame` / `grab-frame` | Video frame preview & high-res JPEG still extractor. |
| `POST` | `/api/photos/{uuid}/note` | Save/clear searchable personal memory note (`user_notes` survives re-scans). |
| `GET` | `/api/photos/{uuid}/download` / `share-clean` | Original download or privacy-safe JPEG (EXIF/GPS stripped). |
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
| `GET` | `/api/albums/suggestions` | Situation-aware Album Suggestions (trips, event days, people, themes, favorites, docs). |
| `POST` | `/api/albums/suggestions/create` / `dismiss` / `reset-dismissed` | Explicit user-approved PhotoKit album creation, persistent dismiss, and restore. |
| `GET` / `POST` / `DELETE` | `/api/people/birthdays` / `birthday` (`/{name}`) | Upcoming birthdays reminder list tied to Best Moments. |
| `GET` / `POST` | `/api/vault/docs` / `/api/vault/backup` | Protected sensitive docs review & backup. |
| `POST` | `/api/backup/plan` / `/api/backup/run` / `/api/export/zip` | Incremental `YYYY/MM/` backup & album/person ZIP export. |
| `GET` / `POST` | `/api/cache/stats` / `/api/cache/clear` | Inspect & reclaim local `.cache/` storage. |

---

## Frontend Views (`frontend/lib/`)

| Module | Responsibility |
| :--- | :--- |
| `dashboard_page.dart` | Main `FScaffold` shell, responsive mobile drawer (`< 920px`), sidebar navigation (`Easy Wins`, `Quick Clean`, `Album Suggestions`, `MEDIA TYPES`, `UTILITIES`, `SMART ALBUMS`), compact accent KPIs, collapsible `More Tools`, shimmer loading, `Shift+Click` bulk bar, Task Tray, and global shortcuts (`⌘K`, `Z`, `?`). |
| `easy_wins_view.dart` / `quick_clean_view.dart` | 0–100 Library Health hub, Upcoming Birthdays, and distraction-free card-by-card Quick Clean Deck. |
| `album_suggestions_view.dart` | Mosaic suggestion cards, category filters, **Not Now / Restore**, and rename/cherry-pick **Confirm Create Album** modal. |
| `world_map_view.dart` / `skeleton_grid.dart` | Interactive GPS pin map and animated shimmer skeleton photo grid. |
| `trash_review_dialog.dart` / `slideshow_dialog.dart` / `multi_compare_dialog.dart` / `video_frame_dialog.dart` | Pre-delete review sheet, Ken Burns slideshow, 2–4 split compare with sync zoom, and video frame scrubber. |
| `photo_detail_dialog.dart` | Cursor/center-anchored zoom, horizontal filmstrip, `I` info toggle, clickable album/person chips, Memory Notes, Clean Share (No GPS), Rotate/Enhance, Grab Frame, video proxy playback, twins, status crop, still export, keyboard triage (`K`/`D`/`P`/`O`/`S`/`F`/`I`/`Space`). |
| `best_moments_view.dart` | `#1 Top Pick` spotlight, ranked grid, live people filtering, `Photos + Videos` toggle, `Then vs Now`, Event Pack export. |
| `people_faces_view.dart` | Circular face avatars, `Visible`/`Hidden` tabs, `Hide`/`Perm.`/`Unhide`, and **iOS Sync Checklist**. |
| `upload_photos_view.dart` | Folder scan, duplicate summary strip, bulk/per-file `Skip`/`Copy`/`Replace`, target album, auto-trash local source. |
| `discover_backup_view.dart` | Storage forecast, On This Day throwbacks, Places explorer, Incremental SSD Backup, Protected Vault. |
| `studio_view.dart` | Together With, Memory Storyteller, Auto-Organize Inbox, Delete Readiness, Local Cache Manager. |
| `analytics_goal_view.dart` | Visual Indexer card, Disk Usage Breakdown, Cleanup Rules Dry-Run, Screenshot Categories, Recipes, Goal Mode, Timeline, Trips, Audit Log. |
| `clusters_view.dart` | Duplicate photo & video cluster cards with AI Pick & Trash Extras. |
| `command_palette_dialog.dart` / `shortcuts_dialog.dart` | `⌘K` quick launcher & `?` cheat sheet. |
| `video_shrink_dialog.dart` | 1-Click Smart Video Shrink & Replace dialog with 3 presets, optional Before vs After frame/spec verification scrubber, auto-trim dead intro/outro detector, live iCloud download/compression progress, and safe replace toggle. |
| `storage_rescue_view.dart` | Phase 17 1-Click Storage Rescue Suite (iCloud Tier Rescue planner, Batch Shrink Videos queue, Old Screen Recordings downgrade, Live → Still, PNG/RAW → HEIC). |
| `power_hub_view.dart` | Phase 15 Power Hub (Year Wrapped PNG, Cloud Backup, Auto-Organize, Custom Rules, Receipt Expenses, Quarantine, Exact Duplicates, Heavy Live Photos, Mood Search, Reels). |
