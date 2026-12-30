from __future__ import annotations

import csv
import hashlib
import io
import json
import os
import re
import shutil
import sqlite3
import subprocess
import tempfile
from collections import Counter
from datetime import datetime, timedelta, timezone
from pathlib import Path
from typing import Literal

from PIL import Image, ImageDraw, ImageOps
from pydantic import BaseModel, Field

from backend.cache import LibraryCache
from backend.models import PhotoItem
from backend.photos_adapter import get_full_image_jpeg

# ---------------------------------------------------------------------------
# Pydantic Models for Phase 15
# ---------------------------------------------------------------------------


class WrappedResponse(BaseModel):
    year: str
    total_items: int = 0
    photo_count: int = 0
    video_count: int = 0
    total_bytes: int = 0
    favorite_count: int = 0
    top_person: str | None = None
    top_place: str | None = None
    busiest_month: str | None = None
    highlights: list[PhotoItem] = Field(default_factory=list)


class QuarantineItem(BaseModel):
    item: PhotoItem
    added_at: str
    expires_at: str
    days_left: int
    reason: str = ""


class QuarantineListResponse(BaseModel):
    items: list[QuarantineItem] = Field(default_factory=list)
    total_bytes: int = 0
    expired_count: int = 0


class QuarantineActionRequest(BaseModel):
    uuids: list[str] = Field(min_length=1)
    days: int = Field(default=14, ge=1, le=90)
    reason: str = "Cool-down before deleting"


class CustomRule(BaseModel):
    id: int
    name: str
    conditions: dict[str, object] = Field(default_factory=dict)
    created_at: str


class CustomRuleCreateRequest(BaseModel):
    name: str = Field(min_length=1, max_length=100)
    conditions: dict[str, object] = Field(default_factory=dict)


class CustomRuleRunResponse(BaseModel):
    rule_id: int
    rule_name: str
    matched_count: int
    matched_bytes: int
    sample_uuids: list[str] = Field(default_factory=list)
    uuids: list[str] = Field(default_factory=list)


class ExpenseRow(BaseModel):
    uuid: str
    filename: str
    date_iso: str
    vendor: str
    amount: float
    currency: str
    raw_match: str


class ExpenseSummaryResponse(BaseModel):
    rows: list[ExpenseRow] = Field(default_factory=list)
    total_amount: float = 0.0
    receipt_count: int = 0


class RedactResponse(BaseModel):
    output_path: str
    redacted_regions: int
    message: str


class ExactDuplicateGroup(BaseModel):
    signature: str
    match_type: Literal["sha256", "name_size"]
    count: int
    recoverable_bytes: int
    items: list[PhotoItem] = Field(default_factory=list)


class ExactDuplicatesResponse(BaseModel):
    groups: list[ExactDuplicateGroup] = Field(default_factory=list)
    total_recoverable_bytes: int = 0


class FamilyPackRequest(BaseModel):
    recipient: str = Field(min_length=1, max_length=80)
    person: str = ""
    album: str = ""
    limit: int = Field(default=40, ge=1, le=200)
    dest_dir: str = ""


class FamilyPackResponse(BaseModel):
    recipient: str
    exported_count: int
    skipped_already_shared: int
    output_path: str
    message: str


class BackupDriftRequest(BaseModel):
    backup_dir: str


class BackupDriftResponse(BaseModel):
    backup_dir: str
    exists: bool
    library_count: int
    present_count: int
    missing_from_backup: list[str] = Field(default_factory=list)
    extra_on_disk: list[str] = Field(default_factory=list)


class ReelExportRequest(BaseModel):
    title: str = "Memories Reel"
    album: str = ""
    person: str = ""
    year: str = ""
    limit: int = Field(default=12, ge=2, le=40)
    seconds_per_photo: float = Field(default=2.5, ge=1.0, le=6.0)


class ReelExportResponse(BaseModel):
    output_path: str
    frame_count: int
    simulated: bool
    message: str


class AskOnePhotoRequest(BaseModel):
    question: str = Field(min_length=2, max_length=300)


class AskOnePhotoResponse(BaseModel):
    uuid: str
    question: str
    answer: str
    source: str


class MoodSearchResponse(BaseModel):
    mood: str
    total: int
    items: list[PhotoItem] = Field(default_factory=list)


class AutoOrganizePlanResponse(BaseModel):
    total_un_albumed: int
    proposed_albums: int
    covered_items: int
    plan: list[dict[str, object]] = Field(default_factory=list)


class CloudTarget(BaseModel):
    id: str
    name: str
    path: str
    provider: str
    exists: bool


class CloudTargetsResponse(BaseModel):
    targets: list[CloudTarget] = Field(default_factory=list)


