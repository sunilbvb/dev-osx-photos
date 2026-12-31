from __future__ import annotations

import hashlib
import io
import mimetypes
import subprocess
from pathlib import Path

from PIL import Image, ImageDraw, ImageOps, UnidentifiedImageError

from backend.demo_data import build_demo_items, render_demo_thumbnail
from backend.models import PhotoItem, ScanMode, ScanThresholds, ScoreBreakdown
from backend.scoring import classify_and_score

CACHE_ROOT = Path(__file__).resolve().parents[2] / ".cache"
THUMB_CACHE_DIR = CACHE_ROOT / "thumbs"
FULL_CACHE_DIR = CACHE_ROOT / "full"
VIDEO_CACHE_DIR = CACHE_ROOT / "videos"


def scan_photos_library(
    *,
    mode: ScanMode,
    library_path: str | None,
    thresholds: ScanThresholds,
) -> tuple[list[PhotoItem], str, str | None, str | None]:
    """Scan Apple Photos via osxphotos (read-only) or fall back to demo items."""
    if mode == "demo":
        return build_demo_items(thresholds), "demo", None, None

    try:
        import osxphotos  # Lazy import: avoids AppleScript init unless Photos is queried.

        db = osxphotos.PhotosDB(dbfile=library_path) if library_path else osxphotos.PhotosDB()
        resolved_path = getattr(db, "library_path", None) or library_path
        photos = db.photos(images=True, movies=True)

        items: list[PhotoItem] = []
        for p in photos:
            if getattr(p, "intrash", False) or getattr(p, "hidden", False):
                continue

            preview_path = _pick_local_preview_path(p)
            original_path = _pick_local_original_path(p)
            score_obj = getattr(p, "score", None)
            scores = ScoreBreakdown(
                overall=_safe_float(getattr(score_obj, "overall", None)),
                failure=_safe_float(getattr(score_obj, "failure", None)),
                noise=_safe_float(getattr(score_obj, "noise", None)),
                low_light=_safe_float(getattr(score_obj, "low_light", None)),
                curation=_safe_float(getattr(score_obj, "curation", None)),
                behavioral=_safe_float(getattr(score_obj, "behavioral", None)),
            )

            dt = getattr(p, "date", None)
            date_iso = dt.isoformat() if dt is not None else ""
            exif = getattr(p, "exif_info", None)
            camera_make = getattr(exif, "camera_make", None) if exif is not None else None
            camera_model = getattr(exif, "camera_model", None) if exif is not None else None
            is_live = bool(getattr(p, "live_photo", False))
            live_bytes = _live_video_size(p) if is_live else 0
            place_name = _extract_place_name(getattr(p, "place", None))
            lat, lon = _extract_location(getattr(p, "location", None))

            raw = PhotoItem(
                uuid=str(p.uuid),
                filename=str(getattr(p, "original_filename", None) or getattr(p, "filename", "unknown")),
                media_type="video" if getattr(p, "ismovie", False) else "photo",
                date_iso=date_iso,
                size_bytes=int(getattr(p, "original_filesize", 0) or 0),
                is_favorite=bool(getattr(p, "favorite", False)),
                is_screenshot=bool(getattr(p, "screenshot", False)),
                is_burst=bool(getattr(p, "burst", False)),
                is_live_photo=is_live,
                live_video_bytes=live_bytes,
                camera_make=str(camera_make) if camera_make else None,
                camera_model=str(camera_model) if camera_model else None,
                place_name=place_name,
                latitude=lat,
                longitude=lon,
                albums=[str(a) for a in (getattr(p, "albums", None) or [])],
                persons=[str(person) for person in (getattr(p, "persons", None) or []) if person],
                labels=[str(lbl) for lbl in (getattr(p, "labels", None) or [])],
                scores=scores,
                has_local_preview=preview_path is not None or original_path is not None,
                preview_path=preview_path,
                original_path=original_path,
            )
            items.append(classify_and_score(raw, thresholds))

        return items, "photos", str(resolved_path) if resolved_path else None, None
    except Exception as exc:
        if mode == "photos":
            raise RuntimeError(
                f"Could not read Apple Photos library ({exc}). "
                "Verify Photos.app is synced and Terminal has Full Disk Access."
            ) from exc

        warning = (
            f"Apple Photos unavailable in this environment ({exc}); "
            "loaded demo library so you can preview the workflow."
        )
        return build_demo_items(thresholds), "demo", None, warning


