# Roadmap

## Phase 1 — Foundation & Safe Triage (Implemented)
- [x] Read-only `osxphotos` scanner with `auto`, `photos`, and `demo` modes
- [x] Storage-ROI scoring, quality tiers (`best`/`average`/`bad`/`worst`), and Anti-Regret Guardrails
- [x] Existing Apple Photos albums view + `Photos Only` / `Videos Only` filtering
- [x] Persistent SQLite cache preserving user triage choices and AI/OCR annotations
- [x] Cached thumbnail serving + instant `Open in Photos.app` + direct PhotoKit deletion (`Recently Deleted`)
- [x] Flutter Web + `Forui` dashboard with System / Light / Dark themes, zoomable detail modal, and native macOS Desktop support

## Phase 2 — Near-Duplicate Clustering & Bulk Triage (Implemented)
- [x] Apple Vision feature print (`VNGenerateImageFeaturePrintRequest`) & perceptual dHash burst/similarity clustering
- [x] Automatic "Winner" selection + 1-click **"Trash Extras"** per cluster
- [x] Multi-select bulk action bar (`Select All`, `Keep`, `Trash`, `Delete`, `AI/OCR`) + **Rapid Triage** preloaded deck

## Phase 3 — On-Device OCR, Local AI & Smart Video Rescue (Implemented)
- [x] Apple Vision OCR (`VNRecognizeTextRequest`) for notes, receipts, and IDs + searchable OCR text
- [x] Local VLM support via **Ollama** (`qwen2.5vl`, `gemma3`, `llava`)
- [x] 6-frame `AVFoundation` video storyboard strips + video archive & 1080p HEVC compression (`avconvert`)

## Phase 4 — Opt-In Frontier AI & Storage Rescue Goals (Implemented)
- [x] Swappable `AiConfig` supporting **Gemini** & **OpenAI** with 3×3 contact-sheet "Best-of-N" cluster picking and PII privacy gate
- [x] Yearly timeline analytics & **"Free X GB" Goal Mode** cleanup planner
- [x] Native `mlx-vlm` direct in-process Apple Silicon VLM runner (optional `pip install mlx-vlm`, in addition to Ollama HTTP)

## Phase 5 — Smart Clutter Filters, Trips, NL Search & Audit Digest (Implemented)
- [x] **Non-Camera / Downloaded & Chat Junk Filter:** Detects `No EXIF` forwarded/downloaded images into `downloaded_junk`
- [x] **Live Photo Storage Analyzer:** Tracks `is_live_photo` count and paired `.MOV` byte overhead (`live_video_bytes`)
- [x] **Natural-Language Library Search (`Ask Library`):** Parses queries like `"blurry Goa without family"` or `"whatsapp junk"` via `POST /api/search/nl`
- [x] **Trip & Event Mode:** Chronological + GPS/place clustering via `GET /api/trips`
- [x] **Deletion Audit Log & Weekly Cleanup Digest:** Persistent `deletion_audit` history + CSV export (`/api/audit-log/export`) + `--digest [--notify]` CLI and `deploy/macos/com.devosxphotos.digest.plist`

## Phase 6 — Background Visual Indexing, Recipes & Twin Compare (Implemented)
- [x] **Rotation-Invariant Expression & Eye Geometry:** Fixed tilted-face EAR/lip geometry and calibrated Apple Vision expression parsing (`smiling`, `crying_or_distressed`, `one_eye_closed`, `eyes_closed`, `group_shot`, `surprised`, `suspicious`)
- [x] **Background Visual Indexer & Live Coverage UI:** Daemon-threaded indexer (`indexer.py`) with `Index 100` / `Index 500` / `Index All Cached` / `Stop`, live ETA, and clickable tag pills
- [x] **Smart Cleanup Recipes:** Seeded and user-saved 1-click NL cleanup queries (`/api/recipes` + `Save Recipe` in Smart Search)
- [x] **Side-by-Side Twin Compare:** Compare same-window shots directly from the detail modal with `Recommended Keep` scoring and instant Keep/Trash/Delete actions

