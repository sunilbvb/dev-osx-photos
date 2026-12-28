from __future__ import annotations

import shutil
import subprocess
import threading
import time
from dataclasses import dataclass, field
from datetime import datetime, timezone
from pathlib import Path
from typing import Literal

from pydantic import BaseModel

from backend.cache import LibraryCache
from backend.models import PhotoItem
from backend.photos_adapter import CACHE_ROOT, ensure_photokit_authorized, get_video_file_path

SHRINK_CACHE_DIR = CACHE_ROOT / "shrink"

ShrinkPreset = Literal["balanced", "high", "max_savings"]

_PRESET_FACTORS: dict[ShrinkPreset, tuple[float, float, str]] = {
    # (low_ratio, high_ratio, label)
    "balanced": (0.14, 0.28, "1080p HEVC • Original Audio (~75–85% smaller)"),
    "high": (0.30, 0.50, "High Quality HEVC • Original Audio (~50–70% smaller)"),
    "max_savings": (0.08, 0.18, "Compact 1080p/720p HEVC • Original Audio (~82–92% smaller)"),
}


class ShrinkEstimateResponse(BaseModel):
    uuid: str
    filename: str
    original_bytes: int
    preset: ShrinkPreset
    estimated_min_bytes: int
    estimated_max_bytes: int
    engine: Literal["ffmpeg", "avconvert", "demo"]
    needs_icloud_download: bool
    albums: list[str]
    summary_text: str


class ShrinkReplaceRequest(BaseModel):
    preset: ShrinkPreset = "balanced"
    replace_original: bool = True


class ShrinkJobStatus(BaseModel):
    uuid: str
    filename: str
    state: Literal["idle", "queued", "downloading", "compressing", "replacing", "done", "error"] = "idle"
    preset: ShrinkPreset = "balanced"
    stage_label: str = ""
    progress: float = 0.0
    original_bytes: int = 0
    compressed_bytes: int = 0
    saved_bytes: int = 0
    savings_percent: float = 0.0
    replaced_original: bool = False
    simulated: bool = False
    output_path: str | None = None
    error: str | None = None
    message: str = ""
    updated_at: str = ""


def _detect_engine(source_mode: str, uuid: str) -> Literal["ffmpeg", "avconvert", "demo"]:
    if source_mode == "demo" or uuid.startswith("DEMO-"):
        return "demo"
    if shutil.which("ffmpeg"):
        return "ffmpeg"
    if shutil.which("avconvert"):
        return "avconvert"
    return "avconvert"


def build_shrink_estimate(item: PhotoItem, source_mode: str, preset: ShrinkPreset = "balanced") -> ShrinkEstimateResponse:
    low_r, high_r, label = _PRESET_FACTORS[preset]
    orig = max(0, int(item.size_bytes))
    est_min = int(orig * low_r)
    est_max = int(orig * high_r)
    engine = _detect_engine(source_mode, item.uuid)
    needs_dl = source_mode != "demo" and (not item.original_path or not Path(item.original_path).is_file())
    orig_gb = orig / (1024**3)
    min_gb = est_min / (1024**3)
    max_gb = est_max / (1024**3)
    if orig_gb >= 1.0:
        size_txt = f"{orig_gb:.2f} GB → ~{min_gb:.2f}–{max_gb:.2f} GB"
    else:
        size_txt = f"{orig / (1024**2):.0f} MB → ~{est_min / (1024**2):.0f}–{est_max / (1024**2):.0f} MB"
    dl_note = " Downloads from iCloud first." if needs_dl else " Local original ready."
    return ShrinkEstimateResponse(
        uuid=item.uuid,
        filename=item.filename,
        original_bytes=orig,
        preset=preset,
        estimated_min_bytes=est_min,
        estimated_max_bytes=est_max,
        engine=engine,
        needs_icloud_download=needs_dl,
        albums=list(item.albums),
        summary_text=f"{label}: {size_txt}.{dl_note}",
    )


def _compress_with_ffmpeg(src: Path, out: Path, preset: ShrinkPreset) -> None:
    ffmpeg = shutil.which("ffmpeg")
    if not ffmpeg:
        raise RuntimeError("ffmpeg not found.")

    if preset == "high":
        vf = "scale='min(1920,iw)':-2"
        crf = "21"
        extra: list[str] = []
    elif preset == "max_savings":
        vf = "scale='min(1280,iw)':-2"
        crf = "26"
        extra = ["-r", "30"]
    else:
        vf = "scale='min(1920,iw)':-2"
        crf = "24"
        extra = []

    cmd = [
        ffmpeg,
        "-y",
        "-i",
        str(src),
        "-vf",
        vf,
        *extra,
        "-c:v",
        "libx265",
        "-preset",
        "medium",
        "-crf",
        crf,
        "-tag:v",
        "hvc1",
        "-c:a",
        "copy",
        "-map_metadata",
        "0",
        "-movflags",
        "+faststart",
        str(out),
    ]
    proc = subprocess.run(cmd, capture_output=True, text=True, check=False)
    if proc.returncode != 0 or not out.is_file() or out.stat().st_size == 0:
        err = (proc.stderr or proc.stdout or "Unknown ffmpeg error").strip()[-400:]
        raise RuntimeError(f"ffmpeg compression failed: {err}")


