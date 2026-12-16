# Backend (`dev-osx-photos`)

FastAPI service and CLI wrapping [`osxphotos`](https://github.com/RhetTbull/osxphotos), SQLite caching, Storage-ROI scoring, and safe Apple Photos album staging.

## Setup & Run

```bash
uv sync
uv run backend
```

By default the server listens on `http://127.0.0.1:8000` with CORS enabled for `localhost` / `127.0.0.1` ports.

### CLI Options
```bash
# Run on a custom port
uv run backend --host 127.0.0.1 --port 8000

# Read-only terminal audit without starting HTTP server
uv run backend --audit --mode auto   # auto | photos | demo

# Weekly cleanup digest summary (optional macOS notification banner)
uv run backend --digest --mode auto [--notify]
```

### Optional On-Device VLM
```bash
# Optional Apple Silicon in-process VLM runner
uv pip install mlx-vlm
```

### Environment Variables
- `DEV_OSX_PHOTOS_DB`: Override SQLite cache path (defaults to `backend/.cache/dev_osx_photos.db`).

## Tests

```bash
PYTHONPATH=src .venv/bin/python -m unittest discover -s tests -v
```

## Notes for Contributors
- Keep `osxphotos` and `photoscript` **lazy-imported** inside `photos_adapter.py` functions so unit tests and `demo` mode never require AppleScript/Photos.app at import time.
- Never write directly to `Photos.sqlite`.
