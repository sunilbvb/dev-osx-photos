from __future__ import annotations

import hashlib
import io
import shutil
import subprocess
import tempfile
from pathlib import Path

from PIL import Image, ImageDraw

from backend.models import PhotoItem
from backend.photos_adapter import CACHE_ROOT, get_thumbnail_jpeg

STORYBOARD_CACHE_DIR = CACHE_ROOT / "storyboards"
VIDEO_PROXY_CACHE_DIR = CACHE_ROOT / "videos"
VIDEO_CLIPS_CACHE_DIR = CACHE_ROOT / "clips"


def trim_video_clip(
    item: PhotoItem,
    *,
    source_mode: str,
    start_sec: float = 0.0,
    duration_sec: float = 10.0,
) -> tuple[Path, bool, str]:
    """Trim a short highlight clip (e.g. 5–15s for WhatsApp Status / Reels)."""
    if item.media_type != "video":
        raise ValueError("Only video items can be trimmed.")

    VIDEO_CLIPS_CACHE_DIR.mkdir(parents=True, exist_ok=True)
    stem = Path(item.filename).stem
    out_path = VIDEO_CLIPS_CACHE_DIR / f"{stem}_{int(start_sec)}s_{int(duration_sec)}s.mp4"

    if source_mode == "demo" or item.uuid.startswith("DEMO-"):
        out_path.write_bytes(get_thumbnail_jpeg(item, source_mode))
        return out_path, True, f"Simulated trimming {duration_sec:.0f}s clip to {out_path}."

    if not item.original_path or not Path(item.original_path).is_file():
        raise FileNotFoundError("Original video is offloaded to iCloud. Download or open it in Photos.app first.")

    ffmpeg = shutil.which("ffmpeg")
    if not ffmpeg:
        raise RuntimeError("ffmpeg is not installed. Install with `brew install ffmpeg` to trim clips.")

    subprocess.run(
        [
            ffmpeg,
            "-y",
            "-ss",
            f"{start_sec:.2f}",
            "-i",
            str(item.original_path),
            "-t",
            f"{duration_sec:.2f}",
            "-c:v",
            "libx264",
            "-preset",
            "veryfast",
            "-c:a",
            "aac",
            str(out_path),
        ],
        check=True,
        capture_output=True,
        timeout=90,
    )
    return out_path, False, f"Saved {duration_sec:.0f}s highlight clip to {out_path}."


def get_video_proxy_path(item: PhotoItem, source_mode: str) -> tuple[Path, str, bool]:
    """Return a fast browser-playable 720p H.264 MP4 proxy cached in .cache/videos/.

    Returns (path, media_type, is_proxy).
    """
    if item.media_type != "video":
        raise ValueError("Only video items support proxy playback.")

    VIDEO_PROXY_CACHE_DIR.mkdir(parents=True, exist_ok=True)
    cached_proxy = VIDEO_PROXY_CACHE_DIR / f"{item.uuid}_720p.mp4"
    if cached_proxy.is_file() and cached_proxy.stat().st_size > 0:
        return cached_proxy, "video/mp4", True

    if source_mode == "demo" or item.uuid.startswith("DEMO-"):
        raise FileNotFoundError("Demo videos do not have real media streams on disk.")

    if not item.original_path or not Path(item.original_path).is_file():
        raise FileNotFoundError(
            "Video is offloaded to iCloud. Open it in Photos.app to stream instantly."
        )

    src = Path(item.original_path)
    avconvert = shutil.which("avconvert")
    if avconvert:
        try:
            subprocess.run(
                [
                    avconvert,
                    "--source",
                    str(src),
                    "--preset",
                    "Preset1280x720",
                    "--output",
                    str(cached_proxy),
                ],
                check=True,
                capture_output=True,
                timeout=90,
            )
            if cached_proxy.is_file() and cached_proxy.stat().st_size > 0:
                return cached_proxy, "video/mp4", True
        except Exception:
            if cached_proxy.is_file():
                cached_proxy.unlink(missing_ok=True)

    ext = src.suffix.lower()
    mime = "video/mp4" if ext == ".mp4" else "video/quicktime"
    return src, mime, False


def is_avconvert_available() -> bool:
    return shutil.which("avconvert") is not None


