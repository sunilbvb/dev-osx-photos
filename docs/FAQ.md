# Frequently Asked Questions (FAQ)

---

### Safety, Privacy & Permissions

**1. Can `dev-osx-photos` corrupt my Apple Photos library?**
No. `Photos.sqlite` is opened strictly **read-only**. All modifications (creating albums, importing photos, or deleting items) go exclusively through Apple's official **PhotoKit** framework.

**2. Are deleted photos gone forever immediately?**
No. Every deletion moves items to Apple Photos' **Recently Deleted** album, where they remain recoverable for **30 days**. You only free iCloud space immediately if you manually empty *Recently Deleted* in Photos.app.

**3. Does my photo library get uploaded to any cloud or third-party AI?**
No by default. Scanning, OCR, expression detection, face cropping, clustering, and local indexing all run **100% locally on your Mac** via Apple Vision and PIL. Cloud VLMs (Gemini / OpenAI) are strictly opt-in and gated behind a local PII/face privacy filter.

**4. Why does macOS ask for Full Disk Access?**
Apple protects `~/Pictures/Photos Library.photoslibrary/database/Photos.sqlite`. Enabling **Full Disk Access** for your Terminal app (under *System Settings → Privacy & Security → Full Disk Access*) allows `osxphotos` to read your library metadata. *Demo Mode works without Full Disk Access.*

**5. What if I want to try the app without granting any permissions?**
Click **Demo** (or run `POST /api/scan` with `{"mode": "demo"}`). You can explore every screen—Triage, Best Moments, People & Faces, Upload, Discover & Backup, and Studio—with a 26-item synthetic library.

---

### Deleting, Popups & Audit Log

**6. Why do I see two delete popups—one from this app and one from Apple Photos?**
- The **bottom popup** is our app's confirmation dialog. Check **"Skip this app confirmation for future deletes (Yes to all)"** to turn it off permanently (a **`Quick Delete: ON`** pill appears in the header so you can re-enable it anytime).
- The **top popup** (`Allow "-" to delete this photo?`) is enforced by **macOS / PhotoKit** for privacy and security. No app can disable it.

**7. How do I avoid clicking the macOS delete popup 50 times in a row?**
Press **`D`** (or click **Mark Trash**) while reviewing—that shows **zero** popups. When you finish reviewing, click **`Delete Now (N)`** once. PhotoKit deletes the entire batch in a single call, so macOS asks **only once** for all `N` items.

**8. I accidentally pressed Keep or Trash—how do I undo?**
Click the **Undo** button (`↩`) in the top header (backed by `POST /api/triage/undo`) to restore the previous status of your last triage batch.

**9. Can I export a record of what I deleted?**
Yes. Open **Timeline & Goal → Deletion Audit Log → Export CSV** (or visit `/api/audit-log/export`).

---

### Visual Search, Expressions & Indexing

**10. Why didn't "smiling", "crying", or "one eye closed" find photos right after scanning?**
Apple Photos does not store detailed eye-blink or expression tags in `Photos.sqlite`. You must run the **Visual Expression & Lighting Indexer** at least once: open **Timeline & Goal** and click **Index 100**, **Index 500**, or **Index All Cached**. After indexing, expression searches return instantly.

**11. Does the visual indexer handle tilted/portrait faces accurately?**
Yes. It uses rotation-invariant eye-aspect-ratio and mouth geometry plus calibrated `VNDetectFaceExpressionsRequest` parsing (`Smile`, `Neutral`, `Disgust`, `Scream`, `Surprise`, `Suspicious`).

**12. What is the difference between `Smart Search` (`Ask Library`) and `Visual Scan`?**
- **`Smart Search`:** Fast query against SQLite metadata, OCR text, albums, dates, people, and already-indexed visual tags.
- **`Visual Scan`:** Runs Apple Vision / your selected VLM live on matching candidate thumbnails right now and indexes the newly discovered tags for future searches.

---

### Best Moments, People & Faces, and iOS Sync

**13. How does "Best Moments" choose the best photos of a person?**
It computes a `0–100` status-ready score from Apple ML `overall`/`curation`/`behavioral`, `is_favorite`, `quality_tier`, positive expression tags (`smiling`, `laughing`, `well_exposed`), and recency—while heavily penalizing `eyes_closed`, `one_eye_closed`, `crying_or_distressed`, `awkward_face`, `soft_blur`, `very_dark`, `overexposed`, `frowning`, and screenshots/junk.

**14. If I hide a person in `People & Faces`, does it hide them on my iPhone automatically?**
**No.** Apple does not provide a public PhotoKit or iCloud API to change iOS's *"Feature This Person Less"* / *"Never Feature This Person"* flag. Instead:
- Hiding / permanently hiding a person persists inside **dev-osx-photos** immediately.
- In **People & Faces → Hidden Persons**, use the built-in **iOS Sync Checklist**: click **`Copy Checklist for iPhone`** (to paste into Apple Notes/Reminders) and check off each person with **`Mark Done on iPhone`** as you mirror it on your iPhone (*Photos → Collections → People & Pets → tap face → `•••` → Feature This Person Less*).

