from __future__ import annotations

import base64
import importlib.util
import io
import json
import math
import re
import tempfile
import urllib.error
import urllib.request
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageStat

from backend.models import AiProvider, PhotoCluster, PhotoItem, VisualAskMatch
from backend.photos_adapter import get_full_image_jpeg, get_thumbnail_jpeg

RECEIPT_KEYWORDS = {
    "invoice",
    "receipt",
    "total",
    "subtotal",
    "gst",
    "tax",
    "amount",
    "paid",
    "bill",
    "estimate",
    "upi",
    "rs",
}

SENSITIVE_PII_KEYWORDS = {
    "passport",
    "aadhaar",
    "pan card",
    "ssn",
    "social security",
    "password",
    "secret",
    "account number",
    "cvv",
    "routing",
    "driver license",
    "driving licence",
}


def probe_ollama(ollama_url: str = "http://127.0.0.1:11434") -> tuple[bool, list[str]]:
    """Check if a local Ollama server is running and return available model names."""
    try:
        req = urllib.request.Request(f"{ollama_url.rstrip('/')}/api/tags", method="GET")
        with urllib.request.urlopen(req, timeout=1.5) as resp:
            payload = json.loads(resp.read().decode("utf-8"))
        models = [m["name"] for m in payload.get("models", []) if isinstance(m, dict) and "name" in m]
        return True, models
    except Exception:
        return False, []


def probe_lmstudio(lmstudio_url: str = "http://127.0.0.1:1234") -> tuple[bool, list[str]]:
    """Check if a local LM Studio OpenAI-compatible server is running and list vision/chat models."""
    try:
        req = urllib.request.Request(f"{lmstudio_url.rstrip('/')}/v1/models", method="GET")
        with urllib.request.urlopen(req, timeout=1.5) as resp:
            payload = json.loads(resp.read().decode("utf-8"))
        models = [
            str(m["id"])
            for m in payload.get("data", [])
            if isinstance(m, dict) and m.get("id") and "embed" not in str(m["id"]).lower()
        ]
        return True, models
    except Exception:
        return False, []


_OUTFIT_COLOR_ALIASES: dict[str, str] = {
    "orange": "orange",
    "red": "red",
    "crimson": "red",
    "maroon": "maroon",
    "burgundy": "maroon",
    "yellow": "yellow",
    "gold": "yellow",
    "green": "green",
    "olive": "green",
    "teal": "teal",
    "cyan": "teal",
    "turquoise": "teal",
    "blue": "blue",
    "navy": "navy",
    "purple": "purple",
    "violet": "purple",
    "lavender": "purple",
    "pink": "pink",
    "magenta": "pink",
    "brown": "brown",
    "beige": "beige",
    "cream": "beige",
    "tan": "beige",
    "khaki": "beige",
    "white": "white",
    "black": "black",
    "grey": "grey",
    "gray": "grey",
    "silver": "grey",
}


def _classify_rgb_outfit_color(r: int, g: int, b: int) -> str | None:
    """Classify an RGB pixel into a human-friendly clothing color, skipping likely skin tones."""
    import colorsys

    h, s, v = colorsys.rgb_to_hsv(r / 255.0, g / 255.0, b / 255.0)
    hue = h * 360.0

    # Achromatic colors
    if v < 0.20:
        return "black"
    if s < 0.16:
        if v >= 0.80:
            return "white"
        if v <= 0.34:
            return "black"
        return "grey"

    # Skip warm mid-saturation skin tones so face/neck pixels don't pollute shirt color.
    if 12.0 <= hue <= 42.0 and 0.18 <= s <= 0.58 and 0.35 <= v <= 0.90:
        return None

    if hue < 15.0 or hue >= 340.0:
        return "maroon" if v < 0.45 else ("pink" if s < 0.55 and v > 0.65 else "red")
    if hue < 42.0:
        if v < 0.48:
            return "brown"
        if s < 0.38 and v > 0.65:
            return "beige"
        return "orange"
    if hue < 68.0:
        if s < 0.35 and v > 0.68:
            return "beige"
        if v < 0.48:
            return "brown"
        return "yellow"
    if hue < 165.0:
        return "green"
    if hue < 198.0:
        return "teal"
    if hue < 252.0:
        return "navy" if v < 0.42 else "blue"
    if hue < 300.0:
        return "purple"
    return "pink"


def detect_torso_outfit_colors(
    image_bytes: bytes,
    face_boxes: list[tuple[float, float, float, float]],
) -> list[str]:
    """Sample upper-torso regions below each detected Vision face box (origin bottom-left).

    Returns sorted `outfit_<color>` tags representing dominant shirt/t-shirt/top colors.
    """
    if not face_boxes:
        return []
    try:
        from collections import Counter

        with Image.open(io.BytesIO(image_bytes)) as img:
            rgb = img.convert("RGB")
            iw, ih = rgb.size
            if iw < 16 or ih < 16:
                return []
            tags: list[str] = []
            for bx, by, bw, bh in face_boxes:
                # Vision coords: (0,0) is bottom-left. Flip to PIL top-left.
                top_face = (1.0 - (by + bh)) * ih
                bot_face = (1.0 - by) * ih
                face_h = max(1.0, bot_face - top_face)
                face_w = max(1.0, bw * iw)
                cx = (bx + bw * 0.5) * iw

                x0 = int(max(0, cx - face_w * 0.80))
                x1 = int(min(iw, cx + face_w * 0.80))
                y0 = int(max(0, bot_face + face_h * 0.12))
                y1 = int(min(ih, bot_face + face_h * 1.65))
                if x1 - x0 < 8 or y1 - y0 < 8:
                    continue

                crop = rgb.crop((x0, y0, x1, y1)).resize((24, 24))
                counts: Counter[str] = Counter()
                total = 0
                for px in crop.get_flattened_data():
                    label = _classify_rgb_outfit_color(px[0], px[1], px[2])
                    if label is not None:
                        counts[label] += 1
                        total += 1
                if total < 20:
                    continue
                for color_name, cnt in counts.most_common(2):
                    if cnt / total >= 0.24:
                        tags.append(f"outfit_{color_name}")
            return sorted(set(tags))
    except Exception:
        return []


_MLX_CACHE: dict[str, tuple[object, object, object]] = {}


