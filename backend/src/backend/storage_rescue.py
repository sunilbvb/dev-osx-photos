from __future__ import annotations

import shutil
import subprocess
import threading
import time
from dataclasses import dataclass, field
from datetime import datetime, timezone
from pathlib import Path
from typing import Literal

from pydantic import BaseModel, Field

from backend.cache import LibraryCache
from backend.models import PhotoItem
from backend.phase15 import find_exact_duplicates
from backend.photos_adapter import (
    CACHE_ROOT,
    ensure_photokit_authorized,
    get_full_image_jpeg,
    get_video_file_path,
)
from backend.video_shrink import (
    SHRINK_CACHE_DIR,
    ShrinkPreset,
    VideoShrinkManager,
    _apply_file_timestamps,
    _parse_item_datetime,
    _replace_video_in_photokit,
    build_shrink_estimate,
)

RESCUE_TEMP_DIR = CACHE_ROOT / "rescue_temp"

_UNCOMPRESSED_EXTS = {
    ".png",
    ".tif",
    ".tiff",
    ".bmp",
    ".dng",
    ".raw",
    ".arw",
    ".cr2",
    ".cr3",
    ".nef",
    ".orf",
    ".rw2",
}
_SCREEN_REC_HINTS = (
    "screen",
    "recording",
    "replay",
    "screencast",
    "scr_",
    "rp_",
)


# ---------------------------------------------------------------------------
# Pydantic Schemas
# ---------------------------------------------------------------------------


class ShrinkQueueCandidate(BaseModel):
    uuid: str
    filename: str
    date_iso: str
    original_bytes: int
    estimated_saved_bytes: int
    albums: list[str] = Field(default_factory=list)
    is_screen_recording: bool = False
    reason: str = ""


class ShrinkQueueResponse(BaseModel):
    count: int
    total_original_bytes: int
    estimated_total_saved_bytes: int
    items: list[ShrinkQueueCandidate]


class BatchShrinkStartRequest(BaseModel):
    uuids: list[str]
    preset: ShrinkPreset = "balanced"
    replace_original: bool = True


class BatchShrinkItemResult(BaseModel):
    uuid: str
    filename: str
    state: Literal["pending", "running", "done", "error", "skipped"] = "pending"
    original_bytes: int = 0
    saved_bytes: int = 0
    message: str = ""


class BatchShrinkStatus(BaseModel):
    running: bool = False
    cancelled: bool = False
    preset: ShrinkPreset = "balanced"
    total: int = 0
    completed: int = 0
    succeeded: int = 0
    failed: int = 0
    total_saved_bytes: int = 0
    current_uuid: str | None = None
    current_filename: str = ""
    current_stage: str = ""
    current_progress: float = 0.0
    items: list[BatchShrinkItemResult] = Field(default_factory=list)
    message: str = ""
    updated_at: str = ""


class SingleReplaceRequest(BaseModel):
    replace_original: bool = True
    quality: int = Field(default=85, ge=50, le=98)


class SingleReplaceResponse(BaseModel):
    uuid: str
    filename: str
    original_bytes: int
    new_bytes: int
    saved_bytes: int
    savings_percent: float
    replaced_original: bool
    simulated: bool
    message: str


class LiveStillCandidate(BaseModel):
    uuid: str
    filename: str
    date_iso: str
    photo_bytes: int
    live_video_bytes: int
    is_favorite: bool
    reason: str


class LiveStillCandidatesResponse(BaseModel):
    count: int
    total_reclaimable_bytes: int
    items: list[LiveStillCandidate]


class HeavyUncompressedCandidate(BaseModel):
    uuid: str
    filename: str
    ext: str
    date_iso: str
    original_bytes: int
    estimated_saved_bytes: int
    is_favorite: bool


class HeavyUncompressedResponse(BaseModel):
    count: int
    total_original_bytes: int
    estimated_total_saved_bytes: int
    items: list[HeavyUncompressedCandidate]


class DeadSegmentReport(BaseModel):
    uuid: str
    filename: str
    duration_sec: float
    dead_intro_sec: float
    dead_outro_sec: float
    suggested_start_sec: float
    suggested_end_sec: float
    estimated_saved_bytes: int
    estimated_savings_percent: float
    has_dead_segments: bool
    simulated: bool
    reason: str


class TrimReplaceRequest(BaseModel):
    start_sec: float = Field(default=0.0, ge=0.0)
    end_sec: float = Field(gt=0.0)
    replace_original: bool = True


class TierRescueRequest(BaseModel):
    target_gb: float = Field(default=50.0, gt=0.0)
    include_duplicates: bool = True


class TierRescuePreviewItem(BaseModel):
    uuid: str
    filename: str
    date_iso: str
    original_bytes: int
    estimated_saved_bytes: int
    reason: str = ""


class TierRescueStep(BaseModel):
    step_id: str
    title: str
    description: str
    item_count: int
    estimated_saved_bytes: int
    uuids: list[str]
    preview_items: list[TierRescuePreviewItem] = Field(default_factory=list)
    deletes_memories: bool = False


class TierRescuePlanResponse(BaseModel):
    current_bytes: int
    target_bytes: int
    needed_savings_bytes: int
    projected_savings_bytes: int
    projected_final_bytes: int
    reaches_target: bool
    steps: list[TierRescueStep]
    summary_text: str


# ---------------------------------------------------------------------------
# Helpers: PhotoKit Image Import & Safe Replace
# ---------------------------------------------------------------------------