def _compress_with_avconvert(src: Path, out: Path, preset: ShrinkPreset) -> None:
    avconvert = shutil.which("avconvert")
    if not avconvert:
        raise RuntimeError("Neither ffmpeg nor macOS avconvert is available on this system.")

    av_preset = {
        "high": "PresetHEVCHighestQuality",
        "balanced": "PresetHEVC1920x1080",
        "max_savings": "Preset1280x720",
    }[preset]

    cmd = [
        avconvert,
        "--source",
        str(src),
        "--preset",
        av_preset,
        "--output",
        str(out),
        "--replace",
    ]
    proc = subprocess.run(cmd, capture_output=True, text=True, check=False)
    if proc.returncode != 0 or not out.is_file() or out.stat().st_size == 0:
        err = (proc.stderr or proc.stdout or "Unknown avconvert error").strip()[-400:]
        raise RuntimeError(f"avconvert compression failed: {err}")


def _replace_video_in_photokit(
    *,
    original_uuid: str,
    compressed_path: Path,
    item: PhotoItem,
    replace_original: bool,
) -> tuple[bool, str]:
    """Import compressed video preserving date, GPS, favorite & albums; optionally delete original."""
    import CoreLocation
    import Foundation
    import Photos

    if not ensure_photokit_authorized():
        raise PermissionError(
            "Photos permission is required to replace videos. Allow Photos access for Terminal in "
            "System Settings → Privacy & Security → Photos."
        )

    orig_asset = None
    fetch = Photos.PHAsset.fetchAssetsWithLocalIdentifiers_options_(
        [f"{original_uuid}/L0/001"], None
    )
    if fetch is not None and fetch.count() > 0:
        orig_asset = fetch.firstObject()
    if orig_asset is None:
        fetch2 = Photos.PHAsset.fetchAssetsWithLocalIdentifiers_options_([original_uuid], None)
        if fetch2 is not None and fetch2.count() > 0:
            orig_asset = fetch2.firstObject()

    # Copy original creationDate, location & favorite cleanly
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

    target_albums = [a.strip() for a in item.albums if a and a.strip()]
    file_url = Foundation.NSURL.fileURLWithPath_(str(compressed_path))

    def change_block() -> None:
        req = Photos.PHAssetChangeRequest.creationRequestForAssetFromVideoAtFileURL_(file_url)
        if req is None:
            raise RuntimeError("PhotoKit declined creating the compressed video asset.")
        if creation_date is not None:
            req.setCreationDate_(creation_date)
        if location is not None:
            req.setLocation_(location)
        if is_fav:
            req.setFavorite_(True)
        placeholder = req.placeholderForCreatedAsset()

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
        change_block,
        None,
    )
    if not success:
        raise RuntimeError(f"Apple Photos replace failed or was declined: {error}")

    replaced = bool(replace_original and orig_asset is not None)
    album_note = f" (restored to album(s): {', '.join(target_albums)})" if target_albums else ""
    action_note = (
        "original moved to Recently Deleted (30-day recovery)"
        if replaced
        else "kept original alongside shrunk copy"
    )
    return replaced, f"Shrunk copy imported into Apple Photos{album_note}; {action_note}."