**15. What is `_UNKNOWN_` in Apple Photos?**
Apple Photos assigns `"_UNKNOWN_"` to detected faces you haven't named yet. **dev-osx-photos** hides `_UNKNOWN_` by default in **People & Faces**, **Best Moments**, and **Auto-Organize Inbox** (toggle **Show Unnamed** if you want to inspect them).

---

### Zoom, Video Playback & Performance

**16. How does zoom work in the web app?**
- **Inside the photo viewer:** 2-finger trackpad pinch, double-click, or `+` / `-` / `0` zooms smoothly around your **cursor / click position** (clamped so the photo never drifts off-screen or clips to a white background).
- **Whole dashboard UI:** Use native browser zoom (`Cmd + +`, `Cmd + -`, `Cmd + 0`).

**17. Why do some large videos stall when playing in Chrome?**
Two reasons:
1. Under *Optimize Mac Storage*, large `.MOV` videos are often **offloaded to iCloud** and must download first.
2. Some iPhone **HEVC / Dolby Vision `.MOV`** files are not natively playable in all browsers.
Use the built-in **720p H.264 Proxy** (`video-proxy`) for local clips, check the **poster/storyboard preview**, or press **`O` (`Open in Photos`)** for instant full-quality playback in macOS Photos.app.

**18. Is `.cache/` safe to delete? How much space does it use?**
Yes—`.cache/` only holds regenerable thumbnails, 720p video proxies, storyboards, and face avatars. It **never** contains your only copy of a photo. Open **Studio & Tools → Local Cache Manager** to inspect exact MB/GB usage and clear video proxies, storyboards, or all cache in 1 click.

---

### Uploading to iCloud Photos

**19. How does "Upload to iCloud Photos" actually reach iCloud?**
It imports approved local files into your Mac's **Apple Photos.app** via native **PhotoKit** (optionally placing them in a target album). macOS then syncs them to **iCloud Photos** automatically.

**20. What happens if a photo I try to upload already exists in my library?**
Before importing, `POST /api/upload/check` flags matches (*Exact match: same name & file size* or *Same filename, different size*) and lets you choose per file or for all duplicates at once:
- **`Skip`** *(recommended)* — Leave the existing photo untouched.
- **`Import as Copy`** — Upload alongside the existing copy.
- **`Replace (Safe)`** — Import the new file and move the old matching copy to **Recently Deleted** (30-day recovery).

**21. Can I automatically clean up my `Downloads` / `Desktop` folder after uploading?**
Yes. Check **"Move local source files to macOS Trash after verified upload"** before clicking Upload. Files are only moved to macOS Trash *after* PhotoKit reports the import succeeded.

---

### Running, Updating & Troubleshooting

**22. Why did "Open in Photos" not highlight the exact photo the first time?**
`dev-osx-photos` uses a fast, bounded (5s timeout) AppleScript `spotlight media item id` call. The first time you click it, macOS may ask once for permission to let your Terminal control **Photos.app**—click **Allow**. If Photos.app is busy or blocked, the backend falls back cleanly to revealing the file in Finder or activating Photos.app.

**23. Why didn't a new feature appear after updating the app?**
Hard-refresh Chrome (**`Cmd + Shift + R`**) and restart the server so both the rebuilt web bundle and backend process are fresh:
```bash
./scripts/dev_osx_photos.sh build && ./scripts/dev_osx_photos.sh restart
```

**24. Can I run the native macOS Desktop app?**
Yes—the Flutter macOS runner (`frontend/macos/`) is scaffolded with `com.apple.security.network.client` entitlements. Compiling the `.app` bundle requires **Xcode** installed from the Mac App Store. Once installed, run:
```bash
./scripts/dev_osx_photos.sh desktop
```

**25. Which Flutter SDK should I use if I see a Dart version error?**
Use `scripts/dev_osx_photos.sh`—it automatically prefers `~/Development/flutter/bin/flutter` (or `$FLUTTER_BIN`), and `frontend/pubspec.yaml` supports Dart `^3.14.0`.

---

### Album Suggestions, Notes, Privacy Share & Permissions

**26. Does `Album Suggestions` create albums in Apple Photos automatically?**
No. It **only proposes** albums grouped by trips, event days, people together, situations (*Celebrations*, *Food & Dining*, *Pets*, *Nature*), yearly Favorites, and receipts/screenshots. Nothing is created until you click **Review & Create**, optionally rename/uncheck photos, and explicitly press **`Yes, Create Album`**.