def _replace_photo_in_photokit(
    *,
    original_uuid: str,
    new_image_path: Path,
    item: PhotoItem,
    replace_original: bool,
) -> tuple[bool, str]:
    """Import a new still/HEIC image preserving date, GPS, favorite & albums; optionally trash original."""
    import CoreLocation
    import Foundation
    import Photos

    if not ensure_photokit_authorized():
        raise PermissionError(
            "Photos permission is required. Allow Photos access for Terminal in "
            "System Settings → Privacy & Security → Photos."
        )

    orig_asset = None
    for cid in (f"{original_uuid}/L0/001", original_uuid):
        res = Photos.PHAsset.fetchAssetsWithLocalIdentifiers_options_([cid], None)
        if res is not None and res.count() > 0:
            orig_asset = res.firstObject()
            break

    creation_date = orig_asset.creationDate() if orig_asset is not None else None
    location = orig_asset.location() if orig_asset is not None else None
    is_fav = bool(orig_asset.isFavorite()) if orig_asset is not None else item.is_favorite

    if creation_date is None and item.date_iso:
        try:
            dt = datetime.fromisoformat(item.date_iso.replace("Z", "+00:00"))
            creation_date = Foundation.NSDate.dateWithTimeIntervalSince1970_(dt.timestamp())
        except Exception:
            pass
    if location is None and item.latitude is not None and item.longitude is not None:
        try:
            location = CoreLocation.CLLocation.alloc().initWithLatitude_longitude_(
                float(item.latitude), float(item.longitude)
            )
        except Exception:
            pass

    orig_dt = _parse_item_datetime(item)
    if creation_date is not None:
        try:
            orig_dt = datetime.fromtimestamp(float(creation_date.timeIntervalSince1970()), tz=timezone.utc)
        except Exception:
            pass
    _apply_file_timestamps(new_image_path, orig_dt)

    target_albums = [a.strip() for a in item.albums if a and a.strip()]
    file_url = Foundation.NSURL.fileURLWithPath_(str(new_image_path))
    created_id_holder: list[str | None] = [None]

    def change_block() -> None:
        req = Photos.PHAssetChangeRequest.creationRequestForAssetFromImageAtFileURL_(file_url)
        if req is None:
            raise RuntimeError("PhotoKit declined creating the replacement photo asset.")
        if creation_date is not None:
            req.setCreationDate_(creation_date)
        if location is not None:
            req.setLocation_(location)
        if is_fav:
            req.setFavorite_(True)
        placeholder = req.placeholderForCreatedAsset()
        if placeholder is not None:
            created_id_holder[0] = str(placeholder.localIdentifier())

        if placeholder is not None and target_albums:
            for album_name in target_albums:
                fetch_opts = Photos.PHFetchOptions.alloc().init()
                fetch_opts.setPredicate_(
                    Foundation.NSPredicate.predicateWithFormat_("title == %@", album_name)
                )
                existing = Photos.PHAssetCollection.fetchAssetCollectionsWithType_subtype_options_(
                    Photos.PHAssetCollectionTypeAlbum,
                    Photos.PHAssetCollectionSubtypeAlbumRegular,
                    fetch_opts,
                )
                if existing is not None and existing.count() > 0:
                    alb_req = Photos.PHAssetCollectionChangeRequest.changeRequestForAssetCollection_(
                        existing.firstObject()
                    )
                    if alb_req is not None:
                        alb_req.addAssets_([placeholder])

        if replace_original and orig_asset is not None:
            Photos.PHAssetChangeRequest.deleteAssets_([orig_asset])

    success, error = Photos.PHPhotoLibrary.sharedPhotoLibrary().performChangesAndWait_error_(
        change_block, None
    )
    if not success:
        raise RuntimeError(f"Apple Photos replace failed or was declined: {error}")

    new_id = created_id_holder[0]
    if new_id and (creation_date is not None or location is not None or is_fav):
        try:
            new_fetch = Photos.PHAsset.fetchAssetsWithLocalIdentifiers_options_([new_id], None)
            if new_fetch is not None and new_fetch.count() > 0:
                new_asset = new_fetch.firstObject()
                needs_date_fix = False
                if creation_date is not None:
                    cur_d = new_asset.creationDate()
                    if cur_d is None or abs(float(cur_d.timeIntervalSince1970()) - float(creation_date.timeIntervalSince1970())) > 1.0:
                        needs_date_fix = True
                needs_loc_fix = location is not None and new_asset.location() is None
                needs_fav_fix = is_fav and not bool(new_asset.isFavorite())
                if needs_date_fix or needs_loc_fix or needs_fav_fix:
                    def lock_meta_block() -> None:
                        upd = Photos.PHAssetChangeRequest.changeRequestForAsset_(new_asset)
                        if upd is not None:
                            if creation_date is not None and needs_date_fix:
                                upd.setCreationDate_(creation_date)
                            if location is not None and needs_loc_fix:
                                upd.setLocation_(location)
                            if is_fav and needs_fav_fix:
                                upd.setFavorite_(True)
                    Photos.PHPhotoLibrary.sharedPhotoLibrary().performChangesAndWait_error_(lock_meta_block, None)
        except Exception:
            pass

    date_note = f" Date preserved: {orig_dt.astimezone().strftime('%Y-%m-%d %H:%M:%S')}." if orig_dt is not None else ""
    replaced = bool(replace_original and orig_asset is not None)
    album_note = f" (restored to {', '.join(target_albums)})" if target_albums else ""
    action_note = (
        "original moved to Recently Deleted (30-day recovery)"
        if replaced
        else "kept original alongside new copy"
    )
    return replaced, f"Saved clean copy to Apple Photos{album_note}; {action_note}.{date_note}"