def is_mlx_vlm_available() -> bool:
    """Return True if optional mlx-vlm package is installed for Apple Silicon VLMs."""
    return importlib.util.find_spec("mlx_vlm") is not None


def is_apple_vision_available() -> bool:
    try:
        import Vision  # noqa: F401
        return True
    except Exception:
        return False


def run_apple_vision_ocr(image_bytes: bytes) -> str:
    """Extract on-device text via macOS Vision VNRecognizeTextRequest."""
    try:
        import Foundation
        import Vision

        ns_data = Foundation.NSData.dataWithBytes_length_(image_bytes, len(image_bytes))
        handler = Vision.VNImageRequestHandler.alloc().initWithData_options_(ns_data, None)
        request = Vision.VNRecognizeTextRequest.alloc().init()
        request.setRecognitionLevel_(Vision.VNRequestTextRecognitionLevelAccurate)
        request.setUsesLanguageCorrection_(True)
        ok, _ = handler.performRequests_error_([request], None)
        if not ok or not request.results():
            return ""

        lines: list[str] = []
        for obs in request.results():
            candidates = obs.topCandidates_(1)
            if candidates and len(candidates) > 0:
                lines.append(str(candidates[0].string()))
        return "\n".join(lines).strip()
    except Exception:
        return ""


def _region_points(region: object) -> list[tuple[float, float]]:
    if region is None:
        return []
    try:
        points = region.normalizedPoints()
        count = int(region.pointCount())
        if count <= 0 or not points:
            return []
        return [(float(points[i].x), float(points[i].y)) for i in range(count)]
    except Exception:
        return []


def _dist(a: tuple[float, float], b: tuple[float, float]) -> float:
    return math.hypot(b[0] - a[0], b[1] - a[1])


def _farthest_pair(pts: list[tuple[float, float]]) -> tuple[tuple[float, float], tuple[float, float], float]:
    best_a, best_b, best_d = pts[0], pts[0], 0.0
    n = len(pts)
    for i in range(n):
        for j in range(i + 1, n):
            d = _dist(pts[i], pts[j])
            if d > best_d:
                best_a, best_b, best_d = pts[i], pts[j], d
    return best_a, best_b, best_d


def _eye_aspect_ratio(eye_region: object) -> float | None:
    """Compute rotation-invariant height/width ratio from eye/lip contour landmarks."""
    pts = _region_points(eye_region)
    if len(pts) < 4:
        return None
    a, b, width = _farthest_pair(pts)
    if width <= 1e-6:
        return None
    ux, uy = (b[0] - a[0]) / width, (b[1] - a[1]) / width
    nx, ny = -uy, ux
    projs = [(p[0] - a[0]) * nx + (p[1] - a[1]) * ny for p in pts]
    height = max(projs) - min(projs)
    ratio = height / width
    if ratio < 0.0 or ratio > 1.25:
        return None
    return round(ratio, 4)


def _lip_geometry(outer_region: object, inner_region: object) -> tuple[float | None, float | None]:
    """Compute rotation-invariant mouth smile curve (corners vs center) and opening ratio."""
    outer = _region_points(outer_region)
    curve: float | None = None
    if len(outer) >= 6:
        a, b, width = _farthest_pair(outer)
        if width > 1e-6:
            # Orient axis left-to-right in face coords so +normal points upward toward eyes.
            if a[0] > b[0]:
                a, b = b, a
            ux, uy = (b[0] - a[0]) / width, (b[1] - a[1]) / width
            nx, ny = -uy, ux
            # Positive curve means mouth center drops below corners (smile); negative means frown.
            center_x = sum(p[0] for p in outer) / len(outer)
            center_y = sum(p[1] for p in outer) / len(outer)
            mid_offset = (center_x - a[0]) * nx + (center_y - a[1]) * ny
            curve = round(-mid_offset / width, 4)
            if abs(curve) > 0.35:
                curve = None

    open_ratio = _eye_aspect_ratio(inner_region)
    return curve, open_ratio


def _extract_expressions_map(raw_exprs: object) -> dict[str, float]:
    if raw_exprs is None:
        return {}
    out: dict[str, float] = {}
    try:
        if hasattr(raw_exprs, "allKeys"):
            for k in raw_exprs.allKeys():
                out[str(k)] = float(raw_exprs[k])
        elif hasattr(raw_exprs, "items"):
            for k, v in raw_exprs.items():
                out[str(k)] = float(v)
    except Exception:
        return {}
    return out


def analyze_pil_image_metrics(image_bytes: bytes) -> tuple[list[str], dict[str, float]]:
    """Fast local exposure, darkness, highlight, contrast, and edge-sharpness analysis."""
    tags: list[str] = []
    metrics: dict[str, float] = {}
    try:
        with Image.open(io.BytesIO(image_bytes)) as img:
            gray = img.convert("L")
            gray.thumbnail((256, 256))
            stat = ImageStat.Stat(gray)
            mean_luma = round(float(stat.mean[0]), 2)
            contrast_std = round(float(stat.stddev[0]), 2)

            pixels = list(gray.getdata())
            total = max(1, len(pixels))
            dark_fraction = round(sum(1 for p in pixels if p < 38) / total, 4)
            highlight_fraction = round(sum(1 for p in pixels if p > 240) / total, 4)

            edges = gray.filter(ImageFilter.FIND_EDGES)
            edge_stat = ImageStat.Stat(edges)
            edge_sharpness = round(float(edge_stat.mean[0]), 2)

            metrics = {
                "mean_luma": mean_luma,
                "dark_fraction": dark_fraction,
                "highlight_fraction": highlight_fraction,
                "contrast_std": contrast_std,
                "blur_score": edge_sharpness,
            }

            if mean_luma < 52.0 or dark_fraction >= 0.72:
                tags.extend(["very_dark", "underexposed"])
            if mean_luma > 222.0 and highlight_fraction >= 0.45:
                tags.append("overexposed")
            if contrast_std < 18.0:
                tags.append("low_contrast")
            if edge_sharpness < 7.5:
                tags.append("soft_blur")
    except Exception:
        pass
    return sorted(set(tags)), metrics


