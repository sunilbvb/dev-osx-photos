# Complete Feature Guide & How Everything Works

**dev-osx-photos** is a local-first Apple Photos & iCloud storage triage, discovery, memory, and upload suite built with **FastAPI + `osxphotos` + Apple Vision/PhotoKit/AVFoundation** and **Flutter Web / macOS Desktop (`Forui`)**.

Every read operation keeps `Photos.sqlite` strictly **read-only**. Destructive operations always go through Apple's official **PhotoKit** APIs (so deleted photos go to **Recently Deleted** for 30-day recovery) and are tracked in a persistent SQLite audit log.

---

## 1. Library Scanning, Scoring & Anti-Regret Guardrails

### Read-Only `osxphotos` Scanner
- **How it works:** Reads metadata, ML scores (`overall`, `failure`, `noise`, `low_light`, `curation`, `behavioral`), faces, albums, GPS places, EXIF camera tags, and Live Photo paired `.MOV` sizes without mutating `Photos.sqlite` or forcing bulk iCloud downloads.
- **Modes:** `auto` (tries Apple Photos, falls back to Demo Mode), `photos` (live library), and `demo` (26-item synthetic library).
- **Endpoint:** `POST /api/scan`

### Storage-ROI & Quality Tiers
- **Buckets:** `large_video`, `blurry`, `screenshot`, `downloaded_junk` (*No EXIF* chat/web forwards), `burst_extra`, and `keeper`.
- **Tiers:** `best`, `average`, `bad`, `worst`, and `unscored`.
- **ROI Formula:** Ranks items by recoverable size weighted by technical failure/blur/junk confidence so the biggest safe wins appear first.

### Anti-Regret Guardrails
- Automatically protects **Favorites**, **recognized people**, **curated albums**, **high behavioral engagement**, and **OCR-detected receipts/IDs/tickets** so they never get accidentally surfaced as junk.

---

## 2. Smart Visual Search & Background Indexing

### Natural-Language "Ask Library" Search
- **Where:** Top search bar → toggle **Smart Search: ON**.
- **Examples:** `"smile photos"`, `"crying photos"`, `"one eye closed"`, `"eyes closed"`, `"dark photos"`, `"awkward face"`, `"group shots"`, `"surprised"`, `"tilted horizon"`, `"food & dinner"`, `"receipts"`, `"Maya"`, `"Goa Trip album"`, `"2025-01-14"`, `"Jan 2025"`.
- **Endpoint:** `POST /api/search/nl`

### Visual Expression & Lighting Indexer
- **Where:** **Timeline & Goal → Visual Expression & Lighting Indexer** (`Index 100`, `Index 500`, `Index All Cached`, `Stop`).
- **How it works:** Runs a daemon background thread over cached local thumbnails using:
  - Rotation-invariant eye-aspect-ratio and mouth geometry (`VNDetectFaceLandmarksRequest`).
  - Objective-C `NSDictionary` parsing with calibrated thresholds for `VNDetectFaceExpressionsRequest` (`Smile`, `Neutral`, `Disgust`, `Scream`, `Surprise`, `Suspicious`).
  - Calibrated `VNDetectFaceCaptureQualityRequest` (`< 0.12`) so normal thumbnails aren't falsely flagged.
  - Exposure/luminance/blur/horizon telemetry (`very_dark`, `underexposed`, `overexposed`, `soft_blur`, `tilted_horizon`).
- **Endpoints:** `GET /api/visual-stats`, `POST /api/ai/index-job/start`, `GET /api/ai/index-job/status`, `POST /api/ai/index-job/stop`, `POST /api/ai/index-library`, `POST /api/ai/ask-photos`.

### Smart Cleanup Recipes
- 6 seeded one-click NL queries (*Blinking / One Eye Closed*, *Crying / Sad Expressions*, *Smiling & Laughing*, *Very Dark & Pocket Shots*, *Group Shots to Check*, *Chat / Web Junk*) plus **Save Recipe** from any Smart Search query.
- **Endpoints:** `GET /api/recipes`, `POST /api/recipes`, `DELETE /api/recipes/{recipe_id}`