# ---------------------------------------------------------------------------
# 1. Top Biggest Videos & Screen Recordings Queues
# ---------------------------------------------------------------------------


def _is_screen_recording(item: PhotoItem) -> bool:
    if item.media_type != "video":
        return False
    low_name = item.filename.lower()
    if any(h in low_name for h in _SCREEN_REC_HINTS):
        return True
    low_labels = " ".join(item.labels).lower()
    return "screen" in low_labels and "record" in low_labels


def list_top_videos_to_shrink(
    cache: LibraryCache,
    *,
    min_mb: float = 100.0,
    limit: int = 10,
) -> ShrinkQueueResponse:
    items, _ = cache.list_photos(bucket="all", media_type="video", sort="size", limit=max(limit * 4, 80))
    min_bytes = int(min_mb * 1024 * 1024)
    source_mode = cache.get_source_mode()
    selected: list[ShrinkQueueCandidate] = []
    for it in items:
        if it.triage_status == "trash":
            continue
        if it.size_bytes < min_bytes and source_mode != "demo":
            continue
        est = build_shrink_estimate(it, source_mode, preset="balanced")
        mid_after = (est.estimated_min_bytes + est.estimated_max_bytes) // 2
        saved = max(0, it.size_bytes - mid_after)
        is_scr = _is_screen_recording(it)
        selected.append(
            ShrinkQueueCandidate(
                uuid=it.uuid,
                filename=it.filename,
                date_iso=it.date_iso,
                original_bytes=it.size_bytes,
                estimated_saved_bytes=saved,
                albums=list(it.albums),
                is_screen_recording=is_scr,
                reason="Screen recording" if is_scr else f"Large video ({it.size_bytes / (1024**2):.0f} MB)",
            )
        )
        if len(selected) >= limit:
            break
    return ShrinkQueueResponse(
        count=len(selected),
        total_original_bytes=sum(x.original_bytes for x in selected),
        estimated_total_saved_bytes=sum(x.estimated_saved_bytes for x in selected),
        items=selected,
    )


def list_old_screen_recordings(
    cache: LibraryCache,
    *,
    min_age_days: int = 90,
    limit: int = 30,
) -> ShrinkQueueResponse:
    items, _ = cache.list_photos(bucket="all", media_type="video", sort="size", limit=500)
    source_mode = cache.get_source_mode()
    now = datetime.now(timezone.utc)
    selected: list[ShrinkQueueCandidate] = []
    for it in items:
        if it.triage_status == "trash":
            continue
        if not _is_screen_recording(it):
            continue
        age_days = 0
        try:
            dt = datetime.fromisoformat(it.date_iso.replace("Z", "+00:00"))
            if dt.tzinfo is None:
                dt = dt.replace(tzinfo=timezone.utc)
            age_days = (now - dt).days
        except Exception:
            age_days = min_age_days
        if age_days < min_age_days and source_mode != "demo":
            continue
        est = build_shrink_estimate(it, source_mode, preset="max_savings")
        mid_after = (est.estimated_min_bytes + est.estimated_max_bytes) // 2
        saved = max(0, it.size_bytes - mid_after)
        selected.append(
            ShrinkQueueCandidate(
                uuid=it.uuid,
                filename=it.filename,
                date_iso=it.date_iso,
                original_bytes=it.size_bytes,
                estimated_saved_bytes=saved,
                albums=list(it.albums),
                is_screen_recording=True,
                reason=f"Screen recording • {age_days} days old",
            )
        )
        if len(selected) >= limit:
            break
    return ShrinkQueueResponse(
        count=len(selected),
        total_original_bytes=sum(x.original_bytes for x in selected),
        estimated_total_saved_bytes=sum(x.estimated_saved_bytes for x in selected),
        items=selected,
    )


