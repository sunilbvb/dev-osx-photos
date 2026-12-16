from __future__ import annotations

import base64
import importlib.util
import io
import json
import re
import tempfile
import urllib.error
import urllib.request
from pathlib import Path

from PIL import Image, ImageDraw

from backend.models import AiProvider, PhotoCluster, PhotoItem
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
