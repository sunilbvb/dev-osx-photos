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
    verify_before_replace: bool = False


class ShrinkConfirmRequest(BaseModel):
    replace_original: bool = True


class ShrinkCompareInfo(BaseModel):
    uuid: str
    filename: str
    original_bytes: int
    compressed_bytes: int
    saved_bytes: int
    savings_percent: float
    duration_sec: float = 0.0
    before_resolution: str = ""
    after_resolution: str = ""
    before_codec: str = ""
    after_codec: str = "HEVC (H.265)"
    audio_note: str = "Original audio preserved"
    ready: bool = False
    simulated: bool = False


class ShrinkJobStatus(BaseModel):
    uuid: str
    filename: str
    state: Literal[
        "idle",
        "queued",
        "downloading",
        "compressing",
        "awaiting_verify",
        "replacing",
        "done",
        "error",
    ] = "idle"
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
    compare: ShrinkCompareInfo | None = None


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


def _parse_item_datetime(item: PhotoItem) -> datetime | None:
    if not item.date_iso:
        return None
    try:
        dt = datetime.fromisoformat(item.date_iso.replace("Z", "+00:00"))
        if dt.tzinfo is None:
            dt = dt.replace(tzinfo=timezone.utc)
        return dt
    except Exception:
        return None


def _apply_file_timestamps(path: Path, dt: datetime | None, src: Path | None = None) -> None:
    """Copy filesystem atime/mtime from the target datetime (or source file) so Photos sees the original date."""
    import os

    ts: float | None = None
    if dt is not None:
        ts = dt.timestamp()
    elif src is not None and src.is_file():
        ts = src.stat().st_mtime
    if ts is not None:
        try:
            os.utime(path, (ts, ts))
        except OSError:
            pass
    # Also set HFS/APFS creation/birthtime if Apple's SetFile utility is installed
    setfile = shutil.which("SetFile")
    if setfile and dt is not None:
        local_dt = dt.astimezone()
        formatted = local_dt.strftime("%m/%d/%Y %H:%M:%S")
        try:
            subprocess.run(
                [setfile, "-d", formatted, "-m", formatted, str(path)],
                capture_output=True,
                check=False,
                timeout=10,
            )
        except Exception:
            pass