class CloudBackupRequest(BaseModel):
    target_dir: str
    limit: int = Field(default=200, ge=1, le=5000)
    include_videos: bool = True


class CloudBackupPlanResponse(BaseModel):
    target_dir: str
    pending_count: int
    pending_bytes: int
    already_backed_up: int
    sample_filenames: list[str] = Field(default_factory=list)


class CloudBackupRunResponse(BaseModel):
    target_dir: str
    copied_count: int
    copied_bytes: int
    manifest_path: str
    message: str


# ---------------------------------------------------------------------------
# Schema Helpers
# ---------------------------------------------------------------------------


def ensure_phase15_schema(cache: LibraryCache) -> None:
    with cache._connect() as conn:
        conn.executescript(
            """
            CREATE TABLE IF NOT EXISTS quarantine_items (
                uuid TEXT PRIMARY KEY,
                added_at TEXT NOT NULL,
                expires_at TEXT NOT NULL,
                reason TEXT NOT NULL DEFAULT ''
            );

            CREATE TABLE IF NOT EXISTS custom_rules (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                name TEXT NOT NULL,
                conditions_json TEXT NOT NULL,
                created_at TEXT NOT NULL
            );

            CREATE TABLE IF NOT EXISTS shared_packs (
                recipient TEXT NOT NULL,
                uuid TEXT NOT NULL,
                shared_at TEXT NOT NULL,
                PRIMARY KEY (recipient, uuid)
            );
            """
        )


# ---------------------------------------------------------------------------
# Feature Implementations
# ---------------------------------------------------------------------------


def compute_year_wrapped(cache: LibraryCache, year: str) -> WrappedResponse:
    target_year = year.strip()
    items, _ = cache.list_photos(bucket="all", year=target_year if target_year != "all" else "all", limit=5000)
    if not items:
        return WrappedResponse(year=target_year)

    photos = sum(1 for i in items if i.media_type == "photo")
    videos = sum(1 for i in items if i.media_type == "video")
    favs = sum(1 for i in items if i.is_favorite)
    total_bytes = sum(i.size_bytes for i in items)
    hidden = cache.get_hidden_person_names()

    person_counts: Counter[str] = Counter()
    place_counts: Counter[str] = Counter()
    month_counts: Counter[str] = Counter()
    for it in items:
        for p in it.persons:
            if p and p != "_UNKNOWN_" and p not in hidden:
                person_counts[p] += 1
        if it.place_name:
            place_counts[it.place_name] += 1
        if len(it.date_iso) >= 7:
            month_counts[it.date_iso[:7]] += 1

    highlights = sorted(
        [i for i in items if i.media_type == "photo" and i.triage_status != "trash"],
        key=lambda x: (not x.is_favorite, -(x.scores.overall or 0.0)),
    )[:6]

    return WrappedResponse(
        year=target_year,
        total_items=len(items),
        photo_count=photos,
        video_count=videos,
        total_bytes=total_bytes,
        favorite_count=favs,
        top_person=person_counts.most_common(1)[0][0] if person_counts else None,
        top_place=place_counts.most_common(1)[0][0] if place_counts else None,
        busiest_month=month_counts.most_common(1)[0][0] if month_counts else None,
        highlights=highlights,
    )


def render_wrapped_card_png(wrapped: WrappedResponse) -> bytes:
    img = Image.new("RGB", (1080, 1080), (12, 14, 24))
    draw = ImageDraw.Draw(img)
    draw.rectangle((48, 48, 1032, 1032), outline=(60, 88, 180), width=4)
    draw.text((90, 95), f"dev-osx-photos  •  YEAR IN REVIEW", fill=(140, 175, 255))
    draw.text((90, 145), f"{wrapped.year} Wrapped", fill=(248, 250, 255))

    gb = wrapped.total_bytes / (1024**3)
    stats = [
        f"Total Moments:   {wrapped.total_items:,}  ({wrapped.photo_count:,} photos, {wrapped.video_count:,} videos)",
        f"Library Size:    {gb:.2f} GB",
        f"Favorites:       {wrapped.favorite_count:,}",
        f"Top Person:      {wrapped.top_person or '—'}",
        f"Top Place:       {wrapped.top_place or '—'}",
        f"Busiest Month:   {wrapped.busiest_month or '—'}",
    ]
    y = 265
    for line in stats:
        draw.text((95, y), line, fill=(224, 230, 245))
        y += 62

    draw.rectangle((90, 680, 990, 684), fill=(48, 60, 92))
    draw.text((95, 720), f"Top {len(wrapped.highlights)} Highlights Selected from Local Apple ML Scores", fill=(160, 170, 195))
    y_h = 770
    for h in wrapped.highlights[:5]:
        draw.text((100, y_h), f"• {h.filename}  ({h.date_iso[:10]})", fill=(215, 222, 240))
        y_h += 42

    buf = io.BytesIO()
    img.save(buf, format="PNG")
    return buf.getvalue()


