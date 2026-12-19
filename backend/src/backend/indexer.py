from __future__ import annotations

import threading
import time
from datetime import datetime, timezone

from backend.ai_analyzer import index_item_visually
from backend.cache import LibraryCache
from backend.models import AiProvider, VisualIndexJobStatus


class VisualIndexer:
    """Thread-safe background indexer scanning local thumbnails with Apple Vision + Pillow."""

    def __init__(self, cache: LibraryCache) -> None:
        self._cache = cache
        self._lock = threading.Lock()
        self._stop_event = threading.Event()
        self._thread: threading.Thread | None = None
        self._running = False
        self._total = 0
        self._processed = 0
        self._indexed = 0
        self._errors = 0
        self._started_at: float | None = None
        self._last_finished_at: str | None = None
        self._current_filename: str | None = None
        self._provider: AiProvider = "apple_vision"

    def start(
        self,
        *,
        provider: AiProvider = "apple_vision",
        model: str | None = None,
        api_key: str | None = None,
        ollama_url: str = "http://127.0.0.1:11434",
        respect_pii_gate: bool = True,
        only_unindexed: bool = True,
        prioritize_people: bool = True,
        limit: int = 200,
    ) -> VisualIndexJobStatus:
        with self._lock:
            if self._running:
                return self._snapshot_locked()

            targets = self._cache.list_index_candidates(
                only_unindexed=only_unindexed,
                prioritize_people=prioritize_people,
                limit=limit,
            )
            self._stop_event.clear()
            self._running = bool(targets)
            self._total = len(targets)
            self._processed = 0
            self._indexed = 0
            self._errors = 0
            self._started_at = time.time() if targets else None
            self._current_filename = None
            self._provider = provider
            if not targets:
                self._last_finished_at = datetime.now(timezone.utc).isoformat()
                return self._snapshot_locked()

            source_mode = self._cache.get_source_mode()
            self._thread = threading.Thread(
                target=self._run,
                args=(targets, source_mode, provider, model, api_key, ollama_url, respect_pii_gate),
                daemon=True,
                name="visual-indexer",
            )
            self._thread.start()
            return self._snapshot_locked()

    def stop(self) -> VisualIndexJobStatus:
        self._stop_event.set()
        with self._lock:
            return self._snapshot_locked()

    def status(self) -> VisualIndexJobStatus:
        with self._lock:
            return self._snapshot_locked()

    def _snapshot_locked(self) -> VisualIndexJobStatus:
        percent = (self._processed / self._total * 100.0) if self._total > 0 else 0.0
        eta: float | None = None
        if self._running and self._started_at and self._processed > 0:
            elapsed = time.time() - self._started_at
            rate = self._processed / max(elapsed, 0.1)
            remaining = max(0, self._total - self._processed)
            eta = round(remaining / max(rate, 0.01), 1)
        return VisualIndexJobStatus(
            running=self._running,
            total=self._total,
            processed=self._processed,
            indexed=self._indexed,
            errors=self._errors,
            current_filename=self._current_filename,
            percent=round(percent, 1),
            eta_seconds=eta,
            provider=self._provider,
            last_finished_at=self._last_finished_at,
            visual_stats=self._cache.get_visual_stats(),
        )

    def _run(
        self,
        targets: list,
        source_mode: str,
        provider: AiProvider,
        model: str | None,
        api_key: str | None,
        ollama_url: str,
        respect_pii_gate: bool,
    ) -> None:
        try:
            for item in targets:
                if self._stop_event.is_set():
                    break
                with self._lock:
                    self._current_filename = item.filename
                try:
                    updated, _ = index_item_visually(
                        item,
                        source_mode=source_mode,
                        provider=provider,
                        model=model,
                        api_key=api_key,
                        ollama_url=ollama_url,
                        respect_pii_gate=respect_pii_gate,
                    )
                    self._cache.update_ai_metadata(
                        updated.uuid,
                        ocr_text=updated.ocr_text,
                        doc_category=updated.doc_category,
                        ai_reason=updated.ai_reason,
                        ai_model=updated.ai_model,
                        ai_caption=updated.ai_caption,
                        visual_tags=updated.visual_tags,
                        face_metrics=updated.face_metrics,
                        extra_labels=updated.labels,
                    )
                    with self._lock:
                        self._indexed += 1
                except Exception:
                    with self._lock:
                        self._errors += 1
                finally:
                    with self._lock:
                        self._processed += 1
        finally:
            with self._lock:
                self._running = False
                self._current_filename = None
                self._last_finished_at = datetime.now(timezone.utc).isoformat()
