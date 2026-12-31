# REST API Reference (`docs/API.md`)

Complete reference for all **148 REST endpoints** exposed by the **dev-osx-photos** FastAPI backend (`backend/src/backend/app.py`), covering Phases 1–18.

- **Base URL:** `http://127.0.0.1:8000` (same-origin `/api/...` when built web UI is served by FastAPI)
- **Interactive OpenAPI / Swagger UI:** `http://127.0.0.1:8000/docs`
- **ReDoc:** `http://127.0.0.1:8000/redoc`

---

## Global Headers & Conventions

### Standard Request Headers
| Header | When Required | Value |
| :--- | :--- | :--- |
| `Content-Type` | All `POST` / `PUT` / `PATCH` requests with a body | `application/json` |
| `Accept` | Optional | `application/json`, `image/jpeg`, `video/mp4`, `text/csv`, `application/zip` |
| `Range` | Optional (video streaming) | `bytes=0-1048575` (`206 Partial Content` supported by `FileResponse`) |

### Standard Response Headers
| Header | Description |
| :--- | :--- |
| `Content-Type` | `application/json`, `image/jpeg`, `video/mp4`, `video/quicktime`, `text/csv; charset=utf-8`, or `application/zip` |
| `Cache-Control` | `public, max-age=1800` / `3600` / `86400` on generated images, crops, storyboards, and face avatars |
| `Content-Disposition` | `attachment; filename="..."` on CSV audit export and ZIP bundle downloads |
| `X-Video-Proxy` | `"1"` when served from cached 720p H.264 MP4 proxy, `"0"` when original file |
| `X-Face-Centered` | `"1"` when Apple Vision centered the crop on a detected face, `"0"` when center fallback |
| `Access-Control-Allow-Origin` | Localhost CORS enabled for Flutter debug/web dev |

### Standard Error Format
HTTP `400`, `403`, `404`, `500`, `502`:
```json
{
  "detail": "Human-readable error message"
}
```

---

## 1. Health, Library, Scan & Settings

### `GET /api/health`
Returns server health, active scan mode, and whether the built Flutter Web UI is mounted.
- **Response (`200 OK`):**
```json
{
  "status": "ok",
  "source_mode": "photos",
  "web_ui": true
}
```

### `GET /api/summary`
Returns aggregate counts, sizes, buckets, quality tiers, Live Photo overhead, and non-camera count.
- **Response (`200 OK`):**
```json
{
  "source_mode": "photos",
  "library_path": "/Users/you/Pictures/Photos Library.photoslibrary",
  "last_scanned_at": "2026-12-26T00:00:00+00:00",
  "total_items": 19441,
  "total_bytes": 179481330260,
  "recoverable_bytes": 22814000000,
  "staged_trash_count": 33,
  "staged_trash_bytes": 142900000,
  "kept_count": 12,
  "protected_count": 15899,
  "pending_cleanup_count": 327,
  "live_photo_count": 1820,
  "live_video_bytes": 4200000000,
  "non_camera_count": 412,
  "buckets": [{ "bucket": "large_video", "label": "Large Videos", "count": 48, "total_bytes": 14000000000 }],
  "tiers": [{ "tier": "worst", "label": "Worst", "count": 120, "total_bytes": 900000000 }]
}
```

### `GET /api/albums`
Lists all Apple Photos albums with per-tier counts (`best`, `average`, `bad`, `worst`, `unscored`).
- **Response (`200 OK`):** `{ "albums": [{ "name": "Goa Trip", "total_count": 42, "total_bytes": 800000000, "best_count": 12, "average_count": 20, "bad_count": 6, "worst_count": 4, "unscored_count": 0 }] }`

### `GET /api/facets`
Returns distinct albums, recognized people (`PersonSummary`), situations/labels, places, and years.
- **Response (`200 OK`):** `{ "albums": [], "persons": [{ "name": "Maya", "total_count": 42, "total_bytes": 90000000, "worst_count": 2, "bad_count": 4 }], "situations": [], "places": [], "years": ["2026", "2025"] }`

### `GET /api/libraries`
Discovers `.photoslibrary` bundles in `~/Pictures/`.
- **Response (`200 OK`):** `{ "libraries": [{ "name": "Photos Library.photoslibrary", "path": "/Users/you/Pictures/Photos Library.photoslibrary", "is_default": true }] }`

### `POST /api/scan`
Scans Apple Photos (or loads the 26-item synthetic Demo Mode library).
- **Headers:** `Content-Type: application/json`
- **Request:**
```json
{
  "mode": "auto",
  "thresholds": {
    "overall_threshold": 0.25,
    "failure_threshold": -0.4,
    "min_video_mb": 100,
    "protect_people": true,
    "protect_albums": true
  }
}
```
- **Response (`200 OK`):** `{ "summary": { "...LibrarySummary..." }, "warning": null }`

### `GET /api/settings`
Reads persistent app settings stored in SQLite (`app_settings`).
- **Response (`200 OK`):** `{ "skip_delete_confirm": false }`

### `POST /api/settings`
Updates persistent app settings.
- **Headers:** `Content-Type: application/json`
- **Request:** `{ "skip_delete_confirm": true }`
- **Response (`200 OK`):** `{ "skip_delete_confirm": true }`

---

## 2. Photos, Media Streaming, Zoom, Crops & Video Tools

### `GET /api/photos`
Paginated, filtered, and sorted library query.
- **Query Params:** `bucket` (`all|candidates|large_video|blurry|screenshot|downloaded_junk|burst_extra|keeper`), `quality_tier` (`all|best|average|bad|worst|unscored`), `media_type` (`all|photo|video`), `album`, `person`, `year`, `live_only` (`bool`), `non_camera_only` (`bool`), `start_date` (`YYYY-MM-DD`), `end_date` (`YYYY-MM-DD`), `place`, `triage_status` (`all|pending|keep|trash|protect`), `search`, `sort` (`roi|largest|worst|newest`), `offset` (`0`), `limit` (`60`).
- **Response (`200 OK`):** `{ "items": [ "...PhotoItem..." ], "total": 120 }`

### `GET /api/photos/{uuid}/thumbnail`
Serves a 480px cached JPEG thumbnail.
- **Response Headers:** `Content-Type: image/jpeg`, `Cache-Control: public, max-age=3600`