---

## 3. Triage, Safety, Duplicates & Video Tools

### Quick Delete Preference (`Skip App Confirmation`)
- Inside the delete confirmation dialog, check **"Skip this app confirmation for future deletes (Yes to all)"**.
- Persisted in SQLite (`app_settings` table) and shown as a reversible **`Quick Delete: ON`** pill in the top header.
- *Note:* macOS itself always enforces Apple's PhotoKit sheet once per `deleteAssets` call. To see it **only once** for a large cleanup, press `D` (Mark Trash) while reviewing and click **`Delete Now (N)`** once at the end.
- **Endpoints:** `GET /api/settings`, `POST /api/settings`

### Persistent Undo (`Z`)
- Every triage update (`keep`, `trash`, `protect`, `pending`) is recorded in `triage_history` so clicking **Undo** restores the previous state instantly.
- **Endpoint:** `POST /api/triage/undo`

### Safe Delete Readiness Score
- Checks pending trash batches before deletion and computes a `0–100` confidence score, flagging any Favorites, recognized people, albums, or sensitive documents.
- **Endpoint:** `POST /api/delete/readiness`

### Near-Duplicate & Burst Clustering + Duplicate Videos
- **Photo Clusters:** Uses Apple Vision feature prints (`VNGenerateImageFeaturePrintRequest`) & perceptual dHash to group similar shots captured within a time window and pick the sharpest Winner.
- **Duplicate Videos:** Groups probable duplicate videos (forwarded WhatsApp clips, screen recordings) by file size & filename similarity.
- **Super-Winner Explainer:** Ranks candidate shots and explains clearly why the top shot wins.
- **Endpoints:** `GET /api/clusters`, `POST /api/clusters/build`, `POST /api/clusters/{cluster_id}/trash-extras`, `POST /api/clusters/{cluster_id}/ai-pick`, `GET /api/videos/duplicates`, `POST /api/photos/super-winner`

### Side-by-Side Twin Compare
- From any photo detail modal, click **Compare Twins** to view same-window shots side by side with a **`Recommended Keep`** badge and instant Keep / Trash / Delete buttons.
- **Endpoint:** `GET /api/photos/{uuid}/twins`

### Video Storyboards, H.264 Proxy Cache, Archive & Highlight Clipper
- **Storyboard Preview:** 6-frame `AVFoundation` grid for local videos, or a crisp centered `1280×720` poster for iCloud-offloaded videos.
- **H.264 Proxy Stream:** On-demand `720p` MP4 proxy cached in `.cache/videos/` via `avconvert` for smooth browser playback with dark-themed native controls (`color-scheme: dark`).
- **Archive / Shrink:** Copy or compress large videos to 1080p HEVC via `avconvert`.
- **Highlight Clipper:** Trim `1–60s` clips for Status/Reels sharing (via `ffmpeg` when installed).
- **Live Photo Still Export:** Safely export just the sharp still image of a Live Photo without deleting the original.
- **Endpoints:** `GET /api/photos/{uuid}/storyboard`, `GET /api/photos/{uuid}/video`, `GET /api/photos/{uuid}/video-proxy`, `POST /api/photos/{uuid}/rescue`, `POST /api/photos/{uuid}/trim`, `POST /api/photos/{uuid}/export-still`

### Direct Photo & Video Download
- Click **Download** inside the photo/video detail modal or on the **Best Moments** `#1 Top Pick` spotlight card to save the original photo (`.HEIC`, `.JPG`, `.PNG`) or video (`.MOV`, `.MP4`) directly to your Downloads folder—fetching from iCloud via PhotoKit if offloaded.
- **Endpoint:** `GET /api/photos/{uuid}/download` (`?as_jpeg=true` optional for photos)

