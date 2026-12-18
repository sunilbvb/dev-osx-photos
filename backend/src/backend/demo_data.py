from __future__ import annotations

import hashlib
import io
from datetime import datetime, timedelta, timezone

from PIL import Image, ImageDraw, ImageFilter

from backend.models import PhotoItem, ScanThresholds, ScoreBreakdown
from backend.scoring import classify_and_score

# (filename, media_type, size_bytes, fav, ss, burst, live, live_bytes, cam_make, cam_model, place, lat, lon, albums, persons, labels, overall, failure, noise, low_light, curation, behavioral)
_DEMO_SPECS = [
    ("IMG_4012.HEIC", "photo", 3_800_000, False, False, False, True, 2_400_000, "Apple", "iPhone 15 Pro", "Bengaluru, India", 12.9716, 77.5946, [], [], ["Outdoor"], 0.14, -0.72, -0.60, -0.20, 0.10, 0.05),
    ("IMG_4013.HEIC", "photo", 4_100_000, False, False, True, False, 0, "Apple", "iPhone 15 Pro", "Bengaluru, India", 12.9716, 77.5946, [], [], ["Street"], 0.24, -0.45, -0.30, -0.10, 0.15, 0.08),
    ("IMG_4014.HEIC", "photo", 4_250_000, True, False, True, True, 2_600_000, "Apple", "iPhone 15 Pro", "Bengaluru, India", 12.9716, 77.5946, ["City Walk"], ["Aarav"], ["Portrait"], 0.86, 0.10, 0.05, 0.05, 0.81, 0.65),
    ("IMG_4015_BLINK.HEIC", "photo", 4_050_000, False, False, True, False, 0, "Apple", "iPhone 15 Pro", "Bengaluru, India", 12.9716, 77.5946, ["City Walk"], ["Aarav"], ["Portrait", "Outdoor"], 0.27, -0.42, -0.15, 0.05, 0.16, 0.04),
    ("IMG_4016_CRY.HEIC", "photo", 4_120_000, False, False, False, False, 0, "Apple", "iPhone 15 Pro", "Bengaluru, India", 12.9716, 77.5946, ["Family"], ["Maya"], ["Portrait", "Indoor"], 0.29, -0.32, -0.10, -0.12, 0.20, 0.06),
    ("VID_20240812_1944.MOV", "video", 1_450_000_000, False, False, False, False, 0, "Apple", "iPhone 15 Pro", "Bengaluru, India", 12.9716, 77.5946, [], [], ["Indoor", "Concert"], 0.22, -0.35, -0.25, -0.45, 0.12, 0.02),
    ("VID_20240903_1120.MOV", "video", 620_000_000, False, False, False, False, 0, "Apple", "iPhone 15 Pro", "Mysuru, India", 12.2958, 76.6394, [], [], ["Car", "Road"], 0.31, -0.15, -0.10, 0.00, 0.20, 0.05),
    ("VID_20241118_2102.MOV", "video", 490_000_000, True, False, False, False, 0, "Apple", "iPhone 15 Pro", "Bengaluru, India", 12.9716, 77.5946, ["Family"], ["Maya", "Aarav"], ["Celebration"], 0.82, 0.05, 0.02, 0.00, 0.78, 0.74),
    ("IMG_4099.PNG", "photo", 2_900_000, False, True, False, False, 0, None, None, None, None, None, [], [], ["Screenshot"], 0.12, -0.10, 0.00, 0.00, 0.05, 0.01),
    ("IMG_4100.PNG", "photo", 3_400_000, False, True, False, False, 0, None, None, None, None, None, [], [], ["Document", "Receipt"], 0.15, -0.05, 0.00, 0.00, 0.04, 0.10),
    ("WA_MEME_9012.JPG", "photo", 1_850_000, False, False, False, False, 0, None, None, None, None, None, [], [], ["Poster", "Meme"], 0.42, 0.00, 0.00, 0.00, 0.12, 0.01),
    ("WA_FLYER_9013.JPG", "photo", 2_250_000, False, False, False, False, 0, None, None, None, None, None, [], [], ["Flyer"], 0.48, 0.00, 0.00, 0.00, 0.15, 0.02),
    ("IMG_4118.HEIC", "photo", 5_400_000, False, False, False, True, 2_800_000, "Apple", "iPhone 15 Pro", "Bengaluru, India", 12.9716, 77.5946, [], [], ["Floor", "Dark"], 0.08, -0.85, -0.75, -0.82, 0.02, 0.00),
    ("IMG_4119_DARK.HEIC", "photo", 4_950_000, False, False, False, False, 0, "Apple", "iPhone 15 Pro", "Bengaluru, India", 12.9716, 77.5946, [], [], ["Dark", "Indoor"], 0.11, -0.70, -0.78, -0.88, 0.03, 0.00),
    ("IMG_4122.HEIC", "photo", 3_950_000, False, False, False, False, 0, "Apple", "iPhone 15 Pro", "Bengaluru, India", 12.9716, 77.5946, [], [], ["Night", "Concert"], 0.19, -0.58, -0.62, -0.70, 0.09, 0.03),
    ("IMG_4130.HEIC", "photo", 4_800_000, False, False, True, True, 2_300_000, "Apple", "iPhone 15 Pro", "Goa, India", 15.2993, 74.1240, ["Goa Trip"], [], ["Beach"], 0.34, -0.12, -0.05, 0.10, 0.25, 0.05),
    ("IMG_4131.HEIC", "photo", 4_750_000, False, False, True, True, 2_250_000, "Apple", "iPhone 15 Pro", "Goa, India", 15.2993, 74.1240, ["Goa Trip"], [], ["Beach"], 0.56, 0.02, 0.00, 0.10, 0.42, 0.12),
    ("IMG_4145.HEIC", "photo", 6_100_000, False, False, False, True, 3_100_000, "Apple", "iPhone 15 Pro", "Goa, India", 15.2993, 74.1240, ["Goa Trip"], ["Sunil"], ["Sunset", "Ocean"], 0.91, 0.15, 0.10, 0.12, 0.89, 0.58),
    ("IMG_4146.HEIC", "photo", 4_100_000, False, False, False, False, 0, "Apple", "iPhone 15 Pro", "Goa, India", 15.2993, 74.1240, ["Goa Trip"], [], ["Sand", "Blur"], 0.13, -0.74, -0.45, -0.20, 0.05, 0.02),
    ("VID_20250104_0915.MOV", "video", 285_000_000, False, False, False, False, 0, None, None, None, None, None, [], [], ["Screen Recording"], 0.16, -0.20, 0.00, 0.00, 0.05, 0.01),
    ("IMG_4188.HEIC", "photo", 4_300_000, False, False, False, False, 0, "Apple", "iPhone 15 Pro", "Bengaluru, India", 12.9716, 77.5946, [], [], ["Desk", "Cables"], 0.18, -0.49, -0.20, -0.15, 0.08, 0.02),
    ("IMG_4189_TILTED.HEIC", "photo", 3_900_000, False, False, False, False, 0, "Apple", "iPhone 15 Pro", "Bengaluru, India", 12.9716, 77.5946, ["City Walk"], [], ["Street", "Pocket"], 0.12, -0.68, -0.30, -0.10, 0.04, 0.01),
    ("IMG_4192.PNG", "photo", 1_850_000, False, True, False, False, 0, None, None, None, None, None, [], [], ["Chat"], 0.10, -0.08, 0.00, 0.00, 0.03, 0.01),
    ("IMG_4204.HEIC", "photo", 5_200_000, False, False, False, True, 2_500_000, "Apple", "iPhone 15 Pro", "Jaipur, India", 26.9124, 75.7873, [], ["Maya"], ["Food", "Dinner"], 0.21, -0.48, -0.35, -0.40, 0.18, 0.12),
    ("IMG_4205_BLINK.HEIC", "photo", 5_050_000, False, False, True, False, 0, "Apple", "iPhone 15 Pro", "Jaipur, India", 26.9124, 75.7873, ["Family"], ["Maya"], ["Food", "Dinner", "Portrait"], 0.15, -0.56, -0.25, -0.30, 0.10, 0.02),
    ("IMG_4210.HEIC", "photo", 4_600_000, False, False, False, False, 0, "Apple", "iPhone 15 Pro", "Jaipur, India", 26.9124, 75.7873, [], [], ["Sky", "Cloud"], 0.67, 0.05, 0.02, 0.05, 0.55, 0.20),
    ("VID_20250214_1830.MOV", "video", 910_000_000, False, False, False, False, 0, "Apple", "iPhone 15 Pro", "Bengaluru, India", 12.9716, 77.5946, [], [], ["Traffic"], 0.25, -0.30, -0.20, -0.30, 0.10, 0.03),
    ("IMG_4225.PNG", "photo", 2_600_000, False, True, False, False, 0, None, None, None, None, None, [], [], ["QR Code"], 0.14, -0.06, 0.00, 0.00, 0.05, 0.04),
    ("IMG_4231.HEIC", "photo", 4_900_000, False, False, False, False, 0, "Apple", "iPhone 15 Pro", "Bengaluru, India", 12.9716, 77.5946, [], [], ["Wall"], 0.13, -0.78, -0.55, -0.35, 0.04, 0.01),
    ("IMG_4244.HEIC", "photo", 5_900_000, True, False, False, True, 2_900_000, "Apple", "iPhone 15 Pro", "Manali, India", 32.2432, 77.1892, ["Favorites 2025"], ["Aarav", "Maya"], ["Mountain"], 0.94, 0.18, 0.12, 0.15, 0.92, 0.85),
    ("IMG_4260.HEIC", "photo", 3_700_000, False, False, True, False, 0, "Apple", "iPhone 15 Pro", "Bengaluru, India", 12.9716, 77.5946, [], [], ["Dog"], 0.28, -0.22, -0.15, 0.00, 0.22, 0.10),
]