@dataclass
class BatchShrinkManager:
    cache: LibraryCache
    shrink_manager: VideoShrinkManager
    _lock: threading.Lock = field(default_factory=threading.Lock)
    _stop_flag: bool = False
    _status: BatchShrinkStatus = field(default_factory=BatchShrinkStatus)

    def _update(self, **kwargs: object) -> BatchShrinkStatus:
        with self._lock:
            data = self._status.model_dump()
            data.update(kwargs)
            data["updated_at"] = datetime.now(timezone.utc).isoformat()
            self._status = BatchShrinkStatus(**data)
            return self._status

    def get_status(self) -> BatchShrinkStatus:
        with self._lock:
            return self._status.model_copy(deep=True)

    def stop(self) -> BatchShrinkStatus:
        with self._lock:
            self._stop_flag = True
        return self._update(cancelled=True, message="Stopping after current video...")

    def start(
        self,
        uuids: list[str],
        *,
        preset: ShrinkPreset = "balanced",
        replace_original: bool = True,
    ) -> BatchShrinkStatus:
        with self._lock:
            if self._status.running:
                return self._status.model_copy(deep=True)
            self._stop_flag = False

        valid_items: list[PhotoItem] = []
        for u in uuids:
            it = cache_get_video(self.cache, u)
            if it is not None:
                valid_items.append(it)

        results = [
            BatchShrinkItemResult(
                uuid=it.uuid,
                filename=it.filename,
                state="pending",
                original_bytes=it.size_bytes,
            )
            for it in valid_items
        ]
        status = self._update(
            running=bool(valid_items),
            cancelled=False,
            preset=preset,
            total=len(valid_items),
            completed=0,
            succeeded=0,
            failed=0,
            total_saved_bytes=0,
            current_uuid=None,
            current_filename="",
            current_stage="Queued" if valid_items else "No eligible videos found.",
            current_progress=0.0,
            items=results,
            message="" if valid_items else "No eligible videos found to shrink.",
        )
        if valid_items:
            t = threading.Thread(
                target=self._run_queue,
                args=(valid_items, preset, replace_original),
                daemon=True,
            )
            t.start()
        return status

    def _run_queue(
        self,
        items: list[PhotoItem],
        preset: ShrinkPreset,
        replace_original: bool,
    ) -> None:
        total_saved = 0
        succeeded = 0
        failed = 0
        for idx, it in enumerate(items):
            with self._lock:
                cancelled = self._stop_flag
                cur_items = [x.model_copy() for x in self._status.items]

            if cancelled:
                for rest in cur_items[idx:]:
                    rest.state = "skipped"
                    rest.message = "Cancelled before starting."
                self._update(
                    running=False,
                    items=cur_items,
                    current_uuid=None,
                    current_stage="Stopped",
                    message=f"Stopped early — shrunk {succeeded} video(s), saved {total_saved / (1024**2):.0f} MB.",
                )
                return

            cur_items[idx].state = "running"
            self._update(
                items=cur_items,
                current_uuid=it.uuid,
                current_filename=it.filename,
                current_stage="Starting...",
                current_progress=0.05,
            )
            self.shrink_manager.start(
                it,
                preset=preset,
                replace_original=replace_original,
                verify_before_replace=False,
            )
            while True:
                st = self.shrink_manager.get_status(it.uuid)
                self._update(
                    current_stage=st.stage_label,
                    current_progress=st.progress,
                )
                if st.state in {"done", "error", "idle"}:
                    with self._lock:
                        cur_items = [x.model_copy() for x in self._status.items]
                    if st.state == "done":
                        succeeded += 1
                        total_saved += st.saved_bytes
                        cur_items[idx].state = "done"
                        cur_items[idx].saved_bytes = st.saved_bytes
                        cur_items[idx].message = st.message
                    else:
                        failed += 1
                        cur_items[idx].state = "error"
                        cur_items[idx].message = st.message or st.error or "Failed."
                    self._update(
                        completed=idx + 1,
                        succeeded=succeeded,
                        failed=failed,
                        total_saved_bytes=total_saved,
                        items=cur_items,
                    )
                    break
                time.sleep(0.25)

        self._update(
            running=False,
            current_uuid=None,
            current_filename="",
            current_stage="Batch complete",
            current_progress=1.0,
            message=(
                f"Finished {len(items)} video(s): {succeeded} shrunk, {failed} skipped/failed • "
                f"Total saved: {total_saved / (1024**3):.2f} GB."
            ),
        )


def cache_get_video(cache: LibraryCache, uuid: str) -> PhotoItem | None:
    it = cache.get_photo(uuid)
    if it is not None and it.media_type == "video":
        return it
    return None


# ---------------------------------------------------------------------------
# 2. Live Photo -> Still Shrink & Replace
# ---------------------------------------------------------------------------


def list_live_still_candidates(cache: LibraryCache, *, limit: int = 30) -> LiveStillCandidatesResponse:
    items, _ = cache.list_photos(bucket="all", live_only=True, sort="size", limit=max(limit * 3, 100))
    # Prioritize heaviest paired .MOV, non-favorites, static/doc shots first
    def _rank(it: PhotoItem) -> tuple[int, int]:
        static_bonus = 1 if (it.is_screenshot or "receipt" in (it.doc_category or "").lower()) else 0
        non_fav_bonus = 1 if not it.is_favorite else 0
        return (-(static_bonus * 2 + non_fav_bonus), -it.live_video_bytes)

    filtered = [it for it in items if it.triage_status != "trash" and it.live_video_bytes > 0]
    filtered.sort(key=_rank)
    selected = filtered[:limit]
    out = [
        LiveStillCandidate(
            uuid=it.uuid,
            filename=it.filename,
            date_iso=it.date_iso,
            photo_bytes=it.size_bytes,
            live_video_bytes=it.live_video_bytes,
            is_favorite=it.is_favorite,
            reason=(
                "Screenshot/Doc Live Photo"
                if it.is_screenshot
                else f"Paired .MOV uses {it.live_video_bytes / (1024**2):.1f} MB"
            ),
        )
        for it in selected
    ]
    return LiveStillCandidatesResponse(
        count=len(out),
        total_reclaimable_bytes=sum(x.live_video_bytes for x in out),
        items=out,
    )