def analyze_visual_signals_apple_vision(
    image_bytes: bytes,
) -> tuple[list[str], dict[str, float], list[str]]:
    """Inspect eyes, expressions, head pose, exposure, tilt, and scenes via Vision + Pillow."""
    tags, metrics = analyze_pil_image_metrics(image_bytes)
    extra_labels: list[str] = []

    try:
        import Foundation
        import Vision

        ns_data = Foundation.NSData.dataWithBytes_length_(image_bytes, len(image_bytes))
    except Exception:
        return tags, metrics, extra_labels

    # 1. Facial landmarks (eye opening/blink, smile/frown geometry, head yaw)
    try:
        handler = Vision.VNImageRequestHandler.alloc().initWithData_options_(ns_data, None)
        landmarks_req = Vision.VNDetectFaceLandmarksRequest.alloc().init()
        ok, _ = handler.performRequests_error_([landmarks_req], None)
        results = landmarks_req.results() if ok else None
        if results:
            metrics["face_count"] = float(len(results))
            if len(results) >= 2:
                tags.append("group_shot")
            min_eye = 1.0
            max_asym = 0.0
            min_rel_ratio = 1.0
            best_pair: tuple[float, float] | None = None
            max_yaw = 0.0
            face_boxes: list[tuple[float, float, float, float]] = []
            for face in results:
                try:
                    bb = face.boundingBox()
                    face_boxes.append(
                        (float(bb.origin.x), float(bb.origin.y), float(bb.size.width), float(bb.size.height))
                    )
                except Exception:
                    pass
                face_yaw = 0.0
                yaw_val = getattr(face, "yaw", lambda: None)()
                if yaw_val is not None:
                    face_yaw = round(abs(float(yaw_val)) * 57.2958, 1)
                    max_yaw = max(max_yaw, face_yaw)
                    if face_yaw >= 28.0:
                        tags.append("looking_away")

                lm = face.landmarks()
                if lm is None:
                    continue
                left_ar = _eye_aspect_ratio(lm.leftEye())
                right_ar = _eye_aspect_ratio(lm.rightEye())
                if left_ar is not None and right_ar is not None:
                    lo, hi = min(left_ar, right_ar), max(left_ar, right_ar)
                    min_eye = min(min_eye, lo)
                    asym = round(hi - lo, 4)
                    rel = round(lo / hi, 4) if hi > 1e-6 else 1.0
                    # Ignore extreme side-profiles for eye asymmetry where perspective hides the far eye.
                    is_frontalish = face_yaw < 38.0
                    if is_frontalish:
                        if asym > max_asym:
                            max_asym = asym
                            best_pair = (left_ar, right_ar)
                        if rel < min_rel_ratio:
                            min_rel_ratio = rel
                    elif best_pair is None:
                        best_pair = (left_ar, right_ar)

                    if left_ar < 0.16 and right_ar < 0.16:
                        tags.append("eyes_closed")
                    elif is_frontalish and (
                        (lo < 0.18 and hi >= 0.21 and asym >= 0.065)
                        or (rel <= 0.68 and asym >= 0.055 and lo < 0.26)
                        or (asym >= 0.09 and lo < 0.24)
                    ):
                        tags.extend(["one_eye_closed", "wink_or_half_blink"])
                    elif lo < 0.15 and hi >= 0.20 and asym >= 0.06:
                        tags.extend(["one_eye_closed", "wink_or_half_blink"])

                mouth_curve, mouth_open = _lip_geometry(lm.outerLips(), lm.innerLips())
                if mouth_curve is not None:
                    metrics["mouth_curve"] = mouth_curve
                    if mouth_curve >= 0.032:
                        tags.append("smiling")
                    elif mouth_curve <= -0.025:
                        tags.append("frowning")
                        if min_eye < 0.22:
                            tags.extend(["crying_or_distressed", "sad"])
                if mouth_open is not None:
                    metrics["mouth_open_ratio"] = mouth_open
                    if mouth_open >= 0.30:
                        tags.append("mouth_open")
                        if mouth_curve is not None and mouth_curve >= 0.022:
                            tags.append("laughing")
            if max_yaw > 0.0:
                metrics["yaw_deg"] = max_yaw
            if best_pair is not None:
                metrics["left_eye_ratio"] = best_pair[0]
                metrics["right_eye_ratio"] = best_pair[1]
            if min_eye < 1.0:
                metrics["min_eye_ratio"] = min_eye
            if max_asym > 0.0:
                metrics["eye_asymmetry"] = max_asym
            if min_rel_ratio < 1.0:
                metrics["min_eye_rel_ratio"] = min_rel_ratio
            if face_boxes:
                tags.extend(detect_torso_outfit_colors(image_bytes, face_boxes))
    except Exception:
        pass

    # 2. Apple Face Expressions (NSDictionary keys: Smile, Neutral, Disgust, Scream, Surprise, Suspicious)
    try:
        handler = Vision.VNImageRequestHandler.alloc().initWithData_options_(ns_data, None)
        expr_req = Vision.VNDetectFaceExpressionsRequest.alloc().init()
        ok, _ = handler.performRequests_error_([expr_req], None)
        results = expr_req.results() if ok else None
        if results:
            for face in results:
                expr_map = _extract_expressions_map(
                    getattr(face, "expressionsAndConfidence", lambda: None)()
                )
                if not expr_map:
                    continue
                for key, val in expr_map.items():
                    metric_key = f"expr_{key.lower()}"
                    metrics[metric_key] = round(max(metrics.get(metric_key, 0.0), val), 3)

                smile = expr_map.get("Smile", 0.0)
                disgust = expr_map.get("Disgust", 0.0)
                scream = expr_map.get("Scream", 0.0)
                surprise = expr_map.get("Surprise", 0.0)
                suspicious = expr_map.get("Suspicious", 0.0)
                top_key = max(expr_map, key=expr_map.get)

                if smile > 0:
                    metrics["smile_score"] = round(max(metrics.get("smile_score", 0.0), smile), 3)
                if (top_key == "Smile" and smile >= 0.30) or smile >= 0.38:
                    tags.append("smiling")
                    if smile >= 0.48 or metrics.get("mouth_open_ratio", 0.0) >= 0.28:
                        tags.append("laughing")
                if scream >= 0.24 or (top_key == "Disgust" and disgust >= 0.30) or (
                    disgust >= 0.24 and ("frowning" in tags or metrics.get("min_eye_ratio", 1.0) < 0.22)
                ):
                    tags.extend(["crying_or_distressed", "sad"])
                if surprise >= 0.26:
                    tags.append("surprised")
                if top_key == "Suspicious" and suspicious >= 0.30:
                    tags.append("suspicious_squint")
    except Exception:
        pass

    # 3. Apple Face Capture Quality (calibrated: only < 0.12 flags low quality on thumbnails)
    try:
        handler = Vision.VNImageRequestHandler.alloc().initWithData_options_(ns_data, None)
        fq_req = Vision.VNDetectFaceCaptureQualityRequest.alloc().init()
        ok, _ = handler.performRequests_error_([fq_req], None)
        results = fq_req.results() if ok else None
        if results:
            qualities = [
                float(f.faceCaptureQuality())
                for f in results
                if f.faceCaptureQuality() is not None
            ]
            if qualities:
                worst_fq = round(min(qualities), 4)
                metrics["face_quality"] = worst_fq
                if worst_fq < 0.12:
                    tags.extend(["unflattering_face", "awkward_face"])
    except Exception:
        pass

    # 4. Horizon tilt angle
    try:
        handler = Vision.VNImageRequestHandler.alloc().initWithData_options_(ns_data, None)
        horizon_req = Vision.VNDetectHorizonRequest.alloc().init()
        ok, _ = handler.performRequests_error_([horizon_req], None)
        results = horizon_req.results() if ok else None
        if results:
            angle_deg = round(abs(float(results[0].angle())) * 57.2958, 2)
            metrics["horizon_deg"] = angle_deg
            if angle_deg >= 6.0:
                tags.append("tilted_horizon")
    except Exception:
        pass

    # 5. Scene / situation classification labels
    try:
        handler = Vision.VNImageRequestHandler.alloc().initWithData_options_(ns_data, None)
        cls_req = Vision.VNClassifyImageRequest.alloc().init()
        ok, _ = handler.performRequests_error_([cls_req], None)
        results = cls_req.results() if ok else None
        if results:
            top = [
                str(obs.identifier()).replace("_", " ").title()
                for obs in results
                if float(obs.confidence()) >= 0.28
            ][:6]
            extra_labels.extend(top)
    except Exception:
        pass

    return sorted(set(tags)), metrics, list(dict.fromkeys(extra_labels))


