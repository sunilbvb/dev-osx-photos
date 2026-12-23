from __future__ import annotations

import hashlib
import io
from datetime import datetime

from PIL import Image

from backend.models import PhotoCluster, PhotoItem
from backend.photos_adapter import get_thumbnail_jpeg


def build_similarity_clusters(
    items: list[PhotoItem],
    *,
    source_mode: str,
    time_window_sec: int = 180,
    distance_threshold: float = 0.32,
) -> list[PhotoCluster]:
    """Group visually similar photos captured near each other and pick one Winner per cluster."""
    photos = [i for i in items if i.media_type == "photo" and i.date_iso]
    if len(photos) < 2:
        return []

    parsed: list[tuple[float, PhotoItem]] = []
    for item in photos:
        ts = _parse_timestamp(item.date_iso)
        if ts is not None:
            parsed.append((ts, item))

    parsed.sort(key=lambda entry: entry[0])
    if len(parsed) < 2:
        return []

    # Group into contiguous temporal sessions first so comparisons stay O(n * window).
    sessions: list[list[PhotoItem]] = []
    current_session: list[PhotoItem] = [parsed[0][1]]
    prev_ts = parsed[0][0]
    for ts, item in parsed[1:]:
        if ts - prev_ts <= time_window_sec:
            current_session.append(item)
        else:
            if len(current_session) >= 2:
                sessions.append(current_session)
            current_session = [item]
        prev_ts = ts
    if len(current_session) >= 2:
        sessions.append(current_session)

    if not sessions:
        return []

    clusters: list[PhotoCluster] = []
    for session in sessions:
        signatures = {
            item.uuid: _compute_visual_signature(item, source_mode)
            for item in session
        }
        remaining = list(session)
        while remaining:
            anchor = remaining.pop(0)
            anchor_sig = signatures[anchor.uuid]
            group = [anchor]
            still_left: list[PhotoItem] = []

            for candidate in remaining:
                dist = _signature_distance(anchor_sig, signatures[candidate.uuid])
                if dist <= distance_threshold:
                    group.append(candidate)
                else:
                    still_left.append(candidate)
            remaining = still_left

            if len(group) >= 2:
                winner = _pick_winner(group)
                extras = [m for m in group if m.uuid != winner.uuid]
                recoverable = sum(e.size_bytes for e in extras)
                cid_src = ",".join(sorted(m.uuid for m in group))
                cid = hashlib.sha1(cid_src.encode()).hexdigest()[:12]
                title = _cluster_title(group)
                clusters.append(
                    PhotoCluster(
                        cluster_id=f"CL-{cid}",
                        title=title,
                        captured_at=winner.date_iso,
                        winner_uuid=winner.uuid,
                        extra_uuids=[e.uuid for e in extras],
                        recoverable_bytes=recoverable,
                        items=sorted(group, key=lambda m: (m.uuid != winner.uuid, -(m.scores.overall or 0.0))),
                    )
                )

    clusters.sort(key=lambda c: c.recoverable_bytes, reverse=True)
    return clusters


def build_duplicate_video_clusters(
    items: list[PhotoItem],
    *,
    size_tolerance_ratio: float = 0.06,
) -> list[PhotoCluster]:
    """Detect probable duplicate videos (e.g. forwarded WhatsApp clips / screen recordings).

    Groups videos with matching duration/size similarity and picks the highest-quality copy.
    """
    videos = [i for i in items if i.media_type == "video" and i.size_bytes > 0]
    if len(videos) < 2:
        return []

    videos.sort(key=lambda v: v.size_bytes, reverse=True)
    visited: set[str] = set()
    clusters: list[PhotoCluster] = []

    for anchor in videos:
        if anchor.uuid in visited:
            continue
        group = [anchor]
        visited.add(anchor.uuid)
        for cand in videos:
            if cand.uuid in visited:
                continue
            ratio = abs(cand.size_bytes - anchor.size_bytes) / max(1, anchor.size_bytes)
            same_stem = _stem_similarity(anchor.filename, cand.filename)
            if ratio <= size_tolerance_ratio and (same_stem or ratio <= 0.015):
                group.append(cand)
                visited.add(cand.uuid)
        if len(group) >= 2:
            winner = _pick_winner(group)
            extras = [m for m in group if m.uuid != winner.uuid]
            cid = hashlib.sha1(",".join(sorted(m.uuid for m in group)).encode()).hexdigest()[:12]
            clusters.append(
                PhotoCluster(
                    cluster_id=f"VID-{cid}",
                    title=f"Duplicate Video ({len(group)} copies)",
                    captured_at=winner.date_iso,
                    winner_uuid=winner.uuid,
                    extra_uuids=[e.uuid for e in extras],
                    recoverable_bytes=sum(e.size_bytes for e in extras),
                    items=sorted(group, key=lambda m: (m.uuid != winner.uuid, -(m.scores.overall or 0.0))),
                )
            )

    clusters.sort(key=lambda c: c.recoverable_bytes, reverse=True)
    return clusters