### `GET /api/photos/{uuid}/full`
Serves a high-res preview or original JPEG.
- **Query Params:** `download` (`bool`, default `false`)
- **Response Headers:** `Content-Type: image/jpeg`, `Cache-Control: public, max-age=3600`

### `GET /api/photos/{uuid}/download`
Downloads the original photo or video as a browser attachment (fetching from iCloud via PhotoKit if offloaded).
- **Query Params:** `as_jpeg` (`bool`, default `false` — forces JPEG conversion for photos)
- **Response Headers:** `Content-Disposition: attachment; filename="<original_filename>"`

### `POST /api/photos/{uuid}/open`
Runs a bounded (5s timeout) AppleScript `spotlight media item id` to open and highlight the asset in **Photos.app** (falling back to Finder `open -R` or activating Photos.app).
- **Response (`200 OK`):** `{ "uuid": "...", "simulated": false, "message": "Opened and highlighted in Apple Photos.app." }`

### `GET /api/photos/{uuid}/video`
Streams the original video file (`206 Partial Content` range requests supported).
- **Query Params:** `download` (`bool`, default `true`)
- **Response Headers:** `Content-Type: video/quicktime` or `video/mp4`, `Accept-Ranges: bytes`

### `GET /api/photos/{uuid}/video-proxy`
Streams an on-demand cached 720p H.264 MP4 proxy (`.cache/videos/` via `avconvert`).
- **Response Headers:** `Content-Type: video/mp4`, `X-Video-Proxy: "1" | "0"`

### `GET /api/photos/{uuid}/storyboard`
Returns a 6-frame `AVFoundation` storyboard JPEG for local videos, or a centered `1280×720` poster for iCloud-offloaded videos.
- **Response Headers:** `Content-Type: image/jpeg`, `Cache-Control: public, max-age=3600`

### `POST /api/photos/{uuid}/rescue`
Copies or compresses a video to 1080p HEVC via `avconvert`.
- **Headers:** `Content-Type: application/json`
- **Request:** `{ "dest_dir": "~/Desktop/Archive", "compress_1080p": true }`
- **Response (`200 OK`):** `{ "output_path": "...", "original_bytes": 120000000, "output_bytes": 28000000, "saved_bytes": 92000000, "compressed": true, "simulated": false, "message": "..." }`

### `POST /api/photos/{uuid}/trim`
Trims a `1–60s` highlight clip via `ffmpeg` (`.cache/clips/`).
- **Headers:** `Content-Type: application/json`
- **Request:** `{ "start_sec": 0.0, "duration_sec": 10.0 }`
- **Response (`200 OK`):** `{ "output_path": "...", "duration_sec": 10.0, "simulated": false, "message": "..." }`

### `POST /api/photos/{uuid}/export-still`
Safely exports only the sharp still frame of a Live Photo without deleting the original.
- **Headers:** `Content-Type: application/json`
- **Request:** `{ "dest_dir": "~/Desktop/dev-osx-photos-stills" }`
- **Response (`200 OK`):** `{ "output_path": "...", "saved_bytes_estimate": 3500000, "simulated": false, "message": "..." }`

### `GET /api/photos/{uuid}/status-crop`
Returns a smart face-centered JPEG crop using Apple Vision.
- **Query Params:** `ratio` (`9:16|1:1|4:5|16:9`, default `9:16`), `download` (`bool`, default `false`)
- **Response Headers:** `Content-Type: image/jpeg`, `X-Face-Centered: "1" | "0"`, `Cache-Control: public, max-age=1800`

### `GET /api/photos/{uuid}/twins`
Returns closest same-window twin photos and the recommended keeper.
- **Query Params:** `window_seconds` (`int`, default `300`)
- **Response (`200 OK`):** `{ "target": "...PhotoItem...", "twins": ["...PhotoItem..."], "recommended_keep_uuid": "..." }`

### `POST /api/photos/super-winner`
Ranks candidate UUIDs and explains why the top shot wins.
- **Headers:** `Content-Type: application/json`
- **Request:** `{ "uuids": ["UUID-1", "UUID-2", "UUID-3"] }`
- **Response (`200 OK`):** `{ "winner_uuid": "UUID-2", "explanation": "Pick IMG_2.HEIC (91/100, +14 pts ahead) — Favorite, Smiling.", "ranked": ["...BestPhotoPick..."] }`

---

## 3. Triage, Staging, Deletion, Undo & Audit Log

### `POST /api/triage`
Updates triage status for one or more UUIDs and records previous values in `triage_history` for Undo.
- **Headers:** `Content-Type: application/json`
- **Request:** `{ "uuids": ["UUID-1"], "status": "trash" }` (`pending|keep|trash|protect`)
- **Response (`200 OK`):** `{ "updated_count": 1, "summary": { "...LibrarySummary..." } }`

### `POST /api/triage/undo`
Restores triage status from the most recent `POST /api/triage` batch.
- **Response (`200 OK`):** `{ "undone_count": 1, "previous_status": "trash", "summary": { "...LibrarySummary..." } }`

### `POST /api/stage`
Stages trash-marked (or explicit) items into an Apple Photos review album via PhotoKit.
- **Headers:** `Content-Type: application/json`
- **Request:** `{ "album_name": "Review Trash", "uuids": null }`
- **Response (`200 OK`):** `{ "album_name": "Review Trash", "staged_count": 12, "estimated_bytes": 45000000, "simulated": false, "message": "..." }`

### `POST /api/delete/readiness`
Computes a `0–100` safety score before deleting a batch, warning about any Favorites, people, albums, or documents.
- **Headers:** `Content-Type: application/json`
- **Request:** `{ "uuids": [] }` *(empty checks all currently trash-marked items)*
- **Response (`200 OK`):** `{ "total_count": 10, "safe_score": 90, "flagged_count": 1, "warnings": ["IMG_1.HEIC: Favorite"] }`

### `POST /api/delete`
Moves selected (or all trash-marked) items to Apple Photos **Recently Deleted** via PhotoKit (30-day recovery) and records in `deletion_audit`.
- **Headers:** `Content-Type: application/json`
- **Request:** `{ "uuids": ["UUID-1"] }` *(or `{}` for all trash-marked)*
- **Response (`200 OK`):** `{ "deleted_count": 1, "estimated_bytes": 2400000, "simulated": false, "message": "...", "summary": { "...LibrarySummary..." } }`