def _compress_with_ffmpeg(
    src: Path,
    out: Path,
    preset: ShrinkPreset,
    *,
    creation_dt: datetime | None = None,
) -> None:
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

    meta_args: list[str] = ["-map_metadata", "0"]
    if creation_dt is not None:
        utc_iso = creation_dt.astimezone(timezone.utc).strftime("%Y-%m-%dT%H:%M:%S.000000Z")
        meta_args.extend(["-metadata", f"creation_time={utc_iso}"])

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
        *meta_args,
        "-movflags",
        "+faststart+use_metadata_tags",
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
        "--disableMetadataFilter",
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
) -> tuple[bool, str, dict[str, object]]:
    """2-step verified import: create shrunk video, verify date/GPS/duration, THEN optionally delete original."""
    import CoreLocation
    import Foundation
    import Photos

    if not ensure_photokit_authorized():
        raise PermissionError(
            "Photos permission is required to replace videos. Allow Photos access for Terminal in "
            "System Settings → Privacy & Security → Photos."
        )

    orig_asset = None
    for cid in (f"{original_uuid}/L0/001", original_uuid):
        fetch = Photos.PHAsset.fetchAssetsWithLocalIdentifiers_options_([cid], None)
        if fetch is not None and fetch.count() > 0:
            orig_asset = fetch.firstObject()
            break

    creation_date = orig_asset.creationDate() if orig_asset is not None else None
    location = orig_asset.location() if orig_asset is not None else None
    is_fav = bool(orig_asset.isFavorite()) if orig_asset is not None else item.is_favorite
    is_hidden = bool(orig_asset.isHidden()) if orig_asset is not None else False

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
    _apply_file_timestamps(compressed_path, orig_dt)

    target_albums = [a.strip() for a in item.albums if a and a.strip()]
    file_url = Foundation.NSURL.fileURLWithPath_(str(compressed_path))
    created_id_holder: list[str | None] = [None]

    # STEP 1: Import new video & restore metadata/albums WITHOUT deleting the original yet
    def import_block() -> None:
        req = Photos.PHAssetChangeRequest.creationRequestForAssetFromVideoAtFileURL_(file_url)
        if req is None:
            raise RuntimeError("PhotoKit declined creating the compressed video asset.")
        if creation_date is not None:
            req.setCreationDate_(creation_date)
        if location is not None:
            req.setLocation_(location)
        if is_fav:
            req.setFavorite_(True)
        if is_hidden:
            req.setHidden_(True)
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

    success, error = Photos.PHPhotoLibrary.sharedPhotoLibrary().performChangesAndWait_error_(
        import_block,
        None,
    )
    if not success:
        raise RuntimeError(f"Apple Photos import failed or was declined: {error}")

    # STEP 2: Verify the new PHAsset exists, has non-zero duration, and force-lock date/GPS/favorite
    new_id = created_id_holder[0]
    date_preserved = True
    gps_preserved = location is not None
    if new_id:
        new_fetch = Photos.PHAsset.fetchAssetsWithLocalIdentifiers_options_([new_id], None)
        if new_fetch is None or new_fetch.count() == 0:
            raise RuntimeError(
                "Pre-delete verification failed: new shrunk video was not found in Apple Photos. Original kept untouched."
            )
        new_asset = new_fetch.firstObject()
        dur = float(new_asset.duration() or 0.0)
        if dur <= 0.0:
            raise RuntimeError(
                "Pre-delete verification failed: new shrunk video reported 0s duration. Original kept untouched."
            )

        needs_date_fix = False
        if creation_date is not None:
            cur_d = new_asset.creationDate()
            if cur_d is None or abs(float(cur_d.timeIntervalSince1970()) - float(creation_date.timeIntervalSince1970())) > 2.0:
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

        # Final verification read
        verify_fetch = Photos.PHAsset.fetchAssetsWithLocalIdentifiers_options_([new_id], None)
        if verify_fetch is not None and verify_fetch.count() > 0:
            va = verify_fetch.firstObject()
            if creation_date is not None:
                vd = va.creationDate()
                date_preserved = vd is not None and abs(float(vd.timeIntervalSince1970()) - float(creation_date.timeIntervalSince1970())) <= 2.0
            gps_preserved = (location is None) or (va.location() is not None)

    # STEP 3: Only move original to Recently Deleted AFTER new asset passed verification
    replaced = False
    if replace_original and orig_asset is not None:
        if creation_date is not None and not date_preserved:
            raise RuntimeError(
                "Pre-delete safety check stopped deletion because the new video's timestamp did not match the original. Original kept safe."
            )
        def delete_block() -> None:
            Photos.PHAssetChangeRequest.deleteAssets_([orig_asset])
        del_ok, del_err = Photos.PHPhotoLibrary.sharedPhotoLibrary().performChangesAndWait_error_(
            delete_block,
            None,
        )
        if not del_ok:
            raise RuntimeError(
                f"Shrunk video imported & verified, but moving original to Recently Deleted failed/cancelled: {del_err}"
            )
        replaced = True

    date_note = f" Date preserved: {orig_dt.astimezone().strftime('%Y-%m-%d %H:%M:%S')}." if orig_dt is not None else ""
    album_note = f" (restored to album(s): {', '.join(target_albums)})" if target_albums else ""
    action_note = (
        "original moved to Recently Deleted (30-day recovery)"
        if replaced
        else "kept original alongside shrunk copy"
    )
    meta = {
        "new_uuid": new_id,
        "date_preserved": date_preserved,
        "gps_preserved": gps_preserved,
        "albums_restored": target_albums,
    }
    return replaced, f"Verified & imported shrunk copy into Apple Photos{album_note}; {action_note}.{date_note}", meta