def extract_face_clusters(
    *,
    source_mode: str,
    library_path: str | None = None,
    demo_items: list[PhotoItem] | None = None,
) -> list[dict[str, object]]:
    """Extract individual Apple Photos ZPERSON face clusters (named + unnamed) read-only."""
    if source_mode == "demo":
        items = demo_items or []
        by_person: dict[str, list[PhotoItem]] = {}
        for it in items:
            for p in it.persons:
                if p:
                    by_person.setdefault(p, []).append(it)
        clusters: list[dict[str, object]] = []
        for idx, (pname, pitems) in enumerate(
            sorted(by_person.items(), key=lambda kv: -len(kv[1]))
        ):
            pitems_sorted = sorted(
                pitems,
                key=lambda x: (not x.is_favorite, -(x.scores.overall or 0.0)),
            )
            clusters.append(
                {
                    "cluster_id": f"DEMO-CLUSTER-{idx + 1}",
                    "original_name": "" if pname == "_UNKNOWN_" else pname,
                    "sample_uuid": pitems_sorted[0].uuid,
                    "face_cx": 0.5,
                    "face_cy": 0.38,
                    "face_size": 0.36,
                    "photo_count": len(pitems_sorted),
                    "photo_uuids": [x.uuid for x in pitems_sorted],
                    "sample_uuids": [x.uuid for x in pitems_sorted[:6]],
                }
            )
        return clusters

    import osxphotos  # Lazy import; strictly read-only.

    db = osxphotos.PhotosDB(dbfile=library_path) if library_path else osxphotos.PhotosDB()
    clusters: list[dict[str, object]] = []
    for person in db.person_info:
        try:
            pid = str(getattr(person, "uuid", "") or "").strip()
            if not pid:
                continue
            raw_name = str(getattr(person, "name", "") or "").strip()
            if raw_name == "_UNKNOWN_":
                raw_name = ""

            face_infos = list(getattr(person, "face_info", None) or [])
            seen_uuids: list[str] = []
            seen_set: set[str] = set()
            best_face = None
            for fi in face_infos:
                au = str(getattr(fi, "asset_uuid", "") or "").strip()
                if not au:
                    continue
                if au not in seen_set:
                    seen_set.add(au)
                    seen_uuids.append(au)
                if best_face is None:
                    best_face = fi

            if not seen_uuids:
                for ph in getattr(person, "photos", None) or []:
                    pu = str(getattr(ph, "uuid", "") or "").strip()
                    if pu and pu not in seen_set:
                        seen_set.add(pu)
                        seen_uuids.append(pu)

            if not seen_uuids:
                continue

            sample_uuid = seen_uuids[0]
            face_cx: float | None = None
            face_cy: float | None = None
            face_size: float | None = None
            if best_face is not None:
                sample_uuid = str(getattr(best_face, "asset_uuid", None) or sample_uuid)
                try:
                    area = best_face.mwg_rs_area
                    ax, ay, ah, aw = float(area.x), float(area.y), float(area.h), float(area.w)
                    if 0.0 <= ax <= 1.0 and 0.0 <= ay <= 1.0 and max(aw, ah) > 0.0:
                        face_cx = round(ax, 4)
                        face_cy = round(ay, 4)
                        face_size = round(max(aw, ah), 4)
                except Exception:
                    pass
                if face_cx is None:
                    try:
                        cx = float(getattr(best_face, "center_x", 0.5))
                        cy = float(getattr(best_face, "center_y", 0.5))
                        sz = float(getattr(best_face, "size", 0.25))
                        if 0.0 <= cx <= 1.0 and 0.0 <= cy <= 1.0:
                            face_cx = round(cx, 4)
                            face_cy = round(1.0 - cy, 4)
                            face_size = round(max(0.08, min(0.9, sz)), 4)
                    except Exception:
                        pass

            clusters.append(
                {
                    "cluster_id": pid,
                    "original_name": raw_name,
                    "sample_uuid": sample_uuid,
                    "face_cx": face_cx,
                    "face_cy": face_cy,
                    "face_size": face_size,
                    "photo_count": len(seen_uuids),
                    "photo_uuids": seen_uuids,
                    "sample_uuids": seen_uuids[:6],
                }
            )
        except Exception:
            continue

    clusters.sort(key=lambda c: int(c["photo_count"]), reverse=True)
    return clusters


def _pick_local_original_path(photo: object) -> str | None:
    """Return local edited or original file path if present on disk."""
    for attr in ("path_edited", "path"):
        candidate = getattr(photo, attr, None)
        if candidate and Path(candidate).is_file():
            return str(candidate)
    return None


def _pick_local_preview_path(photo: object) -> str | None:
    """Return the largest cached local derivative without downloading from iCloud."""
    derivatives = getattr(photo, "path_derivatives", None) or []
    existing: list[tuple[int, str]] = []
    for candidate in derivatives:
        if candidate:
            p = Path(candidate)
            if p.is_file():
                try:
                    existing.append((p.stat().st_size, str(p)))
                except OSError:
                    continue

    if existing:
        existing.sort(key=lambda entry: entry[0], reverse=True)
        return existing[0][1]

    return _pick_local_original_path(photo)


def _safe_float(value: object) -> float | None:
    if value is None:
        return None
    try:
        return round(float(value), 4)
    except (TypeError, ValueError):
        return None


def _live_video_size(photo: object) -> int:
    live_path = getattr(photo, "path_live_photo", None)
    if live_path:
        p = Path(live_path)
        if p.is_file():
            try:
                return int(p.stat().st_size)
            except OSError:
                return 0
    return 0


def _extract_place_name(place: object) -> str | None:
    if place is None:
        return None
    address = getattr(place, "address", None)
    if address is not None:
        parts = [
            getattr(address, "city", None),
            getattr(address, "state_province", None),
            getattr(address, "country", None),
        ]
        cleaned = [str(part).strip() for part in parts if part]
        if cleaned:
            return ", ".join(dict.fromkeys(cleaned))
    name = getattr(place, "name", None)
    return str(name).strip() if name else None


def _extract_location(location: object) -> tuple[float | None, float | None]:
    if not isinstance(location, (tuple, list)) or len(location) != 2:
        return None, None
    lat, lon = location
    if lat is None or lon is None:
        return None, None
    try:
        return float(lat), float(lon)
    except (TypeError, ValueError):
        return None, None


def get_thumbnail_jpeg(item: PhotoItem, source_mode: str) -> bytes:
    """Load and resize a cached local preview into a compact 480px JPEG (fetches iCloud preview if missing)."""
    if source_mode == "demo" or item.uuid.startswith("DEMO-"):
        return render_demo_thumbnail(item)

    src = _first_existing_path(item.preview_path, item.original_path)
    if src is not None:
        try:
            return _load_or_transcode_jpeg(src, item.uuid, max_edge=480, quality=82, cache_dir=THUMB_CACHE_DIR)
        except Exception:
            pass

    # Check if we already cached a PhotoKit preview or full original earlier.
    THUMB_CACHE_DIR.mkdir(parents=True, exist_ok=True)
    pk_thumb = THUMB_CACHE_DIR / f"pk_{item.uuid}.jpg"
    if pk_thumb.is_file() and pk_thumb.stat().st_size > 0:
        return pk_thumb.read_bytes()

    cached_full = _find_cached_media(FULL_CACHE_DIR, item.uuid)
    if cached_full is not None:
        try:
            return _load_or_transcode_jpeg(cached_full, item.uuid, max_edge=480, quality=82, cache_dir=THUMB_CACHE_DIR)
        except Exception:
            pass

    # If Apple Photos has no local derivative on disk (e.g. evicted iCloud photo), ask PhotoKit directly.
    if item.media_type == "photo":
        try:
            fetched = _fetch_photokit_image_jpeg(item.uuid, max_edge=480, quality=82, timeout_sec=15.0)
            if fetched:
                pk_thumb.write_bytes(fetched)
                return fetched
        except Exception:
            pass

    return _render_icloud_placeholder(item)