## Phase 7 — Best Moments, Instant Proxy, Smart Automation & Shortcuts (Implemented)
- [x] **Best Moments & Status Picks:** Rank flattering, sharp, smiling photos per person (`GET /api/people/best`) with `#1 Top Pick` spotlight card, live name filtering, and `Photos + Videos` toggle
- [x] **Memories & Sharing Suite:** Face-centered `9:16` / `1:1` / `4:5` smart status crops (`/api/photos/{uuid}/status-crop`), grid collage generator (`/api/memories/collage`), Birthday/Event Pack folder export (`/api/memories/event-pack`), and `Then vs Now` pairings (`/api/people/then-now`)
- [x] **Video Proxy, Still Export & Duplicate Videos:** On-demand 720p H.264 MP4 proxy cache (`/api/photos/{uuid}/video-proxy`), safe Live Photo still export (`/api/photos/{uuid}/export-still`), and duplicate video detection (`/api/videos/duplicates`)
- [x] **Triage Undo, Cleanup Rules & Screenshot Auto-Categories:** Persistent `triage_history` undo stack (`POST /api/triage/undo`), dry-run automated cleanup rules (`/api/cleanup/rules/dry-run`), OCR screenshot categorization (`/api/screenshots/categories`), and visual disk usage breakdown (`/api/analytics/storage-breakdown`)
- [x] **Power-User UX:** `⌘K` Command Palette, `?` Keyboard Shortcuts cheat sheet, centered/cursor-anchored trackpad pinch zoom, and Quick Delete preference

## Phase 8 — Upload to iCloud Photos, Discover, Vault & Incremental Backup (Implemented)
- [x] **Upload to iCloud Photos with Duplicate Check:** Native PhotoKit import (`/api/upload/check`, `/api/upload/commit`) with `Skip`, `Import as Copy`, `Replace (Safe)` bulk/per-file controls, optional target album, and optional move-local-to-Trash after verified upload
- [x] **On This Day Throwbacks & Places Explorer:** `/api/memories/on-this-day` and `/api/places/summary` inside the new **Discover & Backup** view
- [x] **Storage Forecast & Monthly Trend:** `/api/analytics/forecast` projecting months until the next iCloud tier (`50 GB` / `200 GB` / `2 TB` / `6 TB`)
- [x] **Protected Vault & Incremental SSD Backup:** OCR sensitive docs review + backup (`/api/vault/docs`, `/api/vault/backup`), incremental `YYYY/MM/` backup tracking (`/api/backup/plan`, `/api/backup/run`), and album/person ZIP export (`/api/export/zip`)

## Phase 9 — Studio & Flagship Photo OS Tools (Implemented)
- [x] **Together With (Multi-Person Memories & Timeline):** `/api/people/together` ranks shared photos across 2+ people with year-by-year counts
- [x] **Memory Storyteller:** `/api/memories/story` builds chronological highlight recaps with captions & scores
- [x] **Auto-Organize Inbox:** `/api/albums/suggestions` groups un-albumed photos into suggested albums
- [x] **Super-Winner Explainer:** `/api/photos/super-winner` explains which near-identical shot to keep and why
- [x] **Safe Delete Readiness & Smart Cache Manager:** `/api/delete/readiness` (0–100 safety score) + `/api/cache/stats` & `/api/cache/clear` to reclaim proxy/storyboard disk space safely

## Phase 10 — EXIF Time-Machine, Video Clipper & Multi-Library Discovery (Implemented)
- [x] **EXIF Date Check & Stamp:** `/api/upload/exif-check` & `/api/upload/exif-fix` inspect and stamp corrected capture dates onto JPEG copies before iCloud import
- [x] **Video Highlight Clipper:** `/api/photos/{uuid}/trim` trims 1–60s highlight clips for Status/Reels sharing (via `ffmpeg` when installed; clean demo simulation)
- [x] **Multi-Library Discovery:** `/api/libraries` discovers `.photoslibrary` bundles in `~/Pictures/` safely

## Phase 11 — People & Faces Gallery + Hide / Hidden Persons Vault (Implemented)
- [x] **Cropped Face Avatar Gallery:** `/api/people/gallery` & `/api/people/face/{uuid}` render Apple Vision face-cropped circular portraits cached in `.cache/faces/` (hides `_UNKNOWN_` by default with toggle)
- [x] **Hide & Hide Permanently (App-Level, iOS-Style):** Persistent `person_prefs` table (`/api/people/visibility`, `/api/people/alias`) filters hidden people out of Best Moments and Auto-Organize Inbox
- [x] **Hidden Persons Tab & Restore:** Dedicated `Hidden Persons` tab shows every hidden face with 1-click **Unhide / Restore** and **Open in Photos** shortcut