### Zoom & Open in Photos.app
- **Cursor/Center-Anchored Zoom:** Double-click, `+`/`-`/`0`, or 2-finger trackpad pinch zooms directly around the cursor/click spot with boundary clamping so photos never drift off-screen or show white clipping margins.
- **Open in Photos (`O`):** Runs a fast, bounded (5s timeout) AppleScript `spotlight media item id "<uuid>/L0/001"` to open and highlight the exact photo in `Photos.app`, falling back cleanly to Finder (`open -R`) or activating `Photos.app`.
- **Endpoint:** `POST /api/photos/{uuid}/open`

---

## 4. Best Moments, Memories & Sharing

### Best Moments & Status Picks
- **Where:** Left sidebar → **Best Moments**.
- **How it works:** Enter any partial person name (e.g. `"anjali"` matches `"Anjali Akka"`) or tap a quick-pick chip. Ranks non-trash photos `0–100` using Apple ML scores, `is_favorite`, `quality_tier`, positive expression tags (`smiling`, `laughing`, `well_exposed`), and recency while strongly penalizing blinks, crying, dark, blurry, or junk shots.
- Features a **`#1 Top Pick` spotlight card**, live pill filtering, **`Photos Only` / `Photos + Videos`** toggle, and **`Then vs Now`** multi-year comparison card.
- **Endpoints:** `GET /api/people/best`, `GET /api/people/then-now`

### Smart Face-Centered Status Crops (`9:16` / `1:1` / `4:5`)
- Uses Apple Vision `VNDetectFaceRectanglesRequest` to keep the largest face centered when cropping for WhatsApp Status (`9:16`), Profile DP (`1:1`), or Portrait (`4:5`).
- **Endpoint:** `GET /api/photos/{uuid}/status-crop`

### Collages, Birthday / Event Packs & ZIP Export
- **Collage Maker:** Stitches up to 9 top picks into a clean labeled grid JPEG (`POST /api/memories/collage`).
- **Event Pack Export:** Exports top picks + `00_collage.jpg` into a local folder (`POST /api/memories/event-pack`).
- **ZIP Bundle Export:** Streams a downloadable `.zip` containing JPEGs + `manifest.json` for any album or person (`POST /api/export/zip`).

---

## 5. People & Faces Gallery, Hide Person & iOS Sync Checklist

- **Where:** Left sidebar → **People & Faces**.
- **Cropped Face Avatars:** Auto-cropped square face portraits cached in `.cache/faces/` (`GET /api/people/face/{uuid}`).
- **App-Level Hide / Hide Permanently:** Persisted in `person_prefs` (`visible`, `hidden`, `hidden_permanent`). Automatically filters hidden people and Apple's `_UNKNOWN_` placeholder out of **Best Moments** and **Auto-Organize Inbox**.
- **Custom Alias:** Rename any person inside the app without modifying `Photos.sqlite` (`POST /api/people/alias`).
- **Hidden Persons Tab & iOS Sync Checklist:**
  - View every hidden person's face avatar, hide mode (`Hidden` vs `Permanent`), and photo count, with 1-click **Unhide / Restore**.
  - Track manual mirroring on iPhone/iPad with **`Mark Done on iPhone` / `Done on iPhone ✓`** (`POST /api/people/ios-sync`) and **`Copy Checklist for iPhone`** (ready to paste into Apple Notes/Reminders).
- **Endpoints:** `GET /api/people/gallery`, `POST /api/people/visibility`, `POST /api/people/alias`, `POST /api/people/ios-sync`, `GET /api/people/face/{uuid}`

---

## 6. Upload to iCloud Photos (with Duplicate Check & EXIF Fixer)