def get_full_image_jpeg(item: PhotoItem, source_mode: str, *, download: bool = True) -> bytes:
    """Return a high-resolution (up to 2400px) JPEG for clear photo inspection & zooming."""
    if source_mode == "demo" or item.uuid.startswith("DEMO-"):
        return render_demo_thumbnail(item)

    # Prefer full original on disk first, otherwise fetch from iCloud via PhotoKit if requested.
    src = _first_existing_path(item.original_path)
    if src is None:
        src = _find_cached_media(FULL_CACHE_DIR, item.uuid)
    if src is None and download and item.media_type == "photo":
        try:
            src = _download_asset_via_photokit(item.uuid, dest_dir=FULL_CACHE_DIR, is_video=False)
        except Exception:
            src = None

    if src is None:
        src = _first_existing_path(item.preview_path)

    if src is not None:
        try:
            return _load_or_transcode_jpeg(src, item.uuid, max_edge=2400, quality=90, cache_dir=FULL_CACHE_DIR)
        except Exception:
            pass

    # Missing local derivative & original: fetch a crisp preview straight from PhotoKit/iCloud
    # so the lightbox shows the real photo immediately instead of a blank placeholder.
    if item.media_type == "photo":
        FULL_CACHE_DIR.mkdir(parents=True, exist_ok=True)
        pk_full = FULL_CACHE_DIR / f"pk_{item.uuid}.jpg"
        if pk_full.is_file() and pk_full.stat().st_size > 0:
            return pk_full.read_bytes()
        try:
            fetched = _fetch_photokit_image_jpeg(item.uuid, max_edge=1600, quality=88, timeout_sec=25.0)
            if fetched:
                pk_full.write_bytes(fetched)
                return fetched
        except Exception:
            pass
        pk_thumb = THUMB_CACHE_DIR / f"pk_{item.uuid}.jpg"
        if pk_thumb.is_file() and pk_thumb.stat().st_size > 0:
            return pk_thumb.read_bytes()

    return _render_icloud_placeholder(item)


def ensure_photokit_authorized(timeout_sec: float = 30.0) -> bool:
    """Authorize read/write access to Apple Photos via native PyObjC PhotoKit (no photoscript)."""
    import threading
    import Photos

    # PHAccessLevelReadWrite = 2; PHAuthorizationStatusAuthorized = 3, Limited = 4
    status = Photos.PHPhotoLibrary.authorizationStatusForAccessLevel_(2)
    if status in (3, 4):
        return True
    if status in (1, 2):  # Restricted / Denied
        return False

    done = threading.Event()
    result = [status]

    def handler(new_status: int) -> None:
        result[0] = new_status
        done.set()

    Photos.PHPhotoLibrary.requestAuthorizationForAccessLevel_handler_(2, handler)
    done.wait(timeout=timeout_sec)
    return result[0] in (3, 4)


def get_video_file_path(
    item: PhotoItem,
    source_mode: str,
    *,
    download: bool = True,
    progress_callback: object | None = None,
) -> tuple[Path, str]:
    """Locate or fetch a playable local video file for streaming or compression."""
    if source_mode == "demo" or item.uuid.startswith("DEMO-"):
        raise FileNotFoundError("Demo mode items do not contain real video streams.")
    if item.media_type != "video":
        raise ValueError("Requested item is not a video.")

    src = _first_existing_path(item.original_path)
    if src is None:
        cached = _find_cached_media(VIDEO_CACHE_DIR, item.uuid)
        if cached is not None:
            src = cached
        elif download:
            src = _download_asset_via_photokit(
                item.uuid,
                dest_dir=VIDEO_CACHE_DIR,
                is_video=True,
                progress_callback=progress_callback,
            )

    if src is None or not src.is_file():
        raise FileNotFoundError(
            "Video original is offloaded to iCloud and could not be downloaded right now."
        )

    mime, _ = mimetypes.guess_type(str(src))
    if src.suffix.lower() in {".mov", ".qt"}:
        mime = "video/mp4" if mime is None else mime
    return src, mime or "video/mp4"


def _first_existing_path(*candidates: str | None) -> Path | None:
    for raw in candidates:
        if raw:
            p = Path(raw)
            if p.is_file():
                return p
    return None


def _find_cached_media(cache_dir: Path, uuid: str) -> Path | None:
    if not cache_dir.is_dir():
        return None
    for candidate in cache_dir.glob(f"{uuid}.*"):
        if candidate.is_file():
            return candidate
    return None


def _download_asset_via_photokit(
    uuid: str,
    *,
    dest_dir: Path,
    is_video: bool,
    progress_callback: object | None = None,
) -> Path | None:
    """Stream an offloaded photo/video from iCloud directly to disk via native PHAssetResourceManager."""
    cached = _find_cached_media(dest_dir, uuid)
    if cached is not None:
        return cached

    import threading
    import Foundation
    import Photos

    if not ensure_photokit_authorized():
        raise PermissionError(
            "Photos permission is required to download from iCloud. Allow Photos access for Terminal in "
            "System Settings → Privacy & Security → Photos."
        )

    base_uuid = uuid.split("/")[0]
    fetch_opts = Photos.PHFetchOptions.alloc().init()
    res = Photos.PHAsset.fetchAssetsWithLocalIdentifiers_options_(
        [f"{base_uuid}/L0/001", base_uuid],
        fetch_opts,
    )
    if res is None or res.count() == 0:
        raise FileNotFoundError(f"Asset {uuid} was not found in Apple Photos via PhotoKit.")

    ph_asset = res.firstObject()
    resources = Photos.PHAssetResource.assetResourcesForAsset_(ph_asset)
    if resources is None or len(resources) == 0:
        raise FileNotFoundError(f"No downloadable resources exposed by PhotoKit for {uuid}.")

    preferred_types = (
        (Photos.PHAssetResourceTypeFullSizeVideo, Photos.PHAssetResourceTypeVideo)
        if is_video
        else (Photos.PHAssetResourceTypeFullSizePhoto, Photos.PHAssetResourceTypePhoto)
    )
    chosen = None
    for ptype in preferred_types:
        for r in resources:
            if int(r.type()) == int(ptype):
                chosen = r
                break
        if chosen is not None:
            break
    if chosen is None:
        chosen = resources[0]

    orig_name = str(chosen.originalFilename() or "")
    ext = Path(orig_name).suffix.lower() or (".mov" if is_video else ".jpg")
    dest_dir.mkdir(parents=True, exist_ok=True)
    final_path = dest_dir / f"{base_uuid}{ext}"
    tmp_path = dest_dir / f".{base_uuid}.part{ext}"
    if tmp_path.exists():
        tmp_path.unlink(missing_ok=True)

    options = Photos.PHAssetResourceRequestOptions.alloc().init()
    options.setNetworkAccessAllowed_(True)

    if callable(progress_callback):
        def _on_progress(fraction: float) -> None:
            try:
                progress_callback(float(fraction))
            except Exception:
                pass
        options.setProgressHandler_(_on_progress)

    done = threading.Event()
    err_holder: list[object | None] = [None]

    def _on_complete(err: object | None) -> None:
        err_holder[0] = err
        done.set()

    file_url = Foundation.NSURL.fileURLWithPath_(str(tmp_path))
    mgr = Photos.PHAssetResourceManager.defaultManager()
    mgr.writeDataForAssetResource_toFile_options_completionHandler_(
        chosen,
        file_url,
        options,
        _on_complete,
    )

    finished = done.wait(timeout=1800.0)
    if not finished:
        tmp_path.unlink(missing_ok=True)
        raise TimeoutError(
            "Timed out waiting for iCloud download (30 min). Check your internet connection or download the video in Photos.app first."
        )

    if err_holder[0] is not None:
        tmp_path.unlink(missing_ok=True)
        raise RuntimeError(f"iCloud download failed: {err_holder[0]}")

    if not tmp_path.is_file() or tmp_path.stat().st_size == 0:
        tmp_path.unlink(missing_ok=True)
        raise RuntimeError("iCloud download finished but produced an empty file.")

    tmp_path.replace(final_path)
    return final_path