def classify_ocr_document(ocr_text: str, item: PhotoItem) -> tuple[str, bool]:
    """Classify OCR text into document categories and flag potential sensitive PII."""
    lowered = ocr_text.lower()
    has_pii = any(kw in lowered for kw in SENSITIVE_PII_KEYWORDS)
    if has_pii:
        return "id_document", True
    if any(kw in lowered for kw in RECEIPT_KEYWORDS):
        return "receipt_bill", False
    if len(ocr_text) >= 24:
        return ("screenshot_text" if item.is_screenshot else "handwritten_note"), False
    return "none", False


def analyze_item_with_ai(
    item: PhotoItem,
    *,
    source_mode: str,
    provider: AiProvider,
    model: str | None = None,
    api_key: str | None = None,
    ollama_url: str = "http://127.0.0.1:11434",
    respect_pii_gate: bool = True,
) -> tuple[PhotoItem, bool]:
    """Run on-device OCR + optional Local/Frontier VLM verdict on one item."""
    thumb_bytes = get_full_image_jpeg(item, source_mode, download=False)
    ocr_text = item.ocr_text
    if not ocr_text:
        if source_mode == "demo" or item.uuid.startswith("DEMO-"):
            ocr_text = _demo_ocr_hint(item)
        else:
            ocr_text = run_apple_vision_ocr(thumb_bytes)

    doc_category, has_pii = classify_ocr_document(ocr_text or "", item)

    if provider == "apple_vision":
        verdict, reason = _local_heuristic_verdict(item, ocr_text or "", doc_category)
        updated = item.model_copy(
            update={
                "ocr_text": ocr_text or "",
                "doc_category": doc_category,
                "ai_verdict": verdict,
                "ai_reason": reason,
                "ai_model": "apple-vision-ocr",
            }
        )
        return updated, False

    if provider in {"gemini", "openai"} and respect_pii_gate and (has_pii or bool(item.persons)):
        reason = "Skipped cloud upload by PII privacy gate (sensitive text or recognized person)."
        updated = item.model_copy(
            update={
                "ocr_text": ocr_text or "",
                "doc_category": doc_category,
                "ai_verdict": "protected_pii",
                "ai_reason": reason,
                "ai_model": "pii-gate",
            }
        )
        return updated, True

    prompt = (
        "You are an Apple Photos cleanup assistant. Inspect this thumbnail.\n"
        f"Filename: {item.filename}, Type: {item.media_type}, Apple score: {item.scores.overall}, "
        f"OCR snippet: {(ocr_text or '')[:220]!r}.\n"
        'Reply strictly as JSON: {"verdict": "keep" | "trash" | "note_document", "reason": "<under 18 words>"}'
    )
    resized = _resize_for_vlm(thumb_bytes, max_edge=768)
    raw = _call_vlm(
        provider=provider,
        image_bytes=resized,
        prompt=prompt,
        model=model,
        api_key=api_key,
        ollama_url=ollama_url,
    )
    parsed = _extract_json(raw)
    verdict = str(parsed.get("verdict") or "review")
    reason = str(parsed.get("reason") or raw[:140]).strip()
    model_used = model or _default_model_for(provider)

    updated = item.model_copy(
        update={
            "ocr_text": ocr_text or "",
            "doc_category": doc_category,
            "ai_verdict": verdict,
            "ai_reason": reason,
            "ai_model": f"{provider}:{model_used}",
        }
    )
    return updated, False