### `GET /api/audit-log`
Returns recorded deletion batch history and total reclaimed bytes.
- **Response (`200 OK`):** `{ "total_deleted_count": 15, "total_reclaimed_bytes": 980000000, "entries": [{ "id": 1, "deleted_at": "...", "deleted_count": 5, "total_bytes": 200000000, "simulated": false, "filenames": ["..."], "reasons": ["..."] }] }`

### `GET /api/audit-log/export`
Streams the deletion audit log as downloadable CSV.
- **Response Headers:** `Content-Type: text/csv; charset=utf-8`, `Content-Disposition: attachment; filename="dev-osx-photos-audit-log.csv"`

---

## 4. Duplicates, Bursts & Clustering

### `GET /api/clusters`
Returns previously computed photo clusters.
- **Response (`200 OK`):** `{ "clusters": ["...PhotoCluster..."], "total_recoverable_bytes": 120000000 }`

### `POST /api/clusters/build`
Groups visually similar photos via Apple Vision feature prints / perceptual dHash.
- **Headers:** `Content-Type: application/json`
- **Request:** `{ "time_window_sec": 180, "distance_threshold": 0.32, "limit": 600, "album": "all" }`
- **Response (`200 OK`):** `{ "clusters": ["...PhotoCluster..."], "total_recoverable_bytes": 120000000 }`

### `POST /api/clusters/{cluster_id}/trash-extras`
Marks all non-winner items in a cluster as `trash`.
- **Response (`200 OK`):** `{ "updated_count": 3, "summary": { "...LibrarySummary..." } }`

### `POST /api/clusters/{cluster_id}/ai-pick`
Runs a contact-sheet Best-of-N AI tie-breaker for a cluster.
- **Headers:** `Content-Type: application/json`
- **Request:** `{ "provider": "apple_vision", "model": null, "api_key": null, "ollama_url": "http://127.0.0.1:11434", "respect_pii_gate": true }`
- **Response (`200 OK`):** `PhotoCluster`

### `GET /api/videos/duplicates`
Detects probable duplicate videos by file size & filename similarity.
- **Response (`200 OK`):** `{ "clusters": ["...PhotoCluster..."], "total_recoverable_bytes": 540000000 }`

---

## 5. AI, OCR, Visual Search, Background Indexer & Recipes

### `GET /api/ai/status`
Reports availability of Apple Vision, `mlx-vlm`, Ollama (+ installed models), and `avconvert`.
- **Query Params:** `ollama_url` (default `http://127.0.0.1:11434`)
- **Response (`200 OK`):** `{ "apple_vision_available": true, "mlx_vlm_available": false, "ollama_running": false, "ollama_models": [], "avconvert_available": true }`

### `POST /api/ai/analyze`
Runs OCR & AI analysis on explicit UUIDs or top candidates.
- **Headers:** `Content-Type: application/json`
- **Request:** `{ "uuids": null, "provider": "apple_vision", "model": null, "api_key": null, "ollama_url": "http://127.0.0.1:11434", "respect_pii_gate": true, "limit": 12 }`
- **Response (`200 OK`):** `{ "analyzed_count": 12, "skipped_pii_count": 0, "provider": "apple_vision", "items": ["...PhotoItem..."] }`

### `POST /api/ai/ask-photos`
Live visual question scan (`"smile photos"`, `"crying photos"`, `"one eye closed"`, `"dark photos"`, etc.).
- **Headers:** `Content-Type: application/json`
- **Request:** `{ "question": "one eye closed", "provider": "apple_vision", "person": null, "album": null, "start_date": null, "end_date": null, "limit": 24 }`
- **Response (`200 OK`):** `{ "question": "one eye closed", "provider": "apple_vision", "inspected_count": 24, "skipped_pii_count": 0, "matches": [{ "item": "...PhotoItem...", "confidence": 0.9, "reason": "...", "matched_tags": ["one_eye_closed"] }] }`

### `POST /api/ai/index-library`
Synchronously indexes a batch of photos with Vision expressions, lighting, OCR, and optional VLM captions.
- **Headers:** `Content-Type: application/json`
- **Request:** `{ "uuids": null, "provider": "apple_vision", "only_unindexed": true, "limit": 30 }`
- **Response (`200 OK`):** `{ "indexed_count": 30, "skipped_pii_count": 0, "provider": "apple_vision", "items": ["...PhotoItem..."] }`

### `GET /api/visual-stats`
Live indexing coverage and tag counts across the library.
- **Response (`200 OK`):** `{ "total_photos": 19441, "indexed_photos": 71, "indexed_percent": 0.4, "tag_counts": { "smiling": 25, "crying_or_distressed": 4, "one_eye_closed": 1 } }`

### `POST /api/ai/index-job/start`
Starts the daemon-threaded background visual indexer (`limit: 0` indexes all cached photos).
- **Headers:** `Content-Type: application/json`
- **Request:** `{ "provider": "apple_vision", "only_unindexed": true, "prioritize_people": true, "limit": 500 }`
- **Response (`200 OK`):** `VisualIndexJobStatus`

### `GET /api/ai/index-job/status`
Returns live progress, ETA, error count, and updated `visual_stats`.
- **Response (`200 OK`):** `{ "running": true, "total": 500, "processed": 120, "indexed": 118, "errors": 2, "current_filename": "IMG_1.HEIC", "percent": 24.0, "eta_seconds": 38.5, "provider": "apple_vision", "last_finished_at": null, "visual_stats": { "..." } }`

### `POST /api/ai/index-job/stop`
Signals the active background visual indexing job to stop gracefully.
- **Response (`200 OK`):** `VisualIndexJobStatus`

### `POST /api/search/nl`
Natural-language search against indexed visual tags, people, albums, dates, situations, and OCR text.
- **Headers:** `Content-Type: application/json`
- **Request:** `{ "query": "smiling maya in 2025", "limit": 80 }`
- **Response (`200 OK`):** `{ "query": "smiling maya in 2025", "interpreted_filters": ["tag:smiling", "person:maya", "year:2025"], "total": 14, "items": ["...PhotoItem..."] }`

