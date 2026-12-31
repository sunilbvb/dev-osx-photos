from __future__ import annotations

import io
import re
from datetime import datetime
from pathlib import Path

from PIL import Image, ImageDraw, ImageOps

from backend.models import BestPhotoPick, PhotoItem, ThenNowPair
from backend.photos_adapter import get_full_image_jpeg, get_thumbnail_jpeg

RATIO_DIMENSIONS: dict[str, tuple[int, int]] = {
    "9:16": (1080, 1920),
    "1:1": (1080, 1080),
    "4:5": (1080, 1350),
    "16:9": (1920, 1080),
}


def render_status_crop_jpeg(
    item: PhotoItem,
    *,
    source_mode: str,
    ratio: str = "9:16",
    download: bool = False,
) -> tuple[bytes, bool]:
    """Render a smart-cropped JPEG for WhatsApp Status (9:16), DP (1:1), or Portrait (4:5).

    Uses Apple Vision face bounding boxes to keep the person centered when available.
    Returns (jpeg_bytes, face_centered).
    """
    target_w, target_h = RATIO_DIMENSIONS.get(ratio, RATIO_DIMENSIONS["9:16"])
    raw = get_full_image_jpeg(item, source_mode, download=download)
    with Image.open(io.BytesIO(raw)) as img:
        rgb = ImageOps.exif_transpose(img).convert("RGB")
        center_norm = _detect_primary_face_center(raw) if source_mode != "demo" else None
        cropped = _smart_crop(rgb, target_w, target_h, center_norm=center_norm)
        buf = io.BytesIO()
        cropped.save(buf, format="JPEG", quality=90)
        return buf.getvalue(), center_norm is not None