def _match_local_visual_question(item: PhotoItem, question: str) -> tuple[bool, float, list[str], str]:
    """Evaluate a visual question locally from Vision signals, lighting, metadata, and captions."""
    q = question.lower()
    tags = {t.lower() for t in item.visual_tags}
    labels = " ".join(item.labels).lower()
    reason_lower = (item.ai_reason or "").lower()
    caption_lower = (item.ai_caption or "").lower()
    metrics = item.face_metrics

    if any(k in q for k in ("one eye", "half blink", "wink", "squint")):
        hit = (
            "one_eye_closed" in tags
            or "wink_or_half_blink" in tags
            or "one eye" in reason_lower
            or "one eye" in caption_lower
            or (metrics.get("eye_asymmetry", 0.0) >= 0.07 and metrics.get("min_eye_ratio", 1.0) < 0.18)
        )
        if hit:
            return (
                True,
                0.9,
                ["one_eye_closed"],
                item.ai_reason or "Asymmetric eye opening / one eye closed detected on face landmarks.",
            )
        return False, 0.0, [], ""

    if any(k in q for k in ("eye", "blink", "shut")):
        hit = (
            bool({"eyes_closed", "one_eye_closed", "wink_or_half_blink"} & tags)
            or "eye" in reason_lower
            or "blink" in reason_lower
            or metrics.get("min_eye_ratio", 1.0) < 0.16
        )
        if hit:
            return (
                True,
                0.88,
                sorted({"eyes_closed", "one_eye_closed"} & tags) or ["eyes_closed"],
                item.ai_reason or "Closed eyes or mid-blink detected via Apple Vision facial landmarks.",
            )
        return False, 0.0, [], ""

    if any(k in q for k in ("smile", "smiling", "laugh", "grin", "happy")):
        hit = (
            bool({"smiling", "laughing"} & tags)
            or metrics.get("smile_score", 0.0) >= 0.45
            or metrics.get("mouth_curve", 0.0) >= 0.025
            or any(w in caption_lower or w in reason_lower for w in ("smil", "laugh", "happy"))
        )
        if hit:
            return (
                True,
                0.88,
                sorted({"smiling", "laughing"} & tags) or ["smiling"],
                item.ai_caption or item.ai_reason or "Smiling or laughing expression detected.",
            )
        return False, 0.0, [], ""

    if any(k in q for k in ("cry", "crying", "sad", "tear", "tears", "upset", "frown")):
        hit = (
            bool({"crying_or_distressed", "sad", "frowning"} & tags)
            or metrics.get("mouth_curve", 0.0) <= -0.022
            or any(w in caption_lower or w in reason_lower for w in ("cry", "tears", "sad", "upset", "frown"))
        )
        if hit:
            return (
                True,
                0.86,
                sorted({"crying_or_distressed", "sad", "frowning"} & tags) or ["crying_or_distressed"],
                item.ai_caption or item.ai_reason or "Crying, frowning, or distressed expression detected.",
            )
        return False, 0.0, [], ""

    if any(k in q for k in ("dark", "underexposed", "dim", "shadow", "black")):
        hit = (
            bool({"very_dark", "underexposed"} & tags)
            or metrics.get("mean_luma", 255.0) < 52.0
            or metrics.get("dark_fraction", 0.0) >= 0.72
            or (item.scores.low_light is not None and item.scores.low_light < 0.25)
            or "dark" in labels
            or "dark" in caption_lower
        )
        if hit:
            luma = metrics.get("mean_luma")
            desc = f"Very dark exposure (luma {luma:.0f}/255)." if luma is not None else "Very dark / low-light frame."
            return True, 0.85, sorted({"very_dark", "underexposed"} & tags) or ["very_dark"], item.ai_reason or desc
        return False, 0.0, [], ""

    if any(k in q for k in ("overexposed", "washed out", "blown out", "too bright")):
        hit = "overexposed" in tags or (metrics.get("mean_luma", 0.0) > 222.0 and metrics.get("highlight_fraction", 0.0) >= 0.45)
        if hit:
            return True, 0.84, ["overexposed"], item.ai_reason or "Overexposed highlights / washed-out frame."
        return False, 0.0, [], ""

    if any(k in q for k in ("looking away", "side profile", "turned away")):
        hit = "looking_away" in tags or metrics.get("yaw_deg", 0.0) >= 28.0
        if hit:
            return True, 0.82, ["looking_away"], item.ai_reason or "Subject turned or looking away from camera."
        return False, 0.0, [], ""

    for word, canonical in _OUTFIT_COLOR_ALIASES.items():
        if word in q:
            target_tag = f"outfit_{canonical}"
            if target_tag in tags or word in caption_lower or word in labels:
                return True, 0.84, [target_tag], f"Detected {canonical} outfit/shirt color on subject."
            return False, 0.0, [], ""

    if any(k in q for k in ("ugly", "awkward", "unflattering", "bad face")):
        hit = (
            bool({"unflattering_face", "awkward_face", "one_eye_closed", "eyes_closed", "frowning", "looking_away"} & tags)
            or (metrics.get("face_quality", 1.0) < 0.35)
            or (bool(item.persons) and item.quality_tier in ("worst", "bad"))
        )
        if hit:
            return (
                True,
                0.82,
                sorted({"unflattering_face", "awkward_face", "one_eye_closed", "eyes_closed"} & tags)
                or ["awkward_face"],
                item.ai_reason or "Low face capture quality / unflattering portrait metrics.",
            )
        return False, 0.0, [], ""

    if any(k in q for k in ("tilt", "crooked", "horizon")):
        hit = "tilted_horizon" in tags or metrics.get("horizon_deg", 0.0) >= 6.0
        if hit:
            deg = metrics.get("horizon_deg", 0.0)
            return True, 0.85, ["tilted_horizon"], item.ai_reason or f"Tilted frame ({deg:.1f} deg)."
        return False, 0.0, [], ""

    if any(k in q for k in ("pocket", "floor", "accidental", "finger")):
        hit = (
            "pocket_shot" in tags
            or any(w in labels for w in ("floor", "pocket", "wall"))
            or (item.quality_tier == "worst" and not item.persons)
        )
        if hit:
            return True, 0.78, ["pocket_shot"], item.ai_reason or "Looks like an accidental or obstructed frame."
        return False, 0.0, [], ""

    tokens = [tok for tok in re.findall(r"[a-z0-9_-]+", q) if len(tok) >= 3 and tok not in {"photo", "photos", "pic", "pics", "show", "find", "with", "from"}]
    hay = " ".join(
        [
            item.filename,
            labels,
            " ".join(tags),
            reason_lower,
            caption_lower,
            item.ocr_text or "",
            item.place_name or "",
            " ".join(item.albums),
            " ".join(item.persons),
        ]
    ).lower()
    if tokens and all(tok in hay for tok in tokens):
        return True, 0.75, sorted(tags)[:4], item.ai_caption or item.ai_reason or f"Matched visual context: {', '.join(tokens)}."
    return False, 0.0, [], ""


