from __future__ import annotations

import calendar
import re
from datetime import datetime, timedelta, timezone

from backend.cache import LibraryCache
from backend.models import NaturalSearchResponse, PhotoItem

_MONTHS: dict[str, int] = {
    "jan": 1,
    "january": 1,
    "feb": 2,
    "february": 2,
    "mar": 3,
    "march": 3,
    "apr": 4,
    "april": 4,
    "may": 5,
    "jun": 6,
    "june": 6,
    "jul": 7,
    "july": 7,
    "aug": 8,
    "august": 8,
    "sep": 9,
    "sept": 9,
    "september": 9,
    "oct": 10,
    "october": 10,
    "nov": 11,
    "november": 11,
    "dec": 12,
    "december": 12,
}

_SITUATION_SYNONYMS: dict[str, tuple[str, ...]] = {
    "dinner": ("food", "dinner", "restaurant", "cafe", "lunch", "meal", "menu"),
    "food": ("food", "dinner", "restaurant", "cafe", "lunch", "meal", "menu"),
    "restaurant": ("food", "dinner", "restaurant", "cafe", "menu"),
    "party": ("celebration", "party", "birthday", "wedding", "concert"),
    "celebration": ("celebration", "party", "birthday", "wedding", "concert"),
    "birthday": ("celebration", "birthday", "party", "cake"),
    "wedding": ("wedding", "celebration", "party"),
    "beach": ("beach", "ocean", "sand", "sunset", "sea"),
    "vacation": ("beach", "mountain", "sunset", "ocean", "trip", "goa", "manali", "jaipur"),
    "hiking": ("mountain", "trail", "outdoor", "nature", "trek"),
    "travel": ("car", "road", "airport", "flight", "train", "mountain", "beach"),
    "work": ("desk", "cables", "document", "receipt", "screenshot", "chat", "qr"),
    "pet": ("dog", "cat", "pet", "animal", "puppy", "kitten"),
    "pets": ("dog", "cat", "pet", "animal"),
}

_STOP_WORDS = {
    "a",
    "after",
    "album",
    "albums",
    "all",
    "an",
    "and",
    "at",
    "before",
    "between",
    "by",
    "closed",
    "date",
    "day",
    "days",
    "eye",
    "eyes",
    "face",
    "faces",
    "file",
    "files",
    "find",
    "for",
    "from",
    "image",
    "images",
    "in",
    "is",
    "item",
    "items",
    "last",
    "looking",
    "me",
    "my",
    "no",
    "of",
    "on",
    "one",
    "only",
    "or",
    "person",
    "photo",
    "photos",
    "pic",
    "pics",
    "picture",
    "pictures",
    "show",
    "that",
    "the",
    "this",
    "to",
    "video",
    "videos",
    "with",
    "without",
    "year",
}

_HANDLED_KEYWORDS = {
    "accidental",
    "awkward",
    "bad",
    "best",
    "big",
    "blink",
    "blinking",
    "blur",
    "blurry",
    "burst",
    "bursts",
    "crooked",
    "dark",
    "downloaded",
    "exif",
    "family",
    "finger",
    "floor",
    "forward",
    "forwarded",
    "good",
    "great",
    "heavy",
    "horizon",
    "huge",
    "junk",
    "large",
    "light",
    "live",
    "low",
    "meme",
    "memes",
    "month",
    "months",
    "movie",
    "movies",
    "night",
    "non-camera",
    "people",
    "pocket",
    "receipt",
    "receipts",
    "screenshot",
    "screenshots",
    "shut",
    "squint",
    "squinting",
    "cry",
    "crying",
    "sad",
    "tear",
    "tears",
    "frown",
    "frowning",
    "upset",
    "smile",
    "smiling",
    "laugh",
    "laughing",
    "grin",
    "group",
    "groups",
    "happy",
    "shot",
    "shots",
    "surprised",
    "suspicious",
    "dim",
    "underexposed",
    "overexposed",
    "blown",
    "washed",
    "telegram",
    "tilt",
    "tilted",
    "today",
    "ugly",
    "unflattering",
    "whatsapp",
    "wink",
    "winking",
    "worst",
    "yesterday",
}