## Phase 12 — Photos.app UX, World Map, Smart Albums, Non-Destructive Edits & Power Tools (Implemented)
- [x] **Media Types & Utilities Queues:** `Favorites`, `Videos`, `Live Photos`, `Places / GPS`, `No Location`, `Un-albumed`, `No People`, `No Date`, and `Oldest` chronological sort
- [x] **Interactive World Map View:** Clustered GPS pins plotted via `GET /api/places/map` with thumbnail preview cards and one-click place filtering
- [x] **3-Mode View Switcher & Responsive Drawer:** Comfortable Grid, Compact Photos.app Wall, and List View with monthly headers (`Newest` / `Oldest`) + slide-over navigation drawer below `920px`
- [x] **Saved Smart Albums & Persistent Preferences:** Pin custom filter combos (`GET/POST/DELETE /api/smart-albums`) and persist view mode, default sort, and info panel state (`GET/POST /api/settings`)
- [x] **Lightbox Power Upgrades:** Horizontal filmstrip scrubber, `I` info panel toggle, clickable Album/People chips, Apple Maps GPS copy link, Ken Burns **Slideshow**, non-destructive **Rotate / Auto-Enhance** copy saver (`POST /api/photos/{uuid}/adjust`), and **Video Frame Grabber** (`GET /api/photos/{uuid}/frame`, `POST /api/photos/{uuid}/grab-frame`)
- [x] **Power Triage & Space Impact:** `Shift+Click` range select, `Invert`, `Copy Names`, `Compare (2–4)` synchronized split compare, bulk **ZIP** export (`uuids` in `POST /api/export/zip`), live **What-If Space Impact** (`POST /api/delete/impact`), Session Recap badge, and floating background task tray

## Phase 13 — Everyday Essentials for Normal Users (Implemented)
- [x] **Easy Wins & Library Health Score:** Plain-English 0–100 health score & one-click next-step cards (`GET /api/easy-wins`)
- [x] **Quick Clean Deck:** Card-by-card triage deck with `Keep`/`Trash`/`Protect`/`Skip`, `Undo`, progress bar, and live space freed counter
- [x] **Review Trash Safety Sheet:** Visual pre-delete review with Favorite/People/Album warnings, 1-click **Restore**, and live space impact (`GET /api/trash/review`)
- [x] **Searchable Personal Memory Notes:** Local `user_notes` table surviving re-scans and searchable from the main search bar (`POST /api/photos/{uuid}/note`)
- [x] **Privacy-Safe Share (No GPS):** Downloads resized WhatsApp/social-ready JPEGs with all EXIF/GPS metadata stripped (`GET /api/photos/{uuid}/share-clean`)
- [x] **Upcoming Birthdays Reminder:** Save birthdays and jump straight to Best Moments (`GET/POST/DELETE /api/people/birthday*`) + inline Smart Album delete buttons

## Phase 14 — Situation-Aware Album Suggestions (Approval-Based Creator)
- [x] **Smart Proposals (Never Auto-Creates):** Detects Trips, Event Days, People Together, Celebrations/Food/Pets/Nature situations, Yearly Favorites, and Docs/Screenshots (`GET /api/albums/suggestions`)
- [x] **Review, Rename, Cherry-Pick & Confirm:** Mosaic preview cards + confirmation dialog where users rename and uncheck photos before clicking **`Yes, Create Album`** to create it via PhotoKit (`POST /api/albums/suggestions/create`)
- [x] **Dismiss & Restore:** Persistent `dismissed_album_suggestions` table (`POST /api/albums/suggestions/dismiss`, `POST /api/albums/suggestions/reset-dismissed`)