def replace_live_with_still(
    item: PhotoItem,
    *,
    source_mode: str,
    replace_original: bool = True,
) -> SingleReplaceResponse:
    if not item.is_live_photo:
        raise ValueError("Item is not a Live Photo.")

    orig_total = max(item.size_bytes, item.size_bytes + 0)
    est_mov = max(item.live_video_bytes, int(orig_total * 0.45))

    if source_mode == "demo" or item.uuid.startswith("DEMO-"):
        new_bytes = max(1, orig_total - est_mov) if orig_total > est_mov else max(1, int(orig_total * 0.52))
        saved = max(0, orig_total - new_bytes)
        pct = round((saved / orig_total) * 100.0, 1) if orig_total > 0 else 0.0
        return SingleReplaceResponse(
            uuid=item.uuid,
            filename=item.filename,
            original_bytes=orig_total,
            new_bytes=new_bytes,
            saved_bytes=saved,
            savings_percent=pct,
            replaced_original=replace_original,
            simulated=True,
            message=f"Demo simulation: kept sharp still frame, dropped paired .MOV (saved {saved / (1024**2):.1f} MB • {pct:.0f}%).",
        )

    RESCUE_TEMP_DIR.mkdir(parents=True, exist_ok=True)
    jpg_bytes = get_full_image_jpeg(item, source_mode, download=True)
    if not jpg_bytes:
        raise RuntimeError("Could not extract the still image from this Live Photo.")

    out_path = RESCUE_TEMP_DIR / f"{item.uuid}_still.jpg"
    out_path.write_bytes(jpg_bytes)
    try:
        new_bytes = out_path.stat().st_size
        replaced, note = _replace_photo_in_photokit(
            original_uuid=item.uuid,
            new_image_path=out_path,
            item=item,
            replace_original=replace_original,
        )
        saved = max(0, (orig_total + item.live_video_bytes) - new_bytes)
        base = max(1, orig_total + item.live_video_bytes)
        pct = round((saved / base) * 100.0, 1)
        return SingleReplaceResponse(
            uuid=item.uuid,
            filename=item.filename,
            original_bytes=base,
            new_bytes=new_bytes,
            saved_bytes=saved,
            savings_percent=pct,
            replaced_original=replaced,
            simulated=False,
            message=f"Converted Live Photo to still (saved ~{saved / (1024**2):.1f} MB • {pct:.0f}%). {note}",
        )
    finally:
        out_path.unlink(missing_ok=True)


# ---------------------------------------------------------------------------
# 3. Heavy PNG / RAW / Uncompressed -> HEIC Shrink & Replace
# ---------------------------------------------------------------------------


def list_heavy_uncompressed(
    cache: LibraryCache,
    *,
    min_mb: float = 3.0,
    limit: int = 30,
) -> HeavyUncompressedResponse:
    ext_clauses = " OR ".join(f"LOWER(filename) LIKE '%{e}'" for e in sorted(_UNCOMPRESSED_EXTS))
    with cache._connect() as conn:
        rows = conn.execute(
            f"SELECT * FROM photos WHERE media_type = 'photo' AND triage_status != 'trash' AND ({ext_clauses}) ORDER BY size_bytes DESC"
        ).fetchall()
    items = [cache._row_to_item(r) for r in rows]
    source_mode = cache.get_source_mode()
    min_bytes = int(min_mb * 1024 * 1024)
    selected: list[HeavyUncompressedCandidate] = []
    for it in items:
        ext = Path(it.filename).suffix.lower()
        if ext not in _UNCOMPRESSED_EXTS:
            continue
        if it.size_bytes < min_bytes and source_mode != "demo":
            continue
        est_saved = int(it.size_bytes * 0.72)
        selected.append(
            HeavyUncompressedCandidate(
                uuid=it.uuid,
                filename=it.filename,
                ext=ext,
                date_iso=it.date_iso,
                original_bytes=it.size_bytes,
                estimated_saved_bytes=est_saved,
                is_favorite=it.is_favorite,
            )
        )
        if len(selected) >= limit:
            break
    return HeavyUncompressedResponse(
        count=len(selected),
        total_original_bytes=sum(x.original_bytes for x in selected),
        estimated_total_saved_bytes=sum(x.estimated_saved_bytes for x in selected),
        items=selected,
    )


def convert_uncompressed_to_heic_replace(
    item: PhotoItem,
    *,
    source_mode: str,
    quality: int = 85,
    replace_original: bool = True,
) -> SingleReplaceResponse:
    ext = Path(item.filename).suffix.lower()
    if item.media_type != "photo" or ext not in _UNCOMPRESSED_EXTS:
        raise ValueError(f"Only heavy uncompressed/RAW photos ({', '.join(sorted(_UNCOMPRESSED_EXTS))}) are supported.")

    orig_bytes = max(1, item.size_bytes)
    if source_mode == "demo" or item.uuid.startswith("DEMO-"):
        new_bytes = max(1, int(orig_bytes * 0.24))
        saved = orig_bytes - new_bytes
        pct = round((saved / orig_bytes) * 100.0, 1)
        return SingleReplaceResponse(
            uuid=item.uuid,
            filename=item.filename,
            original_bytes=orig_bytes,
            new_bytes=new_bytes,
            saved_bytes=saved,
            savings_percent=pct,
            replaced_original=replace_original,
            simulated=True,
            message=f"Demo simulation: converted {ext.upper()} → HEIC ({orig_bytes / (1024**2):.1f} MB → {new_bytes / (1024**2):.1f} MB • {pct:.0f}% smaller).",
        )

    src = Path(item.original_path) if item.original_path and Path(item.original_path).is_file() else None
    RESCUE_TEMP_DIR.mkdir(parents=True, exist_ok=True)
    tmp_src: Path | None = None
    out_path = RESCUE_TEMP_DIR / f"{item.uuid}_converted.heic"
    try:
        if src is None:
            raw_bytes = get_full_image_jpeg(item, source_mode, download=True)
            tmp_src = RESCUE_TEMP_DIR / f"{item.uuid}_src.jpg"
            tmp_src.write_bytes(raw_bytes)
            src = tmp_src

        sips = shutil.which("sips")
        if sips:
            proc = subprocess.run(
                [
                    sips,
                    "-s",
                    "format",
                    "heic",
                    "-s",
                    "formatOptions",
                    str(int(quality)),
                    str(src),
                    "--out",
                    str(out_path),
                ],
                capture_output=True,
                text=True,
                check=False,
            )
            if proc.returncode != 0 or not out_path.is_file() or out_path.stat().st_size == 0:
                raise RuntimeError(f"sips HEIC conversion failed: {(proc.stderr or proc.stdout).strip()[:300]}")
        else:
            raise RuntimeError("macOS sips tool is required for HEIC conversion.")

        new_bytes = out_path.stat().st_size
        if new_bytes >= int(orig_bytes * 0.95):
            raise RuntimeError(
                f"Converted HEIC ({new_bytes / (1024**2):.1f} MB) was not meaningfully smaller than original "
                f"({orig_bytes / (1024**2):.1f} MB). Kept original untouched."
            )
        saved = orig_bytes - new_bytes
        pct = round((saved / orig_bytes) * 100.0, 1)
        replaced, note = _replace_photo_in_photokit(
            original_uuid=item.uuid,
            new_image_path=out_path,
            item=item,
            replace_original=replace_original,
        )
        return SingleReplaceResponse(
            uuid=item.uuid,
            filename=item.filename,
            original_bytes=orig_bytes,
            new_bytes=new_bytes,
            saved_bytes=saved,
            savings_percent=pct,
            replaced_original=replaced,
            simulated=False,
            message=f"Converted {ext.upper()} → HEIC (saved {saved / (1024**2):.1f} MB • {pct:.0f}%). {note}",
        )
    finally:
        out_path.unlink(missing_ok=True)
        if tmp_src is not None:
            tmp_src.unlink(missing_ok=True)