def build_demo_items(thresholds: ScanThresholds) -> list[PhotoItem]:
    """Generate a realistic sample library covering trips, live photos, chat junk, and scores."""
    base_time = datetime(2025, 3, 1, 14, 30, tzinfo=timezone.utc)
    items: list[PhotoItem] = []

    for idx, spec in enumerate(_DEMO_SPECS):
        (
            filename,
            media_type,
            size_bytes,
            is_fav,
            is_ss,
            is_burst,
            is_live,
            live_bytes,
            cam_make,
            cam_model,
            place_name,
            lat,
            lon,
            albums,
            persons,
            labels,
            overall,
            failure,
            noise,
            low_light,
            curation,
            behavioral,
        ) = spec
        uuid = f"DEMO-{idx + 1:04d}-{hashlib.sha1(filename.encode()).hexdigest()[:8].upper()}"
        if filename in {"IMG_4130.HEIC", "IMG_4131.HEIC"}:
            dt = base_time - timedelta(days=44, seconds=(idx - 12) * 12)
        elif filename in {"IMG_4145.HEIC", "IMG_4146.HEIC"}:
            dt = base_time - timedelta(days=44, hours=2, seconds=(idx - 14) * 30)
        else:
            dt = base_time - timedelta(days=idx * 4, hours=idx % 9)

        visual_tags: list[str] = []
        face_metrics: dict[str, float] = {}
        ai_reason: str | None = None
        ai_caption: str | None = None
        if filename in {"IMG_4014.HEIC", "IMG_4244.HEIC"}:
            visual_tags = ["smiling", "laughing"]
            face_metrics = {
                "face_count": 1.0,
                "smile_score": 0.91,
                "mouth_curve": 0.048,
                "mouth_open_ratio": 0.36,
                "face_quality": 0.89,
            }
            ai_caption = "Bright smiling portrait enjoying the outdoors."
        elif filename == "IMG_4015_BLINK.HEIC":
            visual_tags = ["one_eye_closed", "wink_or_half_blink", "awkward_face"]
            face_metrics = {
                "face_count": 1.0,
                "left_eye_ratio": 0.25,
                "right_eye_ratio": 0.08,
                "min_eye_ratio": 0.08,
                "eye_asymmetry": 0.17,
                "face_quality": 0.24,
            }
            ai_caption = "Aarav outdoors with right eye shut mid-blink."
            ai_reason = "Right eye closed while left eye is open (mid-blink capture)."
        elif filename == "IMG_4016_CRY.HEIC":
            visual_tags = ["crying_or_distressed", "sad", "frowning"]
            face_metrics = {
                "face_count": 1.0,
                "left_eye_ratio": 0.17,
                "right_eye_ratio": 0.17,
                "min_eye_ratio": 0.17,
                "mouth_curve": -0.045,
                "face_quality": 0.29,
            }
            ai_caption = "Maya crying with downturned mouth and teary squinted eyes indoors."
            ai_reason = "Frowning / crying expression detected on facial landmarks."
        elif filename == "IMG_4205_BLINK.HEIC":
            visual_tags = ["eyes_closed", "unflattering_face", "awkward_face"]
            face_metrics = {
                "face_count": 1.0,
                "left_eye_ratio": 0.09,
                "right_eye_ratio": 0.10,
                "min_eye_ratio": 0.09,
                "eye_asymmetry": 0.01,
                "face_quality": 0.19,
            }
            ai_caption = "Maya at dinner with both eyes closed."
            ai_reason = "Both eyes shut mid-conversation during dinner."
        elif filename == "IMG_4189_TILTED.HEIC":
            visual_tags = ["tilted_horizon", "pocket_shot"]
            face_metrics = {"horizon_deg": 14.5}
            ai_caption = "Severely tilted street frame accidentally snapped at waist level."
            ai_reason = "Crooked 14.5 deg waist-level accidental frame."
        elif filename in {"IMG_4118.HEIC", "IMG_4119_DARK.HEIC"}:
            visual_tags = ["very_dark", "underexposed"]
            if filename == "IMG_4118.HEIC":
                visual_tags.append("pocket_shot")
            face_metrics = {
                "mean_luma": 24.5,
                "dark_fraction": 0.89,
                "blur_score": 11.2,
            }
            ai_caption = "Severely dark underexposed indoor/pocket frame."
            ai_reason = "Very dark underexposed image (luma 24/255)."

        raw = PhotoItem(
            uuid=uuid,
            filename=filename,
            media_type=media_type,  # type: ignore[arg-type]
            date_iso=dt.isoformat(),
            size_bytes=size_bytes,
            is_favorite=is_fav,
            is_screenshot=is_ss,
            is_burst=is_burst,
            is_live_photo=is_live,
            live_video_bytes=live_bytes,
            camera_make=cam_make,
            camera_model=cam_model,
            place_name=place_name,
            latitude=lat,
            longitude=lon,
            albums=albums,
            persons=persons,
            labels=labels,
            scores=ScoreBreakdown(
                overall=overall,
                failure=failure,
                noise=noise,
                low_light=low_light,
                curation=curation,
                behavioral=behavioral,
            ),
            has_local_preview=True,
            visual_tags=visual_tags,
            face_metrics=face_metrics,
            ai_reason=ai_reason,
            ai_caption=ai_caption,
        )
        items.append(classify_and_score(raw, thresholds))

    return items