def _load_or_transcode_jpeg(
    src: Path,
    uuid: str,
    *,
    max_edge: int,
    quality: int,
    cache_dir: Path,
) -> bytes:
    """Serve cached JPEG immediately when present, else resize/transcode once."""
    cache_dir.mkdir(parents=True, exist_ok=True)
    digest = hashlib.sha1(f"{uuid}:{src}:{max_edge}:{quality}".encode()).hexdigest()[:16]
    cached_jpg = cache_dir / f"{digest}.jpg"
    if cached_jpg.is_file():
        return cached_jpg.read_bytes()

    try:
        with Image.open(src) as img:
            img = ImageOps.exif_transpose(img).convert("RGB")
            img.thumbnail((max_edge, max_edge))
            buf = io.BytesIO()
            img.save(buf, format="JPEG", quality=quality)
            data = buf.getvalue()
            cached_jpg.write_bytes(data)
            return data
    except UnidentifiedImageError:
        subprocess.run(
            ["sips", "-s", "format", "jpeg", "-Z", str(max_edge), str(src), "--out", str(cached_jpg)],
            check=True,
            capture_output=True,
        )
        return cached_jpg.read_bytes()


def _fetch_photokit_image_jpeg(
    uuid: str,
    *,
    max_edge: int = 1200,
    quality: int = 86,
    timeout_sec: float = 20.0,
) -> bytes | None:
    """Fetch a photo preview straight from PhotoKit/iCloud via PHImageManager."""
    import threading
    import AppKit
    import Foundation
    import Photos

    if not ensure_photokit_authorized(timeout_sec=10.0):
        return None

    base_uuid = uuid.split("/")[0]
    fetch_opts = Photos.PHFetchOptions.alloc().init()
    res = Photos.PHAsset.fetchAssetsWithLocalIdentifiers_options_(
        [f"{base_uuid}/L0/001", base_uuid],
        fetch_opts,
    )
    if res is None or res.count() == 0:
        return None
    ph_asset = res.firstObject()

    req_opts = Photos.PHImageRequestOptions.alloc().init()
    req_opts.setNetworkAccessAllowed_(True)
    req_opts.setSynchronous_(False)
    # PHImageRequestOptionsDeliveryModeHighQualityFormat = 1
    req_opts.setDeliveryMode_(1)

    done = threading.Event()
    result_holder: list[bytes | None] = [None]

    def _handler(ns_image: object | None, _info: object | None) -> None:
        try:
            if ns_image is not None:
                tiff = ns_image.TIFFRepresentation()
                if tiff is not None:
                    rep = AppKit.NSBitmapImageRep.imageRepWithData_(tiff)
                    if rep is not None:
                        jpg_data = rep.representationUsingType_properties_(
                            AppKit.NSBitmapImageFileTypeJPEG,
                            {AppKit.NSImageCompressionFactor: min(0.95, quality / 100.0)},
                        )
                        if jpg_data is not None and jpg_data.length() > 0:
                            result_holder[0] = bytes(jpg_data)
        except Exception:
            pass
        finally:
            done.set()

    target_size = Foundation.NSMakeSize(float(max_edge), float(max_edge))
    mgr = Photos.PHImageManager.defaultManager()
    # PHImageContentModeAspectFit = 0
    mgr.requestImageForAsset_targetSize_contentMode_options_resultHandler_(
        ph_asset,
        target_size,
        0,
        req_opts,
        _handler,
    )
    done.wait(timeout=timeout_sec)
    raw = result_holder[0]
    if not raw:
        return None
    try:
        with Image.open(io.BytesIO(raw)) as img:
            img = ImageOps.exif_transpose(img).convert("RGB")
            img.thumbnail((max_edge, max_edge))
            buf = io.BytesIO()
            img.save(buf, format="JPEG", quality=quality)
            return buf.getvalue()
    except Exception:
        return raw


def _render_icloud_placeholder(item: PhotoItem) -> bytes:
    """Render a clean placeholder when an iCloud asset has no local thumbnail on disk."""
    img = Image.new("RGB", (480, 360), (26, 28, 34))
    draw = ImageDraw.Draw(img)
    size_mb = item.size_bytes / (1024 * 1024)
    draw.text((28, 120), item.filename, fill=(242, 242, 246))
    draw.text((28, 152), f"{item.media_type.upper()}  |  {size_mb:.1f} MB", fill=(160, 168, 184))
    draw.text((28, 184), "iCloud photo - click HD Original (F) to fetch", fill=(120, 126, 142))
    buf = io.BytesIO()
    img.save(buf, format="JPEG", quality=80)
    return buf.getvalue()