# ---------------------------------------------------------------------------
# 4. Auto-Trim Dead Intro/Outro & Pocket Footage
# ---------------------------------------------------------------------------


def detect_dead_segments(item: PhotoItem, *, source_mode: str) -> DeadSegmentReport:
    if item.media_type != "video":
        raise ValueError("Dead segment detection only applies to videos.")

    if source_mode == "demo" or item.uuid.startswith("DEMO-"):
        dur = 48.0
        intro = 4.5
        outro = 6.0
        kept = dur - intro - outro
        ratio = (intro + outro) / dur
        saved = int(item.size_bytes * ratio)
        return DeadSegmentReport(
            uuid=item.uuid,
            filename=item.filename,
            duration_sec=dur,
            dead_intro_sec=intro,
            dead_outro_sec=outro,
            suggested_start_sec=intro,
            suggested_end_sec=dur - outro,
            estimated_saved_bytes=saved,
            estimated_savings_percent=round(ratio * 100.0, 1),
            has_dead_segments=True,
            simulated=True,
            reason=f"Detected {intro:.1f}s dark pocket intro & {outro:.1f}s static ending (keep {kept:.1f}s).",
        )

    src_path, _ = get_video_file_path(item, source_mode, download=False)
    import AVFoundation
    import CoreMedia
    import Foundation
    from PIL import Image, ImageStat
    import io

    url = Foundation.NSURL.fileURLWithPath_(str(src_path))
    asset = AVFoundation.AVURLAsset.URLAssetWithURL_options_(url, None)
    dur = float(CoreMedia.CMTimeGetSeconds(asset.duration()) or 0.0)
    if dur <= 4.0:
        return DeadSegmentReport(
            uuid=item.uuid,
            filename=item.filename,
            duration_sec=round(dur, 1),
            dead_intro_sec=0.0,
            dead_outro_sec=0.0,
            suggested_start_sec=0.0,
            suggested_end_sec=round(dur, 1),
            estimated_saved_bytes=0,
            estimated_savings_percent=0.0,
            has_dead_segments=False,
            simulated=False,
            reason="Video is short (≤ 4s); no trimming needed.",
        )

    gen = AVFoundation.AVAssetImageGenerator.assetImageGeneratorWithAsset_(asset)
    gen.setAppliesPreferredTrackTransform_(True)
    gen.setMaximumSize_(Foundation.CGSizeMake(160, 160))

    import AppKit

    step = max(1.0, dur / 24.0)
    times = [i * step for i in range(int(dur / step) + 1) if i * step < dur]
    lumas: list[tuple[float, float]] = []
    for ts in times:
        ct = CoreMedia.CMTimeMakeWithSeconds(ts, 600)
        cg, _, _ = gen.copyCGImageAtTime_actualTime_error_(ct, None, None)
        if cg is None:
            continue
        rep = AppKit.NSBitmapImageRep.alloc().initWithCGImage_(cg)
        raw = rep.representationUsingType_properties_(AppKit.NSBitmapImageFileTypeJPEG, None)
        im = Image.open(io.BytesIO(bytes(raw))).convert("L")
        mean_l = float(ImageStat.Stat(im).mean[0])
        lumas.append((ts, mean_l))

    dark_thresh = 24.0
    start_ts = 0.0
    for ts, lum in lumas:
        if lum < dark_thresh:
            start_ts = min(dur - 2.0, ts + step)
        else:
            break

    end_ts = dur
    for ts, lum in reversed(lumas):
        if lum < dark_thresh:
            end_ts = max(start_ts + 2.0, ts)
        else:
            break

    intro = round(max(0.0, start_ts), 1)
    outro = round(max(0.0, dur - end_ts), 1)
    has_dead = (intro >= 1.5 or outro >= 1.5) and (end_ts - start_ts) >= 2.0
    ratio = ((intro + outro) / dur) if (has_dead and dur > 0) else 0.0
    saved = int(item.size_bytes * ratio)
    return DeadSegmentReport(
        uuid=item.uuid,
        filename=item.filename,
        duration_sec=round(dur, 1),
        dead_intro_sec=intro,
        dead_outro_sec=outro,
        suggested_start_sec=intro if has_dead else 0.0,
        suggested_end_sec=round(end_ts, 1) if has_dead else round(dur, 1),
        estimated_saved_bytes=saved,
        estimated_savings_percent=round(ratio * 100.0, 1),
        has_dead_segments=has_dead,
        simulated=False,
        reason=(
            f"Detected {intro:.1f}s dark intro and {outro:.1f}s dark outro."
            if has_dead
            else "No dark/pocket intro or outro frames detected."
        ),
    )