def render_demo_thumbnail(item: PhotoItem) -> bytes:
    """Render a crisp synthetic thumbnail image reflecting the item's bucket and quality."""
    width, height = 480, 360
    palette = {
        "blurry": ((52, 40, 44), (168, 72, 82)),
        "large_video": ((30, 42, 66), (76, 132, 214)),
        "screenshot": ((44, 44, 56), (138, 114, 210)),
        "downloaded_junk": ((56, 38, 60), (192, 92, 178)),
        "burst_extra": ((54, 48, 32), (208, 160, 64)),
        "keeper": ((28, 54, 44), (66, 178, 132)),
    }
    bg, accent = palette[item.quality_bucket]

    img = Image.new("RGB", (width, height), bg)
    draw = ImageDraw.Draw(img)

    seed = int(hashlib.md5(item.uuid.encode()).hexdigest()[:8], 16)
    cx = 110 + (seed % 260)
    cy = 90 + ((seed >> 4) % 160)
    radius = 65 + ((seed >> 8) % 55)
    draw.ellipse((cx - radius, cy - radius, cx + radius, cy + radius), fill=accent)
    draw.rectangle((28, height - 108, width - 28, height - 24), fill=(18, 18, 22))

    if item.quality_bucket == "blurry":
        img = img.filter(ImageFilter.GaussianBlur(radius=5.5))
        draw = ImageDraw.Draw(img)

    if item.media_type == "video":
        draw.polygon([(218, 128), (218, 188), (274, 158)], fill=(245, 245, 248))

    size_mb = item.size_bytes / (1024 * 1024)
    score_txt = f"{item.scores.overall:.2f}" if item.scores.overall is not None else "n/a"
    draw.text((42, height - 92), f"{item.filename}  •  {size_mb:.1f} MB", fill=(245, 245, 248))
    draw.text(
        (42, height - 62),
        f"Bucket: {item.quality_bucket}  •  Score: {score_txt}",
        fill=(195, 198, 206),
    )

    buf = io.BytesIO()
    img.save(buf, format="JPEG", quality=84)
    return buf.getvalue()
