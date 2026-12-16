# Security & Privacy Policy

`dev-osx-photos` inspects personal macOS photo libraries (`Photos Library.photoslibrary`), so privacy and data safety are core design priorities.

## Core Privacy Guarantees
- **Local by default:** All Phase 1 scanning, scoring, thumbnail extraction, and SQLite caching run locally on `127.0.0.1`. No images or metadata leave your Mac.
- **Read-only database access:** `osxphotos` reads `Photos.sqlite` without modifying it.
- **No silent deletions:** The backend never deletes photos from Apple Photos or disk. It only adds user-marked candidates to a review album in Photos.app.
- **Why Full Disk Access is needed:** macOS TCC blocks direct reads inside `~/Pictures/Photos Library.photoslibrary` unless the terminal/process running `osxphotos` has Full Disk Access. Grant it only to the terminal running the local backend, or test with **Demo Mode** first.

## Reporting a Vulnerability
If you discover a security or data-loss issue (for example, accidental file deletion, unsafe path traversal in thumbnail/file routes, or unintended network/telemetry behavior):
1. Please **do not** disclose sensitive exploit details in public issues before a fix is ready.
2. Open a private security advisory on the repository (or contact the maintainer directly) with reproduction steps and affected commit/version.