- **Where:** Left sidebar → **Upload to iCloud**.
- **How it works:**
  1. Click **`Choose Files...`** or **`Choose Folder...`** to open the **native macOS Finder dialog** (zero path typing, zero browser copying even for multi-GB videos), or type/click a quick folder (`Desktop`, `Downloads`, `Pictures`).
  2. Preview **real photo & video thumbnails** right in each row (powered by `AVFoundation` upright video frames), and **click any item** to open a zoomable photo preview or playable local video clip before uploading.
  3. Checks every file against your scanned library (`Exact match` by filename + size, or `Same filename` with different size).
  4. Choose per-file or bulk actions: **`Skip`** *(recommended)*, **`Import as Copy`**, or **`Replace (Safe)`** (imports new copy & moves old copy to *Recently Deleted*).
  5. Optionally assign a **Target Album** and check **"Move local source files to macOS Trash after verified upload"**.
  6. Imports via native **PhotoKit** so macOS automatically syncs everything to **iCloud Photos**, recording imports in `upload_log` for instant duplicate detection on re-check.
- **EXIF Date Check & Fixer:** Inspect `DateTimeOriginal` and stamp corrected capture dates onto clean JPEG copies without modifying source files.
- **Endpoints:** `POST /api/upload/pick`, `GET /api/upload/preview`, `GET /api/upload/media`, `POST /api/upload/check`, `POST /api/upload/commit`, `POST /api/upload/exif-check`, `POST /api/upload/exif-fix`

---

## 7. Discover, Vault, Incremental Backup & Studio

### Discover & Backup Hub
- **Storage Forecast & Monthly Trend:** Projects months until your next iCloud tier (`50 GB` / `200 GB` / `2 TB` / `6 TB`) based on recent monthly GB growth (`GET /api/analytics/forecast`).
- **On This Day Throwbacks:** Photos taken on today's `MM-DD` across previous years (`GET /api/memories/on-this-day`).
- **Places & Locations:** Aggregated counts, sizes, and GPS coordinates by place (`GET /api/places/summary`).
- **Incremental SSD / Folder Backup:** Copies only new/unbacked-up items into an organized `YYYY/MM/` folder tracked in `backup_log` (`POST /api/backup/plan`, `POST /api/backup/run`).
- **Protected Vault:** Lists OCR-detected IDs, passports, receipts, and tickets with 1-click folder backup (`GET /api/vault/docs`, `POST /api/vault/backup`).
- **Multi-Library Discovery:** Lists `.photoslibrary` bundles in `~/Pictures/` (`GET /api/libraries`).

### Studio & Smart Tools Hub
- **Together With:** Pick 2+ people to see shared photos ranked by quality + year-by-year timeline (`GET /api/people/together`).
- **Memory Storyteller:** Generates chronological highlight recaps with captions and scores (`POST /api/memories/story`).
- **Auto-Organize Inbox:** Suggests smart albums for un-albumed items (`GET /api/albums/suggestions`).
- **Smart Cache Manager:** Shows exact disk usage of `.cache/thumbs/`, `.cache/videos/`, and `.cache/storyboards/` with 1-click **Clear Video Proxies / Clear Storyboards / Clear All Cache** (`GET /api/cache/stats`, `POST /api/cache/clear`).

### Power-User Shortcuts & Automation
- **`⌘K` Command Palette:** Jump to any view, person, album, smart recipe, or action.
- **`?` Cheat Sheet:** Displays all keyboard shortcuts.
- **Deletion Audit Log & CSV Export:** Persistent history of deleted batches with downloadable CSV (`GET /api/audit-log`, `GET /api/audit-log/export`).
- **Automated Cleanup Rules (Dry-Run):** Built-in rules for 90+ day non-doc screenshots, large chat junk, OTP screenshots, and very low quality shots (`GET /api/cleanup/rules/dry-run`).
- **Screenshot Auto-Categories:** Splits screenshots into temporary junk vs protected records (`GET /api/screenshots/categories`).
- **Disk Usage Breakdown:** Visual proportional breakdown by bucket, media type, and top albums (`GET /api/analytics/storage-breakdown`).

