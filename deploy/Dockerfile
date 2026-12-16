# Multi-stage container for dev-osx-photos (Linux/Docker serves Demo Mode or mounted snapshots;
# live Apple Photos.sqlite + Photos.app album staging require running natively on macOS).

FROM ghcr.io/cirruslabs/flutter:3.50.2 AS web-builder
WORKDIR /app/frontend
COPY frontend/pubspec.yaml frontend/pubspec.lock ./
RUN flutter pub get
COPY frontend/ ./
RUN flutter build web --release

FROM python:3.12-slim AS runtime
COPY --from=ghcr.io/astral-sh/uv:0.7 /uv /uvx /bin/

WORKDIR /app
COPY backend/pyproject.toml backend/uv.lock backend/README.md ./backend/
COPY backend/src ./backend/src
RUN cd backend && uv sync --frozen --no-dev

COPY --from=web-builder /app/frontend/build/web ./frontend/build/web

ENV HOST=0.0.0.0
ENV PORT=8000
ENV DEV_OSX_PHOTOS_DB=/data/dev_osx_photos.db
ENV DEV_OSX_PHOTOS_WEB_DIR=/app/frontend/build/web

RUN mkdir -p /data && useradd --create-home appuser && chown -R appuser:appuser /app /data
USER appuser

EXPOSE 8000

HEALTHCHECK --interval=30s --timeout=5s --start-period=10s --retries=3 \
  CMD python -c "import urllib.request; urllib.request.urlopen('http://127.0.0.1:8000/api/health', timeout=3)" || exit 1

WORKDIR /app/backend
CMD [".venv/bin/uvicorn", "backend.app:app", "--host", "0.0.0.0", "--port", "8000"]
