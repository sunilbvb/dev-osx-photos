# End-to-End Working Feature Flow Demos (`dev-osx-photos`)

Every clip below demonstrates a **real, interactive, end-to-end working flow** (not static tabs) recorded against an isolated **Demo Mode** server (`http://127.0.0.1:8014` with synthetic data — zero personal photos exposed) using headless Chrome + native macOS `AVFoundation` H.264 encoding. **47 / 47 interactive flow steps verified `OK`.**

---

## 1. Name, Tag & Rename Person Flow (Read-Only `Photos.sqlite`)
**Rename `Maya` → `Maya Rao` in `People & Faces` → open `IMG_4118.HEIC` in the Lightbox → scroll to `People` → click `+ Name Person` → tag `Anjali Akka` → live chip appears (`Anjali Akka ×`) → both `Maya Rao` and `Anjali Akka` immediately appear in `People & Faces` (persisted across re-scans).**

![Name, Tag & Rename Person Flow](assets/demos/01_name_tag_and_rename_person.gif)

**[▶ Watch / Download HD Clip (`01_name_tag_and_rename_person.mp4`)](assets/demos/01_name_tag_and_rename_person.mp4)**

---

## 2. Smart Search, Multi-Select Trash Staging & Outfit Colors
**Enable `Ask Library (NL)` → click `one eye closed` → `Multi-Select` → `Select All` → `Mark Trash` (safe staging) → filter `Orange` shirt outfit color → query `smile photos`.**

![Smart Search, Multi-Select Trash & Outfit Colors](assets/demos/02_smart_search_triage_and_undo.gif)

**[▶ Watch / Download HD Clip (`02_smart_search_triage_and_undo.mp4`)](assets/demos/02_smart_search_triage_and_undo.mp4)**

---

## 3. 1-Click Video Shrink & Before/After Quality Verification
**Filter `Videos Only` → open `VID_20240812_1944.MOV` storyboard lightbox → `Shrink & Replace` → select `High Quality` HEVC → enable `Verify Before vs After` → click `Compress & Verify` → inspect side-by-side frames, scrubber (`1.0s / 42.5s`), `1.35 GB → 553.1 MB (-60%)`, lossless AAC audio, and `Confirm & Replace Original`.**

![1-Click Video Shrink & Verify Flow](assets/demos/03_video_shrink_verify_flow.gif)

**[▶ Watch / Download HD Clip (`03_video_shrink_verify_flow.mp4`)](assets/demos/03_video_shrink_verify_flow.mp4)**

---

## 4. Easy Wins → Quick Clean Deck Live Triage
**Open `Easy Wins` Health Score → launch `Quick Clean Deck` → press `Keep (K)`, `Trash (D)`, `Protect (P)`, and `Skip (Space)` → watch card counter (`3 of 16`), progress bar, `Staged: 1 (867.8 MB)`, and `Delete Now` badge update live.**

![Easy Wins -> Quick Clean Deck Live Triage](assets/demos/04_quick_clean_deck_live_triage.gif)

**[▶ Watch / Download HD Clip (`04_quick_clean_deck_live_triage.mp4`)](assets/demos/04_quick_clean_deck_live_triage.mp4)**

---

## 5. Album Suggestions: Review & Create Approval Flow
**Open `Album Suggestions` inbox → click `Review & Create` → confirm `Yes, Create Album` → see confirmation toast (`Simulated album "Bengaluru, India (2024-11)" (3)`) and `Restore Dismissed (1)` badge → switch to `Duplicates & Bursts`.**

![Album Suggestions: Review & Create Flow](assets/demos/05_album_suggestions_create_flow.gif)

**[▶ Watch / Download HD Clip (`05_album_suggestions_create_flow.mp4`)](assets/demos/05_album_suggestions_create_flow.mp4)**

---

## 6. Storage Rescue Suite & Shrink History
**Step through `iCloud Tier Rescue` inline previews, `Batch Shrink Videos`, `Old Screen Recordings`, `Live → Still`, `PNG / RAW → HEIC`, `Shrink History` (`Date ✓` / `GPS ✓` / `Albums ✓`), and `Date & Timezone Rescue`.**

![Storage Rescue & History Flow](assets/demos/06_storage_rescue_and_history.gif)

**[▶ Watch / Download HD Clip (`06_storage_rescue_and_history.mp4`)](assets/demos/06_storage_rescue_and_history.mp4)**

---

## 7. Best Moments (with Renamed Person) & Local LM Studio Models
**Open `Best Moments` → filter picks for the newly renamed **`Maya Rao`** → click `Next Pick` → open `AI` settings → select **`LM Studio`** showing live local vision models.**

![Best Moments & Local LM Studio Models](assets/demos/07_best_moments_and_lmstudio.gif)

**[▶ Watch / Download HD Clip (`07_best_moments_and_lmstudio.mp4`)](assets/demos/07_best_moments_and_lmstudio.mp4)**

---

## How to Use on Your Real Apple Photos Library
1. Run `./scripts/dev_osx_photos.sh restart` from **Terminal.app** (keeps macOS Photos TCC permission).
2. Click **`People & Faces`** → **`Name Photos Now`**, or open any photo in **Library Triage** and click **`+ Name Person`** (also works in bulk via **Multi-Select → `Name Person`**).
3. Your names persist in local SQLite across Apple Photos re-scans (while `Photos.sqlite` stays 100% read-only) and immediately unlock **Sidebar `PEOPLE`**, **Best Moments**, and **`<Person> + <Color>`** Smart Search.
4. Click **`Index All Photos`** under the search bar to tag eye blinks (`one_eye_closed`), expressions, lighting, and outfit shirt colors (`outfit_<color>`) across your full library.