---

## 8. Photos.app UX, Smart Albums, World Map & Power Tools (Phase 12)

- **Media Types & Utilities Queues:** Filter directly by **Favorites**, **Videos**, **Live Photos**, **Places / GPS**, **No Location**, **Un-albumed**, **No People**, and **No Date**, and sort chronologically by **Newest** or **Oldest** (`GET /api/photos`).
- **Interactive World Map:** Clustered GPS pins plotted across a zoom-free coordinate canvas with thumbnail previews and one-click place filtering (`GET /api/places/map`).
- **3-Mode View Switcher & Responsive Drawer:** Switch between **Comfortable Grid**, **Compact Photos.app Wall**, and **List View** (with automatic monthly headers on `Newest`/`Oldest`), plus a slide-over navigation drawer below `920px`.
- **Saved Smart Albums & Persistent Preferences:** Pin any filter combination as a sidebar **Smart Album** (`GET/POST/DELETE /api/smart-albums`), and persist view mode, default sort, info panel visibility, and Quick Delete state (`GET/POST /api/settings`).
- **Lightbox Power Tools:** Horizontal filmstrip scrubber, `I` inspector toggle, clickable Album/People chips, Apple Maps GPS link copy, Ken Burns **Slideshow**, non-destructive **Rotate L/R & Auto-Enhance** copy saver (`POST /api/photos/{uuid}/adjust`), and **Video Frame Grabber** (`GET /api/photos/{uuid}/frame`, `POST /api/photos/{uuid}/grab-frame`).
- **Power Triage & Space Impact:** `Shift+Click` range select, **Invert**, **Copy Names**, **Compare (2–4)** synchronized split compare, bulk **ZIP** export (`POST /api/export/zip`), live **What-If Space Impact** (`POST /api/delete/impact`), Session Recap badge, and floating background task tray.
- **Upload Quick Paste:** One-click **Paste Path** button inside **Upload to iCloud** alongside native Finder pickers and quick folders.

---

## 9. Everyday Essentials for Normal Users (Phase 13)

- **Easy Wins & Library Health Score:** Friendly **0–100 Library Health** home screen highlighting top one-click cleanup and organization steps in plain English (`GET /api/easy-wins`).
- **Quick Clean Deck:** Card-by-card, distraction-free cleanup view with big **Trash (`D`/`←`)**, **Skip (`Space`)**, **Protect (`P`)**, **Keep (`K`/`→`)**, **Undo (`Z`)**, progress bar, and live space freed counter.
- **Review Trash Safety Sheet:** Clicking **Delete Now (N)** opens a visual review sheet showing every staged item, safety warnings (Favorites / People / Albums), 1-click **Restore**, and live Space Impact before moving items to Recently Deleted (`GET /api/trash/review`).
- **Personal Memory Notes:** Jot searchable notes/captions on any photo or video inside the detail viewer — stored in `user_notes` so they survive re-scans without ever touching `Photos.sqlite` (`POST /api/photos/{uuid}/note`).
- **Privacy-Safe Share (`Share Clean (No GPS)`):** Downloads a resized (`1600px`) WhatsApp/social-ready JPEG with all GPS and camera EXIF metadata stripped (`GET /api/photos/{uuid}/share-clean`).
- **Upcoming Birthdays Reminder:** Save friends/family birthdays inside **Easy Wins** and jump straight to their **Best Moments** for WhatsApp Status (`GET /api/people/birthdays`, `POST /api/people/birthday`, `DELETE /api/people/birthday/{name}`).
- **Smart Album Management:** Delete any pinned Smart Album directly from the sidebar with one click.

---

## 10. Situation-Aware Album Suggestions (Approval-Based Creator)