def _stem_similarity(a: str, b: str) -> bool:
    sa = a.lower().rsplit(".", 1)[0].replace("_copy", "").replace(" copy", "").strip()
    sb = b.lower().rsplit(".", 1)[0].replace("_copy", "").replace(" copy", "").strip()
    return sa == sb or sa[:8] == sb[:8]


def _parse_timestamp(date_iso: str) -> float | None:
    try:
        return datetime.fromisoformat(date_iso.replace("Z", "+00:00")).timestamp()
    except ValueError:
        return None


def _compute_visual_signature(item: PhotoItem, source_mode: str) -> tuple[str, object]:
    """Compute Apple Vision feature print when available, else normalized 64-bit dHash."""
    jpeg_bytes = get_thumbnail_jpeg(item, source_mode)
    if source_mode != "demo" and not item.uuid.startswith("DEMO-"):
        fp = _vision_feature_print(jpeg_bytes)
        if fp is not None:
            return ("vision", fp)
    return ("dhash", _dhash_bits(jpeg_bytes))


def _vision_feature_print(jpeg_bytes: bytes) -> object | None:
    try:
        import Foundation
        import Vision

        ns_data = Foundation.NSData.dataWithBytes_length_(jpeg_bytes, len(jpeg_bytes))
        handler = Vision.VNImageRequestHandler.alloc().initWithData_options_(ns_data, None)
        request = Vision.VNGenerateImageFeaturePrintRequest.alloc().init()
        ok, _ = handler.performRequests_error_([request], None)
        if ok and request.results() and len(request.results()) > 0:
            return request.results()[0]
    except Exception:
        return None
    return None


def _dhash_bits(jpeg_bytes: bytes) -> int:
    with Image.open(io.BytesIO(jpeg_bytes)) as img:
        gray = img.convert("L").resize((9, 8), Image.Resampling.BILINEAR)
        pixels = list(gray.get_flattened_data())
    bits = 0
    for row in range(8):
        offset = row * 9
        for col in range(8):
            bits = (bits << 1) | (1 if pixels[offset + col] > pixels[offset + col + 1] else 0)
    return bits


def _signature_distance(sig_a: tuple[str, object], sig_b: tuple[str, object]) -> float:
    kind_a, val_a = sig_a
    kind_b, val_b = sig_b
    if kind_a == "vision" and kind_b == "vision":
        try:
            ok, dist, _ = val_a.computeDistance_toFeaturePrint_error_(val_b, None)  # type: ignore[attr-defined]
            if ok:
                # Apple Vision featureprint distances typically range 0.0..1.5 (~<0.45 is similar).
                return float(dist) / 1.5
        except Exception:
            pass
    if kind_a == "dhash" and kind_b == "dhash":
        xor_val = int(val_a) ^ int(val_b)  # type: ignore[arg-type]
        return xor_val.bit_count() / 64.0
    return 1.0


def _pick_winner(group: list[PhotoItem]) -> PhotoItem:
    return max(
        group,
        key=lambda item: (
            1 if item.is_favorite else 0,
            1 if item.persons else 0,
            item.scores.overall if item.scores.overall is not None else -1.0,
            item.scores.failure if item.scores.failure is not None else -1.0,
            item.size_bytes,
        ),
    )


def _cluster_title(group: list[PhotoItem]) -> str:
    albums = [a for m in group for a in m.albums]
    if albums:
        return f"{albums[0]} ({len(group)} similar)"
    labels = [lbl for m in group for lbl in m.labels if lbl.lower() not in {"outdoor", "indoor"}]
    if labels:
        return f"{labels[0]} Burst ({len(group)} shots)"
    return f"Similar Group ({len(group)} shots)"