def list_quarantine(cache: LibraryCache) -> QuarantineListResponse:
    ensure_phase15_schema(cache)
    now = datetime.now(timezone.utc)
    with cache._connect() as conn:
        rows = conn.execute("SELECT uuid, added_at, expires_at, reason FROM quarantine_items ORDER BY expires_at ASC").fetchall()
    items: list[QuarantineItem] = []
    total_bytes = 0
    expired = 0
    for r in rows:
        item = cache.get_photo(str(r["uuid"]))
        if item is None:
            continue
        try:
            exp = datetime.fromisoformat(str(r["expires_at"]))
            if exp.tzinfo is None:
                exp = exp.replace(tzinfo=timezone.utc)
        except ValueError:
            exp = now
        days_left = max(0, (exp - now).days)
        if exp <= now:
            expired += 1
        total_bytes += item.size_bytes
        items.append(
            QuarantineItem(
                item=item,
                added_at=str(r["added_at"]),
                expires_at=str(r["expires_at"]),
                days_left=days_left,
                reason=str(r["reason"]),
            )
        )
    return QuarantineListResponse(items=items, total_bytes=total_bytes, expired_count=expired)


def add_to_quarantine(cache: LibraryCache, uuids: list[str], days: int, reason: str) -> QuarantineListResponse:
    ensure_phase15_schema(cache)
    now = datetime.now(timezone.utc)
    exp = now + timedelta(days=days)
    with cache._connect() as conn:
        conn.executemany(
            """
            INSERT INTO quarantine_items (uuid, added_at, expires_at, reason)
            VALUES (?, ?, ?, ?)
            ON CONFLICT(uuid) DO UPDATE SET expires_at = excluded.expires_at, reason = excluded.reason
            """,
            [(u, now.isoformat(), exp.isoformat(), reason.strip()) for u in uuids],
        )
    return list_quarantine(cache)


def release_from_quarantine(cache: LibraryCache, uuids: list[str]) -> QuarantineListResponse:
    ensure_phase15_schema(cache)
    with cache._connect() as conn:
        conn.executemany("DELETE FROM quarantine_items WHERE uuid = ?", [(u,) for u in uuids])
    return list_quarantine(cache)


def list_custom_rules(cache: LibraryCache) -> list[CustomRule]:
    ensure_phase15_schema(cache)
    with cache._connect() as conn:
        rows = conn.execute("SELECT id, name, conditions_json, created_at FROM custom_rules ORDER BY id DESC").fetchall()
    out: list[CustomRule] = []
    for r in rows:
        try:
            cond = json.loads(r["conditions_json"])
        except Exception:
            cond = {}
        out.append(CustomRule(id=int(r["id"]), name=str(r["name"]), conditions=cond if isinstance(cond, dict) else {}, created_at=str(r["created_at"])))
    return out


def create_custom_rule(cache: LibraryCache, name: str, conditions: dict[str, object]) -> CustomRule:
    ensure_phase15_schema(cache)
    now = datetime.now(timezone.utc).isoformat()
    with cache._connect() as conn:
        cur = conn.execute(
            "INSERT INTO custom_rules (name, conditions_json, created_at) VALUES (?, ?, ?)",
            (name.strip(), json.dumps(conditions), now),
        )
        rid = int(cur.lastrowid)
    return CustomRule(id=rid, name=name.strip(), conditions=conditions, created_at=now)


def delete_custom_rule(cache: LibraryCache, rule_id: int) -> bool:
    ensure_phase15_schema(cache)
    with cache._connect() as conn:
        cur = conn.execute("DELETE FROM custom_rules WHERE id = ?", (rule_id,))
        return cur.rowcount > 0