- **Never Auto-Creates:** Groups un-albumed photos into smart album proposals across **Trips & Places**, **Event Days**, **People Together**, **Situations** (*Celebrations & Parties*, *Food & Dining Out*, *Pets & Animals*, *Nature, Beaches & Hills*), **Favorites**, and **Receipts & Screenshots** (`GET /api/albums/suggestions`).
- **Preview, Rename & Cherry-Pick:** Click **Review & Create** on any mosaic card to rename the album and check/uncheck individual photos before clicking **`Yes, Create Album`** — only then does native PhotoKit create the real album inside Apple Photos (`POST /api/albums/suggestions/create`).
- **Dismiss & Restore:** Click **Not Now** to hide a suggestion permanently in SQLite (`dismissed_album_suggestions`), or **Restore Dismissed** anytime (`POST /api/albums/suggestions/dismiss`, `POST /api/albums/suggestions/reset-dismissed`).


---

## 11. Next-Gen Photo OS — Smart Search, Auto-Organize & Cloud Backup (Phase 15)

Open **Workspace → Power Hub (Phase 15)** (plus new viewer & sidebar actions):
- **Year Wrapped & Shareable PNG:** Yearly summary (`total_items`, photos vs videos, size, favorites, top person, top place, busiest month) + downloadable `1080×1080` PNG card (`GET /api/memories/wrapped`, `GET /api/memories/wrapped/card`).
- **Cloud Backup Hub & Drift Detector:** Auto-detects mounted **iCloud Drive**, **Google Drive**, **OneDrive**, **Dropbox**, and **Local/SSD** folders, runs incremental `YYYY/MM/` backups with `manifest.json` (`GET /api/cloud-backup/targets`, `POST /api/cloud-backup/plan`, `POST /api/cloud-backup/run`), and audits missing/extra files (`POST /api/backup/drift`).
- **Automatic Organization & Custom Rules Builder:** One-click dry-run plan over un-albumed photos (`POST /api/organize/auto-plan`) plus custom cleanup rules (`GET/POST/DELETE /api/cleanup/custom-rules`, `POST /api/cleanup/custom-rules/{rule_id}/run`).
- **Receipt & Expense Extractor (CSV):** Parses currency amounts from OCR'd receipts/invoices and exports a clean CSV (`GET /api/receipts/expenses`, `GET /api/receipts/expenses/export`).
- **Family Photo Pack (Zero-Duplicate Share):** Tracks sent photos per recipient in `shared_packs` so subsequent exports only include *new* photos (`POST /api/share/family-pack`).
- **14-Day Quarantine Waiting Room:** Cool down uncertain photos before deletion (`GET /api/quarantine`, `POST /api/quarantine/add`, `POST /api/quarantine/release`).
- **Exact Duplicates & Heavy Live Photos:** SHA-256 / size+name exact duplicate finder (`GET /api/duplicates/exact`) and Live Photo `.MOV` overhead ranker (`GET /api/live-photos/heavy`).
- **Smart Search Upgrades:** Color/Mood search (`GET /api/search/moods`), **Ask AI** about a single photo in the viewer (`POST /api/photos/{uuid}/ask`), and **Redact Copy** to mask sensitive screenshots (`POST /api/photos/{uuid}/redact`).
- **Memories MP4 Reel Export:** Renders 1080p MP4 slideshows via `ffmpeg` (with storyboard preview fallback) (`POST /api/memories/reel`).
- **Multi-Library Quick Switcher:** Sidebar **Switch Library** dialog listing `.photoslibrary` bundles in `~/Pictures/`.


---

## 12. 1-Click Smart Video Shrink & Replace in iCloud (Phase 16)