def _extract_date_filters(
    lower: str,
    now: datetime,
) -> tuple[str | None, str | None, list[str], set[str], list[str]]:
    """Parse exact dates, month/year pairs, and relative date phrases from a query."""
    start_date: str | None = None
    end_date: str | None = None
    years: list[str] = []
    consumed: set[str] = set()
    labels: list[str] = []

    exact_dates = re.findall(r"\b(\d{4}-\d{2}-\d{2})\b", lower)
    if len(exact_dates) >= 2 and ("to" in lower or "between" in lower or "and" in lower):
        start_date, end_date = sorted(exact_dates[:2])
        consumed.update(exact_dates[:2])
        labels.append(f"date:{start_date}..{end_date}")
    elif exact_dates:
        d = exact_dates[0]
        consumed.add(d)
        if f"after {d}" in lower:
            start_date = d
            labels.append(f"date:>={d}")
        elif f"before {d}" in lower:
            end_date = d
            labels.append(f"date:<={d}")
        else:
            start_date = d
            end_date = d
            labels.append(f"date:{d}")

    if start_date is None and end_date is None:
        ym_matches = re.findall(r"\b((?:19|20)\d{2}-\d{2})\b", lower)
        if ym_matches:
            ym = ym_matches[0]
            yr_num, mo_num = int(ym[:4]), int(ym[5:7])
            last_day = calendar.monthrange(yr_num, max(1, min(12, mo_num)))[1]
            start_date = f"{ym}-01"
            end_date = f"{ym}-{last_day:02d}"
            consumed.add(ym)
            labels.append(f"month:{ym}")

    if start_date is None and end_date is None:
        month_match = re.search(
            r"\b(" + "|".join(_MONTHS.keys()) + r")\b(?:\s+(19\d{2}|20\d{2}))?",
            lower,
        )
        if month_match:
            mo_word = month_match.group(1)
            yr_word = month_match.group(2)
            consumed.add(mo_word)
            mo_num = _MONTHS[mo_word]
            if yr_word:
                yr_num = int(yr_word)
                last_day = calendar.monthrange(yr_num, mo_num)[1]
                start_date = f"{yr_num}-{mo_num:02d}-01"
                end_date = f"{yr_num}-{mo_num:02d}-{last_day:02d}"
                consumed.add(yr_word)
                labels.append(f"month:{yr_num}-{mo_num:02d}")
            else:
                labels.append(f"month:{mo_num:02d}")

    if "today" in lower and start_date is None:
        today = now.strftime("%Y-%m-%d")
        start_date = end_date = today
        consumed.add("today")
        labels.append(f"date:{today}")
    elif "yesterday" in lower and start_date is None:
        yday = (now - timedelta(days=1)).strftime("%Y-%m-%d")
        start_date = end_date = yday
        consumed.add("yesterday")
        labels.append(f"date:{yday}")
    elif rel_match := re.search(r"\blast\s+(\d+)\s+days\b", lower):
        days = int(rel_match.group(1))
        start_date = (now - timedelta(days=days)).strftime("%Y-%m-%d")
        consumed.add(rel_match.group(1))
        labels.append(f"last_{days}_days")
    elif "this year" in lower:
        yr = str(now.year)
        years.append(yr)
        labels.append(f"year:{yr}")
    elif "last year" in lower:
        yr = str(now.year - 1)
        years.append(yr)
        labels.append(f"year:{yr}")

    found_years = re.findall(r"\b(19\d{2}|20\d{2})\b", lower)
    if start_date is None and end_date is None:
        for yr in found_years:
            if f"before {yr}" in lower:
                end_date = f"{int(yr) - 1}-12-31"
                consumed.add(yr)
                labels.append(f"before:{yr}")
            elif f"after {yr}" in lower:
                start_date = f"{int(yr) + 1}-01-01"
                consumed.add(yr)
                labels.append(f"after:{yr}")
            elif yr not in consumed:
                years.append(yr)
                consumed.add(yr)
                labels.append(f"year:{yr}")
    else:
        consumed.update(found_years)

    return start_date, end_date, years, consumed, labels