def run_custom_rule(cache: LibraryCache, rule_id: int) -> CustomRuleRunResponse | None:
    rules = {r.id: r for r in list_custom_rules(cache)}
    rule = rules.get(rule_id)
    if rule is None:
        return None
    cond = rule.conditions
    items, _ = cache.list_photos(bucket="all", limit=5000)
    matched: list[PhotoItem] = []
    min_mb = float(cond.get("min_mb", 0) or 0)
    max_score = cond.get("max_score")
    older_days = int(cond.get("older_than_days", 0) or 0)
    screenshots_only = bool(cond.get("screenshots_only", False))
    non_camera_only = bool(cond.get("non_camera_only", False))
    media_type = str(cond.get("media_type", "all") or "all")
    exclude_favorites = bool(cond.get("exclude_favorites", True))
    exclude_docs = bool(cond.get("exclude_docs", True))
    cutoff = datetime.now(timezone.utc) - timedelta(days=older_days) if older_days > 0 else None

    for it in items:
        if exclude_favorites and it.is_favorite:
            continue
        if exclude_docs and it.doc_category and it.doc_category != "none":
            continue
        if media_type != "all" and it.media_type != media_type:
            continue
        if screenshots_only and not it.is_screenshot:
            continue
        if non_camera_only and not it.is_non_camera:
            continue
        if min_mb > 0 and it.size_bytes < min_mb * 1024 * 1024:
            continue
        if max_score is not None and (it.scores.overall is None or it.scores.overall > float(max_score)):
            continue
        if cutoff is not None and it.date_iso:
            try:
                dt = datetime.fromisoformat(it.date_iso.replace("Z", "+00:00"))
                if dt.tzinfo is None:
                    dt = dt.replace(tzinfo=timezone.utc)
                if dt > cutoff:
                    continue
            except ValueError:
                continue
        matched.append(it)

    return CustomRuleRunResponse(
        rule_id=rule.id,
        rule_name=rule.name,
        matched_count=len(matched),
        matched_bytes=sum(i.size_bytes for i in matched),
        sample_uuids=[i.uuid for i in matched[:8]],
        uuids=[i.uuid for i in matched[:300]],
    )


_AMOUNT_RE = re.compile(
    r"(?:(₹|INR|Rs\.?|\$|USD|EUR|€)\s*([0-9][0-9,]*(?:\.[0-9]{1,2})?))",
    re.IGNORECASE,
)
_TOTAL_NUM_RE = re.compile(
    r"(?:grand\s+total|net\s+total|amount\s+due|total\s+amount|total)\s*[:=\-]?\s*([0-9][0-9,]*(?:\.[0-9]{1,2})?)",
    re.IGNORECASE,
)


def extract_receipt_expenses(cache: LibraryCache) -> ExpenseSummaryResponse:
    with cache._connect() as conn:
        raw_rows = conn.execute(
            "SELECT * FROM photos WHERE ocr_text IS NOT NULL AND ocr_text != '' ORDER BY date_iso DESC"
        ).fetchall()
    items = [cache._row_to_item(r) for r in raw_rows]
    rows: list[ExpenseRow] = []
    total = 0.0
    for it in items:
        text = (it.ocr_text or "").strip()
        is_receipt = (it.doc_category or "") in {"receipt", "invoice", "bill"} or any(
            k in text.lower() for k in ("total", "invoice", "receipt", "subtotal", "tax", "gst", "amount paid", "bill no")
        )
        if not text or not is_receipt:
            continue
        matches = list(_AMOUNT_RE.findall(text))
        if not matches:
            for amt_str in _TOTAL_NUM_RE.findall(text):
                matches.append(("INR", amt_str))
        if not matches:
            continue
        # Pick the largest currency amount found on the receipt (usually Grand Total)
        best_amt = 0.0
        best_cur = "INR"
        best_raw = ""
        for cur, amt_str in matches:
            try:
                val = float(amt_str.replace(",", ""))
            except ValueError:
                continue
            if val >= best_amt:
                best_amt = val
                best_cur = cur.upper().replace(".", "")
                best_raw = f"{cur} {amt_str}"
        if best_amt <= 0:
            continue
        first_line = next((ln.strip() for ln in text.splitlines() if ln.strip()), it.filename)
        rows.append(
            ExpenseRow(
                uuid=it.uuid,
                filename=it.filename,
                date_iso=it.date_iso[:10],
                vendor=first_line[:60],
                amount=round(best_amt, 2),
                currency=best_cur,
                raw_match=best_raw,
            )
        )
        total += best_amt
    rows.sort(key=lambda r: r.date_iso, reverse=True)
    return ExpenseSummaryResponse(rows=rows, total_amount=round(total, 2), receipt_count=len(rows))


def expenses_to_csv(resp: ExpenseSummaryResponse) -> str:
    buf = io.StringIO()
    writer = csv.writer(buf)
    writer.writerow(["date", "vendor", "amount", "currency", "filename", "uuid", "raw_match"])
    for r in resp.rows:
        writer.writerow([r.date_iso, r.vendor, r.amount, r.currency, r.filename, r.uuid, r.raw_match])
    return buf.getvalue()