### `GET /api/recipes`
Lists seeded and user-saved smart cleanup recipes.
- **Response (`200 OK`):** `{ "recipes": [{ "id": 1, "name": "Blinking / One Eye Closed", "query": "one eye closed", "description": "...", "created_at": "..." }] }`

### `POST /api/recipes`
Creates a custom saved recipe.
- **Headers:** `Content-Type: application/json`
- **Request:** `{ "name": "Blurry Vacation", "query": "blurry goa", "description": "Find blurry Goa shots" }`
- **Response (`200 OK`):** `SmartRecipe`

### `DELETE /api/recipes/{recipe_id}`
Deletes a saved recipe by ID.
- **Response (`200 OK`):** `{ "deleted": true, "id": 1 }`

---

## 6. Best Moments, People & Faces, Memories & Stories

### `GET /api/people/best`
Ranks status-ready, flattering photos (`0–100`) for a person (partial, case-insensitive match).
- **Query Params:** `person` (optional), `limit` (`36`), `include_videos` (`false`)
- **Response (`200 OK`):** `{ "person": "Anjali Akka", "total_candidates": 42, "picks": [{ "item": "...PhotoItem...", "beauty_score": 94, "highlights": ["Favorite", "Smiling", "Sharp Quality"] }] }`

### `GET /api/people/then-now`
Pairs the best earlier and best recent photo of a person taken 1+ year apart.
- **Query Params:** `person`
- **Response (`200 OK`):** `{ "pair": { "earlier": "...BestPhotoPick...", "recent": "...BestPhotoPick...", "years_apart": 3 } }`

### `GET /api/people/together`
Finds shared photos containing ALL comma-separated people, ranked by quality + yearly timeline.
- **Query Params:** `persons` (e.g. `Maya,Kartik`), `limit` (`36`)
- **Response (`200 OK`):** `{ "persons": ["Maya", "Kartik"], "total_shared": 18, "year_counts": { "2024": 6, "2025": 12 }, "picks": ["...BestPhotoPick..."] }`

### `GET /api/people/gallery`
Lists person profiles with cropped avatar sample UUID, counts, alias, visibility, and iOS sync status.
- **Query Params:** `include_unknown` (`bool`, default `false`)
- **Response (`200 OK`):** `{ "visible_count": 20, "hidden_count": 2, "ios_synced_count": 1, "people": [{ "name": "Anjali Akka", "display_name": "Anjali Akka", "visibility": "visible", "ios_synced": false, "total_count": 42, "total_bytes": 90000000, "best_count": 12, "worst_count": 1, "sample_uuid": "..." }] }`

### `GET /api/people/face/{uuid}`
Serves a 256×256 cropped square face avatar JPEG (cached in `.cache/faces/`).
- **Response Headers:** `Content-Type: image/jpeg`, `Cache-Control: public, max-age=86400`

### `POST /api/people/visibility`
Sets a person's app-level visibility (`visible`, `hidden`, or `hidden_permanent`).
- **Headers:** `Content-Type: application/json`
- **Request:** `{ "name": "Old Contact", "visibility": "hidden_permanent" }`
- **Response (`200 OK`):** `{ "name": "Old Contact", "visibility": "hidden_permanent" }`

### `POST /api/people/alias`
Sets a custom display name inside `dev-osx-photos` without modifying `Photos.sqlite`.
- **Headers:** `Content-Type: application/json`
- **Request:** `{ "name": "Anjali", "alias": "Anjali Akka" }`
- **Response (`200 OK`):** `{ "name": "Anjali", "alias": "Anjali Akka" }`

### `POST /api/people/rename`
Renames a named person across cached photos, `user_person_tags`, `person_prefs`, Sidebar `PEOPLE`, `Best Moments`, and `<Person> + <Color>` Smart Search — and persists across Apple Photos re-scans (`Photos.sqlite` remains strictly read-only). Bulk-renaming `_UNKNOWN_` is rejected with `400 Bad Request`.
- **Headers:** `Content-Type: application/json`
- **Request:** `{ "old_name": "Maya", "new_name": "Maya Rao" }`
- **Response (`200 OK`):** `{ "old_name": "Maya", "new_name": "Maya Rao", "updated_count": 5, "message": "Renamed \"Maya\" → \"Maya Rao\" across 5 item(s)." }`

### `POST /api/photos/{uuid}/tag-person`
Names/tags a person on a single photo or video directly inside `dev-osx-photos` (persisted across re-scans).
- **Headers:** `Content-Type: application/json`
- **Request:** `{ "name": "Anjali Akka", "replace_unknown": true }`
- **Response (`200 OK`):** `{ "name": "Anjali Akka", "updated_count": 1, "persons": ["Anjali Akka"], "message": "Named \"Anjali Akka\" on this item." }`

### `POST /api/photos/{uuid}/untag-person`
Removes a person tag from a single photo or video inside `dev-osx-photos`.
- **Headers:** `Content-Type: application/json`
- **Request:** `{ "name": "Anjali Akka" }`
- **Response (`200 OK`):** `{ "name": "Anjali Akka", "updated_count": 1, "persons": [], "message": "Removed \"Anjali Akka\" from this item." }`

### `POST /api/photos/tag-person-batch`
Names/tags a person across multiple selected photos/videos in one request (persisted across re-scans).
- **Headers:** `Content-Type: application/json`
- **Request:** `{ "uuids": ["UUID1", "UUID2"], "name": "Anjali Akka", "replace_unknown": true }`
- **Response (`200 OK`):** `{ "name": "Anjali Akka", "updated_count": 2, "persons": [], "message": "Named \"Anjali Akka\" on 2 item(s)." }`

### `POST /api/people/ios-sync`
Tracks whether a hidden person has been manually mirrored on iPhone/iPad Photos.
- **Headers:** `Content-Type: application/json`
- **Request:** `{ "name": "Old Contact", "ios_synced": true }`
- **Response (`200 OK`):** `{ "name": "Old Contact", "ios_synced": true }`

### `POST /api/memories/collage`
Stitches up to 9 top picks into a shareable grid JPEG collage.
- **Headers:** `Content-Type: application/json`
- **Request:** `{ "person": "Anjali", "title": "Happy Birthday!", "ratio": "1:1", "limit": 9 }`
- **Response Headers:** `Content-Type: image/jpeg`