def _extract_named_entities(
    lower: str,
    known_values: list[str],
) -> tuple[list[str], list[str], set[str]]:
    """Detect known albums or persons mentioned in the query, supporting `without <name>`."""
    include: list[str] = []
    exclude: list[str] = []
    consumed: set[str] = set()

    for val in sorted(known_values, key=len, reverse=True):
        v_low = val.strip().lower()
        if not v_low:
            continue
        pattern = r"\b" + re.escape(v_low) + r"\b"
        if not re.search(pattern, lower):
            continue
        neg_pattern = r"\b(?:without|no|exclude)\s+" + re.escape(v_low) + r"\b"
        if re.search(neg_pattern, lower):
            exclude.append(val)
        else:
            include.append(val)
        consumed.update(re.findall(r"[a-z0-9_-]+", v_low))

    return include, exclude, consumed


def natural_language_search(
    cache: LibraryCache,
    query: str,
    *,
    limit: int = 80,
) -> NaturalSearchResponse:
    """Parse a natural-language query for defects, albums, dates, persons, situations, and OCR."""
    raw = query.strip()
    lower = raw.lower()
    interpreted: list[str] = []
    now = datetime.now(timezone.utc)

    facets = cache.list_facets()
    alias_to_primary, _ = cache.get_person_alias_maps()
    person_names = [p.name for p in facets.persons]
    all_person_terms = list(dict.fromkeys([*person_names, *alias_to_primary.keys()]))

    include_albums, exclude_albums, album_tokens = _extract_named_entities(lower, facets.albums)
    raw_inc_persons, raw_exc_persons, person_tokens = _extract_named_entities(lower, all_person_terms)
    include_persons = list(
        dict.fromkeys(alias_to_primary.get(p.lower(), p) for p in raw_inc_persons)
    )
    exclude_persons = list(
        dict.fromkeys(alias_to_primary.get(p.lower(), p) for p in raw_exc_persons)
    )

    start_date, end_date, years, date_tokens, date_labels = _extract_date_filters(lower, now)
    month_only_num: int | None = None
    for lbl in date_labels:
        if lbl.startswith("month:") and len(lbl) == 8:
            month_only_num = int(lbl.split(":")[1])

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
    want_night = any(w in lower for w in ("night", "dark", "low light", "underexposed", "dim"))
    want_overexposed = any(w in lower for w in ("overexposed", "washed out", "blown out"))
    want_large = any(w in lower for w in ("large", "huge", "heavy", "big"))
    want_receipt = any(w in lower for w in ("receipt", "invoice", "bill", "document", "doc"))
    exclude_people = any(
        phrase in lower
        for phrase in ("without family", "without people", "no family", "no people", "no faces")
    )

    want_one_eye_closed = any(p in lower for p in ("one eye", "half blink", "wink", "squint"))
    want_eyes_closed = not want_one_eye_closed and any(
        p in lower for p in ("eyes closed", "eyes shut", "blink", "eye closed", "shut eyes")
    )
    want_smiling = any(p in lower for p in ("smile", "smiling", "laugh", "grin", "happy"))
    want_crying = any(p in lower for p in ("cry", "crying", "sad", "tear", "tears", "upset", "frown"))
    want_looking_away = any(p in lower for p in ("looking away", "side profile", "turned away"))
    want_group = any(p in lower for p in ("group shot", "group photo", "group"))
    want_surprised = "surprised" in lower
    want_ugly_face = any(p in lower for p in ("ugly", "awkward", "unflattering", "bad face"))
    want_tilted = any(p in lower for p in ("tilt", "crooked", "horizon"))
    want_pocket = any(p in lower for p in ("pocket", "floor", "accidental", "finger"))

    _color_map = {
        "orange": "orange", "red": "red", "crimson": "red", "maroon": "maroon",
        "yellow": "yellow", "green": "green", "teal": "teal", "blue": "blue",
        "navy": "navy", "purple": "purple", "pink": "pink", "brown": "brown",
        "beige": "beige", "cream": "beige", "white": "white", "black": "black",
        "grey": "grey", "gray": "grey",
    }
    _garment_words = {
        "shirt", "tshirt", "t-shirt", "tee", "kurta", "saree", "dress",
        "jacket", "hoodie", "top", "coat", "outfit", "wearing", "cloth", "clothes",
    }
    q_words = set(re.findall(r"[a-z]+", lower))
    want_outfit_colors = sorted({_color_map[w] for w in q_words if w in _color_map})
    outfit_tokens = (set(_color_map) | _garment_words | {"t"}) if want_outfit_colors else set()

    if want_videos and not want_photos:
        interpreted.append("type:video")
    elif want_photos and not want_videos:
        interpreted.append("type:photo")
    if want_live:
        interpreted.append("live_photo:true")
    if want_non_camera:
        interpreted.append("non_camera:true")
    if want_one_eye_closed:
        interpreted.append("visual:one_eye_closed")
        try:
            vs = cache.get_visual_stats()
            if vs.total_photos > 0 and vs.indexed_percent < 50.0:
                interpreted.append(
                    f"notice:only {vs.indexed_photos}/{vs.total_photos} ({vs.indexed_percent:.1f}%) indexed — run Visual Indexer to scan more"
                )
        except Exception:
            pass
    if want_eyes_closed:
        interpreted.append("visual:eyes_closed")
    if want_smiling:
        interpreted.append("expression:smiling")
    if want_crying:
        interpreted.append("expression:crying_or_sad")
    if want_looking_away:
        interpreted.append("pose:looking_away")
    if want_group:
        interpreted.append("visual:group_shot")
    if want_surprised:
        interpreted.append("expression:surprised")
    if want_ugly_face:
        interpreted.append("visual:awkward_or_ugly")
    if want_tilted:
        interpreted.append("visual:tilted_horizon")
    if want_pocket:
        interpreted.append("visual:pocket_or_floor")
    if want_outfit_colors:
        interpreted.extend(f"outfit:{c}" for c in want_outfit_colors)
        try:
            vs = cache.get_visual_stats()
            if vs.total_photos > 0 and vs.indexed_percent < 50.0:
                interpreted.append(
                    f"notice:only {vs.indexed_photos}/{vs.total_photos} ({vs.indexed_percent:.1f}%) indexed — run Index All Photos to tag shirt colors"
                )
        except Exception:
            pass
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
        interpreted.append("lighting:dark_or_low_light")
    if want_overexposed:
        interpreted.append("lighting:overexposed")
    if want_large:
        interpreted.append("sort:largest")
    if want_receipt:
        interpreted.append("documents/receipts")
    if exclude_people:
        interpreted.append("exclude:people")
    interpreted.extend(f"album:{a}" for a in include_albums)
    interpreted.extend(f"exclude_album:{a}" for a in exclude_albums)
    interpreted.extend(f"person:{p}" for p in include_persons)
    interpreted.extend(f"exclude_person:{p}" for p in exclude_persons)
    interpreted.extend(date_labels)

    handled_all = _STOP_WORDS | _HANDLED_KEYWORDS | album_tokens | person_tokens | date_tokens | outfit_tokens
    tokens = [
        t
        for t in re.findall(r"[a-z0-9_-]+", lower)
        if t not in handled_all
    ]
    if tokens:
        interpreted.extend(f"situation/text:{t}" for t in tokens)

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

        item_albums_lower = {a.lower() for a in item.albums}
        if include_albums and not any(a.lower() in item_albums_lower for a in include_albums):
            continue
        if exclude_albums and any(a.lower() in item_albums_lower for a in exclude_albums):
            continue

        item_persons_lower = {p.lower() for p in item.persons}
        if include_persons and not all(p.lower() in item_persons_lower for p in include_persons):
            continue
        if exclude_persons and any(p.lower() in item_persons_lower for p in exclude_persons):
            continue

        item_day = item.date_iso[:10]
        if start_date and item_day < start_date:
            continue
        if end_date and item_day > end_date:
            continue
        if month_only_num is not None:
            if len(item.date_iso) < 7 or item.date_iso[5:7] != f"{month_only_num:02d}":
                continue
        if years and item.date_iso[:4] not in years:
            continue

        if want_worst and item.quality_tier != "worst":
            continue
        if want_bad and item.quality_tier not in ("bad", "worst"):
            continue
        if want_best and item.quality_tier != "best":
            continue

        tags_lower = {t.lower() for t in item.visual_tags}
        reason_lower = (item.ai_reason or "").lower()
        labels_lower = " ".join(item.labels).lower()
        metrics = item.face_metrics

        if want_one_eye_closed:
            asym_val = metrics.get("eye_asymmetry", 0.0)
            min_val = metrics.get("min_eye_ratio", 1.0)
            rel_val = metrics.get("min_eye_rel_ratio", 1.0)
            hit = (
                "one_eye_closed" in tags_lower
                or "wink_or_half_blink" in tags_lower
                or "one eye" in reason_lower
                or (asym_val >= 0.065 and min_val < 0.22)
                or (asym_val >= 0.09 and min_val < 0.25)
                or (rel_val <= 0.68 and asym_val >= 0.055 and min_val < 0.26)
            )
            if not hit:
                continue

        if want_eyes_closed:
            hit = (
                bool({"eyes_closed", "one_eye_closed", "wink_or_half_blink"} & tags_lower)
                or "blink" in reason_lower
                or "eyes shut" in reason_lower
                or metrics.get("min_eye_ratio", 1.0) < 0.16
            )
            if not hit:
                continue

        if want_ugly_face:
            hit = (
                bool({"unflattering_face", "awkward_face", "one_eye_closed", "eyes_closed"} & tags_lower)
                or metrics.get("face_quality", 1.0) < 0.35
                or (bool(item.persons) and item.quality_tier in ("worst", "bad"))
            )
            if not hit:
                continue

        if want_tilted:
            if "tilted_horizon" not in tags_lower and metrics.get("horizon_deg", 0.0) < 6.0:
                continue

        if want_pocket:
            hit = (
                "pocket_shot" in tags_lower
                or any(w in labels_lower for w in ("pocket", "floor", "wall"))
                or (item.quality_tier == "worst" and not item.persons)
            )
            if not hit:
                continue

        if want_outfit_colors:
            caption_lower = (item.ai_caption or "").lower()
            reason_and_note = f"{reason_lower} {caption_lower} {labels_lower} {(item.user_note or '').lower()}"
            color_hit = any(
                f"outfit_{c}" in tags_lower or c in reason_and_note
                for c in want_outfit_colors
            )
            if not color_hit:
                continue

        if want_smiling:
            caption_lower = (item.ai_caption or "").lower()
            hit = (
                bool({"smiling", "laughing"} & tags_lower)
                or metrics.get("smile_score", 0.0) >= 0.45
                or metrics.get("mouth_curve", 0.0) >= 0.025
                or "smil" in caption_lower
                or "laugh" in caption_lower
            )
            if not hit:
                continue

        if want_crying:
            caption_lower = (item.ai_caption or "").lower()
            hit = (
                bool({"crying_or_distressed", "sad", "frowning"} & tags_lower)
                or metrics.get("mouth_curve", 0.0) <= -0.022
                or any(w in caption_lower or w in reason_lower for w in ("cry", "tear", "sad", "frown", "upset"))
            )
            if not hit:
                continue

        if want_looking_away:
            if "looking_away" not in tags_lower and metrics.get("yaw_deg", 0.0) < 28.0:
                continue

        if want_group:
            if "group_shot" not in tags_lower and metrics.get("face_count", float(len(item.persons))) < 2:
                continue

        if want_surprised:
            if "surprised" not in tags_lower and metrics.get("expr_surprise", 0.0) < 0.26:
                continue

        if want_blurry:
            is_blur = (
                item.quality_bucket == "blurry"
                or "soft_blur" in tags_lower
                or item.quality_tier in ("worst", "bad")
                or (item.scores.failure is not None and item.scores.failure <= -0.3)
            )
            if not is_blur:
                continue

        if want_night:
            caption_lower = (item.ai_caption or "").lower()
            is_low_light = (
                bool({"very_dark", "underexposed"} & tags_lower)
                or metrics.get("mean_luma", 255.0) < 65.0
                or metrics.get("dark_fraction", 0.0) >= 0.65
                or "night" in labels_lower
                or "dark" in labels_lower
                or "low light" in labels_lower
                or "dark" in caption_lower
            )
            if not is_low_light:
                continue

        if want_overexposed:
            hit = "overexposed" in tags_lower or (
                metrics.get("mean_luma", 0.0) > 222.0 and metrics.get("highlight_fraction", 0.0) >= 0.45
            )
            if not hit:
                continue

        if want_receipt:
            hay_doc = " ".join(
                [
                    item.doc_category or "",
                    item.ocr_text or "",
                    labels_lower,
                    "screenshot" if item.is_screenshot else "",
                ]
            ).lower()
            if not any(k in hay_doc for k in ("receipt", "invoice", "bill", "document", "total", "₹", "$")):
                continue

        searchable = " ".join(
            [
                item.filename,
                item.date_iso[:10],
                item.place_name or "",
                " ".join(item.albums),
                " ".join(item.persons),
                labels_lower,
                " ".join(tags_lower),
                item.ocr_text or "",
                item.doc_category or "",
                item.ai_caption or "",
                reason_lower,
                " ".join(item.cleanup_reasons),
                item.user_note or "",
                item.camera_make or "",
                item.camera_model or "",
            ]
        ).lower()

        token_ok = True
        for tok in tokens:
            candidates = _SITUATION_SYNONYMS.get(tok, (tok,))
            if not any(cand in searchable for cand in candidates):
                token_ok = False
                break
        if not token_ok:
            continue

        score = item.roi_score
        if want_large:
            score += item.size_bytes / (10 * 1024 * 1024)
        if want_one_eye_closed or want_eyes_closed or want_ugly_face:
            score += 6.0 if tags_lower else 2.0
        for tok in tokens:
            if item.place_name and tok in item.place_name.lower():
                score += 4.0
            if any(c in labels_lower for c in _SITUATION_SYNONYMS.get(tok, (tok,))):
                score += 3.5
            if tok in (item.ocr_text or "").lower():
                score += 3.0
            if tok in (item.user_note or "").lower():
                score += 3.0
        matched.append((score, item))

    # Broad fallback: when a multi-word free-text query returns 0 strict AND hits,
    # surface partial matches ranked by number of matching terms (unless the query
    # strictly asked for a specific outfit color or blink tag that hasn't been indexed).
    if not matched and len(tokens) >= 2 and not (want_outfit_colors or want_one_eye_closed or want_eyes_closed):
        broad: list[tuple[int, float, PhotoItem]] = []
        for item in items:
            hay = " ".join(
                [
                    item.filename,
                    item.date_iso[:10],
                    item.place_name or "",
                    " ".join(item.albums),
                    " ".join(item.persons),
                    " ".join(item.labels),
                    " ".join(item.visual_tags),
                    item.ocr_text or "",
                    item.doc_category or "",
                    item.ai_caption or "",
                    item.ai_reason or "",
                    item.user_note or "",
                    item.camera_make or "",
                    item.camera_model or "",
                ]
            ).lower()
            hits = sum(
                1 for tok in tokens
                if any(cand in hay for cand in _SITUATION_SYNONYMS.get(tok, (tok,)))
            )
            if hits > 0:
                broad.append((hits, item.roi_score, item))
        if broad:
            broad.sort(key=lambda t: (t[0], t[1], t[2].size_bytes), reverse=True)
            interpreted.append("broad_match:any_term")
            return NaturalSearchResponse(
                query=raw,
                interpreted_filters=interpreted,
                total=len(broad),
                items=[it for _, _, it in broad[:limit]],
            )

    matched.sort(key=lambda pair: (pair[0], pair[1].size_bytes), reverse=True)
    result_items = [item for _, item in matched[:limit]]
    return NaturalSearchResponse(
        query=raw,
        interpreted_filters=interpreted or ["all_matching"],
        total=len(matched),
        items=result_items,
    )
