# Feature-by-Feature Video Demos (`dev-osx-photos`)

Every clip below was recorded directly against a live **Demo Mode** instance (`http://127.0.0.1:8014` with synthetic data — zero personal photos exposed) using headless Chrome + `AVFoundation` H.264 encoding, and cross-verified interactively in a live browser tab.

---

## 1. Library Triage & Filters
**Media Types (`Photos Only`, `Videos Only`, `All Media`), Quality Tiers (`Worst`, `All Quality`), and Sidebar Queues.**

![Library Triage & Filters](assets/demos/01_library_triage_and_filters.gif)

**[▶ Watch / Download HD Clip (`01_library_triage_and_filters.mp4`)](assets/demos/01_library_triage_and_filters.mp4)**

---

## 2. Smart Search: `one eye closed`, `smile photos` & Outfit Colors
**Toggle `Smart Search: ON`, click `one eye closed` (`2` matched items with `1 EYE CLOSED` badges), click `Orange` / `Blue` Outfit Color chips (`11` orange matches), plus `Index 500` & `Index All Photos` right under the search bar.**

![Smart Search: One Eye Closed & Outfit Colors](assets/demos/02_smart_search_one_eye_and_outfit.gif)

**[▶ Watch / Download HD Clip (`02_smart_search_one_eye_and_outfit.mp4`)](assets/demos/02_smart_search_one_eye_and_outfit.mp4)**

---

## 3. Lightbox Viewer, 1-Click Shrink & Auto-Trim Dead Footage
**Video Lightbox with 6-frame storyboard & filmstrip scrubber → `1-Click Shrink & Replace` dialog (presets, `Verify Before vs After` toggle, safe 30-day recovery) → `Auto-Trim Dead Intro / Outro` detecting `4.5s` dark intro + `6.0s` static ending.**

![Lightbox & Video Shrink](assets/demos/03_lightbox_and_video_shrink.gif)

**[▶ Watch / Download HD Clip (`03_lightbox_and_video_shrink.mp4`)](assets/demos/03_lightbox_and_video_shrink.mp4)**

---

## 4. Easy Wins & Quick Clean Deck
**0–100 Library Health Score, plain-English action cards, Upcoming Birthdays reminder (`Anjali`), and card-by-card `Quick Clean Deck` (`Keep`/`Trash`/`Protect`/`Skip`).**

![Easy Wins & Quick Clean Deck](assets/demos/04_easy_wins_and_quick_clean.gif)

**[▶ Watch / Download HD Clip (`04_easy_wins_and_quick_clean.mp4`)](assets/demos/04_easy_wins_and_quick_clean.mp4)**

---

## 5. Album Suggestions, Duplicates & Timeline
**Situation-aware approval-based `Album Suggestions` (`11` mosaic proposals, never auto-creates), `Duplicates & Bursts`, and `Timeline & Goal`.**

![Album Suggestions, Duplicates & Timeline](assets/demos/05_album_suggestions_and_duplicates.gif)

**[▶ Watch / Download HD Clip (`05_album_suggestions_and_duplicates.mp4`)](assets/demos/05_album_suggestions_and_duplicates.mp4)**

---

## 6. Best Moments & People / Faces Gallery
**`#1 Top Pick` spotlight with `Next Pick` cycling, album/year/person filtering (`Anjali`), `Then vs Now`, and `People & Faces` (`Visible` / `Hidden Persons` tabs + iOS Sync Checklist).**

![Best Moments & People Gallery](assets/demos/06_best_moments_and_people_faces.gif)

**[▶ Watch / Download HD Clip (`06_best_moments_and_people_faces.mp4`)](assets/demos/06_best_moments_and_people_faces.mp4)**

---

## 7. Storage Rescue Suite & Date/Timezone Rescue (Phases 17–18)
**All 7 tabs: `iCloud Tier Rescue` (inline affected-file previews with savings), `Batch Shrink Videos`, `Old Screen Recordings`, `Live → Still`, `PNG / RAW → HEIC`, `Shrink History` (`Date ✓` / `GPS ✓` / `Albums ✓`), and `Date & Timezone Rescue` (WhatsApp filename date fixer).**

![Storage Rescue & Date/Timezone Rescue](assets/demos/07_storage_rescue_and_date_rescue.gif)

**[▶ Watch / Download HD Clip (`07_storage_rescue_and_date_rescue.mp4`)](assets/demos/07_storage_rescue_and_date_rescue.mp4)**

---

## 8. Upload, Discover, Studio, Power Hub & Local LM Studio Models
**`Upload to iCloud`, `Discover & Backup`, `Studio & Tools`, `Power Hub (Phase 15)` (`Year Wrapped`, `Cloud Backup`), and `Local & Frontier AI Settings` showing live `LM Studio: Running (5 model(s))` with clickable local vision models.**

![Upload, Discover, Studio, Power Hub & LM Studio](assets/demos/08_upload_discover_power_hub_and_ai.gif)

**[▶ Watch / Download HD Clip (`08_upload_discover_power_hub_and_ai.mp4`)](assets/demos/08_upload_discover_power_hub_and_ai.mp4)**

---

## Notes on Live Library vs Demo Mode
- **Demo Mode** ships with synthetic pre-tagged media so every feature can be tested immediately without permissions.
- **On your real Apple Photos library:**
  1. Run `./scripts/dev_osx_photos.sh restart` from **Terminal.app** (keeps macOS Photos TCC permissions).
  2. Click **`Index All Photos`** right under the search bar so Apple Vision tags eye blinks (`one_eye_closed`), expressions, lighting, and torso/shirt colors (`outfit_<color>`) across all local photos.
  3. Name faces once in **Photos.app → People & Pets** and re-scan to unlock named **People & Faces** and **`<Person> + <Color>`** outfit searches.