### `POST /api/memories/event-pack`
Exports top picks + `00_collage.jpg` into a local folder.
- **Headers:** `Content-Type: application/json`
- **Request:** `{ "person": "Anjali", "theme": "Birthday", "dest_dir": "~/Desktop/dev-osx-photos-packs", "limit": 12, "crop_ratio": "9:16" }`
- **Response (`200 OK`):** `{ "output_dir": "...", "exported_count": 12, "simulated": false, "message": "..." }`

### `POST /api/memories/story`
Generates a chronological highlight recap with captions and scores.
- **Headers:** `Content-Type: application/json`
- **Request:** `{ "person": "Anjali", "title": "2026 Highlights", "limit": 10 }`
- **Response (`200 OK`):** `{ "title": "2026 Highlights", "summary": "...", "chapters": [{ "caption": "...", "item": "...PhotoItem...", "beauty_score": 92 }] }`

### `GET /api/memories/on-this-day`
Returns photos taken on today's `MM-DD` (or supplied `month_day`) across previous years.
- **Query Params:** `month_day` (optional `MM-DD`)
- **Response (`200 OK`):** `{ "month_day": "12-26", "total_items": 8, "groups": [{ "year": "2025", "items": ["...PhotoItem..."] }] }`

---

## 7. Upload to iCloud Photos & EXIF Tools

### `POST /api/upload/pick`
Opens the native macOS Finder dialog (`osascript`) so users can select photos/videos or a folder directly with zero path typing and zero browser copying.
- **Headers:** `Content-Type: application/json`
- **Request:** `{ "mode": "files" }` (`"files"` or `"folder"`)
- **Response (`200 OK`):** `{ "mode": "files", "cancelled": false, "folder_path": null, "file_paths": ["/Users/you/Downloads/clip.mov"] }`

### `GET /api/upload/preview`
Generates and caches a JPEG thumbnail/poster for a local upload candidate photo or video (`AVFoundation` upright frame for videos). Only accepts supported image/video extensions.
- **Query Params:** `path` (URL-encoded absolute local path), `max_edge` (`120..2400`, default `480`)
- **Response Headers:** `Content-Type: image/jpeg`, `Cache-Control: public, max-age=3600`

### `GET /api/upload/media`
Streams a local upload candidate photo (high-res JPEG for HEIC/RAW) or video (`206 Partial Content` range requests supported) for the clickable preview modal.
- **Query Params:** `path` (URL-encoded absolute local path)
- **Response Headers:** `Content-Type: image/jpeg | video/mp4 | video/quicktime`

### `POST /api/upload/check`
Scans a local folder/file list and flags duplicates against the scanned library before upload.
- **Headers:** `Content-Type: application/json`
- **Request:** `{ "folder_path": "~/Desktop/ToUpload", "file_paths": [] }`
- **Response (`200 OK`):** `{ "source_dir": "...", "new_count": 12, "duplicate_count": 3, "unsupported_count": 1, "candidates": [{ "file_path": "...", "filename": "IMG_1.HEIC", "size_bytes": 2400000, "media_type": "photo", "status": "duplicate", "duplicate": { "uuid": "...", "filename": "IMG_1.HEIC", "date_iso": "...", "size_bytes": 2400000, "match_reason": "Exact match (same name & file size)" } }] }`

### `POST /api/upload/commit`
Imports approved files into Apple Photos via PhotoKit (auto-syncs to iCloud Photos).
- **Headers:** `Content-Type: application/json`
- **Request:**
```json
{
  "target_album": "Imported via dev-osx-photos",
  "delete_local_after_import": false,
  "actions": [
    { "file_path": "/path/new.jpg", "action": "keep_both" },
    { "file_path": "/path/dup.jpg", "action": "replace", "replace_uuid": "EXISTING-UUID" }
  ]
}
```
- **Response (`200 OK`):** `{ "imported_count": 2, "skipped_count": 0, "replaced_count": 1, "failed_count": 0, "deleted_local_count": 0, "simulated": false, "message": "...", "errors": [] }`

### `POST /api/upload/exif-check`
Checks whether candidate upload files contain EXIF `DateTimeOriginal` / `DateTime`.
- **Headers:** `Content-Type: application/json`
- **Request:** `{ "file_paths": ["/path/no_exif.jpg"] }`
- **Response (`200 OK`):** `{ "files": [{ "file_path": "...", "filename": "no_exif.jpg", "date_original": null, "has_exif_date": false }] }`

### `POST /api/upload/exif-fix`
Writes a clean JPEG copy with `DateTimeOriginal` stamped (never mutates the source file).
- **Headers:** `Content-Type: application/json`
- **Request:** `{ "file_path": "/path/no_exif.jpg", "date_iso": "2025-05-10" }`
- **Response (`200 OK`):** `{ "output_path": ".../.cache/exif_fixed/no_exif_dated.jpg", "date_applied": "2025:05:10 12:00:00", "message": "..." }`

---

## 8. Analytics, Goal Mode, Cleanup Rules, Vault, Backup, ZIP & Cache

### `GET /api/analytics`
Returns year-by-year library counts, sizes, and recoverable bytes.
- **Response (`200 OK`):** `{ "years": [{ "year": "2025", "total_count": 1200, "total_bytes": 18000000000, "recoverable_bytes": 3000000000, "worst_count": 40, "bad_count": 110, "average_count": 600, "best_count": 450 }] }`

### `GET /api/analytics/storage-breakdown`
Disk usage breakdown by media type, cleanup bucket, and top 10 albums.
- **Response (`200 OK`):** `{ "total_bytes": 179481330260, "by_media_type": [], "by_bucket": [], "top_albums": [] }`

### `GET /api/analytics/forecast`
Monthly growth trend and projected months until next iCloud storage tier (`50 GB`/`200 GB`/`2 TB`/`6 TB`).
- **Response (`200 OK`):** `{ "current_bytes": 179481330260, "avg_monthly_bytes": 1997515255, "next_tier_label": "200 GB", "next_tier_bytes": 214748364800, "months_until_full": 17.7, "monthly_trend": [{ "month": "2026-12", "count": 120, "added_bytes": 2100000000 }] }`