def _probe_video_meta(path: Path | None) -> tuple[float, str, str]:
    """Return (duration_sec, resolution_str, codec_str) using AVFoundation or safe fallback."""
    if path is None or not path.is_file():
        return 0.0, "Unknown", "Unknown"
    try:
        import AVFoundation
        import CoreMedia
        import Foundation

        url = Foundation.NSURL.fileURLWithPath_(str(path))
        asset = AVFoundation.AVURLAsset.URLAssetWithURL_options_(url, None)
        dur_sec = float(CoreMedia.CMTimeGetSeconds(asset.duration()) or 0.0)
        if dur_sec != dur_sec or dur_sec < 0:
            dur_sec = 0.0
        vtracks = asset.tracksWithMediaType_(AVFoundation.AVMediaTypeVideo)
        res = "Unknown"
        codec = "H.264/HEVC"
        if vtracks and len(vtracks) > 0:
            tr = vtracks[0]
            nat = tr.naturalSize()
            w, h = int(round(nat.width)), int(round(nat.height))
            if w > 0 and h > 0:
                res = f"{w}×{h}"
            fdescs = tr.formatDescriptions()
            if fdescs and len(fdescs) > 0:
                try:
                    sub = CoreMedia.CMFormatDescriptionGetMediaSubType(fdescs[0])
                    codec = "".join(chr((sub >> (8 * i)) & 0xFF) for i in (3, 2, 1, 0)).strip()
                except Exception:
                    pass
        return round(dur_sec, 1), res, codec
    except Exception:
        return 0.0, "Original", "Original"


def _extract_frame_bytes(path: Path, timestamp_sec: float = 1.0, label: str | None = None) -> bytes:
    """Extract a single upright JPEG frame at timestamp_sec via AVFoundation."""
    import io
    import AVFoundation
    import CoreMedia
    import Foundation
    import Quartz
    from PIL import Image, ImageDraw

    url = Foundation.NSURL.fileURLWithPath_(str(path))
    asset = AVFoundation.AVURLAsset.URLAssetWithURL_options_(url, None)
    gen = AVFoundation.AVAssetImageGenerator.assetImageGeneratorWithAsset_(asset)
    gen.setAppliesPreferredTrackTransform_(True)
    gen.setMaximumSize_(Foundation.CGSizeMake(1280, 1280))
    t = CoreMedia.CMTimeMakeWithSeconds(max(0.0, float(timestamp_sec)), 600)
    cg_img, _actual, err = gen.copyCGImageAtTime_actualTime_error_(t, None, None)
    if cg_img is None:
        raise RuntimeError(f"Could not extract frame: {err}")

    rep = Quartz.NSBitmapImageRep.alloc().initWithCGImage_(cg_img) if hasattr(Quartz, "NSBitmapImageRep") else None
    if rep is not None:
        data = rep.representationUsingType_properties_(4, None)
        img = Image.open(io.BytesIO(bytes(data))).convert("RGB")
    else:
        import AppKit
        rep = AppKit.NSBitmapImageRep.alloc().initWithCGImage_(cg_img)
        data = rep.representationUsingType_properties_(AppKit.NSBitmapImageFileTypeJPEG, {AppKit.NSImageCompressionFactor: 0.88})
        img = Image.open(io.BytesIO(bytes(data))).convert("RGB")

    if label:
        draw = ImageDraw.Draw(img)
        draw.rectangle([12, 12, 12 + len(label) * 8 + 16, 42], fill=(0, 0, 0))
        draw.text((20, 20), label, fill=(255, 255, 255))

    buf = io.BytesIO()
    img.save(buf, format="JPEG", quality=88)
    return buf.getvalue()


def _render_demo_compare_frame(item: PhotoItem, side: str, timestamp_sec: float) -> bytes:
    """Render a clean side-by-side demo frame JPEG for Before/After verification."""
    import io
    from PIL import Image, ImageDraw
    from backend.photos_adapter import render_demo_thumbnail

    base = Image.open(io.BytesIO(render_demo_thumbnail(item))).convert("RGB").resize((960, 540))
    draw = ImageDraw.Draw(base)
    tag = (
        f"BEFORE • ORIGINAL @ {timestamp_sec:.1f}s"
        if side == "before"
        else f"AFTER • HEVC SHRUNK @ {timestamp_sec:.1f}s"
    )
    bg = (180, 45, 45) if side == "before" else (16, 145, 100)
    draw.rectangle([16, 16, 16 + len(tag) * 9 + 18, 52], fill=bg)
    draw.text((26, 26), tag, fill=(255, 255, 255))
    buf = io.BytesIO()
    base.save(buf, format="JPEG", quality=88)
    return buf.getvalue()