def _fetch_photokit_assets(uuids: list[str]) -> list[object]:
    """Fetch PHAsset objects via native PhotoKit (expanding /L0/001 identifiers cleanly)."""
    import Photos

    if not ensure_photokit_authorized():
        raise PermissionError(
            "Photos permission is required. "
            "Allow Photos access for Terminal in System Settings → Privacy & Security → Photos."
        )

    expanded_ids = list(dict.fromkeys([*uuids, *(f"{u.split('/')[0]}/L0/001" for u in uuids)]))
    fetch_options = Photos.PHFetchOptions.alloc().init()
    try:
        import Foundation

        fetch_options.setSortDescriptors_(
            [Foundation.NSSortDescriptor.sortDescriptorWithKey_ascending_("creationDate", True)]
        )
    except Exception:
        pass
    fetch_result = Photos.PHAsset.fetchAssetsWithLocalIdentifiers_options_(
        expanded_ids,
        fetch_options,
    )
    count = fetch_result.count() if fetch_result is not None else 0
    return [fetch_result.objectAtIndex_(idx) for idx in range(count)]


def stage_uuids_to_album(
    *,
    uuids: list[str],
    album_name: str,
    source_mode: str,
) -> tuple[int, bool, str]:
    """Add staged UUIDs to an Apple Photos album via native PhotoKit (never blocks on AppleScript)."""
    if source_mode == "demo":
        return (
            len(uuids),
            True,
            f"Simulated staging {len(uuids)} demo item(s) to album '{album_name}'.",
        )

    import Photos

    assets = _fetch_photokit_assets(uuids)
    if not assets:
        return 0, False, "No matching photos found in Apple Photos for the selected UUIDs."

    existing_album = None
    albums_res = Photos.PHAssetCollection.fetchAssetCollectionsWithType_subtype_options_(
        Photos.PHAssetCollectionTypeAlbum,
        Photos.PHAssetCollectionSubtypeAlbumRegular,
        None,
    )
    if albums_res is not None:
        for idx in range(albums_res.count()):
            col = albums_res.objectAtIndex_(idx)
            if str(col.localizedTitle() or "") == album_name:
                existing_album = col
                break

    def change_block() -> None:
        if existing_album is not None:
            req = Photos.PHAssetCollectionChangeRequest.changeRequestForAssetCollection_(existing_album)
        else:
            req = Photos.PHAssetCollectionChangeRequest.creationRequestForAssetCollectionWithTitle_(album_name)
        req.addAssets_(assets)

    success, error = Photos.PHPhotoLibrary.sharedPhotoLibrary().performChangesAndWait_error_(
        change_block,
        None,
    )
    if not success:
        raise RuntimeError(f"Apple Photos failed to stage album '{album_name}': {error}")

    return (
        len(assets),
        False,
        f"Staged {len(assets)} item(s) to Apple Photos album '{album_name}'. "
        "Review and delete them safely inside Photos.app.",
    )


def open_in_photos_app(
    *,
    uuid: str,
    source_mode: str,
    original_path: str | None = None,
) -> tuple[bool, str]:
    """Open and highlight the exact asset in Apple Photos.app with strict timeout fallbacks."""
    if source_mode == "demo" or uuid.startswith("DEMO-"):
        return True, "Simulated opening demo item in Apple Photos.app."

    base_uuid = uuid.split("/")[0].strip()
    photokit_id = f"{base_uuid}/L0/001"
    safe_id = photokit_id.replace('"', "")

    # 1. Direct AppleScript spotlight (fast when Photos is warm, strictly capped at 5s).
    #    Unlike photos://asset?identifier= (iOS-only), `spotlight` actually selects the photo on macOS.
    script = (
        'tell application "Photos"\n'
        "    activate\n"
        f'    spotlight media item id "{safe_id}"\n'
        "end tell"
    )
    osascript_error = ""
    try:
        res_script = subprocess.run(
            ["osascript", "-e", script],
            capture_output=True,
            text=True,
            timeout=5,
        )
        if res_script.returncode == 0:
            return False, "Opened and highlighted in Apple Photos.app."
        osascript_error = res_script.stderr.strip()
    except subprocess.TimeoutExpired:
        osascript_error = "Photos.app AppleScript timed out after 5s"
    except Exception as exc:
        osascript_error = str(exc)

    # 2. Fallback: reveal local original in Finder if available on disk so the user sees the exact file.
    if original_path and Path(original_path).is_file():
        res_finder = subprocess.run(
            ["open", "-R", original_path],
            capture_output=True,
            text=True,
            timeout=4,
        )
        if res_finder.returncode == 0:
            return False, "Could not spotlight in Photos.app; revealed local file in Finder."

    # 3. Last resort: bring Photos.app to the front.
    res_app = subprocess.run(
        ["open", "-a", "Photos"],
        capture_output=True,
        text=True,
        timeout=4,
    )
    if res_app.returncode == 0:
        reason = f" ({osascript_error})" if osascript_error else ""
        return False, f"Activated Apple Photos.app, but could not highlight asset automatically{reason}."

    detail = osascript_error or res_app.stderr.strip() or "LaunchServices returned non-zero status"
    raise RuntimeError(f"Could not open Photos.app: {detail}")


def delete_uuids_from_photos(
    *,
    uuids: list[str],
    source_mode: str,
) -> tuple[int, bool, str]:
    """Move selected UUIDs to Apple Photos 'Recently Deleted' via native PhotoKit."""
    if source_mode == "demo":
        return (
            len(uuids),
            True,
            f"Simulated deleting {len(uuids)} demo item(s).",
        )

    import Photos

    assets = _fetch_photokit_assets(uuids)
    if not assets:
        return 0, False, "No matching assets found in Apple Photos for deletion."

    def change_block() -> None:
        Photos.PHAssetChangeRequest.deleteAssets_(assets)

    success, error = Photos.PHPhotoLibrary.sharedPhotoLibrary().performChangesAndWait_error_(
        change_block,
        None,
    )
    if not success:
        raise RuntimeError(f"Apple Photos declined or failed deletion: {error}")

    return (
        len(assets),
        False,
        f"Moved {len(assets)} item(s) to Apple Photos 'Recently Deleted' "
        "(recoverable for 30 days, or empty Recently Deleted in Photos.app to free iCloud space now).",
    )