def ask_item_visually(
    item: PhotoItem,
    *,
    question: str,
    source_mode: str,
    provider: AiProvider,
    model: str | None = None,
    api_key: str | None = None,
    ollama_url: str = "http://127.0.0.1:11434",
    respect_pii_gate: bool = True,
) -> tuple[PhotoItem, VisualAskMatch | None, bool]:
    """Inspect a single photo against any visual question using Apple Vision/PIL and/or active VLM."""
    thumb_bytes = get_thumbnail_jpeg(item, source_mode)
    vision_tags, vision_metrics, extra_labels = (
        ([], {}, [])
        if source_mode == "demo" or item.uuid.startswith("DEMO-")
        else analyze_visual_signals_apple_vision(thumb_bytes)
    )

    merged_tags = sorted(set(item.visual_tags) | set(vision_tags))
    merged_metrics = {**item.face_metrics, **vision_metrics}
    merged_labels = list(dict.fromkeys([*item.labels, *extra_labels]))
    enriched = item.model_copy(
        update={
            "visual_tags": merged_tags,
            "face_metrics": merged_metrics,
            "labels": merged_labels,
        }
    )

    if provider == "apple_vision":
        is_match, conf, hit_tags, reason = _match_local_visual_question(enriched, question)
        if not is_match:
            return enriched, None, False
        updated = enriched.model_copy(
            update={
                "ai_verdict": enriched.ai_verdict or ("trash" if conf >= 0.8 else "review"),
                "ai_reason": reason,
                "ai_model": enriched.ai_model or "apple-vision-landmarks",
            }
        )
        return updated, VisualAskMatch(item=updated, confidence=conf, reason=reason, matched_tags=hit_tags), False

    if provider in {"gemini", "openai"} and respect_pii_gate and (enriched.persons or enriched.doc_category == "id_document"):
        return enriched, None, True

    prompt = (
        f"Question about this photo: {question!r}.\n"
        "Inspect facial expression (smiling, crying, frowning, squinting, one eye closed, blinking), "
        "lighting (very dark, overexposed), objects, clothing, activities, framing tilt, or blur.\n"
        'Reply strictly as JSON: {"match": true | false, "confidence": 0.0..1.0, '
        '"tags": ["short_snake_tag"], "caption": "<12 word description of photo>", "reason": "<under 18 words>"}'
    )
    resized = _resize_for_vlm(thumb_bytes, max_edge=640)
    raw = _call_vlm(
        provider=provider,
        image_bytes=resized,
        prompt=prompt,
        model=model,
        api_key=api_key,
        ollama_url=ollama_url,
    )
    parsed = _extract_json(raw)
    matched = bool(parsed.get("match", False))
    conf_raw = parsed.get("confidence", 0.7 if matched else 0.0)
    try:
        conf = max(0.0, min(1.0, float(conf_raw)))  # type: ignore[arg-type]
    except (TypeError, ValueError):
        conf = 0.7 if matched else 0.0
    raw_tags = parsed.get("tags")
    vlm_tags = [str(t).strip().lower().replace(" ", "_") for t in raw_tags] if isinstance(raw_tags, list) else []
    reason = str(parsed.get("reason") or raw[:140]).strip()
    caption = str(parsed.get("caption") or "").strip() or enriched.ai_caption
    model_used = model or _default_model_for(provider)

    all_tags = sorted(set(enriched.visual_tags) | set(vlm_tags))
    updated = enriched.model_copy(
        update={
            "visual_tags": all_tags,
            "ai_caption": caption,
            "ai_reason": reason or enriched.ai_reason,
            "ai_model": f"{provider}:{model_used}",
        }
    )
    if not matched:
        return updated, None, False
    return (
        updated,
        VisualAskMatch(item=updated, confidence=conf, reason=reason, matched_tags=vlm_tags or all_tags[:4]),
        False,
    )


def index_item_visually(
    item: PhotoItem,
    *,
    source_mode: str,
    provider: AiProvider,
    model: str | None = None,
    api_key: str | None = None,
    ollama_url: str = "http://127.0.0.1:11434",
    respect_pii_gate: bool = True,
) -> tuple[PhotoItem, bool]:
    """Generate searchable expression, lighting, scene tags, and optional VLM caption for one photo."""
    thumb_bytes = get_thumbnail_jpeg(item, source_mode)
    is_demo = source_mode == "demo" or item.uuid.startswith("DEMO-")
    vision_tags, vision_metrics, extra_labels = (
        ([], {}, [])
        if is_demo
        else analyze_visual_signals_apple_vision(thumb_bytes)
    )
    ocr_text = item.ocr_text
    if not ocr_text:
        ocr_text = _demo_ocr_hint(item) if is_demo else run_apple_vision_ocr(thumb_bytes)
    doc_category, has_pii = classify_ocr_document(ocr_text or "", item)

    merged_tags = sorted(set(item.visual_tags) | set(vision_tags))
    merged_metrics = {**item.face_metrics, **vision_metrics}
    merged_labels = list(dict.fromkeys([*item.labels, *extra_labels]))

    if provider == "apple_vision":
        caption = item.ai_caption
        if not caption:
            parts = []
            if item.persons:
                parts.append(", ".join(item.persons))
            if merged_tags:
                parts.append(", ".join(t.replace("_", " ") for t in merged_tags[:3]))
            if merged_labels:
                parts.append(", ".join(merged_labels[:3]))
            if item.place_name:
                parts.append(f"in {item.place_name}")
            caption = " • ".join(parts) if parts else item.filename
        updated = item.model_copy(
            update={
                "ocr_text": ocr_text or "",
                "doc_category": doc_category,
                "visual_tags": merged_tags,
                "face_metrics": merged_metrics,
                "labels": merged_labels,
                "ai_caption": caption,
                "ai_model": item.ai_model or "apple-vision-index",
            }
        )
        return updated, False

    if provider in {"gemini", "openai"} and respect_pii_gate and (has_pii or bool(item.persons)):
        updated = item.model_copy(
            update={
                "ocr_text": ocr_text or "",
                "doc_category": doc_category,
                "visual_tags": merged_tags,
                "face_metrics": merged_metrics,
                "labels": merged_labels,
                "ai_model": "pii-gate+apple-vision",
            }
        )
        return updated, True

    prompt = (
        "Index this photo for search. Summarize expression (smiling, laughing, crying, sad, eyes closed, winking), "
        "lighting (dark, bright, overexposed), people/activities, and key objects.\n"
        'Reply strictly as JSON: {"caption": "<under 16 words>", "tags": ["snake_tag_1", "snake_tag_2", "snake_tag_3"]}'
    )
    resized = _resize_for_vlm(thumb_bytes, max_edge=640)
    raw = _call_vlm(
        provider=provider,
        image_bytes=resized,
        prompt=prompt,
        model=model,
        api_key=api_key,
        ollama_url=ollama_url,
    )
    parsed = _extract_json(raw)
    raw_tags = parsed.get("tags")
    vlm_tags = [str(t).strip().lower().replace(" ", "_") for t in raw_tags] if isinstance(raw_tags, list) else []
    caption = str(parsed.get("caption") or item.ai_caption or "").strip() or None
    model_used = model or _default_model_for(provider)
    updated = item.model_copy(
        update={
            "ocr_text": ocr_text or "",
            "doc_category": doc_category,
            "visual_tags": sorted(set(merged_tags) | set(vlm_tags)),
            "face_metrics": merged_metrics,
            "labels": merged_labels,
            "ai_caption": caption,
            "ai_model": f"{provider}:{model_used}",
        }
    )
    return updated, False


