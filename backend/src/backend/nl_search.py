from __future__ import annotations

import re

from backend.cache import LibraryCache
from backend.models import NaturalSearchResponse, PhotoItem

_STOP_WORDS = {
    "a",
    "all",
    "an",
    "and",
    "at",
    "by",
    "file",
    "files",
    "find",
    "for",
    "from",
    "image",
    "images",
    "in",
    "item",
    "items",
    "me",
    "my",
    "no",
    "of",
    "on",
    "only",
    "or",
    "photo",
    "photos",
    "pic",
    "pics",
    "picture",
    "pictures",
    "show",
    "that",
    "the",
    "to",
    "video",
    "videos",
    "with",
    "without",
}

_HANDLED_KEYWORDS = {
    "bad",
    "best",
    "big",
    "blur",
    "blurry",
    "burst",
    "bursts",
    "dark",
    "downloaded",
    "exif",
    "faces",
    "family",
    "forward",
    "forwarded",
    "good",
    "great",
    "heavy",
    "huge",
    "junk",
    "large",
    "live",
    "low",
    "light",
    "meme",
    "memes",
    "movie",
    "night",
    "non-camera",
    "people",
    "receipt",
    "receipts",
    "screenshot",
    "screenshots",
    "telegram",
    "whatsapp",
    "worst",
}


def natural_language_search(
    cache: LibraryCache,
    query: str,
    *,
    limit: int = 80,
) -> NaturalSearchResponse:
    """Parse a natural-language query into structured filters and token relevance ranking."""
    raw = query.strip()
    lower = raw.lower()
    interpreted: list[str] = []

    want_videos = any(w in lower for w in ("video", "videos", "movie", "movies"))
    want_photos = any(w in lower for w in ("photo", "photos", "pic", "pics", "picture", "pictures", "image", "images"))
    want_live = "live photo" in lower or bool(re.search(r"\blive\b", lower))
    want_non_camera = any(
        w in lower
        for w in ("whatsapp", "telegram", "downloaded", "meme", "forwarded", "non-camera", "no exif", "junk")
    )
    want_blurry = "blur" in lower
    want_worst = "worst" in lower
    want_bad = bool(re.search(r"\bbad\b", lower))
    want_best = any(w in lower for w in ("best", "great", "sharp"))
    want_screenshot = "screenshot" in lower
    want_burst = "burst" in lower
    want_night = any(w in lower for w in ("night", "dark", "low light"))
    want_large = any(w in lower for w in ("large", "huge", "heavy", "big"))
    want_receipt = any(w in lower for w in ("receipt", "invoice", "bill", "document", "doc"))
    exclude_people = any(
        phrase in lower
        for phrase in ("without family", "without people", "no family", "no people", "no faces")
    )
    years = re.findall(r"\b(19\d{2}|20\d{2})\b", lower)

    if want_videos and not want_photos:
        interpreted.append("type:video")
    elif want_photos and not want_videos:
        interpreted.append("type:photo")
    if want_live:
        interpreted.append("live_photo:true")
    if want_non_camera:
        interpreted.append("non_camera:true")
    if want_blurry:
        interpreted.append("blurry")
    if want_worst:
        interpreted.append("tier:worst")
    elif want_bad:
        interpreted.append("tier:bad")
    elif want_best:
        interpreted.append("tier:best")
    if want_screenshot:
        interpreted.append("bucket:screenshot")
    if want_burst:
        interpreted.append("bucket:burst_extra")
    if want_night:
        interpreted.append("low_light")
    if want_large:
        interpreted.append("sort:largest")
    if want_receipt:
        interpreted.append("documents/receipts")
    if exclude_people:
        interpreted.append("exclude:people")
    for yr in years:
        interpreted.append(f"year:{yr}")

    tokens = [
        t
        for t in re.findall(r"[a-z0-9_-]+", lower)
        if t not in _STOP_WORDS and t not in _HANDLED_KEYWORDS and t not in years
    ]
    if tokens:
        interpreted.extend(f"text:{t}" for t in tokens)

    items = cache.list_all_photos()
    matched: list[tuple[float, PhotoItem]] = []

    for item in items:
        if want_videos and not want_photos and item.media_type != "video":
            continue
        if want_photos and not want_videos and item.media_type != "photo":
            continue
        if want_live and not item.is_live_photo:
            continue
        if want_non_camera and not (item.is_non_camera or item.quality_bucket == "downloaded_junk"):
            continue
        if want_screenshot and not (item.is_screenshot or item.quality_bucket == "screenshot"):
            continue
        if want_burst and not (item.is_burst or item.quality_bucket == "burst_extra"):
            continue
        if exclude_people and item.persons:
            continue
        if years and item.date_iso[:4] not in years:
            continue

        if want_worst and item.quality_tier != "worst":
            continue
        if want_bad and item.quality_tier not in ("bad", "worst"):
            continue
        if want_best and item.quality_tier != "best":
            continue

        if want_blurry:
            is_blur = (
                item.quality_bucket == "blurry"
                or item.quality_tier in ("worst", "bad")
                or (item.scores.failure is not None and item.scores.failure <= -0.3)
            )
            if not is_blur:
                continue

        if want_night:
            labels_lower = " ".join(item.labels).lower()
            is_low_light = (
                (item.scores.low_light is not None and item.scores.low_light < 0.25)
                or "night" in labels_lower
                or "low light" in labels_lower
            )
            if not is_low_light:
                continue

        if want_receipt:
            hay_doc = " ".join(
                [
                    item.doc_category or "",
                    item.ocr_text or "",
                    " ".join(item.labels),
                    "screenshot" if item.is_screenshot else "",
                ]
            ).lower()
            if not any(k in hay_doc for k in ("receipt", "invoice", "bill", "document", "total", "₹", "$")):
                continue

        searchable = " ".join(
            [
                item.filename,
                item.place_name or "",
                " ".join(item.albums),
                " ".join(item.persons),
                " ".join(item.labels),
                item.ocr_text or "",
                item.doc_category or "",
                item.ai_reason or "",
                " ".join(item.cleanup_reasons),
                item.camera_make or "",
                item.camera_model or "",
            ]
        ).lower()

        if tokens and not all(tok in searchable for tok in tokens):
            continue

        score = item.roi_score
        if want_large:
            score += item.size_bytes / (10 * 1024 * 1024)
        for tok in tokens:
            if item.place_name and tok in item.place_name.lower():
                score += 4.0
            if tok in (item.ocr_text or "").lower():
                score += 3.0
        matched.append((score, item))

    matched.sort(key=lambda pair: (pair[0], pair[1].size_bytes), reverse=True)
    result_items = [item for _, item in matched[:limit]]
    return NaturalSearchResponse(
        query=raw,
        interpreted_filters=interpreted or ["all_matching"],
        total=len(matched),
        items=result_items,
    )