def trim_and_replace_video(
    item: PhotoItem,
    *,
    source_mode: str,
    start_sec: float,
    end_sec: float,
    replace_original: bool = True,
) -> SingleReplaceResponse:
    if item.media_type != "video":
        raise ValueError("Only videos can be trimmed.")
    if end_sec <= start_sec + 0.5:
        raise ValueError("end_sec must be at least 0.5s after start_sec.")

    orig_bytes = max(1, item.size_bytes)
    if source_mode == "demo" or item.uuid.startswith("DEMO-"):
        ratio = max(0.15, min(0.90, (end_sec - start_sec) / 48.0))
        new_bytes = max(1, int(orig_bytes * ratio))
        saved = orig_bytes - new_bytes
        pct = round((saved / orig_bytes) * 100.0, 1)
        return SingleReplaceResponse(
            uuid=item.uuid,
            filename=item.filename,
            original_bytes=orig_bytes,
            new_bytes=new_bytes,
            saved_bytes=saved,
            savings_percent=pct,
            replaced_original=replace_original,
            simulated=True,
            message=f"Demo simulation: trimmed to {start_sec:.1f}s–{end_sec:.1f}s (saved {saved / (1024**2):.1f} MB • {pct:.0f}%).",
        )

    src_path, _ = get_video_file_path(item, source_mode, download=True)
    SHRINK_CACHE_DIR.mkdir(parents=True, exist_ok=True)
    ffmpeg = shutil.which("ffmpeg")
    if not ffmpeg:
        raise RuntimeError("Install ffmpeg (`brew install ffmpeg`) to auto-trim and replace videos.")

    orig_dt = _parse_item_datetime(item)
    meta_args = ["-map_metadata", "0"]
    if orig_dt is not None:
        utc_iso = orig_dt.astimezone(timezone.utc).strftime("%Y-%m-%dT%H:%M:%S.000000Z")
        meta_args.extend(["-metadata", f"creation_time={utc_iso}"])
    out_path = SHRINK_CACHE_DIR / f"{item.uuid}_trimmed.mp4"
    try:
        proc = subprocess.run(
            [
                ffmpeg,
                "-y",
                "-ss",
                f"{start_sec:.2f}",
                "-to",
                f"{end_sec:.2f}",
                "-i",
                str(src_path),
                "-c",
                "copy",
                *meta_args,
                "-movflags",
                "+faststart+use_metadata_tags",
                str(out_path),
            ],
            capture_output=True,
            text=True,
            check=False,
        )
        if proc.returncode != 0 or not out_path.is_file() or out_path.stat().st_size == 0:
            raise RuntimeError(f"ffmpeg trim failed: {(proc.stderr or proc.stdout).strip()[:300]}")
        _apply_file_timestamps(out_path, orig_dt, src=src_path)
        new_bytes = out_path.stat().st_size
        if new_bytes >= int(orig_bytes * 0.95):
            raise RuntimeError("Trimmed video was not meaningfully smaller than original. Kept original untouched.")
        saved = orig_bytes - new_bytes
        pct = round((saved / orig_bytes) * 100.0, 1)
        replaced, note, _meta = _replace_video_in_photokit(
            original_uuid=item.uuid,
            compressed_path=out_path,
            item=item,
            replace_original=replace_original,
        )
        return SingleReplaceResponse(
            uuid=item.uuid,
            filename=item.filename,
            original_bytes=orig_bytes,
            new_bytes=new_bytes,
            saved_bytes=saved,
            savings_percent=pct,
            replaced_original=replaced,
            simulated=False,
            message=f"Trimmed {start_sec:.1f}s–{end_sec:.1f}s (saved {saved / (1024**2):.1f} MB • {pct:.0f}%). {note}",
        )
    finally:
        out_path.unlink(missing_ok=True)


# ---------------------------------------------------------------------------
# 5. Smart iCloud Tier Rescue Planner
# ---------------------------------------------------------------------------


