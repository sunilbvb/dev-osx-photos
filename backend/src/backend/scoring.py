from __future__ import annotations

from backend.models import PhotoItem, QualityBucket, QualityTier, ScanThresholds, ScoreBreakdown

PROTECTED_DOC_LABELS = {
    "document",
    "receipt",
    "text",
    "passport",
    "id card",
    "driver's license",
    "boarding pass",
}


def classify_and_score(item: PhotoItem, thresholds: ScanThresholds) -> PhotoItem:
    """Apply Anti-Regret guardrails, classify quality bucket, and compute Storage-ROI."""
    protected_reasons: list[str] = []
    cleanup_reasons: list[str] = []

    if item.is_favorite:
        protected_reasons.append("Marked as Favorite")
    if thresholds.protect_people and item.persons:
        names = ", ".join(item.persons[:2])
        suffix = f" +{len(item.persons) - 2}" if len(item.persons) > 2 else ""
        protected_reasons.append(f"Person detected ({names}{suffix})")
    if thresholds.protect_albums and item.albums:
        protected_reasons.append(f"In curated album ({item.albums[0]})")
    if item.scores.behavioral is not None and item.scores.behavioral >= 0.5:
        protected_reasons.append("High engagement history")

    lowered_labels = {lbl.lower() for lbl in item.labels}
    if item.is_screenshot and lowered_labels & PROTECTED_DOC_LABELS:
        protected_reasons.append("Looks like receipt/document")

    size_mb = item.size_bytes / (1024 * 1024)
    has_camera_exif = bool(item.camera_make or item.camera_model)
    is_non_camera = (not has_camera_exif) and (not item.is_screenshot)
    bucket: QualityBucket = "keeper"
    badness_weight = 0.0

    if not protected_reasons:
        if item.media_type == "video" and size_mb >= thresholds.min_video_mb:
            bucket = "large_video"
            cleanup_reasons.append(f"Large video ({size_mb:.1f} MB)")
            badness_weight = 1.6
            if item.scores.overall is not None and item.scores.overall < 0.35:
                cleanup_reasons.append(f"Low Apple quality ({item.scores.overall:.2f})")
                badness_weight += 0.6
        elif item.is_screenshot:
            bucket = "screenshot"
            cleanup_reasons.append("Non-favorite screenshot")
            badness_weight = 1.4
        elif _is_blurry_or_failed(item, thresholds, cleanup_reasons):
            bucket = "blurry"
            badness_weight = 2.0
            if item.scores.overall is not None:
                badness_weight += max(0.0, 1.0 - item.scores.overall)
        elif is_non_camera:
            bucket = "downloaded_junk"
            cleanup_reasons.append("No camera EXIF (downloaded / chat media)")
            badness_weight = 1.5
        elif item.is_burst:
            bucket = "burst_extra"
            cleanup_reasons.append("Non-favorite burst shot")
            badness_weight = 1.3

    # ROI balances gigabytes saved against confidence that the shot is low-value.
    roi_score = round(size_mb * badness_weight, 2) if badness_weight > 0 else 0.0
    quality_tier = compute_quality_tier(item.scores, thresholds.failure_threshold)

    return item.model_copy(
        update={
            "protected_reasons": protected_reasons,
            "cleanup_reasons": cleanup_reasons,
            "quality_bucket": bucket,
            "quality_tier": quality_tier,
            "is_non_camera": is_non_camera,
            "roi_score": roi_score,
        }
    )


def compute_quality_tier(
    scores: ScoreBreakdown,
    failure_threshold: float = -0.4,
) -> QualityTier:
    """Classify an asset's pure visual quality tier regardless of guardrails or albums."""
    if scores.overall is None and scores.failure is None:
        return "unscored"

    if (scores.failure is not None and scores.failure < failure_threshold) or (
        scores.overall is not None and scores.overall < 0.20
    ):
        return "worst"

    if (
        (scores.overall is not None and scores.overall < 0.35)
        or (scores.noise is not None and scores.noise < -0.5)
        or (scores.low_light is not None and scores.low_light < -0.5)
    ):
        return "bad"

    if scores.overall is not None and scores.overall >= 0.70:
        return "best"

    return "average"


def _is_blurry_or_failed(
    item: PhotoItem,
    thresholds: ScanThresholds,
    reasons: list[str],
) -> bool:
    """Determine if Apple's ML scores indicate technical failure, blur, or heavy noise."""
    scores = item.scores
    matched = False

    if scores.overall is not None and scores.overall < thresholds.overall_threshold:
        reasons.append(f"Low overall score ({scores.overall:.2f})")
        matched = True
    if scores.failure is not None and scores.failure < thresholds.failure_threshold:
        reasons.append(f"Technical failure/blur ({scores.failure:.2f})")
        matched = True
    if scores.noise is not None and scores.noise < -0.5:
        reasons.append(f"Heavy noise ({scores.noise:.2f})")
        matched = True
    if scores.low_light is not None and scores.low_light < -0.5:
        reasons.append(f"Very dark/underexposed ({scores.low_light:.2f})")
        matched = True

    return matched


def classify_screenshot_category(ocr_text: str | None, filename: str = "") -> str:
    """Categorize screenshots into temporary junk vs important records using OCR keywords."""
    text = f"{filename} {ocr_text or ''}".lower()
    if any(k in text for k in ("otp", "verification code", "one-time password", "passcode", "2fa")):
        return "otp_temp"
    if any(k in text for k in ("passport", "aadhaar", "pan card", "license", "id card", "national id")):
        return "id_keep"
    if any(k in text for k in ("receipt", "invoice", "total", "subtotal", "tax", "paid", "upi", "payment")):
        return "receipt_keep"
    if any(k in text for k in ("boarding pass", "pnr", "flight", "ticket", "booking", "reservation")):
        return "ticket_keep"
    if any(k in text for k in ("directions", "google maps", "eta ", "km away", "route")):
        return "map_nav"
    if any(k in text for k in ("whatsapp", "telegram", "instagram", "reddit", "twitter", "meme")):
        return "meme_chat"
    return "general_screenshot"