### `POST /api/goal-plan`
Assembles an optimal safe cleanup queue to reclaim a target GB amount.
- **Headers:** `Content-Type: application/json`
- **Request:** `{ "target_gb": 10.0, "include_large_videos": true, "include_blurry": true, "include_screenshots": true, "include_downloaded_junk": true, "include_bursts": true }`
- **Response (`200 OK`):** `{ "target_bytes": 10737418240, "planned_bytes": 10900000000, "item_count": 42, "items": ["...PhotoItem..."] }`

### `GET /api/trips`
Chronological + GPS/place trip clusters.
- **Response (`200 OK`):** `{ "trips": [{ "trip_id": "...", "title": "Goa · Jan 2025", "place_name": "Goa, India", "start_date": "2025-01-12", "end_date": "2025-01-14", "total_count": 42, "total_bytes": 800000000, "recoverable_bytes": 120000000, "worst_count": 2, "bad_count": 5, "best_count": 18 }] }`

### `GET /api/places/summary`
Aggregated place stats with average GPS coordinates (`lat`/`lon`).
- **Query Params:** `limit` (`30`)
- **Response (`200 OK`):** `{ "places": [{ "place_name": "Goa, India", "count": 42, "total_bytes": 800000000, "recoverable_bytes": 120000000, "latitude": 15.2993, "longitude": 74.1240 }] }`

### `GET /api/cleanup/rules/dry-run`
Previews built-in automated cleanup rules without modifying any media.
- **Response (`200 OK`):** `{ "rules": [{ "rule_id": "old_screenshots", "title": "Screenshots older than 90 days", "description": "...", "count": 22, "total_bytes": 48000000, "uuids": ["..."] }] }`

### `GET /api/screenshots/categories`
Returns OCR-classified screenshot categories (`otp_temp`, `meme_chat`, `map_nav`, `receipt_keep`, `id_keep`, `ticket_keep`, `general_screenshot`).
- **Response (`200 OK`):** `[{ "category": "receipt_keep", "label": "Receipts & Invoices", "count": 12, "total_bytes": 18000000, "safe_to_clean": false }]`

### `GET /api/albums/suggestions`
Suggests smart albums for un-albumed items (excluding `_UNKNOWN_` and hidden people).
- **Response (`200 OK`):** `{ "total_un_albumed": 4677, "suggestions": [{ "suggestion_id": "receipts_docs", "title": "Receipts & Important Docs", "reason": "...", "count": 48, "total_bytes": 62000000, "uuids": ["..."] }] }`

### `GET /api/vault/docs`
Lists OCR-detected sensitive documents (IDs, passports, receipts, tickets).
- **Query Params:** `limit` (`80`)
- **Response (`200 OK`):** `{ "total_count": 18, "total_bytes": 32000000, "items": ["...PhotoItem..."] }`

### `POST /api/vault/backup`
Backs up all protected vault documents into a local folder.
- **Headers:** `Content-Type: application/json`
- **Request:** `{ "dest_dir": "~/Desktop/dev-osx-photos-vault", "limit": 500 }`
- **Response (`200 OK`):** `{ "dest_dir": "...", "backed_up_count": 18, "backed_up_bytes": 32000000, "simulated": false, "message": "..." }`

### `POST /api/backup/plan`
Dry-run incremental SSD/folder backup plan using persistent `backup_log`.
- **Headers:** `Content-Type: application/json`
- **Request:** `{ "dest_dir": "~/Desktop/dev-osx-photos-backup", "limit": 500 }`
- **Response (`200 OK`):** `{ "dest_dir": "...", "unbacked_count": 420, "unbacked_bytes": 1200000000, "already_backed_count": 80 }`

### `POST /api/backup/run`
Executes an incremental backup organized into `YYYY/MM/` subdirectories.
- **Headers:** `Content-Type: application/json`
- **Request:** `{ "dest_dir": "~/Desktop/dev-osx-photos-backup", "limit": 200 }`
- **Response (`200 OK`):** `{ "dest_dir": "...", "backed_up_count": 200, "backed_up_bytes": 550000000, "simulated": false, "message": "..." }`

### `POST /api/export/zip`
Streams a downloadable `.zip` bundle (containing JPEGs + `manifest.json`) for an album or *Best Moments* person.
- **Headers:** `Content-Type: application/json`
- **Request:** `{ "album": "Goa Trip", "person": null, "limit": 24 }`
- **Response Headers:** `Content-Type: application/zip`, `Content-Disposition: attachment; filename="album_Goa_Trip.zip"`

### `GET /api/cache/stats`
Inspects exact disk usage of `.cache/thumbs/`, `.cache/videos/`, and `.cache/storyboards/`.
- **Response (`200 OK`):** `{ "total_bytes": 202474919, "buckets": [{ "bucket": "videos", "label": "Video Proxies (720p MP4)", "file_count": 3, "total_bytes": 173555163 }] }`

### `POST /api/cache/clear`
Safely clears selected local cache directories (never touches Apple Photos).
- **Headers:** `Content-Type: application/json`
- **Request:** `{ "buckets": ["videos", "storyboards"] }`
- **Response (`200 OK`):** `{ "cleared_files": 6, "reclaimed_bytes": 173632593, "stats": { "...CacheStatsResponse..." } }`

---

## Phase 12 Endpoints (Smart Albums, World Map, Space Impact, Adjust & Video Frame)

### `GET /api/photos` (Added Query Params)
- `favorites_only` (`bool`, default `false`)
- `has_location_only` (`bool`, default `false`)
- `missing_location_only` (`bool`, default `false`)
- `un_albumed_only` (`bool`, default `false`)
- `no_people_only` (`bool`, default `false`)
- `no_date_only` (`bool`, default `false`)
- `sort` now accepts `"oldest"` in addition to `"roi" | "size" | "worst_score" | "best_score" | "newest"`.

### `GET /api/smart-albums`
- **Response (`200 OK`):** `{ "albums": [{ "id": 1, "name": "Big Videos", "filters": { "media_type": "video" }, "created_at": "..." }] }`

### `POST /api/smart-albums`
- **Request Body:** `{ "name": "Big Videos", "filters": { "media_type": "video" } }`
- **Response (`200 OK`):** `SmartAlbum`

