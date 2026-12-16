# Contributing to `dev-osx-photos`

Thank you for your interest in contributing to **`dev-osx-photos`**! This guide covers local setup, our Git branching workflow, testing expectations, and safety rules for working with Apple Photos libraries.

---

## 1. Local Development Setup

### Prerequisites
- **macOS** (Apple Silicon or Intel; Apple Photos integration requires macOS)
- **Python 3.12+** via [`uv`](https://docs.astral.sh/uv/)
- **Flutter SDK 3.50+** (Web enabled) + Chrome
- *(For live Photos testing)* **Full Disk Access** enabled for your Terminal in *System Settings → Privacy & Security → Full Disk Access*

### Setup Commands
```bash
# Backend
cd backend
uv sync

# Frontend
cd ../frontend
flutter pub get
```

---

## 2. Standard Git Branch Workflow

We follow a clean **branch + PR** workflow so `main` always stays runnable and tested:

1. **Sync `main` first:**
   ```bash
   git checkout main
   git pull origin main
   ```
2. **Create a descriptive branch from `main`:**
   - `feat/<short-topic>` — new features (e.g., `feat/burst-clustering`)
   - `fix/<short-topic>` — bug fixes (e.g., `fix/heic-thumbnail-fallback`)
   - `docs/<short-topic>` — documentation updates (e.g., `docs/contributing-guide`)
   - `refactor/<short-topic>` — internal cleanup without behavior change
   - `test/<short-topic>` — test coverage additions

   ```bash
   git checkout -b feat/your-feature-name
   ```

3. **Commit with clear, atomic Conventional Commits:**
   - `feat(backend): add perceptual hash burst clustering`
   - `fix(frontend): preserve scroll position on triage`
   - `docs: update architecture diagram and setup guide`
   - `test(backend): add guardrail test for receipt labels`

4. **Verify before pushing / opening a PR:**
   ```bash
   # Backend tests
   cd backend
   PYTHONPATH=src .venv/bin/python -m unittest discover -s tests -v

   # Frontend static analysis & tests
   cd ../frontend
   flutter analyze
   flutter test
   ```

5. **Open a Pull Request against `main`** using our PR template, wait for review/checks, and **squash-merge** (or rebase-merge) cleanly.

---

## 3. Non-Negotiable Safety & Privacy Rules

Because this tool reads users' personal photo libraries, every PR must follow these principles:

1. **Never mutate `Photos.sqlite` directly.** All database access through `osxphotos` must remain strictly read-only. Modifications in Apple Photos must go through safe, reversible album staging (`photoscript` / Apple Photos UI).
2. **Never auto-delete user media.** Flagged items must be staged into a review album so the user performs final deletion inside Photos.app.
3. **Respect *Optimize Mac Storage*.** Do not trigger bulk iCloud downloads implicitly when generating thumbnails or running scans.
4. **Keep AI opt-in & privacy-first.** Any future cloud/frontier model integration must remain explicitly opt-in, resize to thumbnails only, and honor local PII/face guardrails. Never commit API keys, `.db` caches, or personal photo data.

---

## 4. Project Conventions

### Python (`backend/`)
- Target Python `>=3.12` with type annotations (`from __future__ import annotations`).
- Keep `osxphotos` and `photoscript` lazy-imported inside adapter functions so tests and demo mode work cleanly without AppleScript/Photos.app.
- Add unit tests in `backend/tests/` for every new scoring rule, cache query, or API route.

### Flutter (`frontend/`)
- Use `Forui` (`FTheme`, `FScaffold`, `FCard`, `FButton`, `FDialog`, `FToaster`) and verify **both Light and Dark themes** visually.
- Keep Web-only `dart:js_interop` calls isolated behind conditional imports (`http_transport_stub.dart` / `http_transport_web.dart`) so `flutter test` continues to run on the Dart VM.