def export_live_photo_still(
    item: PhotoItem,
    *,
    source_mode: str,
    dest_dir: Path,
) -> tuple[Path, int, bool, str]:
    """Safely export only the still image of a Live Photo without deleting the original."""
    if not item.is_live_photo:
        raise ValueError("Selected item is not a Live Photo.")

    resolved_dir = dest_dir.expanduser().resolve()
    resolved_dir.mkdir(parents=True, exist_ok=True)
    stem = Path(item.filename).stem
    out_path = resolved_dir / f"{stem}_still.jpg"
    jpeg_bytes = get_full_image_jpeg(item, source_mode, download=False)
    out_path.write_bytes(jpeg_bytes)

    simulated = source_mode == "demo" or item.uuid.startswith("DEMO-")
    saved_estimate = max(0, item.live_video_bytes or int(item.size_bytes * 0.45))
    return (
        out_path,
        saved_estimate,
        simulated,
        f"Exported sharp still frame to {out_path}. Original Live Photo was left untouched.",
    )


UPLOAD_IMAGE_EXTS = {".jpg", ".jpeg", ".png", ".heic", ".heif", ".webp", ".tiff", ".tif", ".dng"}
UPLOAD_VIDEO_EXTS = {".mov", ".mp4", ".m4v"}


def scan_local_upload_files(
    *,
    folder_path: str | None = None,
    file_paths: list[str] | None = None,
    max_files: int = 300,
) -> tuple[str | None, list[tuple[Path, str]], int]:
    """Resolve local candidate photo/video files from a folder or explicit path list."""
    found: list[tuple[Path, str]] = []
    unsupported = 0
    resolved_dir: str | None = None

    raw_paths: list[Path] = []
    if folder_path and folder_path.strip():
        target = Path(folder_path.strip()).expanduser().resolve()
        if not target.exists() or not target.is_dir():
            raise FileNotFoundError(f"Folder not found: {target}")
        resolved_dir = str(target)
        for entry in sorted(target.iterdir()):
            if entry.is_file() and not entry.name.startswith("."):
                raw_paths.append(entry)

    for fp in file_paths or []:
        if fp.strip():
            p = Path(fp.strip()).expanduser().resolve()
            if p.is_file():
                raw_paths.append(p)

    seen: set[str] = set()
    for p in raw_paths:
        key = str(p)
        if key in seen:
            continue
        seen.add(key)
        ext = p.suffix.lower()
        if ext in UPLOAD_IMAGE_EXTS:
            found.append((p, "photo"))
        elif ext in UPLOAD_VIDEO_EXTS:
            found.append((p, "video"))
        else:
            unsupported += 1
        if len(found) >= max_files:
            break

    return resolved_dir, found, unsupported


def import_files_to_photos(
    *,
    actions: list[dict[str, object]],
    source_mode: str,
    target_album: str | None = None,
    delete_local_after_import: bool = False,
) -> tuple[int, int, int, int, int, bool, list[str], str]:
    """Import approved local files into Apple Photos (syncs automatically to iCloud Photos).

    Supports:
    - skip: do nothing
    - keep_both: import alongside any existing matching photo
    - replace: import new file and move the replaced UUID to Recently Deleted (30-day recovery)
    """
    imported = 0
    skipped = 0
    replaced = 0
    failed = 0
    deleted_local = 0
    errors: list[str] = []

    if source_mode == "demo":
        for act in actions:
            choice = str(act.get("action") or "skip")
            if choice == "skip":
                skipped += 1
            elif choice == "replace":
                imported += 1
                replaced += 1
            else:
                imported += 1
        if delete_local_after_import:
            deleted_local = imported
        return (
            imported,
            skipped,
            replaced,
            0,
            deleted_local,
            True,
            [],
            f"Simulated uploading {imported} item(s) to iCloud Photos"
            f"{f' (album: {target_album})' if target_album else ''} • "
            f"{skipped} skipped • {replaced} replaced"
            f"{f' • {deleted_local} local trashed' if deleted_local else ''}.",
        )

    import Foundation
    import Photos

    if not ensure_photokit_authorized():
        raise PermissionError(
            "Photos permission is denied for the process running the backend. "
            "Allow Photos access for Terminal (or your launcher app) in "
            "System Settings → Privacy & Security → Photos, then restart the server "
            "from Terminal.app (`./scripts/dev_osx_photos.sh restart`) or double-click "
            "`Start dev-osx-photos.command`."
        )

    to_import: list[tuple[Path, str, str | None]] = []
    for act in actions:
        choice = str(act.get("action") or "skip")
        if choice == "skip":
            skipped += 1
            continue
        fp = Path(str(act.get("file_path") or "")).expanduser()
        if not fp.is_file():
            failed += 1
            errors.append(f"File not found: {fp.name}")
            continue
        ext = fp.suffix.lower()
        media_kind = "video" if ext in UPLOAD_VIDEO_EXTS else "photo"
        rep_uuid = str(act["replace_uuid"]) if choice == "replace" and act.get("replace_uuid") else None
        to_import.append((fp, media_kind, rep_uuid))

    if not to_import:
        return 0, skipped, 0, failed, 0, False, errors, f"No files uploaded ({skipped} skipped)."

    replace_uuids = [u for _, _, u in to_import if u]
    replace_assets = _fetch_photokit_assets(replace_uuids) if replace_uuids else []
    created_placeholders: list[object] = []

    def change_block() -> None:
        nonlocal imported
        for fp, media_kind, _ in to_import:
            url = Foundation.NSURL.fileURLWithPath_(str(fp))
            if media_kind == "video":
                req = Photos.PHAssetChangeRequest.creationRequestForAssetFromVideoAtFileURL_(url)
            else:
                req = Photos.PHAssetChangeRequest.creationRequestForAssetFromImageAtFileURL_(url)
            if req is not None:
                placeholder = req.placeholderForCreatedAsset()
                if placeholder is not None:
                    created_placeholders.append(placeholder)
                imported += 1

        if target_album and target_album.strip() and created_placeholders:
            album_name = target_album.strip()
            fetch_opts = Photos.PHFetchOptions.alloc().init()
            fetch_opts.setPredicate_(
                Foundation.NSPredicate.predicateWithFormat_("title == %@", album_name)
            )
            existing = Photos.PHAssetCollection.fetchAssetCollectionsWithType_subtype_options_(
                Photos.PHAssetCollectionTypeAlbum,
                Photos.PHAssetCollectionSubtypeAlbumRegular,
                fetch_opts,
            )
            if existing.count() > 0:
                alb_req = Photos.PHAssetCollectionChangeRequest.changeRequestForAssetCollection_(
                    existing.firstObject()
                )
            else:
                alb_req = Photos.PHAssetCollectionChangeRequest.creationRequestForAssetCollectionWithTitle_(
                    album_name
                )
            if alb_req is not None:
                alb_req.addAssets_(created_placeholders)

        if replace_assets:
            Photos.PHAssetChangeRequest.deleteAssets_(replace_assets)

    success, error = Photos.PHPhotoLibrary.sharedPhotoLibrary().performChangesAndWait_error_(
        change_block,
        None,
    )
    if not success:
        raise RuntimeError(f"Apple Photos import failed or was declined: {error}")

    replaced = len(replace_assets)
    if delete_local_after_import:
        for fp, _, _ in to_import:
            try:
                safe_fp = str(fp).replace('"', '\\"')
                subprocess.run(
                    ["osascript", "-e", f'tell application "Finder" to delete POSIX file "{safe_fp}"'],
                    capture_output=True,
                    timeout=5,
                )
                deleted_local += 1
            except Exception as exc:
                errors.append(f"Could not move local file to Trash ({fp.name}): {exc}")

    album_note = f' into album "{target_album.strip()}"' if target_album and target_album.strip() else ""
    msg = (
        f"Imported {imported} item(s){album_note} — macOS will sync them to iCloud Photos automatically."
        f" ({skipped} skipped, {replaced} old copy/copies moved to Recently Deleted"
        f"{f', {deleted_local} local file(s) moved to Trash' if deleted_local else ''}.)"
    )
    return imported, skipped, replaced, failed, deleted_local, False, errors, msg