### `DELETE /api/smart-albums/{album_id}`
- **Response (`200 OK`):** `{ "deleted": true, "id": 1 }`

### `POST /api/delete/impact`
- **Request Body:** `{ "uuids": ["..."] }` (omit or empty list to simulate all currently staged trash items)
- **Response (`200 OK`):** `{ "item_count": 2, "bytes_freed": 124000000, "current_library_bytes": 168000000000, "projected_library_bytes": 167876000000, "current_icloud_tier_gb": 200, "projected_icloud_tier_gb": 200, "estimated_months_gained": 0.2, "summary_text": "..." }`

### `GET /api/places/map`
- **Query:** `limit` (`int`, `1–200`, default `80`)
- **Response (`200 OK`):** `{ "pins": [{ "label": "Goa", "latitude": 15.49, "longitude": 73.82, "count": 42, "total_bytes": 120000000, "sample_uuid": "..." }], "total_geotagged": 42 }`

### `POST /api/photos/{uuid}/adjust`
- **Request Body:** `{ "action": "rotate_left" | "rotate_right" | "auto_enhance" | "straighten", "angle_deg": 0.0 }`
- **Response (`200 OK`):** `{ "output_path": "...", "width": 4032, "height": 3024, "action": "rotate_right", "message": "..." }`

### `GET /api/photos/{uuid}/frame`
- **Query:** `timestamp_sec` (`float`, default `1.0`)
- **Response (`200 OK`):** `image/jpeg` frame preview bytes

### `POST /api/photos/{uuid}/grab-frame`
- **Request Body:** `{ "timestamp_sec": 1.0 }`
- **Response (`200 OK`):** `{ "output_path": "...", "timestamp_sec": 1.0, "simulated": false, "message": "..." }`

### `GET /api/settings` / `POST /api/settings`
- Now also persists `view_mode` (`"grid" | "compact" | "list"`), `default_sort`, and `show_info_panel` (`bool`).

### `POST /api/export/zip`
- Now accepts optional `uuids: list[str]` to export any multi-selected batch as a `.zip`.

---

## Phase 13 Endpoints (Everyday Essentials)

### `POST /api/photos/{uuid}/note`
- **Request Body:** `{ "note": "Goa villa wifi secret" }` (empty string clears the note)
- **Response (`200 OK`):** `{ "uuid": "...", "note": "Goa villa wifi secret" }`

### `GET /api/photos/{uuid}/share-clean`
- **Query:** `max_edge` (`int`, `400–3200`, default `1600`)
- **Response (`200 OK`):** `image/jpeg` attachment with all EXIF/GPS metadata stripped

### `GET /api/easy-wins`
- **Response (`200 OK`):** `{ "health_score": 76, "health_label": "Healthy", "total_items": 20694, "total_bytes": ..., "potential_savings_bytes": ..., "wins": [{ "id": "large_videos", "title": "...", "description": "...", "item_count": 16, "estimated_bytes": ..., "action_label": "Open Large Videos", "filter_key": "large_video", "tone": "warning" }] }`

### `GET /api/trash/review`
- **Response (`200 OK`):** `{ "items": [...], "total_bytes": ..., "favorite_warning_count": 0, "person_warning_count": 0, "album_warning_count": 0, "impact": { "...SpaceImpactResponse..." } }`

### `GET /api/people/birthdays`
- **Response (`200 OK`):** `{ "birthdays": [{ "name": "Maya", "month": 12, "day": 28, "days_until": 1, "sample_uuid": "...", "total_count": 14 }] }`

### `POST /api/people/birthday`
- **Request Body:** `{ "name": "Maya", "month": 12, "day": 28 }`
- **Response (`200 OK`):** `PersonBirthdayItem`

### `DELETE /api/people/birthday/{name}`
- **Response (`200 OK`):** `{ "deleted": true, "name": "Maya" }`

---

## Situation-Aware Album Suggestions (Approval-Based Creator)

### `GET /api/albums/suggestions`
- **Query:** `include_dismissed` (`bool`, default `false`)
- **Response (`200 OK`):** `{ "total_un_albumed": 120, "dismissed_count": 2, "suggestions": [{ "suggestion_id": "trip_Goa_2025-01", "title": "Goa (2025-01)", "reason": "Taken in Goa during 2025-01", "category": "trip", "count": 14, "total_bytes": 54000000, "date_range": "2025-01-10 → 2025-01-14", "cover_uuid": "...", "sample_uuids": ["..."], "uuids": ["..."] }] }`

### `POST /api/albums/suggestions/create`
- **Request Body:** `{ "suggestion_id": "trip_Goa_2025-01", "album_name": "Goa Beach Trip", "uuids": ["..."] }`
- **Response (`200 OK`):** `{ "album_name": "Goa Beach Trip", "added_count": 14, "simulated": false, "message": "..." }`

### `POST /api/albums/suggestions/dismiss`
- **Request Body:** `{ "suggestion_id": "trip_Goa_2025-01" }`
- **Response (`200 OK`):** `{ "dismissed": true, "suggestion_id": "trip_Goa_2025-01" }`

### `POST /api/albums/suggestions/reset-dismissed`
- **Response (`200 OK`):** `{ "restored": 2 }`

---

## Phase 15 Endpoints (Next-Gen Photo OS: 23 New Routes)