@dataclass
class VideoShrinkManager:
    cache: LibraryCache
    _lock: threading.Lock = field(default_factory=threading.Lock)
    _jobs: dict[str, ShrinkJobStatus] = field(default_factory=dict)
    _pending_files: dict[str, tuple[PhotoItem, Path, Path | None]] = field(default_factory=dict)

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

    def list_jobs(self) -> list[ShrinkJobStatus]:
        with self._lock:
            jobs = list(self._jobs.values())
        active_states = {"queued", "downloading", "compressing", "awaiting_verify", "replacing"}
        jobs.sort(key=lambda j: (j.state not in active_states, j.updated_at or ""), reverse=False)
        # Put active first, then newest updated_at first within each group
        active = sorted(
            [j for j in jobs if j.state in active_states],
            key=lambda j: j.updated_at or "",
            reverse=True,
        )
        other = sorted(
            [j for j in jobs if j.state not in active_states and j.state != "idle"],
            key=lambda j: j.updated_at or "",
            reverse=True,
        )
        return [*active, *other[:15]]

    def get_compare_info(self, uuid: str) -> ShrinkCompareInfo | None:
        with self._lock:
            job = self._jobs.get(uuid)
            return job.compare if job is not None else None

    def get_compare_frame(self, item: PhotoItem, side: Literal["before", "after"], timestamp_sec: float = 1.0) -> bytes:
        source_mode = self.cache.get_source_mode()
        if source_mode == "demo" or item.uuid.startswith("DEMO-"):
            return _render_demo_compare_frame(item, side, timestamp_sec)
        with self._lock:
            pending = self._pending_files.get(item.uuid)
        if pending is None:
            raise FileNotFoundError("No pending compressed video found for comparison.")
        _, out_path, src_path = pending
        target = src_path if side == "before" else out_path
        if target is None or not target.is_file():
            raise FileNotFoundError(f"Requested {side} video file is not available.")
        label = "BEFORE • Original" if side == "before" else "AFTER • HEVC Shrunk"
        return _extract_frame_bytes(target, timestamp_sec=timestamp_sec, label=label)

    def start(
        self,
        item: PhotoItem,
        *,
        preset: ShrinkPreset = "balanced",
        replace_original: bool = True,
        verify_before_replace: bool = False,
    ) -> ShrinkJobStatus:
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
            compare=None,
        )
        t = threading.Thread(
            target=self._run,
            args=(item, preset, replace_original, verify_before_replace),
            daemon=True,
        )
        t.start()
        return status

    def confirm_replace(self, uuid: str, *, replace_original: bool = True) -> ShrinkJobStatus:
        with self._lock:
            job = self._jobs.get(uuid)
            pending = self._pending_files.get(uuid)
        if job is None or job.state != "awaiting_verify":
            raise ValueError("No compressed video is awaiting verification.")
        if job.simulated:
            saved = job.saved_bytes
            pct = job.savings_percent
            return self._set(
                uuid,
                state="done",
                stage_label="Done (Demo Mode)",
                progress=1.0,
                replaced_original=replace_original,
                message=(
                    f"Verified & applied (demo): saved {saved / (1024**3):.2f} GB • {pct:.0f}% smaller. "
                    f"{'Original moved to Recently Deleted.' if replace_original else 'Kept original alongside shrunk copy.'}"
                ),
            )
        if pending is None:
            raise FileNotFoundError("Temporary compressed file is no longer available.")
        item, out_path, _ = pending
        t = threading.Thread(
            target=self._finalize_replace,
            args=(item, out_path, replace_original, job.original_bytes, job.compressed_bytes),
            daemon=True,
        )
        t.start()
        return self._set(
            uuid,
            state="replacing",
            stage_label="Saving verified video to Apple Photos...",
            progress=0.90,
        )

    def discard_pending(self, uuid: str) -> ShrinkJobStatus:
        with self._lock:
            pending = self._pending_files.pop(uuid, None)
        if pending is not None:
            _, out_path, _ = pending
            try:
                out_path.unlink(missing_ok=True)
            except OSError:
                pass
        return self._set(
            uuid,
            state="idle",
            stage_label="Cancelled — original untouched.",
            progress=0.0,
            message="Discarded compressed preview; original remains untouched.",
            compare=None,
        )

    def _finalize_replace(
        self,
        item: PhotoItem,
        out_path: Path,
        replace_original: bool,
        orig_bytes: int,
        new_bytes: int,
    ) -> None:
        saved = max(0, orig_bytes - new_bytes)
        pct = round((saved / orig_bytes) * 100.0, 1) if orig_bytes > 0 else 0.0
        try:
            replaced, note, meta = _replace_video_in_photokit(
                original_uuid=item.uuid,
                compressed_path=out_path,
                item=item,
                replace_original=replace_original,
            )
            try:
                from backend.metadata_trust import copy_note_to_new_uuid, record_shrink_history

                new_uid = str(meta["new_uuid"]) if meta.get("new_uuid") else None
                copy_note_to_new_uuid(self.cache, item.uuid, new_uid)
                record_shrink_history(
                    self.cache,
                    original_uuid=item.uuid,
                    new_uuid=new_uid,
                    filename=item.filename,
                    operation="video_shrink",
                    original_bytes=orig_bytes,
                    new_bytes=new_bytes,
                    date_preserved=bool(meta.get("date_preserved", True)),
                    gps_preserved=bool(meta.get("gps_preserved", False)),
                    albums_restored=list(meta.get("albums_restored", [])),  # type: ignore[arg-type]
                    simulated=False,
                )
            except Exception:
                pass
            with self._lock:
                self._pending_files.pop(item.uuid, None)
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
            self._set(
                item.uuid,
                state="error",
                stage_label="Replace failed — original is untouched.",
                progress=0.0,
                error=str(exc),
                message=str(exc),
            )

    def _run(
        self,
        item: PhotoItem,
        preset: ShrinkPreset,
        replace_original: bool,
        verify_before_replace: bool,
    ) -> None:
        source_mode = self.cache.get_source_mode()
        SHRINK_CACHE_DIR.mkdir(parents=True, exist_ok=True)
        out_path: Path | None = None

        try:
            if source_mode == "demo" or item.uuid.startswith("DEMO-"):
                self._set(item.uuid, state="downloading", stage_label="Fetching video from iCloud (demo)...", progress=0.25)
                time.sleep(0.2)
                self._set(item.uuid, state="compressing", stage_label="Compressing with Apple HEVC (audio untouched)...", progress=0.65)
                time.sleep(0.25)
                low_r, high_r, _ = _PRESET_FACTORS[preset]
                est_bytes = max(1, int(item.size_bytes * ((low_r + high_r) / 2.0)))
                saved = max(0, item.size_bytes - est_bytes)
                pct = round((saved / item.size_bytes) * 100.0, 1) if item.size_bytes > 0 else 0.0
                cmp_info = ShrinkCompareInfo(
                    uuid=item.uuid,
                    filename=item.filename,
                    original_bytes=item.size_bytes,
                    compressed_bytes=est_bytes,
                    saved_bytes=saved,
                    savings_percent=pct,
                    duration_sec=42.5,
                    before_resolution="3840×2160 (4K)",
                    after_resolution="1920×1080 (HEVC)" if preset != "max_savings" else "1280×720 (HEVC)",
                    before_codec="H.264 / High-Bitrate",
                    after_codec="HEVC (hvc1)",
                    audio_note="Original AAC audio preserved (lossless copy)",
                    ready=True,
                    simulated=True,
                )
                if verify_before_replace:
                    self._set(
                        item.uuid,
                        state="awaiting_verify",
                        stage_label="Ready to verify Before vs After (Demo)",
                        progress=0.88,
                        compressed_bytes=est_bytes,
                        saved_bytes=saved,
                        savings_percent=pct,
                        simulated=True,
                        compare=cmp_info,
                        message="Compare frames & specs below before moving the original to Recently Deleted.",
                    )
                    return

                self._set(item.uuid, state="replacing", stage_label="Saving shrunk copy to Apple Photos (demo)...", progress=0.90)
                time.sleep(0.15)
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
                    compare=cmp_info,
                    message=(
                        f"Demo simulation: {item.size_bytes / (1024**3):.2f} GB → "
                        f"{est_bytes / (1024**3):.2f} GB (saved {saved / (1024**3):.2f} GB • {pct:.0f}% smaller)."
                    ),
                )
                try:
                    from backend.metadata_trust import record_shrink_history

                    record_shrink_history(
                        self.cache,
                        original_uuid=item.uuid,
                        new_uuid=f"{item.uuid}-SHRUNK",
                        filename=item.filename,
                        operation="video_shrink",
                        original_bytes=item.size_bytes,
                        new_bytes=est_bytes,
                        date_preserved=True,
                        gps_preserved=item.latitude is not None,
                        albums_restored=list(item.albums),
                        simulated=True,
                    )
                except Exception:
                    pass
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
            orig_dt = _parse_item_datetime(item)
            if use_ffmpeg:
                _compress_with_ffmpeg(src_path, out_path, preset, creation_dt=orig_dt)
            else:
                _compress_with_avconvert(src_path, out_path, preset)
            _apply_file_timestamps(out_path, orig_dt, src=src_path)

            new_bytes = out_path.stat().st_size
            if new_bytes <= 0 or new_bytes >= int(orig_bytes * 0.95):
                raise RuntimeError(
                    f"Compressed file ({new_bytes / (1024**2):.1f} MB) was not meaningfully smaller than original "
                    f"({orig_bytes / (1024**2):.1f} MB). Kept original untouched."
                )

            saved = orig_bytes - new_bytes
            pct = round((saved / orig_bytes) * 100.0, 1)
            dur, b_res, b_codec = _probe_video_meta(src_path)
            _, a_res, a_codec = _probe_video_meta(out_path)
            cmp_info = ShrinkCompareInfo(
                uuid=item.uuid,
                filename=item.filename,
                original_bytes=orig_bytes,
                compressed_bytes=new_bytes,
                saved_bytes=saved,
                savings_percent=pct,
                duration_sec=dur,
                before_resolution=b_res,
                after_resolution=a_res,
                before_codec=b_codec,
                after_codec=a_codec or "HEVC",
                audio_note="Original audio preserved (-c:a copy)" if use_ffmpeg else "Apple avconvert high-quality audio",
                ready=True,
                simulated=False,
            )

            if verify_before_replace:
                with self._lock:
                    self._pending_files[item.uuid] = (item, out_path, src_path)
                self._set(
                    item.uuid,
                    state="awaiting_verify",
                    stage_label="Ready to verify Before vs After",
                    progress=0.86,
                    compressed_bytes=new_bytes,
                    saved_bytes=saved,
                    savings_percent=pct,
                    output_path=str(out_path),
                    compare=cmp_info,
                    message=(
                        f"Compressed to {new_bytes / (1024**2):.1f} MB (saved {pct:.0f}%). "
                        "Inspect frames below, then confirm replacement."
                    ),
                )
                return

            # 3. Replace in Apple Photos via PhotoKit (preserving date, GPS, favorite & albums)
            self._set(
                item.uuid,
                state="replacing",
                compressed_bytes=new_bytes,
                saved_bytes=saved,
                savings_percent=pct,
                compare=cmp_info,
                stage_label="Saving shrunk video to Apple Photos (preserving date, location & albums)...",
                progress=0.86,
            )
            self._finalize_replace(item, out_path, replace_original, orig_bytes, new_bytes)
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