def build_collage_jpeg(
    picks: list[BestPhotoPick],
    *,
    source_mode: str,
    title: str = "Best Moments",
    ratio: str = "1:1",
) -> bytes:
    """Stitch top picks (up to 9) into a clean, shareable grid JPEG collage."""
    selected = picks[:9]
    if not selected:
        raise ValueError("No photos available to build a collage.")

    out_w, out_h = RATIO_DIMENSIONS.get(ratio, (1200, 1200))
    header_h = 92
    pad = 16
    count = len(selected)
    if count == 1:
        cols, rows = 1, 1
    elif count == 2:
        cols, rows = 2, 1
    elif count <= 4:
        cols, rows = 2, 2
    elif count <= 6:
        cols, rows = 3, 2
    else:
        cols, rows = 3, 3

    canvas = Image.new("RGB", (out_w, out_h), (12, 13, 18))
    draw = ImageDraw.Draw(canvas)
    draw.rectangle((0, 0, out_w, header_h), fill=(18, 20, 26))
    draw.text((28, 26), title[:48], fill=(248, 250, 252))
    draw.text((28, 56), f"{count} curated highlight(s) • dev-osx-photos", fill=(160, 168, 184))

    grid_w = out_w - pad * (cols + 1)
    grid_h = out_h - header_h - pad * (rows + 1)
    cell_w = max(1, grid_w // cols)
    cell_h = max(1, grid_h // rows)

    for idx, pick in enumerate(selected):
        r, c = divmod(idx, cols)
        x0 = pad + c * (cell_w + pad)
        y0 = header_h + pad + r * (cell_h + pad)
        raw = get_thumbnail_jpeg(pick.item, source_mode)
        with Image.open(io.BytesIO(raw)) as img:
            rgb = ImageOps.exif_transpose(img).convert("RGB")
            tile = _smart_crop(rgb, cell_w, cell_h, center_norm=None)
            canvas.paste(tile, (x0, y0))

    buf = io.BytesIO()
    canvas.save(buf, format="JPEG", quality=88)
    return buf.getvalue()


def export_event_pack(
    picks: list[BestPhotoPick],
    *,
    source_mode: str,
    person: str,
    theme: str,
    dest_dir: Path,
    crop_ratio: str | None = None,
) -> tuple[Path, int, bool]:
    """Export top curated picks (and a collage) to a clean local folder for sharing."""
    safe_person = re.sub(r"[^a-zA-Z0-9_-]+", "_", person.strip() or "All_People").strip("_")
    safe_theme = re.sub(r"[^a-zA-Z0-9_-]+", "_", theme.strip() or "Highlights").strip("_")
    pack_dir = dest_dir.expanduser().resolve() / f"{safe_person}_{safe_theme}"
    pack_dir.mkdir(parents=True, exist_ok=True)

    exported = 0
    for idx, pick in enumerate(picks, start=1):
        stem = Path(pick.item.filename).stem
        out_file = pack_dir / f"{idx:02d}_{stem}.jpg"
        if crop_ratio and crop_ratio in RATIO_DIMENSIONS:
            data, _ = render_status_crop_jpeg(
                pick.item,
                source_mode=source_mode,
                ratio=crop_ratio,
                download=False,
            )
        else:
            data = get_full_image_jpeg(pick.item, source_mode, download=False)
        out_file.write_bytes(data)
        exported += 1

    if picks:
        collage = build_collage_jpeg(
            picks[:9],
            source_mode=source_mode,
            title=f"{person or 'Best Moments'} — {theme}",
            ratio="1:1",
        )
        (pack_dir / "00_collage.jpg").write_bytes(collage)

    return pack_dir, exported, source_mode == "demo"


def find_then_vs_now_pair(picks: list[BestPhotoPick]) -> ThenNowPair | None:
    """Pair the best older photo and best recent photo of the same person (1+ year apart)."""
    dated: list[tuple[int, BestPhotoPick]] = []
    for pick in picks:
        if len(pick.item.date_iso) >= 4:
            try:
                year = int(pick.item.date_iso[:4])
                dated.append((year, pick))
            except ValueError:
                continue

    if len(dated) < 2:
        return None

    min_year = min(y for y, _ in dated)
    max_year = max(y for y, _ in dated)
    if max_year - min_year < 1:
        return None

    older_candidates = [p for y, p in dated if y == min_year]
    newer_candidates = [p for y, p in dated if y == max_year]
    older = max(older_candidates, key=lambda p: p.beauty_score)
    newer = max(newer_candidates, key=lambda p: p.beauty_score)
    if older.item.uuid == newer.item.uuid:
        return None

    return ThenNowPair(
        earlier=older,
        recent=newer,
        years_apart=max_year - min_year,
    )


def _smart_crop(
    img: Image.Image,
    target_w: int,
    target_h: int,
    *,
    center_norm: tuple[float, float] | None,
) -> Image.Image:
    src_w, src_h = img.size
    target_aspect = target_w / max(1, target_h)
    src_aspect = src_w / max(1, src_h)

    if src_aspect > target_aspect:
        crop_h = src_h
        crop_w = max(1, int(round(src_h * target_aspect)))
    else:
        crop_w = src_w
        crop_h = max(1, int(round(src_w / target_aspect)))

    cx = (center_norm[0] * src_w) if center_norm else (src_w / 2)
    cy = (center_norm[1] * src_h) if center_norm else (src_h / 2)

    x0 = int(round(max(0, min(src_w - crop_w, cx - crop_w / 2))))
    y0 = int(round(max(0, min(src_h - crop_h, cy - crop_h / 2))))
    return img.crop((x0, y0, x0 + crop_w, y0 + crop_h)).resize(
        (target_w, target_h),
        Image.Resampling.LANCZOS,
    )


def _detect_primary_face_center(jpeg_bytes: bytes) -> tuple[float, float] | None:
    """Return normalized (x, y) top-origin center of the largest face via Apple Vision."""
    try:
        import Foundation
        import Vision

        ns_data = Foundation.NSData.dataWithBytes_length_(jpeg_bytes, len(jpeg_bytes))
        handler = Vision.VNImageRequestHandler.alloc().initWithData_options_(ns_data, None)
        req = Vision.VNDetectFaceRectanglesRequest.alloc().init()
        ok, _ = handler.performRequests_error_([req], None)
        if not ok:
            return None
        results = list(req.results() or [])
        if not results:
            return None
        largest = max(results, key=lambda f: f.boundingBox().size.width * f.boundingBox().size.height)
        bb = largest.boundingBox()
        # Vision uses bottom-left origin; PIL uses top-left origin.
        cx = float(bb.origin.x + bb.size.width / 2.0)
        cy = float(1.0 - (bb.origin.y + bb.size.height / 2.0))
        return (cx, cy)
    except Exception:
        return None


def render_face_avatar_jpeg(
    item: PhotoItem,
    *,
    source_mode: str,
    size: int = 256,
    face_cx: float | None = None,
    face_cy: float | None = None,
    face_size: float | None = None,
) -> bytes:
    """Return a tightly cropped square face portrait using exact Apple Photos bbox or Vision."""
    raw = get_thumbnail_jpeg(item, source_mode)
    with Image.open(io.BytesIO(raw)) as img:
        rgb = ImageOps.exif_transpose(img).convert("RGB")
        src_w, src_h = rgb.size

        if (
            face_cx is not None
            and face_cy is not None
            and 0.0 <= face_cx <= 1.0
            and 0.0 <= face_cy <= 1.0
        ):
            # Zoom tightly onto THIS exact face with natural headroom (like iOS Photos.app bubbles).
            ref_size = float(face_size) if (face_size is not None and face_size > 0.02) else 0.22
            crop_side = max(48, int(round(max(src_w, src_h) * min(0.92, max(0.16, ref_size * 2.1)))))
            crop_side = min(crop_side, src_w, src_h)
            cx_px = face_cx * src_w
            cy_px = face_cy * src_h
            x0 = int(round(max(0, min(src_w - crop_side, cx_px - crop_side / 2))))
            y0 = int(round(max(0, min(src_h - crop_side, cy_px - crop_side / 2))))
            avatar = rgb.crop((x0, y0, x0 + crop_side, y0 + crop_side)).resize(
                (size, size),
                Image.Resampling.LANCZOS,
            )
            buf = io.BytesIO()
            avatar.save(buf, format="JPEG", quality=88)
            return buf.getvalue()

        center_norm = _detect_primary_face_center(raw) if source_mode != "demo" else None
        # Focus tighter on the upper center where faces usually sit if Vision finds none.
        fallback_center = center_norm if center_norm is not None else (0.5, 0.36)
        avatar = _smart_crop(rgb, size, size, center_norm=fallback_center)
        buf = io.BytesIO()
        avatar.save(buf, format="JPEG", quality=86)
        return buf.getvalue()