## Phase 15 — Next-Gen Photo OS: Smart Search, Auto-Organize & Cloud Backup (Implemented)
- [x] **Year Wrapped & Shareable PNG** (`GET /api/memories/wrapped`, `/card`)
- [x] **Cloud Backup Hub & Drift Detector** (iCloud Drive, Google Drive, OneDrive, Dropbox, Local SSD + `POST /api/backup/drift`)
- [x] **Auto-Organize Plan & Custom Cleanup Rules Builder** (`POST /api/organize/auto-plan`, `/api/cleanup/custom-rules*`)
- [x] **Receipt Expense Extractor (CSV) & Sensitive Screenshot Redaction** (`/api/receipts/expenses*`, `/api/photos/{uuid}/redact`)
- [x] **14-Day Quarantine, Exact Duplicates & Heavy Live Photos** (`/api/quarantine*`, `/api/duplicates/exact`, `/api/live-photos/heavy`)
- [x] **Family Pack (Zero-Duplicate), Memories MP4 Reel, Ask One Photo, Mood Search & Library Switcher**

## Phase 16 — 1-Click Smart Video Shrink & Replace in iCloud (Implemented)
- [x] **1-Click Pipeline (`video_shrink.py`):** Auto-downloads offloaded iCloud video, compresses with `ffmpeg` H.265 (`-c:a copy`) or native Apple Silicon `avconvert` HEVC, preserves `creationDate`, GPS `location`, `favorite`, and album memberships, and safely replaces original into *Recently Deleted* (30-day recovery)
- [x] **Native PyObjC PhotoKit Streaming (`photos_adapter.py`):** Replaced broken `osxphotos.photokit`/`photoscript` imports with `ensure_photokit_authorized()` and `PHAssetResourceManager.writeDataForAssetResource_toFile_...` with live `Downloading from iCloud: X%...` progress, atomic `.part` writes, 30-min timeout, and real error propagation
- [x] **3 Presets + Live Progress Dialog (`video_shrink_dialog.dart`):** Balanced, High Quality, Max Savings with pre-flight size estimate, safety guard (`< 95%` check), and background status polling
- [x] **Power Hub Alignment Fix:** Top-aligned `PowerHubView` inside `FScaffold`

## Phase 17 — 1-Click Storage Rescue Suite (Implemented)
- [x] **Batch Shrink Top Biggest Videos Queue:** Sequential background worker with live progress, skip-on-error safety, and Stop control (`/api/shrink/top-videos`, `/api/shrink/batch/*`)
- [x] **Live Photo → Sharp Still & Heavy PNG/RAW → HEIC:** Safe metadata/album-preserving PhotoKit replacements with 30-day recovery (`/api/live-photos/shrink-candidates`, `/api/photos/{uuid}/live-to-still-replace`, `/api/photos/heavy-uncompressed`, `/api/photos/{uuid}/convert-heic-replace`)
- [x] **Auto-Trim Dead Intro/Outro & Old Screen Recordings:** `AVFoundation` luminance detection + safe trim/replace, and 720p HEVC downgrade queue for 90+ day old screen recordings (`/api/photos/{uuid}/detect-dead-segments`, `/api/photos/{uuid}/trim-replace`, `/api/videos/screen-recordings*`)
- [x] **Smart iCloud Tier Rescue Planner & Before/After Verification:** Zero-regret combined tier rescue plan (`/api/rescue/tier-plan`) + optional `verify_before_replace` frame/spec scrubber in `VideoShrinkDialog` (`shrink-compare*`, `shrink-confirm-replace`, `shrink-discard`)

## Phase 18 — Metadata Trust, Shrink History & Date Rescue (Implemented)
- [x] **4-Layer Timestamp Lock & 2-Step Pre-Delete Verification:** `avconvert --disableMetadataFilter`, `ffmpeg creation_time`, `os.utime`/`SetFile`, post-import PhotoKit verification (non-zero duration, matching date `<= 2s`), `isHidden` & `user_note` carry-over before touching originals
- [x] **Shrink History Log (`shrink_history`):** Persistent record of every replaced asset with all-time saved GB and `Date ✓`/`GPS ✓`/`Albums ✓` badges (`/api/shrink/history`)
- [x] **1-Click Date Repair, WhatsApp Date Rescue & Timezone Drift:** Fix single/batch mismatched timestamps and timezone offsets via native PhotoKit (`/api/photos/{uuid}/set-date`, `/api/metadata/whatsapp-date-candidates`, `/api/metadata/fix-dates-batch`, `/api/metadata/timezone-drift`, `/api/metadata/shift-timezone`)