def read_file_exif_date(file_path: Path) -> str | None:
    """Return EXIF DateTimeOriginal (or DateTime) string if present."""
    try:
        with Image.open(file_path) as img:
            exif = img.getexif()
            if not exif:
                return None
            # 36867 = DateTimeOriginal, 306 = DateTime
            raw = exif.get(36867) or exif.get(306)
            return str(raw).strip() if raw else None
    except Exception:
        return None


def stamp_exif_date_copy(file_path: Path, date_iso: str) -> tuple[Path, str]:
    """Write a clean JPEG copy with DateTimeOriginal stamped without mutating the source file."""
    clean = date_iso.strip().replace("T", " ")[:19]
    if len(clean) == 10:
        clean = f"{clean} 12:00:00"
    exif_dt = clean.replace("-", ":")

    out_dir = CACHE_ROOT / "exif_fixed"
    out_dir.mkdir(parents=True, exist_ok=True)
    out_path = out_dir / f"{file_path.stem}_dated.jpg"

    with Image.open(file_path) as img:
        rgb = ImageOps.exif_transpose(img).convert("RGB")
        exif = img.getexif()
        exif[306] = exif_dt
        exif[36867] = exif_dt
        rgb.save(out_path, format="JPEG", quality=92, exif=exif.tobytes())

    return out_path, exif_dt


def discover_photos_libraries() -> list[tuple[str, str, bool]]:
    """Discover .photoslibrary bundles inside ~/Pictures."""
    pics = Path.home() / "Pictures"
    try:
        if not pics.is_dir():
            return []
        default_name = "Photos Library.photoslibrary"
        found: list[tuple[str, str, bool]] = []
        for entry in sorted(pics.glob("*.photoslibrary")):
            if entry.is_dir():
                found.append((entry.name, str(entry), entry.name == default_name))
        return found
    except OSError:
        return []


def pick_local_paths_dialog(*, mode: str = "files") -> tuple[str | None, list[str], bool]:
    """Open the native macOS Finder picker via osascript and return POSIX path(s).

    Returns (folder_path, file_paths, cancelled).
    """
    if mode == "folder":
        script = (
            'tell application "System Events"\n'
            "    activate\n"
            '    set chosen to choose folder with prompt "Select a folder to upload to iCloud Photos"\n'
            "    return POSIX path of chosen\n"
            "end tell"
        )
    else:
        script = (
            'tell application "System Events"\n'
            "    activate\n"
            '    set chosen to choose file with prompt "Select photos or videos to upload to iCloud Photos" '
            'of type {"public.image", "public.movie"} with multiple selections allowed\n'
            "    set out to {}\n"
            "    repeat with f in chosen\n"
            "        set end of out to POSIX path of f\n"
            "    end repeat\n"
            "    set AppleScript's text item delimiters to linefeed\n"
            "    return out as text\n"
            "end tell"
        )

    try:
        res = subprocess.run(
            ["osascript", "-e", script],
            capture_output=True,
            text=True,
            timeout=180,
        )
    except subprocess.TimeoutExpired:
        return None, [], True

    if res.returncode != 0:
        err = (res.stderr or "").strip()
        if "-128" in err or "User canceled" in err or "cancelled" in err.lower():
            return None, [], True
        raise RuntimeError(err or "Could not open macOS Finder picker.")

    lines = [line.strip() for line in (res.stdout or "").splitlines() if line.strip()]
    if not lines:
        return None, [], True

    if mode == "folder":
        return lines[0], [], False
    return None, lines, False


UPLOAD_PREVIEW_CACHE_DIR = CACHE_ROOT / "upload_thumbs"


def _validate_local_media_file(raw_path: str) -> tuple[Path, str]:
    """Validate that a local path exists and is a supported image or video file."""
    if not raw_path or not raw_path.strip():
        raise ValueError("Missing local file path.")
    p = Path(raw_path.strip()).expanduser().resolve()
    if not p.is_file():
        raise FileNotFoundError(f"File not found: {p.name}")
    ext = p.suffix.lower()
    if ext in UPLOAD_IMAGE_EXTS:
        return p, "photo"
    if ext in UPLOAD_VIDEO_EXTS:
        return p, "video"
    raise ValueError(f"Unsupported media file type: {ext or 'none'}")


