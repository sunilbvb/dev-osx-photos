from __future__ import annotations

import math
from collections import Counter
from datetime import datetime

from backend.models import PhotoItem, TripSummary


def _parse_dt(date_iso: str) -> datetime | None:
    try:
        clean = date_iso.replace("Z", "+00:00")
        dt = datetime.fromisoformat(clean)
        return dt.replace(tzinfo=None)
    except ValueError:
        return None


def _haversine_km(lat1: float, lon1: float, lat2: float, lon2: float) -> float:
    r = 6371.0
    p1 = math.radians(lat1)
    p2 = math.radians(lat2)
    dp = math.radians(lat2 - lat1)
    dl = math.radians(lon2 - lon1)
    a = math.sin(dp / 2) ** 2 + math.cos(p1) * math.cos(p2) * math.sin(dl / 2) ** 2
    return 2 * r * math.atan2(math.sqrt(a), math.sqrt(max(0.0, 1.0 - a)))


def _same_trip(prev: PhotoItem, curr: PhotoItem, gap_days: float, distance_km: float) -> bool:
    prev_dt = _parse_dt(prev.date_iso)
    curr_dt = _parse_dt(curr.date_iso)
    if prev_dt is None or curr_dt is None:
        return prev.date_iso[:10] == curr.date_iso[:10]

    delta_hours = abs((curr_dt - prev_dt).total_seconds()) / 3600.0
    if delta_hours > gap_days * 24.0:
        return False

    if (
        prev.latitude is not None
        and prev.longitude is not None
        and curr.latitude is not None
        and curr.longitude is not None
    ):
        dist = _haversine_km(prev.latitude, prev.longitude, curr.latitude, curr.longitude)
        if dist > distance_km and delta_hours > 12.0:
            return False

    if prev.place_name and curr.place_name and prev.place_name != curr.place_name:
        if delta_hours > 24.0:
            return False

    return True


def _build_trip_summary(idx: int, group: list[PhotoItem]) -> TripSummary:
    places = [item.place_name for item in group if item.place_name]
    dominant_place = Counter(places).most_common(1)[0][0] if places else None

    start_date = group[0].date_iso[:10]
    end_date = group[-1].date_iso[:10]
    dt = _parse_dt(group[0].date_iso)
    month_label = dt.strftime("%b %Y") if dt else start_date[:7]

    if dominant_place:
        city = dominant_place.split(",")[0].strip()
        title = f"{city} · {month_label}"
    else:
        title = f"Event · {start_date}"

    total_bytes = sum(i.size_bytes for i in group)
    recoverable_bytes = sum(
        i.size_bytes
        for i in group
        if i.quality_bucket != "keeper" and i.triage_status not in ("keep", "protect")
    )

    return TripSummary(
        trip_id=f"trip-{idx}-{start_date}",
        title=title,
        place_name=dominant_place,
        start_date=start_date,
        end_date=end_date,
        total_count=len(group),
        total_bytes=total_bytes,
        recoverable_bytes=recoverable_bytes,
        worst_count=sum(1 for i in group if i.quality_tier == "worst"),
        bad_count=sum(1 for i in group if i.quality_tier == "bad"),
        best_count=sum(1 for i in group if i.quality_tier == "best"),
    )


def build_trips(
    items: list[PhotoItem],
    *,
    gap_days: float = 2.0,
    distance_km: float = 40.0,
) -> list[TripSummary]:
    """Group library items into trips/events by time continuity and GPS/place shifts."""
    if not items:
        return []

    ordered = sorted(items, key=lambda i: i.date_iso)
    min_cluster_size = 3 if len(ordered) > 100 else 2

    groups: list[list[PhotoItem]] = [[ordered[0]]]
    for item in ordered[1:]:
        if _same_trip(groups[-1][-1], item, gap_days=gap_days, distance_km=distance_km):
            groups[-1].append(item)
        else:
            groups.append([item])

    summaries: list[TripSummary] = []
    for idx, group in enumerate(groups):
        has_named_place = any(i.place_name for i in group)
        if len(group) >= min_cluster_size or (has_named_place and len(group) >= 2):
            summaries.append(_build_trip_summary(idx, group))

    summaries.sort(key=lambda t: (t.recoverable_bytes, t.start_date), reverse=True)
    return summaries[:40]