**27. If I add a personal Memory Note to a photo, will it be lost when I re-scan?**
No. Notes are stored in a dedicated `user_notes` SQLite table that is **preserved across re-scans** and is automatically searchable from the main search bar. `Photos.sqlite` is never touched.

**28. What does `Share Clean (No GPS)` do?**
It downloads a resized (`1600px`) JPEG copy of the photo with **all EXIF, camera, and GPS location metadata stripped**, making it safe to share on WhatsApp or social media.

**29. Why should I restart the server from `Terminal.app` instead of an IDE agent?**
macOS binds Photos (`PHAuthorizationStatus`) TCC permissions to the launching application. Starting or restarting the backend via `./scripts/dev_osx_photos.sh restart` inside **Terminal.app** ensures PhotoKit import, album creation, and deletion have your granted Photos access.

**30. How do `Rotate L/R` and `Enhance Copy` work — do they overwrite my original photo?**
Never. They create a new adjusted JPEG copy in `~/Downloads/dev-osx-photos-adjusted/`, leaving your original Apple Photos asset completely untouched.

---

### 1-Click Smart Video Shrink & Native PhotoKit Streaming

**31. How can a 5+ GB iPhone video shrink to under 1 GB without noticeable quality loss?**
iPhone camera recordings (especially 4K or high-bitrate 1080p) use very generous bitrates to capture fast motion safely. **1-Click Smart Video Shrink & Replace** re-encodes the video stream with **HEVC / H.265** (via `ffmpeg` `-c:a copy` for exact original audio, or built-in Apple Silicon **`avconvert`**) at a balanced target bitrate. It typically saves **75–85%** while keeping the original `creationDate`, GPS location, favorite flag, and all album memberships intact.

**32. Is `Shrink & Replace` safe if the video is offloaded to iCloud or the compressed file isn't smaller?**
Yes. Offloaded videos are streamed straight from iCloud to disk (atomic `.part` write, 30-minute timeout, live `Downloading from iCloud: X%...` progress) before compression starts. A **zero-regret guard** aborts replacement if the compressed output is not `< 95%` of the original size. When replacement runs, the giant original is moved to Apple Photos' **Recently Deleted** (30-day recovery), never permanently erased. You can also uncheck *Replace original safely* to keep both copies.

**33. Why does `dev-osx-photos` use native PyObjC PhotoKit instead of `osxphotos.photokit` for downloads and auth?**
Importing `osxphotos.photokit` or `osxphotos.photokit_utils` eagerly loads `photoscript`, which crashes on newer macOS versions with `applescript.ScriptError (-2741)`. Calling Apple's native `PHPhotoLibrary` and `PHAssetResourceManager` directly via PyObjC avoids that crash, enables real-time iCloud download progress callbacks, and surfaces exact Apple error messages if a download or permission fails.

**34. Do I need to install `ffmpeg`?**
No — the built-in macOS `avconvert` hardware encoder works out of the box. Installing `ffmpeg` (`brew install ffmpeg`) is optional and unlocks lossless `-c:a copy` audio passthrough in **Video Shrink**, **Auto-Trim Dead Footage**, **Video Highlight Clipper**, and **1080p MP4 Memories Reels**.

**35. Can I visually check the compressed video *before* replacing the giant original?**
Yes. Inside **1-Click Shrink & Replace**, check **"Verify Before vs After frames & specs before replacing original"**. The dialog will compress first, pause, and display side-by-side Before/After frames with a timestamp scrubber, resolution, codec, audio preservation note, and exact savings before you click **Confirm & Replace Original** (or **Discard & Keep Original**).

**36. How does `Smart iCloud Tier Rescue` save space without deleting memories?**
In **Workspace → Storage Rescue → iCloud Tier Rescue**, pick your target tier (`50 GB` / `200 GB` / `2 TB`). It builds a zero-regret plan combining HEVC video shrinking, 720p screen recording downgrades, PNG/RAW → HEIC conversion, Live Photo → Still conversion, and verified exact duplicates—keeping every real moment intact.

**37. How does `dev-osx-photos` guarantee a shrunk video keeps the exact original date & GPS?**
It uses a 4-layer lock: `avconvert --disableMetadataFilter` (or `ffmpeg -map_metadata 0 -metadata creation_time=...`), filesystem `os.utime`/`SetFile`, and a **2-step pre-delete verification** that creates and checks the new `PHAsset` (exists, non-zero duration, `creationDate` within 2s, GPS/favorite/albums restored) *before* moving the original to *Recently Deleted*. If verification fails, your original stays untouched.

**38. Can I fix old WhatsApp videos or already-shrunk clips whose date reset to "Today"?**
Yes. Open **Storage Rescue → Date & Timezone Rescue** to scan for filename-dated WhatsApp/forwarded media (`VID-20230308-WA0004.mp4`, etc.) or timezone-shifted timestamps and fix them in one click. You can also call `POST /api/photos/{uuid}/set-date` to copy date/GPS/albums from another asset.