def get_local_upload_preview_jpeg(raw_path: str, *, max_edge: int = 480) -> bytes:
    """Return a cached JPEG thumbnail/poster for any local upload candidate photo or video."""
    src, media_kind = _validate_local_media_file(raw_path)
    UPLOAD_PREVIEW_CACHE_DIR.mkdir(parents=True, exist_ok=True)
    stat = src.stat()
    digest = hashlib.sha1(f"{src}:{stat.st_size}:{int(stat.st_mtime)}:{max_edge}".encode()).hexdigest()[:16]
    cached_jpg = UPLOAD_PREVIEW_CACHE_DIR / f"{digest}.jpg"
    if cached_jpg.is_file():
        return cached_jpg.read_bytes()

    if media_kind == "photo":
        return _load_or_transcode_jpeg(
            src,
            digest,
            max_edge=max_edge,
            quality=86 if max_edge <= 640 else 90,
            cache_dir=UPLOAD_PREVIEW_CACHE_DIR,
        )

    # Video: extract upright frame with macOS AVFoundation.
    try:
        import AVFoundation
        import CoreMedia
        import Foundation
        import Quartz

        url = Foundation.NSURL.fileURLWithPath_(str(src))
        asset = AVFoundation.AVURLAsset.assetWithURL_(url)
        duration_sec = float(CoreMedia.CMTimeGetSeconds(asset.duration()))
        sec = max(0.05, min(duration_sec * 0.2, 2.0)) if duration_sec > 0 else 0.0

        generator = AVFoundation.AVAssetImageGenerator.assetImageGeneratorWithAsset_(asset)
        generator.setAppliesPreferredTrackTransform_(True)
        generator.setMaximumSize_((max_edge, max_edge))
        cm_time = CoreMedia.CMTimeMakeWithSeconds(sec, 600)
        cg_img, _, _ = generator.copyCGImageAtTime_actualTime_error_(cm_time, None, None)
        if cg_img is not None:
            data = Foundation.NSMutableData.data()
            dest = Quartz.CGImageDestinationCreateWithData(data, "public.jpeg", 1, None)
            if dest is not None:
                Quartz.CGImageDestinationAddImage(dest, cg_img, None)
                Quartz.CGImageDestinationFinalize(dest)
                raw_bytes = bytes(data)
                if raw_bytes:
                    cached_jpg.write_bytes(raw_bytes)
                    return raw_bytes
    except Exception:
        pass

    # Clean fallback poster for videos whose frame could not be decoded.
    img = Image.new("RGB", (480, 360), (20, 22, 28))
    draw = ImageDraw.Draw(img)
    size_mb = stat.st_size / (1024 * 1024)
    draw.text((28, 138), src.name[:34], fill=(242, 244, 248))
    draw.text((28, 170), f"VIDEO • {size_mb:.1f} MB", fill=(160, 168, 184))
    buf = io.BytesIO()
    img.save(buf, format="JPEG", quality=82)
    return buf.getvalue()


def get_local_upload_media_response(raw_path: str) -> tuple[str, Path | bytes, str, str]:
    """Resolve local upload media for full preview (zoomable image or streamable video).

    Returns (kind, path_or_bytes, media_type, filename) where kind is 'file' or 'bytes'.
    """
    src, media_kind = _validate_local_media_file(raw_path)
    if media_kind == "video":
        mime, _ = mimetypes.guess_type(str(src))
        if src.suffix.lower() in {".mov", ".qt"}:
            mime = "video/mp4" if mime is None else mime
        return "file", src, mime or "video/mp4", src.name

    # Browser-native photo formats can stream directly; HEIC/RAW transcode to high-res JPEG.
    if src.suffix.lower() in {".jpg", ".jpeg", ".png", ".webp"}:
        mime, _ = mimetypes.guess_type(str(src))
        return "file", src, mime or "image/jpeg", src.name

    jpeg_bytes = get_local_upload_preview_jpeg(str(src), max_edge=2400)
    return "bytes", jpeg_bytes, "image/jpeg", f"{src.stem}.jpg"


def adjust_photo_copy(
    item: PhotoItem,
    *,
    source_mode: str,
    action: str,
    angle_deg: float = 0.0,
    dest_dir: Path | None = None,
) -> tuple[str, int, int, str]:
    """Apply a non-destructive edit (rotate, straighten, auto-enhance) to a saved JPEG copy."""
    from PIL import ImageEnhance, ImageOps

    raw = get_full_image_jpeg(item, source_mode, download=False)
    img = Image.open(io.BytesIO(raw))
    img = ImageOps.exif_transpose(img).convert("RGB")

    if action == "rotate_left":
        img = img.rotate(90, expand=True)
        suffix = "rotL"
        label = "Rotated 90° left"
    elif action == "rotate_right":
        img = img.rotate(-90, expand=True)
        suffix = "rotR"
        label = "Rotated 90° right"
    elif action == "straighten":
        img = img.rotate(angle_deg, resample=Image.Resampling.BICUBIC, expand=False)
        suffix = f"straight_{int(round(angle_deg))}"
        label = f"Straightened ({angle_deg:+.1f}°)"
    elif action == "auto_enhance":
        img = ImageOps.autocontrast(img, cutoff=1)
        img = ImageEnhance.Color(img).enhance(1.08)
        img = ImageEnhance.Sharpness(img).enhance(1.15)
        suffix = "enhanced"
        label = "Auto-enhanced (contrast, color & sharpness)"
    else:
        raise ValueError(f"Unsupported adjustment action: {action}")

    target_dir = dest_dir or (Path.home() / "Downloads" / "dev-osx-photos-adjusted")
    target_dir.mkdir(parents=True, exist_ok=True)
    stem = Path(item.filename).stem
    out_path = target_dir / f"{stem}_{suffix}.jpg"
    idx = 1
    while out_path.exists():
        out_path = target_dir / f"{stem}_{suffix}_{idx}.jpg"
        idx += 1

    img.save(out_path, format="JPEG", quality=92)
    return str(out_path), img.width, img.height, f"{label} → saved to {out_path}"


def render_privacy_share_jpeg(
    item: PhotoItem,
    *,
    source_mode: str,
    max_edge: int = 1600,
) -> bytes:
    """Return a clean, WhatsApp/social-ready JPEG with all EXIF/GPS metadata stripped."""
    from PIL import ImageOps

    raw = get_full_image_jpeg(item, source_mode, download=False)
    img = Image.open(io.BytesIO(raw))
    img = ImageOps.exif_transpose(img).convert("RGB")
    img.thumbnail((max_edge, max_edge), Image.Resampling.LANCZOS)

    clean = Image.new("RGB", img.size)
    clean.paste(img)
    buf = io.BytesIO()
    clean.save(buf, format="JPEG", quality=86)
    return buf.getvalue()