@dataclass
class VideoShrinkManager:
    cache: LibraryCache
    _lock: threading.Lock = field(default_factory=threading.Lock)
    _jobs: dict[str, ShrinkJobStatus] = field(default_factory=dict)

    def _set(self, uuid: str, **updates: object) -> ShrinkJobStatus:
        with self._lock:
            cur = self._jobs.get(uuid) or ShrinkJobStatus(uuid=uuid, filename="")
            data = cur.model_dump()
            data.update(updates)
            data["updated_at"] = datetime.now(timezone.utc).isoformat()
            nxt = ShrinkJobStatus(**data)
            self._jobs[uuid] = nxt
            return nxt

    def get_status(self, uuid: str) -> ShrinkJobStatus:
        with self._lock:
            return self._jobs.get(uuid) or ShrinkJobStatus(uuid=uuid, filename="")

    def start(self, item: PhotoItem, *, preset: ShrinkPreset = "balanced", replace_original: bool = True) -> ShrinkJobStatus:
        with self._lock:
            cur = self._jobs.get(item.uuid)
            if cur is not None and cur.state in {"queued", "downloading", "compressing", "replacing"}:
                return cur

        status = self._set(
            item.uuid,
            filename=item.filename,
            state="queued",
            preset=preset,
            stage_label="Starting shrink job...",
            progress=0.05,
            original_bytes=item.size_bytes,
            compressed_bytes=0,
            saved_bytes=0,
            savings_percent=0.0,
            replaced_original=False,
            simulated=False,
            error=None,
            message="",
        )
        t = threading.Thread(
            target=self._run,
            args=(item, preset, replace_original),
            daemon=True,
        )
        t.start()
        return status

    def _run(self, item: PhotoItem, preset: ShrinkPreset, replace_original: bool) -> None:
        source_mode = self.cache.get_source_mode()
        SHRINK_CACHE_DIR.mkdir(parents=True, exist_ok=True)
        out_path: Path | None = None

        try:
            if source_mode == "demo" or item.uuid.startswith("DEMO-"):
                self._set(item.uuid, state="downloading", stage_label="Fetching video from iCloud (demo)...", progress=0.25)
                time.sleep(0.3)
                self._set(item.uuid, state="compressing", stage_label="Compressing with Apple HEVC (audio untouched)...", progress=0.65)
                time.sleep(0.4)
                self._set(item.uuid, state="replacing", stage_label="Saving shrunk copy to Apple Photos (demo)...", progress=0.90)
                time.sleep(0.25)
                low_r, high_r, _ = _PRESET_FACTORS[preset]
                est_bytes = max(1, int(item.size_bytes * ((low_r + high_r) / 2.0)))
                saved = max(0, item.size_bytes - est_bytes)
                pct = round((saved / item.size_bytes) * 100.0, 1) if item.size_bytes > 0 else 0.0
                self._set(
                    item.uuid,
                    state="done",
                    stage_label="Done (Demo Mode)",
                    progress=1.0,
                    compressed_bytes=est_bytes,
                    saved_bytes=saved,
                    savings_percent=pct,
                    replaced_original=replace_original,
                    simulated=True,
                    message=(
                        f"Demo simulation: {item.size_bytes / (1024**3):.2f} GB → "
                        f"{est_bytes / (1024**3):.2f} GB (saved {saved / (1024**3):.2f} GB • {pct:.0f}% smaller)."
                    ),
                )
                return

            # 1. Fetch local original (streaming from iCloud with real progress if offloaded)
            self._set(
                item.uuid,
                state="downloading",
                stage_label="Downloading original video from iCloud...",
                progress=0.08,
            )

            def _dl_progress(frac: float) -> None:
                clamped = max(0.0, min(1.0, frac))
                self._set(
                    item.uuid,
                    state="downloading",
                    stage_label=f"Downloading from iCloud: {int(round(clamped * 100))}%...",
                    progress=0.08 + clamped * 0.40,
                )

            src_path, _ = get_video_file_path(
                item,
                source_mode,
                download=True,
                progress_callback=_dl_progress,
            )
            orig_bytes = max(item.size_bytes, src_path.stat().st_size)

            # 2. Compress with ffmpeg (if available) or native Apple Silicon avconvert
            use_ffmpeg = shutil.which("ffmpeg") is not None
            ext = ".mp4" if use_ffmpeg else ".mov"
            out_path = SHRINK_CACHE_DIR / f"{item.uuid}_shrunk{ext}"
            if out_path.exists():
                out_path.unlink()

            engine_label = "ffmpeg H.265 (exact audio copy)" if use_ffmpeg else "Apple Silicon HEVC (avconvert)"
            self._set(
                item.uuid,
                state="compressing",
                original_bytes=orig_bytes,
                stage_label=f"Compressing with {engine_label}...",
                progress=0.52,
            )
            if use_ffmpeg:
                _compress_with_ffmpeg(src_path, out_path, preset)
            else:
                _compress_with_avconvert(src_path, out_path, preset)

            new_bytes = out_path.stat().st_size
            if new_bytes <= 0 or new_bytes >= int(orig_bytes * 0.95):
                raise RuntimeError(
                    f"Compressed file ({new_bytes / (1024**2):.1f} MB) was not meaningfully smaller than original "
                    f"({orig_bytes / (1024**2):.1f} MB). Kept original untouched."
                )

            saved = orig_bytes - new_bytes
            pct = round((saved / orig_bytes) * 100.0, 1)

            # 3. Replace in Apple Photos via PhotoKit (preserving date, GPS, favorite & albums)
            self._set(
                item.uuid,
                state="replacing",
                compressed_bytes=new_bytes,
                saved_bytes=saved,
                savings_percent=pct,
                stage_label="Saving shrunk video to Apple Photos (preserving date, location & albums)...",
                progress=0.86,
            )
            replaced, note = _replace_video_in_photokit(
                original_uuid=item.uuid,
                compressed_path=out_path,
                item=item,
                replace_original=replace_original,
            )

            # Clean up temp shrunk file after verified import
            try:
                out_path.unlink(missing_ok=True)
            except OSError:
                pass

            self._set(
                item.uuid,
                state="done",
                stage_label="Completed!",
                progress=1.0,
                compressed_bytes=new_bytes,
                saved_bytes=saved,
                savings_percent=pct,
                replaced_original=replaced,
                simulated=False,
                message=(
                    f"{orig_bytes / (1024**3):.2f} GB → {new_bytes / (1024**3):.2f} GB "
                    f"(saved {saved / (1024**3):.2f} GB • {pct:.0f}% smaller). {note}"
                ),
            )
        except Exception as exc:
            if out_path is not None and out_path.exists():
                try:
                    out_path.unlink(missing_ok=True)
                except OSError:
                    pass
            self._set(
                item.uuid,
                state="error",
                stage_label="Shrink failed — original is untouched.",
                progress=0.0,
                error=str(exc),
                message=str(exc),
            )