def build_icloud_tier_rescue_plan(
    cache: LibraryCache,
    *,
    target_gb: float = 50.0,
    include_duplicates: bool = True,
) -> TierRescuePlanResponse:
    summary = cache.get_summary()
    current_bytes = int(summary.total_bytes)
    target_bytes = int(target_gb * (1024**3))
    needed = max(0, current_bytes - target_bytes)

    steps: list[TierRescueStep] = []

    top_vids = list_top_videos_to_shrink(cache, min_mb=150.0, limit=15)
    if top_vids.count > 0:
        steps.append(
            TierRescueStep(
                step_id="shrink_videos",
                title=f"Shrink Top {top_vids.count} Biggest Videos",
                description="Re-encode giant videos to HEVC while keeping original audio, date, GPS & albums.",
                item_count=top_vids.count,
                estimated_saved_bytes=top_vids.estimated_total_saved_bytes,
                uuids=[x.uuid for x in top_vids.items],
                preview_items=[
                    TierRescuePreviewItem(
                        uuid=x.uuid,
                        filename=x.filename,
                        date_iso=x.date_iso,
                        original_bytes=x.original_bytes,
                        estimated_saved_bytes=x.estimated_saved_bytes,
                        reason=x.reason,
                    )
                    for x in top_vids.items[:10]
                ],
                deletes_memories=False,
            )
        )

    scr = list_old_screen_recordings(cache, min_age_days=90, limit=25)
    if scr.count > 0:
        steps.append(
            TierRescueStep(
                step_id="downgrade_screen_recordings",
                title=f"Downgrade {scr.count} Old Screen Recordings",
                description="Compress 90+ day old screen recordings to compact 720p HEVC (~85% smaller).",
                item_count=scr.count,
                estimated_saved_bytes=scr.estimated_total_saved_bytes,
                uuids=[x.uuid for x in scr.items],
                preview_items=[
                    TierRescuePreviewItem(
                        uuid=x.uuid,
                        filename=x.filename,
                        date_iso=x.date_iso,
                        original_bytes=x.original_bytes,
                        estimated_saved_bytes=x.estimated_saved_bytes,
                        reason=x.reason,
                    )
                    for x in scr.items[:10]
                ],
                deletes_memories=False,
            )
        )

    raws = list_heavy_uncompressed(cache, min_mb=3.0, limit=30)
    if raws.count > 0:
        steps.append(
            TierRescueStep(
                step_id="convert_heic",
                title=f"Convert {raws.count} Heavy PNG / RAW → HEIC",
                description="Convert bulky uncompressed photos to high-quality HEIC with zero visible loss.",
                item_count=raws.count,
                estimated_saved_bytes=raws.estimated_total_saved_bytes,
                uuids=[x.uuid for x in raws.items],
                preview_items=[
                    TierRescuePreviewItem(
                        uuid=x.uuid,
                        filename=x.filename,
                        date_iso=x.date_iso,
                        original_bytes=x.original_bytes,
                        estimated_saved_bytes=x.estimated_saved_bytes,
                        reason=f"{x.ext.upper()} → HEIC",
                    )
                    for x in raws.items[:10]
                ],
                deletes_memories=False,
            )
        )

    lives = list_live_still_candidates(cache, limit=40)
    if lives.count > 0:
        steps.append(
            TierRescueStep(
                step_id="live_to_still",
                title=f"Convert {lives.count} Heavy Live Photos → Still",
                description="Keep sharp still frames and drop bulky paired .MOV motion clips.",
                item_count=lives.count,
                estimated_saved_bytes=lives.total_reclaimable_bytes,
                uuids=[x.uuid for x in lives.items],
                preview_items=[
                    TierRescuePreviewItem(
                        uuid=x.uuid,
                        filename=x.filename,
                        date_iso=x.date_iso,
                        original_bytes=x.photo_bytes + x.live_video_bytes,
                        estimated_saved_bytes=x.live_video_bytes,
                        reason=x.reason,
                    )
                    for x in lives.items[:10]
                ],
                deletes_memories=False,
            )
        )

    if include_duplicates:
        dups = find_exact_duplicates(cache, limit_groups=40)
        dup_uuids: list[str] = []
        dup_previews: list[TierRescuePreviewItem] = []
        for g in dups.groups:
            if len(g.items) > 1:
                keeper = g.items[0]
                for extra in g.items[1:]:
                    dup_uuids.append(extra.uuid)
                    if len(dup_previews) < 10:
                        dup_previews.append(
                            TierRescuePreviewItem(
                                uuid=extra.uuid,
                                filename=extra.filename,
                                date_iso=extra.date_iso,
                                original_bytes=extra.size_bytes,
                                estimated_saved_bytes=extra.size_bytes,
                                reason=f"Duplicate of {keeper.filename} ({g.match_type})",
                            )
                        )
        if dup_uuids:
            steps.append(
                TierRescueStep(
                    step_id="exact_duplicates",
                    title=f"Remove {len(dup_uuids)} Exact Duplicate Extra(s)",
                    description="Identical file copies (always keeps the original copy safely).",
                    item_count=len(dup_uuids),
                    estimated_saved_bytes=dups.total_recoverable_bytes,
                    uuids=dup_uuids,
                    preview_items=dup_previews,
                    deletes_memories=False,
                )
            )

    projected_saved = sum(s.estimated_saved_bytes for s in steps)
    projected_final = max(0, current_bytes - projected_saved)
    reaches = projected_final <= target_bytes
    summary_text = (
        f"Your library is {current_bytes / (1024**3):.1f} GB. "
        f"This zero-regret plan saves ~{projected_saved / (1024**3):.1f} GB → ~{projected_final / (1024**3):.1f} GB "
        f"({'reaches' if reaches else 'gets closer to'} your {target_gb:.0f} GB target without deleting real memories)."
    )
    return TierRescuePlanResponse(
        current_bytes=current_bytes,
        target_bytes=target_bytes,
        needed_savings_bytes=needed,
        projected_savings_bytes=projected_saved,
        projected_final_bytes=projected_final,
        reaches_target=reaches,
        steps=steps,
        summary_text=summary_text,
    )