def get_video_storyboard_jpeg(item: PhotoItem, source_mode: str) -> bytes:
    """Return a 3x2 (6-frame) JPEG storyboard preview for a video in <0.5s."""
    STORYBOARD_CACHE_DIR.mkdir(parents=True, exist_ok=True)
    cached = STORYBOARD_CACHE_DIR / f"{item.uuid}.jpg"
    if cached.is_file():
        return cached.read_bytes()

    if source_mode == "demo" or item.uuid.startswith("DEMO-"):
        data = _render_demo_storyboard(item)
        cached.write_bytes(data)
        return data

    if item.original_path and Path(item.original_path).is_file():
        frames = _extract_avfoundation_frames(Path(item.original_path), count=6)
        if frames:
            data = _stitch_storyboard(frames, item)
            cached.write_bytes(data)
            return data

    # Offloaded iCloud video fallback: render clean storyboard using cached thumbnail + info.
    base_thumb = get_thumbnail_jpeg(item, source_mode)
    with Image.open(io.BytesIO(base_thumb)) as img:
        rgb = img.convert("RGB")
        data = _stitch_storyboard([(0.0, rgb)], item, note="iCloud video (preview poster)")
    return data


def rescue_video_to_folder(
    item: PhotoItem,
    *,
    source_mode: str,
    dest_dir: Path,
    compress_1080p: bool,
) -> tuple[Path, int, int, bool, str]:
    """Copy or compress (1080p HEVC via avconvert) a video into a target archive folder."""
    if item.media_type != "video":
        raise ValueError("Only video items can be archived or compressed here.")

    resolved_dest = dest_dir.expanduser().resolve()
    resolved_dest.mkdir(parents=True, exist_ok=True)

    stem = Path(item.filename).stem
    suffix = Path(item.filename).suffix or ".mov"
    out_path = _unique_path(resolved_dest / f"{stem}{'-1080p' if compress_1080p else ''}{suffix}")

    if source_mode == "demo" or item.uuid.startswith("DEMO-"):
        placeholder = get_thumbnail_jpeg(item, source_mode)
        out_path.write_bytes(placeholder)
        simulated_out_bytes = max(1, item.size_bytes // 6) if compress_1080p else item.size_bytes
        saved = max(0, item.size_bytes - simulated_out_bytes)
        return (
            out_path,
            item.size_bytes,
            simulated_out_bytes,
            True,
            f"Simulated {'1080p HEVC compression' if compress_1080p else 'archive export'} to {out_path}.",
        )

    if not item.original_path or not Path(item.original_path).is_file():
        raise FileNotFoundError(
            "Original video is offloaded to iCloud. Open it in Photos.app or download it first before archiving."
        )

    src = Path(item.original_path)
    original_bytes = src.stat().st_size

    if compress_1080p:
        avconvert = shutil.which("avconvert")
        if not avconvert:
            raise RuntimeError("macOS avconvert is not available on this machine.")
        subprocess.run(
            [
                avconvert,
                "--source",
                str(src),
                "--preset",
                "PresetHEVC1920x1080",
                "--output",
                str(out_path),
                "--disableMetadataFilter",
                "--replace",
            ],
            check=True,
            capture_output=True,
        )
        shutil.copystat(src, out_path)
    else:
        shutil.copy2(src, out_path)

    out_bytes = out_path.stat().st_size
    saved = max(0, original_bytes - out_bytes)
    action = "Compressed to 1080p HEVC" if compress_1080p else "Archived original"
    return (
        out_path,
        original_bytes,
        out_bytes,
        False,
        f"{action} at {out_path} (you can now delete the iCloud copy safely).",
    )


def _extract_avfoundation_frames(video_path: Path, count: int = 6) -> list[tuple[float, Image.Image]]:
    try:
        import AVFoundation
        import CoreMedia
        import Foundation
        import Quartz

        url = Foundation.NSURL.fileURLWithPath_(str(video_path))
        asset = AVFoundation.AVURLAsset.assetWithURL_(url)
        duration_sec = float(CoreMedia.CMTimeGetSeconds(asset.duration()))
        if duration_sec <= 0:
            return []

        generator = AVFoundation.AVAssetImageGenerator.assetImageGeneratorWithAsset_(asset)
        generator.setAppliesPreferredTrackTransform_(True)
        generator.setMaximumSize_((480, 360))

        frames: list[tuple[float, Image.Image]] = []
        for idx in range(count):
            frac = (idx + 0.5) / count
            sec = max(0.1, min(duration_sec - 0.1, duration_sec * frac))
            cm_time = CoreMedia.CMTimeMakeWithSeconds(sec, 600)
            cg_img, _, _ = generator.copyCGImageAtTime_actualTime_error_(cm_time, None, None)
            if cg_img is None:
                continue

            data = Foundation.NSMutableData.data()
            dest = Quartz.CGImageDestinationCreateWithData(data, "public.jpeg", 1, None)
            if dest is None:
                continue
            Quartz.CGImageDestinationAddImage(dest, cg_img, None)
            Quartz.CGImageDestinationFinalize(dest)
            with Image.open(io.BytesIO(bytes(data))) as pil_img:
                frames.append((sec, pil_img.convert("RGB")))
        return frames
    except Exception:
        return []


def _stitch_storyboard(
    frames: list[tuple[float, Image.Image]],
    item: PhotoItem,
    *,
    note: str | None = None,
) -> bytes:
    # Single-frame iCloud poster fallback: render full-frame centered instead of a tiny 1/6 tile.
    if len(frames) == 1:
        _, frame = frames[0]
        canvas_w, canvas_h = 1280, 720
        canvas = Image.new("RGB", (canvas_w, canvas_h), (12, 13, 17))
        fitted = frame.copy()
        fitted.thumbnail((canvas_w, canvas_h - 44), Image.Resampling.LANCZOS)
        x0 = (canvas_w - fitted.width) // 2
        y0 = (canvas_h - 44 - fitted.height) // 2
        canvas.paste(fitted, (x0, y0))

        draw = ImageDraw.Draw(canvas)
        size_mb = item.size_bytes / (1024 * 1024)
        footer = note or f"{item.filename}  •  {size_mb:.1f} MB  •  Preview poster"
        draw.rectangle((0, canvas_h - 40, canvas_w, canvas_h), fill=(16, 17, 22))
        draw.text((20, canvas_h - 26), footer, fill=(220, 224, 235))

        buf = io.BytesIO()
        canvas.save(buf, format="JPEG", quality=86)
        return buf.getvalue()

    cols, rows = 3, 2
    tile_w, tile_h = 320, 200
    canvas = Image.new("RGB", (cols * tile_w, rows * tile_h + 36), (16, 17, 21))
    draw = ImageDraw.Draw(canvas)

    for idx in range(cols * rows):
        r, c = divmod(idx, cols)
        x0, y0 = c * tile_w, r * tile_h
        if idx < len(frames):
            sec, frame = frames[idx]
            tile = frame.copy()
            tile.thumbnail((tile_w - 6, tile_h - 6))
            tx = x0 + (tile_w - tile.width) // 2
            ty = y0 + (tile_h - tile.height) // 2
            canvas.paste(tile, (tx, ty))
            mins, secs = divmod(int(sec), 60)
            draw.rectangle((x0 + 8, y0 + 8, x0 + 62, y0 + 28), fill=(10, 10, 14))
            draw.text((x0 + 14, y0 + 12), f"{mins}:{secs:02d}", fill=(245, 245, 250))

    size_mb = item.size_bytes / (1024 * 1024)
    footer = note or f"{item.filename}  •  {size_mb:.1f} MB  •  6-frame storyboard"
    draw.text((12, rows * tile_h + 10), footer, fill=(205, 208, 218))

    buf = io.BytesIO()
    canvas.save(buf, format="JPEG", quality=84)
    return buf.getvalue()


def _render_demo_storyboard(item: PhotoItem) -> bytes:
    frames: list[tuple[float, Image.Image]] = []
    seed = int(hashlib.md5(item.uuid.encode()).hexdigest()[:8], 16)
    for idx in range(6):
        img = Image.new("RGB", (320, 200), (24 + idx * 8, 34 + ((seed >> idx) % 30), 54))
        draw = ImageDraw.Draw(img)
        cx = 60 + ((seed + idx * 45) % 200)
        cy = 50 + ((seed + idx * 25) % 100)
        draw.ellipse((cx - 32, cy - 32, cx + 32, cy + 32), fill=(86 + idx * 18, 145, 215))
        frames.append((idx * 4.5 + 1.0, img))
    return _stitch_storyboard(frames, item, note=f"{item.filename}  •  Demo 6-frame storyboard")


def _unique_path(candidate: Path) -> Path:
    if not candidate.exists():
        return candidate
    stem, suffix = candidate.stem, candidate.suffix
    counter = 1
    while True:
        alt = candidate.with_name(f"{stem}_{counter}{suffix}")
        if not alt.exists():
            return alt
        counter += 1


def extract_video_frame_jpeg(
    item: PhotoItem,
    *,
    source_mode: str,
    timestamp_sec: float = 1.0,
) -> tuple[bytes, bool]:
    """Extract a single JPEG frame from a video at timestamp_sec (uses ffmpeg when available)."""
    if source_mode == "demo":
        return _render_demo_frame(item, timestamp_sec), True

    source_path = Path(item.original_path) if item.original_path and Path(item.original_path).is_file() else None
    if source_path is not None:
        ffmpeg = shutil.which("ffmpeg")
        if ffmpeg:
            with tempfile.TemporaryDirectory() as tmp:
                out_jpg = Path(tmp) / "frame.jpg"
                proc = subprocess.run(
                    [
                        ffmpeg,
                        "-y",
                        "-ss",
                        f"{max(0.0, timestamp_sec):.2f}",
                        "-i",
                        str(source_path),
                        "-frames:v",
                        "1",
                        "-q:v",
                        "2",
                        str(out_jpg),
                    ],
                    capture_output=True,
                    timeout=20,
                    check=False,
                )
                if proc.returncode == 0 and out_jpg.is_file():
                    return out_jpg.read_bytes(), False

        # Fallback: AVFoundation thumbnail generator on macOS
        if item.preview_path and Path(item.preview_path).is_file():
            img = Image.open(item.preview_path).convert("RGB")
            buf = io.BytesIO()
            img.save(buf, format="JPEG", quality=90)
            return buf.getvalue(), True

    if item.preview_path and Path(item.preview_path).is_file():
        img = Image.open(item.preview_path).convert("RGB")
        buf = io.BytesIO()
        img.save(buf, format="JPEG", quality=90)
        return buf.getvalue(), True

    return _render_demo_frame(item, timestamp_sec), True


def save_video_frame_jpeg(
    item: PhotoItem,
    *,
    source_mode: str,
    timestamp_sec: float = 1.0,
    dest_dir: Path | None = None,
) -> tuple[str, bool, str]:
    """Extract and save a video still frame JPEG into ~/Downloads/dev-osx-photos-frames."""
    data, simulated = extract_video_frame_jpeg(item, source_mode=source_mode, timestamp_sec=timestamp_sec)
    target_dir = dest_dir or (Path.home() / "Downloads" / "dev-osx-photos-frames")
    target_dir.mkdir(parents=True, exist_ok=True)
    safe_stem = Path(item.filename).stem
    out_path = _unique_path(target_dir / f"{safe_stem}_frame_{int(round(timestamp_sec))}s.jpg")
    out_path.write_bytes(data)
    note = (
        f"Saved frame at {timestamp_sec:.1f}s to {out_path}"
        if not simulated
        else f"Saved preview frame (install ffmpeg for exact timestamp seeking) to {out_path}"
    )
    return str(out_path), simulated, note


def _render_demo_frame(item: PhotoItem, timestamp_sec: float) -> bytes:
    seed = int(hashlib.md5(item.uuid.encode()).hexdigest()[:8], 16)
    shift = int(timestamp_sec * 12) % 160
    img = Image.new("RGB", (960, 540), (22 + (shift // 6), 34 + ((seed >> 4) % 40), 58))
    draw = ImageDraw.Draw(img)
    cx = 160 + ((seed + shift * 3) % 640)
    cy = 140 + ((seed + shift * 2) % 240)
    draw.ellipse((cx - 80, cy - 80, cx + 80, cy + 80), fill=(88, 162, 235))
    draw.rectangle((0, 492, 960, 540), fill=(12, 13, 18))
    draw.text((20, 508), f"{item.filename}  •  Frame @ {timestamp_sec:.1f}s", fill=(235, 238, 245))
    buf = io.BytesIO()
    img.save(buf, format="JPEG", quality=88)
    return buf.getvalue()