def pick_best_cluster_with_ai(
    cluster: PhotoCluster,
    *,
    source_mode: str,
    provider: AiProvider,
    model: str | None = None,
    api_key: str | None = None,
    ollama_url: str = "http://127.0.0.1:11434",
    respect_pii_gate: bool = True,
) -> tuple[str, str]:
    """Stitch up to 9 cluster shots into one numbered 3x3 contact sheet and ask VLM for the winner."""
    candidates = cluster.items[:9]
    if provider == "apple_vision":
        winner = next((i for i in candidates if i.uuid == cluster.winner_uuid), candidates[0])
        score = f"{winner.scores.overall:.2f}" if winner.scores.overall is not None else "n/a"
        return winner.uuid, f"Highest Apple quality score ({score}) in this {len(candidates)}-shot group."

    if provider in {"gemini", "openai"} and respect_pii_gate:
        if any(i.persons or i.doc_category == "id_document" for i in candidates):
            raise PermissionError(
                "Skipped cloud contact sheet because this group contains recognized faces or sensitive text. "
                "Use Ollama (local) or disable the PII privacy gate in AI settings."
            )

    grid_bytes = render_contact_sheet([get_thumbnail_jpeg(i, source_mode) for i in candidates])
    prompt = (
        f"This contact sheet shows {len(candidates)} similar photos numbered [1] through [{len(candidates)}]. "
        "Pick the SINGLE sharpest, best-framed photo with best expressions/open eyes.\n"
        'Reply strictly as JSON: {"pick": 1, "reason": "<under 20 words explaining why>"}'
    )
    raw = _call_vlm(
        provider=provider,
        image_bytes=grid_bytes,
        prompt=prompt,
        model=model,
        api_key=api_key,
        ollama_url=ollama_url,
    )
    parsed = _extract_json(raw)
    idx = int(parsed.get("pick", 1)) - 1
    idx = max(0, min(idx, len(candidates) - 1))
    reason = str(parsed.get("reason") or raw[:140]).strip()
    return candidates[idx].uuid, f"[{provider}] {reason}"


def render_contact_sheet(images: list[bytes]) -> bytes:
    """Stitch up to 9 thumbnails into one numbered 3x3 JPEG grid."""
    cols = 3 if len(images) >= 5 else 2
    rows = (len(images) + cols - 1) // cols
    tile_w, tile_h = 320, 240
    canvas = Image.new("RGB", (cols * tile_w, rows * tile_h), (18, 18, 22))
    draw = ImageDraw.Draw(canvas)

    for idx, img_bytes in enumerate(images):
        r, c = divmod(idx, cols)
        x0, y0 = c * tile_w, r * tile_h
        with Image.open(io.BytesIO(img_bytes)) as tile:
            tile_rgb = tile.convert("RGB")
            tile_rgb.thumbnail((tile_w - 8, tile_h - 8))
            canvas.paste(tile_rgb, (x0 + 4, y0 + 4))
        draw.rectangle((x0 + 10, y0 + 10, x0 + 52, y0 + 36), fill=(12, 12, 16))
        draw.text((x0 + 18, y0 + 16), f"[{idx + 1}]", fill=(250, 250, 252))

    buf = io.BytesIO()
    canvas.save(buf, format="JPEG", quality=85)
    return buf.getvalue()


def _resize_for_vlm(image_bytes: bytes, max_edge: int = 768) -> bytes:
    with Image.open(io.BytesIO(image_bytes)) as img:
        rgb = img.convert("RGB")
        rgb.thumbnail((max_edge, max_edge))
        buf = io.BytesIO()
        rgb.save(buf, format="JPEG", quality=84)
        return buf.getvalue()


def _default_model_for(provider: AiProvider) -> str:
    return {
        "apple_vision": "apple-vision-ocr",
        "lmstudio": "google/gemma-4-e4b",
        "ollama": "qwen2.5vl:7b",
        "mlx_vlm": "mlx-community/Qwen2.5-VL-7B-Instruct-4bit",
        "gemini": "gemini-2.5-flash",
        "openai": "gpt-4o-mini",
    }[provider]