Open any video in the **Lightbox Viewer** → click **`Shrink & Replace`**:
- **1-Click Automatic Pipeline:** Streams offloaded originals directly from iCloud via native PyObjC **`PHAssetResourceManager`** (atomic `.part` writes, 30-min timeout, live `Downloading from iCloud: X%...` progress, and real error propagation without `osxphotos.photokit`/`photoscript`), compresses with **`ffmpeg` H.265 (`-c:a copy`, exact original audio)** or native **Apple Silicon `avconvert` HEVC**, preserves the original **`creationDate`**, **GPS location**, **favorite flag**, and **all album memberships** (e.g., `Gadag Office`), and safely moves the giant original to **Recently Deleted (30-day recovery)**.
- **3 Presets:** **Balanced (`1080p HEVC`, ~75–85% smaller)**, **High Quality (~50–70% smaller)**, and **Max Savings (`1080p/720p`, ~82–92% smaller)**.
- **Zero-Regret Guard:** Refuses to replace if the compressed file is not meaningfully smaller (`< 95%` of original), and supports **Keep original alongside shrunk copy**.
- **Endpoints:** `GET /api/photos/{uuid}/shrink-estimate`, `POST /api/photos/{uuid}/shrink-replace`, `GET /api/photos/{uuid}/shrink-status`, `GET /api/photos/{uuid}/shrink-compare`, `GET /api/photos/{uuid}/shrink-compare-frame`, `POST /api/photos/{uuid}/shrink-confirm-replace`, `POST /api/photos/{uuid}/shrink-discard`.

---

## 13. 1-Click Storage Rescue Suite (Phase 17)

Open **Workspace → Storage Rescue** (plus upgraded **`VideoShrinkDialog`**):
- **iCloud Tier Rescue Planner:** Pick a target tier (`50 GB` / `200 GB` / `2 TB`) to get a single zero-regret plan combining video shrinking, screen recording downgrades, PNG/RAW → HEIC, Live → Still, and exact duplicate removal without deleting real memories.
- **Batch "Shrink Top Biggest Videos" Queue:** Shrink multiple giant videos sequentially in the background with live per-item status, aggregate saved bytes, and safe Stop/skip handling.
- **Downgrade Old Screen Recordings:** Detects `90+ day` old screen recordings and batch-compresses them to crisp 720p HEVC (`max_savings`).
- **Live Photo → Sharp Still Replace:** Keeps the sharp still frame, preserves date/GPS/favorite/albums, and moves the bulky Live Photo to *Recently Deleted* (30-day recovery).
- **Heavy PNG / RAW → HEIC:** Converts bulky uncompressed images via macOS `sips` with the `< 95%` zero-regret guard and metadata preservation.
- **Auto-Trim Dead Intro/Outro & Pocket Footage:** Scans sampled frames via `AVFoundation` inside `VideoShrinkDialog` to detect dark intros/outros and trim them in 1 click.
- **Before vs After Frame & Spec Verification:** Optional checkbox in `VideoShrinkDialog` pauses before replacement to compare side-by-side frames, resolution, codec, audio preservation, and byte savings.

---

## 14. Metadata Trust, Shrink History & Date Rescue (Phase 18)

- **4-Layer Timestamp & Metadata Lock:** Every shrink/replace/archive uses `avconvert --disableMetadataFilter`, `ffmpeg -map_metadata 0 -metadata creation_time=... -movflags +faststart+use_metadata_tags`, filesystem `os.utime`/`SetFile`, and a post-import PhotoKit double-lock preserving `creationDate`, GPS, `isFavorite`, `isHidden`, `albums`, and local `user_note`.
- **2-Step Pre-Delete Verification:** Imports and verifies the new asset *first* (exists, non-zero duration, matching `creationDate` within 2s) before ever moving the original to *Recently Deleted*.
- **Shrink History Log:** Persistent `shrink_history` table in **Storage Rescue → Shrink History** showing all-time space saved plus `Date ✓`, `GPS ✓`, and `Albums ✓` badges (`GET /api/shrink/history`).
- **Date & Timezone Rescue:** In **Storage Rescue → Date & Timezone Rescue**, fix WhatsApp/filename-mismatched dates in 1 click, shift timezone-drifted timestamps cleanly, or repair any single asset's date/GPS/albums via `POST /api/photos/{uuid}/set-date`.