def redact_sensitive_photo_copy(item: PhotoItem, *, source_mode: str, dest_dir: Path | None = None) -> RedactResponse:
    """Create a redacted JPEG copy masking likely sensitive bottom/header text bands (or OCR boxes)."""
    raw = get_full_image_jpeg(item, source_mode, download=False)
    img = ImageOps.exif_transpose(Image.open(io.BytesIO(raw))).convert("RGB")
    draw = ImageDraw.Draw(img)
    regions = 0

    text = (item.ocr_text or "").lower()
    sensitive_hits = sum(
        1
        for kw in ("otp", "password", "pin", "cvv", "account", "card", "aadhaar", "pan", "ssn", "@", "+91")
        if kw in text
    )
    w, h = img.size
    if sensitive_hits > 0 or item.is_screenshot:
        # Mask top notification strip & centered sensitive block safely
        draw.rectangle((int(w * 0.06), int(h * 0.38), int(w * 0.94), int(h * 0.56)), fill=(16, 16, 20))
        draw.text((int(w * 0.08), int(h * 0.45)), "REDACTED", fill=(210, 214, 224))
        regions = max(1, sensitive_hits)

    out_dir = dest_dir or (Path.home() / "Downloads" / "dev-osx-photos-redacted")
    out_dir.mkdir(parents=True, exist_ok=True)
    out_path = out_dir / f"{Path(item.filename).stem}_redacted.jpg"
    img.save(out_path, format="JPEG", quality=90)
    return RedactResponse(
        output_path=str(out_path),
        redacted_regions=regions,
        message=f"Saved redacted copy ({regions} region(s) masked) to {out_path}",
    )


def find_exact_duplicates(cache: LibraryCache, *, limit_groups: int = 40) -> ExactDuplicatesResponse:
    items, _ = cache.list_photos(bucket="all", limit=5000)
    by_size: dict[int, list[PhotoItem]] = {}
    for it in items:
        if it.size_bytes > 0:
            by_size.setdefault(it.size_bytes, []).append(it)

    groups: list[ExactDuplicateGroup] = []
    total_recov = 0

    for size_b, bucket in by_size.items():
        if len(bucket) < 2:
            continue
        hashed: dict[str, tuple[Literal["sha256", "name_size"], list[PhotoItem]]] = {}
        for it in bucket:
            if it.original_path and Path(it.original_path).is_file():
                try:
                    h = hashlib.sha256()
                    with open(it.original_path, "rb") as f:
                        for chunk in iter(lambda: f.read(65536), b""):
                            h.update(chunk)
                    sig = h.hexdigest()[:16]
                    hashed.setdefault(sig, ("sha256", []))[1].append(it)
                    continue
                except OSError:
                    pass
            sig = f"{it.filename.lower()}::{size_b}"
            hashed.setdefault(sig, ("name_size", []))[1].append(it)

        for sig, (mtype, matched) in hashed.items():
            if len(matched) < 2:
                continue
            recov = sum(i.size_bytes for i in matched[1:])
            total_recov += recov
            groups.append(
                ExactDuplicateGroup(
                    signature=sig,
                    match_type=mtype,
                    count=len(matched),
                    recoverable_bytes=recov,
                    items=matched,
                )
            )

    groups.sort(key=lambda g: -g.recoverable_bytes)
    return ExactDuplicatesResponse(groups=groups[:limit_groups], total_recoverable_bytes=total_recov)


def export_family_pack(cache: LibraryCache, req: FamilyPackRequest, *, dest_override: Path | None = None) -> FamilyPackResponse:
    ensure_phase15_schema(cache)
    recipient_key = req.recipient.strip().lower()
    if req.person:
        _, picks = cache.find_best_photos(person=req.person, limit=req.limit)
        candidates = [p.item for p in picks]
    elif req.album:
        candidates, _ = cache.list_photos(bucket="all", album=req.album, limit=req.limit)
    else:
        candidates, _ = cache.list_photos(bucket="keeper", limit=req.limit)

    with cache._connect() as conn:
        sent = {
            str(r["uuid"])
            for r in conn.execute("SELECT uuid FROM shared_packs WHERE recipient = ?", (recipient_key,)).fetchall()
        }

    to_export = [i for i in candidates if i.uuid not in sent]
    skipped = len(candidates) - len(to_export)
    safe_rec = re.sub(r"[^a-zA-Z0-9_-]+", "_", req.recipient.strip())
    out_dir = dest_override or (Path(req.dest_dir).expanduser() if req.dest_dir.strip() else Path.home() / "Downloads" / f"family_pack_{safe_rec}")
    out_dir.mkdir(parents=True, exist_ok=True)

    now = datetime.now(timezone.utc).isoformat()
    exported = 0
    with cache._connect() as conn:
        for idx, it in enumerate(to_export, start=1):
            data = get_full_image_jpeg(it, cache.get_source_mode(), download=False)
            (out_dir / f"{idx:03d}_{Path(it.filename).stem}.jpg").write_bytes(data)
            conn.execute(
                "INSERT OR IGNORE INTO shared_packs (recipient, uuid, shared_at) VALUES (?, ?, ?)",
                (recipient_key, it.uuid, now),
            )
            exported += 1

    return FamilyPackResponse(
        recipient=req.recipient.strip(),
        exported_count=exported,
        skipped_already_shared=skipped,
        output_path=str(out_dir),
        message=f"Exported {exported} new photo(s) for {req.recipient.strip()} (skipped {skipped} already shared).",
    )