def _call_vlm(
    *,
    provider: AiProvider,
    image_bytes: bytes,
    prompt: str,
    model: str | None,
    api_key: str | None,
    ollama_url: str,
) -> str:
    b64 = base64.b64encode(image_bytes).decode("ascii")
    chosen_model = model or _default_model_for(provider)

    if provider == "mlx_vlm":
        if not is_mlx_vlm_available():
            raise ValueError(
                "mlx-vlm is not installed. Run `pip install mlx-vlm` to run native Apple Silicon VLMs locally."
            )
        mlx_vlm = __import__("mlx_vlm")
        prompt_utils = __import__("mlx_vlm.prompt_utils", fromlist=["apply_chat_template"])
        utils = __import__("mlx_vlm.utils", fromlist=["load_config"])

        if chosen_model not in _MLX_CACHE:
            loaded_model, processor = mlx_vlm.load(chosen_model)
            config = utils.load_config(chosen_model)
            _MLX_CACHE[chosen_model] = (loaded_model, processor, config)
        loaded_model, processor, config = _MLX_CACHE[chosen_model]
        formatted_prompt = prompt_utils.apply_chat_template(
            processor,
            config,
            prompt,
            num_images=1,
        )
        with tempfile.NamedTemporaryFile(suffix=".jpg", delete=True) as tmp:
            tmp_path = Path(tmp.name)
            tmp_path.write_bytes(image_bytes)
            output = mlx_vlm.generate(
                loaded_model,
                processor,
                formatted_prompt,
                [str(tmp_path)],
                max_tokens=180,
                verbose=False,
            )
        return str(getattr(output, "text", output))

    if provider == "lmstudio":
        lm_base = (
            ollama_url.rstrip("/")
            if ("1234" in ollama_url or "/v1" in ollama_url)
            else "http://127.0.0.1:1234"
        )
        endpoint = f"{lm_base}/chat/completions" if lm_base.endswith("/v1") else f"{lm_base}/v1/chat/completions"
        payload = {
            "model": chosen_model,
            "temperature": 0.1,
            "max_tokens": 220,
            "messages": [
                {
                    "role": "user",
                    "content": [
                        {"type": "text", "text": prompt},
                        {"type": "image_url", "image_url": {"url": f"data:image/jpeg;base64,{b64}"}},
                    ],
                }
            ],
        }
        req = urllib.request.Request(
            endpoint,
            data=json.dumps(payload).encode("utf-8"),
            headers={"Content-Type": "application/json"},
            method="POST",
        )
        with urllib.request.urlopen(req, timeout=120) as resp:
            data = json.loads(resp.read().decode("utf-8"))
        return str(data["choices"][0]["message"]["content"])

    if provider == "ollama":
        payload = {
            "model": chosen_model,
            "prompt": prompt,
            "images": [b64],
            "stream": False,
        }
        req = urllib.request.Request(
            f"{ollama_url.rstrip('/')}/api/generate",
            data=json.dumps(payload).encode("utf-8"),
            headers={"Content-Type": "application/json"},
            method="POST",
        )
        with urllib.request.urlopen(req, timeout=60) as resp:
            data = json.loads(resp.read().decode("utf-8"))
        return str(data.get("response", ""))

    if not api_key:
        raise ValueError(f"API key is required for {provider}.")

    if provider == "gemini":
        url = (
            f"https://generativelanguage.googleapis.com/v1beta/models/"
            f"{chosen_model}:generateContent?key={api_key}"
        )
        payload = {
            "contents": [
                {
                    "parts": [
                        {"text": prompt},
                        {"inline_data": {"mime_type": "image/jpeg", "data": b64}},
                    ]
                }
            ]
        }
        req = urllib.request.Request(
            url,
            data=json.dumps(payload).encode("utf-8"),
            headers={"Content-Type": "application/json"},
            method="POST",
        )
        with urllib.request.urlopen(req, timeout=45) as resp:
            data = json.loads(resp.read().decode("utf-8"))
        candidates = data.get("candidates", [])
        if candidates:
            parts = candidates[0].get("content", {}).get("parts", [])
            return "".join(str(p.get("text", "")) for p in parts)
        return ""

    if provider == "openai":
        payload = {
            "model": chosen_model,
            "messages": [
                {
                    "role": "user",
                    "content": [
                        {"type": "text", "text": prompt},
                        {"type": "image_url", "image_url": {"url": f"data:image/jpeg;base64,{b64}"}},
                    ],
                }
            ],
            "max_tokens": 180,
        }
        req = urllib.request.Request(
            "https://api.openai.com/v1/chat/completions",
            data=json.dumps(payload).encode("utf-8"),
            headers={
                "Content-Type": "application/json",
                "Authorization": f"Bearer {api_key}",
            },
            method="POST",
        )
        with urllib.request.urlopen(req, timeout=45) as resp:
            data = json.loads(resp.read().decode("utf-8"))
        choices = data.get("choices", [])
        if choices:
            return str(choices[0].get("message", {}).get("content", ""))
        return ""

    raise ValueError(f"Unsupported AI provider: {provider}")


def _extract_json(text: str) -> dict[str, object]:
    match = re.search(r"\{.*\}", text, flags=re.DOTALL)
    if not match:
        return {}
    try:
        parsed = json.loads(match.group(0))
        return parsed if isinstance(parsed, dict) else {}
    except json.JSONDecodeError:
        return {}


def _local_heuristic_verdict(item: PhotoItem, ocr_text: str, doc_category: str) -> tuple[str, str]:
    if doc_category == "id_document":
        return "keep", "Sensitive ID/document text detected by Apple Vision OCR."
    if doc_category == "receipt_bill":
        return "note_document", "Receipt or bill text detected by Apple Vision OCR."
    if doc_category == "handwritten_note":
        return "note_document", "Handwritten/printed note detected by Apple Vision OCR."
    if doc_category == "screenshot_text":
        return "review", f"Text screenshot detected ({len(ocr_text)} chars)."
    if item.quality_tier == "worst":
        return "trash", "No readable text found and Apple ML scored this in Worst tier."
    if item.quality_tier == "best":
        return "keep", "High Apple ML aesthetic/quality score."
    return "review", "Analyzed locally; no text or critical flaw detected."


def _demo_ocr_hint(item: PhotoItem) -> str:
    lowered_labels = {lbl.lower() for lbl in item.labels}
    if "receipt" in lowered_labels or "document" in lowered_labels:
        return "INVOICE #4021\nElectricity Bill Total: Rs 2,250\nPaid via UPI"
    if "menu" in lowered_labels:
        return "Cafe Menu • Cold Coffee Rs 180 • Sandwich Rs 240"
    if "qr code" in lowered_labels:
        return "Wi-Fi Guest Access QR Code"
    return ""