- `GET /api/memories/wrapped?year=2025` — Yearly summary stats & top 6 highlights.
- `GET /api/memories/wrapped/card?year=2025` — Downloadable `1080×1080` PNG Wrapped card.
- `GET /api/quarantine` / `POST /api/quarantine/add` / `POST /api/quarantine/release` — 14-day cool-down waiting room.
- `GET /api/cleanup/custom-rules` / `POST /api/cleanup/custom-rules` / `DELETE /api/cleanup/custom-rules/{rule_id}` / `POST /api/cleanup/custom-rules/{rule_id}/run` — User-defined cleanup rules with dry-run matching.
- `GET /api/receipts/expenses` / `GET /api/receipts/expenses/export` — OCR receipt expense extractor & CSV download.
- `POST /api/photos/{uuid}/redact` — Export a redacted JPEG copy masking sensitive screenshot regions.
- `GET /api/duplicates/exact?limit_groups=40` — Exact SHA-256 / size+filename duplicate finder.
- `GET /api/live-photos/heavy?limit=40` — Rank heaviest Live Photo `.MOV` overhead candidates.
- `POST /api/share/family-pack` — Zero-duplicate incremental photo pack per recipient.
- `POST /api/backup/drift` — Audit missing/extra files compared to a local backup directory.
- `POST /api/memories/reel` — Render 1080p MP4 memories reel via `ffmpeg` (storyboard preview fallback).
- `POST /api/photos/{uuid}/ask` — Ask a natural-language question about a single photo.
- `GET /api/search/moods?mood=warm_sunset&limit=80` — Mood/color search (`warm_sunset`, `cool_blue`, `dark_mood`, `celebration`, `food_cafe`, `nature_green`).
- `POST /api/organize/auto-plan` — Dry-run automatic organization plan over un-albumed items.
- `GET /api/cloud-backup/targets` / `POST /api/cloud-backup/plan` / `POST /api/cloud-backup/run` — Mounted cloud drive discovery (iCloud Drive, Google Drive, OneDrive, Dropbox, Local SSD) & incremental `YYYY/MM/` backup with `manifest.json`.


---

## 1-Click Smart Video Shrink & Replace Endpoints

### `GET /api/photos/{uuid}/shrink-estimate?preset=balanced`
- **Query:** `preset` (`"balanced" | "high" | "max_savings"`, default `"balanced"`)
- **Response (`200 OK`):** `{ "uuid": "...", "filename": "IMG_2309.MOV", "original_bytes": 6151385313, "preset": "balanced", "estimated_min_bytes": ..., "estimated_max_bytes": ..., "engine": "avconvert", "needs_icloud_download": true, "albums": ["Gadag Office"], "summary_text": "..." }`

### `POST /api/photos/{uuid}/shrink-replace`
- **Request Body:** `{ "preset": "balanced", "replace_original": true }`
- **Response (`200 OK`):** `ShrinkJobStatus` (`state`: `"queued" | "downloading" | "compressing" | "replacing" | "done" | "error"`)

### `GET /api/photos/{uuid}/shrink-status`
- **Response (`200 OK`):** Live `ShrinkJobStatus` with `progress` (`0.08–0.48` streams real `Downloading from iCloud: X%...` updates from native `PHAssetResourceManager`), `stage_label`, `original_bytes`, `compressed_bytes`, `saved_bytes`, `savings_percent`, `replaced_original`, `simulated`, `compare`, and `message`. On failure (`state: "error"`), returns the exact underlying permission, timeout, or Apple `NSError` message rather than a generic fallback.

### Before vs After Shrink Verification
- `POST /api/photos/{uuid}/shrink-replace` accepts `verify_before_replace: true` to pause at `state: "awaiting_verify"`.
- `GET /api/photos/{uuid}/shrink-compare` — returns `ShrinkCompareInfo` (sizes, savings %, duration, resolution/codec before & after, audio preservation note).
- `GET /api/photos/{uuid}/shrink-compare-frame?side=before|after&timestamp_sec=1.0` — returns upright JPEG frame preview (`no-store`).
- `POST /api/photos/{uuid}/shrink-confirm-replace` (`{ "replace_original": true }`) — commits replacement into Apple Photos.
- `POST /api/photos/{uuid}/shrink-discard` — discards temp compressed preview without touching the original.

---

## Phase 17 Endpoints (1-Click Storage Rescue Suite: 13 New Routes)

- `GET /api/shrink/top-videos?min_mb=100&limit=10` — ranked biggest video candidates with estimated HEVC savings.
- `POST /api/shrink/batch/start` (`{ "uuids": [...], "preset": "balanced", "replace_original": true }`) / `GET /api/shrink/batch/status` / `POST /api/shrink/batch/stop` — sequential background batch shrink queue.
- `GET /api/videos/screen-recordings?min_age_days=90&limit=30` & `POST /api/videos/screen-recordings/batch-shrink` — detect & downgrade old screen recordings to 720p HEVC.
- `GET /api/live-photos/shrink-candidates?limit=30` & `POST /api/photos/{uuid}/live-to-still-replace` — safely replace heavy Live Photos with sharp still frames.
- `GET /api/photos/heavy-uncompressed?min_mb=3&limit=30` & `POST /api/photos/{uuid}/convert-heic-replace` (`{ "quality": 85, "replace_original": true }`) — convert heavy PNG/TIFF/BMP/RAW photos to HEIC (`sips`).
- `POST /api/photos/{uuid}/detect-dead-segments` & `POST /api/photos/{uuid}/trim-replace` (`{ "start_sec": 4.5, "end_sec": 42.0, "replace_original": true }`) — detect dark/pocket intro & outro footage and trim safely.
- `POST /api/rescue/tier-plan` (`{ "target_gb": 50, "include_duplicates": true }`) — unified zero-regret iCloud tier rescue plan across all categories.

---

## Phase 18 Endpoints (Metadata Trust, History & Date Rescue: 6 New Routes)

- `GET /api/shrink/history?limit=50` — all-time `shrink_history` entries with `total_original_bytes`, `total_saved_bytes`, and per-item `date_preserved`, `gps_preserved`, and `albums_restored` flags.
- `POST /api/photos/{uuid}/set-date` (`{ "date_iso": "...", "source_uuid": null, "copy_gps": true, "copy_albums": true }`) — updates an asset's timestamp in Apple Photos via PhotoKit (and optionally copies GPS, favorite & albums from `source_uuid`).
- `GET /api/metadata/whatsapp-date-candidates?limit=50` — detects WhatsApp / forwarded / filename-dated media whose stored Photos date drifts `>= 1.5 days`.
- `POST /api/metadata/fix-dates-batch` (`{ "items": [{ "uuid": "...", "suggested_date_iso": "..." }] }`) — batch-fixes mismatched timestamps via PhotoKit.
- `GET /api/metadata/timezone-drift?limit=50` — detects media whose clock hour drifts `1.0–13.5h` from its filename timestamp.
- `POST /api/metadata/shift-timezone` (`{ "uuids": [...], "offset_hours": 5.5 }`) — shifts capture timestamps cleanly by `offset_hours`.