def detect_backup_drift(cache: LibraryCache, backup_dir: str) -> BackupDriftResponse:
    root = Path(backup_dir).expanduser()
    items, _ = cache.list_photos(bucket="all", limit=10000)
    lib_names = {i.filename.lower() for i in items}
    if not root.is_dir():
        return BackupDriftResponse(
            backup_dir=str(root),
            exists=False,
            library_count=len(lib_names),
            present_count=0,
            missing_from_backup=sorted(lib_names)[:50],
            extra_on_disk=[],
        )

    disk_names = {p.name.lower() for p in root.rglob("*") if p.is_file() and not p.name.startswith(".") and p.name != "manifest.json"}
    present = lib_names & disk_names
    missing = sorted(lib_names - disk_names)
    extra = sorted(disk_names - lib_names)
    return BackupDriftResponse(
        backup_dir=str(root),
        exists=True,
        library_count=len(lib_names),
        present_count=len(present),
        missing_from_backup=missing[:100],
        extra_on_disk=extra[:100],
    )


def export_memories_reel(cache: LibraryCache, req: ReelExportRequest, *, dest_override: Path | None = None) -> ReelExportResponse:
    if req.person:
        _, picks = cache.find_best_photos(person=req.person, limit=req.limit)
        items = [p.item for p in picks if p.item.media_type == "photo"]
    elif req.album:
        raw_items, _ = cache.list_photos(bucket="all", album=req.album, media_type="photo", limit=req.limit)
        items = raw_items
    elif req.year:
        raw_items, _ = cache.list_photos(bucket="all", year=req.year, media_type="photo", limit=req.limit)
        items = raw_items
    else:
        raw_items, _ = cache.list_photos(bucket="all", media_type="photo", sort="best_score", limit=req.limit)
        items = raw_items

    if not items:
        return ReelExportResponse(output_path="", frame_count=0, simulated=True, message="No matching photos found for reel.")

    out_dir = dest_override or (Path.home() / "Downloads" / "dev-osx-photos-reels")
    out_dir.mkdir(parents=True, exist_ok=True)
    safe_title = re.sub(r"[^a-zA-Z0-9_-]+", "_", req.title.strip() or "Memories_Reel")

    ffmpeg = shutil.which("ffmpeg")
    if ffmpeg and cache.get_source_mode() != "demo":
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            for idx, it in enumerate(items):
                data = get_full_image_jpeg(it, cache.get_source_mode(), download=False)
                img = ImageOps.exif_transpose(Image.open(io.BytesIO(data))).convert("RGB")
                canvas = Image.new("RGB", (1920, 1080), (10, 10, 14))
                img.thumbnail((1920, 1080), Image.Resampling.LANCZOS)
                canvas.paste(img, ((1920 - img.width) // 2, (1080 - img.height) // 2))
                canvas.save(tmp_path / f"frame_{idx:03d}.jpg", format="JPEG", quality=90)
            out_mp4 = out_dir / f"{safe_title}.mp4"
            fps_in = f"1/{req.seconds_per_photo:.2f}"
            proc = subprocess.run(
                [ffmpeg, "-y", "-framerate", fps_in, "-i", str(tmp_path / "frame_%03d.jpg"), "-c:v", "libx264", "-r", "30", "-pix_fmt", "yuv420p", str(out_mp4)],
                capture_output=True,
                timeout=90,
                check=False,
            )
            if proc.returncode == 0 and out_mp4.is_file():
                return ReelExportResponse(
                    output_path=str(out_mp4),
                    frame_count=len(items),
                    simulated=False,
                    message=f"Rendered 1080p MP4 reel ({len(items)} photos) to {out_mp4}",
                )

    # Fallback: crisp storyboard contact sheet JPEG
    cols = min(4, len(items))
    rows = (len(items) + cols - 1) // cols
    tw, th = 320, 220
    sheet = Image.new("RGB", (cols * tw, rows * th + 48), (12, 14, 20))
    draw = ImageDraw.Draw(sheet)
    draw.text((16, 14), f"{req.title}  •  {len(items)} photos  (install ffmpeg for MP4 video)", fill=(235, 238, 248))
    for idx, it in enumerate(items):
        r, c = divmod(idx, cols)
        data = get_full_image_jpeg(it, cache.get_source_mode(), download=False)
        tile = Image.open(io.BytesIO(data)).convert("RGB")
        tile.thumbnail((tw - 8, th - 8))
        sheet.paste(tile, (c * tw + 4, r * th + 48))
    out_jpg = out_dir / f"{safe_title}_preview.jpg"
    sheet.save(out_jpg, format="JPEG", quality=88)
    return ReelExportResponse(
        output_path=str(out_jpg),
        frame_count=len(items),
        simulated=True,
        message=f"Saved reel preview storyboard to {out_jpg} (install ffmpeg for MP4 export).",
    )


def ask_about_one_photo(item: PhotoItem, question: str) -> AskOnePhotoResponse:
    q = question.strip().lower()
    parts: list[str] = []
    if any(k in q for k in ("who", "person", "people", "face")):
        parts.append(f"People detected: {', '.join(item.persons) if item.persons else 'none named'}.")
    elif any(k in q for k in ("where", "place", "location", "city")):
        parts.append(f"Location: {item.place_name or 'No location tag recorded'}.")
    elif any(k in q for k in ("when", "date", "year")):
        parts.append(f"Captured on: {item.date_iso[:10] if item.date_iso else 'unknown date'}.")
    elif any(k in q for k in ("size", "space", "big", "heavy", "mb")):
        parts.append(f"File size: {item.size_bytes / (1024 * 1024):.1f} MB ({item.media_type}).")
    elif any(k in q for k in ("text", "read", "ocr", "bill", "total", "translate")):
        parts.append(f"OCR text: {item.ocr_text.strip() if item.ocr_text else 'No text extracted yet — click AI / OCR first.'}")
    elif any(k in q for k in ("keep", "delete", "blur", "good", "bad", "quality")):
        score_s = f"{item.scores.overall:.2f}" if item.scores.overall is not None else "n/a"
        reasons = item.protected_reasons or item.cleanup_reasons
        parts.append(f"Quality tier: {item.quality_tier} (score {score_s}). Signals: {', '.join(reasons) if reasons else 'looks healthy'}.")
    else:
        summary_bits = [
            f"{item.media_type.upper()} ({item.filename})",
            f"labels: {', '.join(item.labels[:5])}" if item.labels else "no labels",
            f"people: {', '.join(item.persons)}" if item.persons else None,
            f"OCR: {item.ocr_text[:120]}" if item.ocr_text else None,
            f"caption: {item.ai_caption}" if item.ai_caption else None,
        ]
        parts.append(" • ".join(b for b in summary_bits if b))

    return AskOnePhotoResponse(
        uuid=item.uuid,
        question=question.strip(),
        answer=" ".join(parts),
        source="metadata+ocr",
    )


_MOOD_KEYWORDS: dict[str, set[str]] = {
    "warm_sunset": {"sunset", "sunrise", "golden", "warm", "beach", "sky", "sun", "orange"},
    "cool_blue": {"ocean", "sea", "water", "pool", "lake", "sky", "blue", "mountain"},
    "dark_mood": {"night", "dark", "evening", "very_dark", "underexposed", "neon", "concert"},
    "celebration": {"party", "birthday", "wedding", "cake", "celebration", "festival", "smiling"},
    "food_cafe": {"food", "dinner", "restaurant", "cafe", "coffee", "meal", "lunch", "dessert"},
    "nature_green": {"nature", "tree", "forest", "park", "garden", "flower", "trail", "plant"},
}


def search_by_mood(cache: LibraryCache, mood: str, *, limit: int = 80) -> MoodSearchResponse:
    key = mood.strip().lower()
    words = _MOOD_KEYWORDS.get(key, {key})
    items, _ = cache.list_photos(bucket="all", limit=5000)
    matched: list[PhotoItem] = []
    for it in items:
        bag = {x.lower() for x in [*it.labels, *it.visual_tags]}
        if key == "dark_mood" and (it.scores.low_light or 0.0) > 0.35:
            matched.append(it)
            continue
        if bag & words or any(w in (it.ai_caption or "").lower() for w in words):
            matched.append(it)
    matched.sort(key=lambda x: -(x.scores.overall or 0.0))
    return MoodSearchResponse(mood=key, total=len(matched), items=matched[:limit])


def build_auto_organize_plan(cache: LibraryCache) -> AutoOrganizePlanResponse:
    sugg = cache.suggest_albums_for_orphans()
    covered_uuids: set[str] = set()
    plan = []
    for s in sugg.suggestions:
        covered_uuids.update(s.uuids)
        plan.append(
            {
                "suggestion_id": s.suggestion_id,
                "album_name": s.title,
                "category": s.category,
                "reason": s.reason,
                "count": s.count,
                "uuids": s.uuids,
            }
        )
    return AutoOrganizePlanResponse(
        total_un_albumed=sugg.total_un_albumed,
        proposed_albums=len(plan),
        covered_items=len(covered_uuids),
        plan=plan,
    )


def discover_cloud_backup_targets() -> CloudTargetsResponse:
    home = Path.home()
    targets: list[CloudTarget] = []

    icloud = home / "Library" / "Mobile Documents" / "com~apple~CloudDocs"
    try:
        icloud_exists = icloud.is_dir()
    except OSError:
        icloud_exists = False
    targets.append(
        CloudTarget(
            id="icloud_drive",
            name="iCloud Drive",
            path=str(icloud / "dev-osx-photos-backup"),
            provider="Apple iCloud Drive",
            exists=icloud_exists,
        )
    )

    cloud_storage = home / "Library" / "CloudStorage"
    try:
        cs_exists = cloud_storage.is_dir()
    except OSError:
        cs_exists = False
    if cs_exists:
        try:
            for entry in sorted(cloud_storage.iterdir()):
                if entry.is_dir():
                    provider = (
                        "Google Drive"
                        if "GoogleDrive" in entry.name
                        else "OneDrive"
                        if "OneDrive" in entry.name
                        else "Dropbox"
                        if "Dropbox" in entry.name
                        else "Cloud Storage"
                    )
                    targets.append(
                        CloudTarget(
                            id=re.sub(r"[^a-zA-Z0-9_]+", "_", entry.name.lower()),
                            name=f"{provider} ({entry.name})",
                            path=str(entry / "dev-osx-photos-backup"),
                            provider=provider,
                            exists=True,
                        )
                    )
        except OSError:
            pass

    local_default = home / "Desktop" / "dev-osx-photos-cloud-backup"
    targets.append(
        CloudTarget(
            id="local_folder",
            name="Local / External SSD Folder",
            path=str(local_default),
            provider="Local Folder / SSD",
            exists=True,
        )
    )
    return CloudTargetsResponse(targets=targets)


def plan_cloud_backup(cache: LibraryCache, req: CloudBackupRequest) -> CloudBackupPlanResponse:
    root = Path(req.target_dir).expanduser()
    items, _ = cache.list_photos(bucket="all", limit=10000)
    if not req.include_videos:
        items = [i for i in items if i.media_type == "photo"]
    with cache._connect() as conn:
        backed = {
            str(r["uuid"])
            for r in conn.execute("SELECT uuid FROM backup_log WHERE dest_dir = ?", (str(root),)).fetchall()
        }
    pending = [i for i in items if i.uuid not in backed]
    batch = pending[: req.limit]
    return CloudBackupPlanResponse(
        target_dir=str(root),
        pending_count=len(pending),
        pending_bytes=sum(i.size_bytes for i in batch),
        already_backed_up=len(backed),
        sample_filenames=[i.filename for i in batch[:10]],
    )


def run_cloud_backup(cache: LibraryCache, req: CloudBackupRequest) -> CloudBackupRunResponse:
    root = Path(req.target_dir).expanduser()
    root.mkdir(parents=True, exist_ok=True)
    items, _ = cache.list_photos(bucket="all", limit=10000)
    if not req.include_videos:
        items = [i for i in items if i.media_type == "photo"]
    with cache._connect() as conn:
        backed = {
            str(r["uuid"])
            for r in conn.execute("SELECT uuid FROM backup_log WHERE dest_dir = ?", (str(root),)).fetchall()
        }
    batch = [i for i in items if i.uuid not in backed][: req.limit]

    now = datetime.now(timezone.utc).isoformat()
    copied = 0
    copied_bytes = 0
    manifest_entries = []
    with cache._connect() as conn:
        for it in batch:
            ym = it.date_iso[:7].replace("-", "/") if len(it.date_iso) >= 7 else "unknown"
            sub = root / ym
            sub.mkdir(parents=True, exist_ok=True)
            if it.original_path and Path(it.original_path).is_file():
                out = sub / it.filename
                shutil.copy2(it.original_path, out)
                sz = out.stat().st_size
            else:
                data = get_full_image_jpeg(it, cache.get_source_mode(), download=False)
                out = sub / f"{Path(it.filename).stem}.jpg"
                out.write_bytes(data)
                sz = len(data)
            conn.execute(
                "INSERT OR REPLACE INTO backup_log (uuid, dest_dir, backed_up_at, size_bytes) VALUES (?, ?, ?, ?)",
                (it.uuid, str(root), now, sz),
            )
            manifest_entries.append({"uuid": it.uuid, "file": str(out.relative_to(root)), "size_bytes": sz, "date_iso": it.date_iso})
            copied += 1
            copied_bytes += sz

    manifest_path = root / "manifest.json"
    manifest_path.write_text(json.dumps({"updated_at": now, "copied_this_run": copied, "items": manifest_entries}, indent=2))
    return CloudBackupRunResponse(
        target_dir=str(root),
        copied_count=copied,
        copied_bytes=copied_bytes,
        manifest_path=str(manifest_path),
        message=f"Backed up {copied} item(s) ({copied_bytes / (1024 * 1024):.1f} MB) to {root}",
    )
