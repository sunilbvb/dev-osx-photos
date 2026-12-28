from __future__ import annotations

import json
import re
from datetime import datetime, timedelta, timezone
from typing import Literal

from pydantic import BaseModel, Field

from backend.cache import LibraryCache
from backend.models import PhotoItem
from backend.photos_adapter import ensure_photokit_authorized


class ShrinkHistoryEntry(BaseModel):
    id: int
    original_uuid: str
    new_uuid: str | None = None
    filename: str
    operation: str
    original_bytes: int
    new_bytes: int
    saved_bytes: int
    savings_percent: float
    date_preserved: bool
    gps_preserved: bool
    albums_restored: list[str] = Field(default_factory=list)
    simulated: bool = False
    created_at: str


class ShrinkHistoryResponse(BaseModel):
    count: int
    total_original_bytes: int
    total_saved_bytes: int
    entries: list[ShrinkHistoryEntry] = Field(default_factory=list)


class SetAssetDateRequest(BaseModel):
    date_iso: str | None = None
    source_uuid: str | None = None
    copy_gps: bool = True
    copy_albums: bool = True


class SetAssetDateResponse(BaseModel):
    uuid: str
    applied_date_iso: str
    gps_copied: bool = False
    albums_copied: list[str] = Field(default_factory=list)
    simulated: bool = False
    message: str


class DateRescueCandidate(BaseModel):
    uuid: str
    filename: str
    media_type: Literal["photo", "video"]
    current_date_iso: str
    suggested_date_iso: str
    drift_days: float
    source: str
    reason: str


class DateRescueListResponse(BaseModel):
    count: int
    items: list[DateRescueCandidate] = Field(default_factory=list)


class BatchDateFixItem(BaseModel):
    uuid: str
    suggested_date_iso: str


class BatchDateFixRequest(BaseModel):
    items: list[BatchDateFixItem]


class BatchDateFixResponse(BaseModel):
    updated_count: int
    failed_count: int
    simulated: bool
    errors: list[str] = Field(default_factory=list)
    message: str


class TimezoneDriftCandidate(BaseModel):
    uuid: str
    filename: str
    media_type: Literal["photo", "video"]
    stored_date_iso: str
    filename_time_iso: str
    suggested_offset_hours: float
    reason: str


class TimezoneDriftResponse(BaseModel):
    count: int
    items: list[TimezoneDriftCandidate] = Field(default_factory=list)


class ShiftTimezoneRequest(BaseModel):
    uuids: list[str]
    offset_hours: float = Field(ge=-14.0, le=14.0)


def ensure_phase18_schema(cache: LibraryCache) -> None:
    with cache._connect() as conn:
        conn.executescript(
            """
            CREATE TABLE IF NOT EXISTS shrink_history (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                original_uuid TEXT NOT NULL,
                new_uuid TEXT,
                filename TEXT NOT NULL,
                operation TEXT NOT NULL,
                original_bytes INTEGER NOT NULL,
                new_bytes INTEGER NOT NULL,
                saved_bytes INTEGER NOT NULL,
                savings_percent REAL NOT NULL,
                date_preserved INTEGER NOT NULL DEFAULT 1,
                gps_preserved INTEGER NOT NULL DEFAULT 0,
                albums_json TEXT NOT NULL DEFAULT '[]',
                simulated INTEGER NOT NULL DEFAULT 0,
                created_at TEXT NOT NULL
            );
            CREATE INDEX IF NOT EXISTS idx_shrink_history_created ON shrink_history(created_at DESC);
            """
        )


def record_shrink_history(
    cache: LibraryCache,
    *,
    original_uuid: str,
    new_uuid: str | None,
    filename: str,
    operation: str,
    original_bytes: int,
    new_bytes: int,
    date_preserved: bool,
    gps_preserved: bool,
    albums_restored: list[str],
    simulated: bool = False,
) -> None:
    ensure_phase18_schema(cache)
    saved = max(0, original_bytes - new_bytes)
    pct = round((saved / original_bytes) * 100.0, 1) if original_bytes > 0 else 0.0
    now = datetime.now(timezone.utc).isoformat()
    with cache._connect() as conn:
        conn.execute(
            """
            INSERT INTO shrink_history (
                original_uuid, new_uuid, filename, operation,
                original_bytes, new_bytes, saved_bytes, savings_percent,
                date_preserved, gps_preserved, albums_json, simulated, created_at
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            """,
            (
                original_uuid,
                new_uuid,
                filename,
                operation,
                int(original_bytes),
                int(new_bytes),
                int(saved),
                float(pct),
                1 if date_preserved else 0,
                1 if gps_preserved else 0,
                json.dumps(albums_restored),
                1 if simulated else 0,
                now,
            ),
        )


def get_shrink_history(cache: LibraryCache, *, limit: int = 50) -> ShrinkHistoryResponse:
    ensure_phase18_schema(cache)
    with cache._connect() as conn:
        rows = conn.execute(
            "SELECT * FROM shrink_history ORDER BY id DESC LIMIT ?",
            (limit,),
        ).fetchall()
        totals = conn.execute(
            "SELECT COUNT(*) AS cnt, COALESCE(SUM(original_bytes), 0) AS orig, COALESCE(SUM(saved_bytes), 0) AS saved FROM shrink_history"
        ).fetchone()
    entries = [
        ShrinkHistoryEntry(
            id=int(r["id"]),
            original_uuid=r["original_uuid"],
            new_uuid=r["new_uuid"],
            filename=r["filename"],
            operation=r["operation"],
            original_bytes=int(r["original_bytes"]),
            new_bytes=int(r["new_bytes"]),
            saved_bytes=int(r["saved_bytes"]),
            savings_percent=float(r["savings_percent"]),
            date_preserved=bool(r["date_preserved"]),
            gps_preserved=bool(r["gps_preserved"]),
            albums_restored=json.loads(r["albums_json"] or "[]"),
            simulated=bool(r["simulated"]),
            created_at=r["created_at"],
        )
        for r in rows
    ]
    return ShrinkHistoryResponse(
        count=int(totals["cnt"]),
        total_original_bytes=int(totals["orig"]),
        total_saved_bytes=int(totals["saved"]),
        entries=entries,
    )


def copy_note_to_new_uuid(cache: LibraryCache, old_uuid: str, new_uuid: str | None) -> None:
    if not new_uuid:
        return
    try:
        item = cache.get_photo(old_uuid)
        if item is not None and item.user_note.strip():
            cache.set_photo_note(new_uuid, item.user_note.strip())
    except Exception:
        pass


# ---------------------------------------------------------------------------
# Filename Date & Timezone Parsers
# ---------------------------------------------------------------------------

_WA_RE = re.compile(r"(?:IMG|VID|PTT|DOC)-(\d{4})(\d{2})(\d{2})-WA\d+", re.IGNORECASE)
_DT_RE = re.compile(r"(?<!\d)(20\d{2})[-_]?(\d{2})[-_]?(\d{2})[-_ ](\d{2})[-_.]?(\d{2})[-_.]?(\d{2})(?!\d)")
_D_RE = re.compile(r"(?<!\d)(20\d{2})[-_](\d{2})[-_](\d{2})(?!\d)")


def _safe_dt(y: int, m: int, d: int, hh: int = 12, mm: int = 0, ss: int = 0) -> datetime | None:
    if not (2000 <= y <= 2035 and 1 <= m <= 12 and 1 <= d <= 31 and 0 <= hh <= 23 and 0 <= mm <= 59 and 0 <= ss <= 59):
        return None
    try:
        return datetime(y, m, d, hh, mm, ss, tzinfo=timezone.utc)
    except ValueError:
        return None


def _parse_iso(raw: str) -> datetime | None:
    if not raw:
        return None
    try:
        dt = datetime.fromisoformat(raw.replace("Z", "+00:00"))
        if dt.tzinfo is None:
            dt = dt.replace(tzinfo=timezone.utc)
        return dt
    except Exception:
        return None


def parse_filename_date(filename: str) -> tuple[datetime | None, str, bool]:
    """Return (parsed_dt, source_label, has_explicit_time)."""
    m = _WA_RE.search(filename)
    if m:
        dt = _safe_dt(int(m.group(1)), int(m.group(2)), int(m.group(3)), 12, 0, 0)
        if dt is not None:
            return dt, "WhatsApp filename", False
    m2 = _DT_RE.search(filename)
    if m2:
        dt = _safe_dt(
            int(m2.group(1)),
            int(m2.group(2)),
            int(m2.group(3)),
            int(m2.group(4)),
            int(m2.group(5)),
            int(m2.group(6)),
        )
        if dt is not None:
            return dt, "Filename timestamp", True
    m3 = _D_RE.search(filename)
    if m3:
        dt = _safe_dt(int(m3.group(1)), int(m3.group(2)), int(m3.group(3)), 12, 0, 0)
        if dt is not None:
            return dt, "Filename date", False
    return None, "", False


def find_whatsapp_date_candidates(cache: LibraryCache, *, limit: int = 50) -> DateRescueListResponse:
    items, _ = cache.list_photos(bucket="all", sort="newest", limit=1500)
    found: list[DateRescueCandidate] = []
    for it in items:
        parsed, src_label, has_time = parse_filename_date(it.filename)
        if parsed is None:
            continue
        cur = _parse_iso(it.date_iso)
        if cur is None:
            continue
        drift_days = abs((cur - parsed).total_seconds()) / 86400.0
        if drift_days >= 1.5:
            suggested = parsed if has_time else parsed.replace(hour=cur.hour, minute=cur.minute, second=cur.second)
            found.append(
                DateRescueCandidate(
                    uuid=it.uuid,
                    filename=it.filename,
                    media_type=it.media_type,
                    current_date_iso=it.date_iso,
                    suggested_date_iso=suggested.isoformat(),
                    drift_days=round(drift_days, 1),
                    source=src_label,
                    reason=f"Stored date is {drift_days:.0f} days off from {src_label.lower()} ({parsed.strftime('%Y-%m-%d')}).",
                )
            )
            if len(found) >= limit:
                break
    return DateRescueListResponse(count=len(found), items=found)


def detect_timezone_drift(cache: LibraryCache, *, limit: int = 50) -> TimezoneDriftResponse:
    items, _ = cache.list_photos(bucket="all", sort="newest", limit=1500)
    found: list[TimezoneDriftCandidate] = []
    for it in items:
        parsed, _, has_time = parse_filename_date(it.filename)
        if parsed is None or not has_time:
            continue
        cur = _parse_iso(it.date_iso)
        if cur is None:
            continue
        # Compare clock-time difference ignoring timezone tag when same calendar day (+/- 1 day)
        stored_naive = cur.astimezone().replace(tzinfo=None)
        file_naive = parsed.replace(tzinfo=None)
        diff_hours = (file_naive - stored_naive).total_seconds() / 3600.0
        if 1.0 <= abs(diff_hours) <= 13.5:
            rounded = round(diff_hours * 2) / 2.0  # snap to nearest 30m (handles IST +5.5!)
            found.append(
                TimezoneDriftCandidate(
                    uuid=it.uuid,
                    filename=it.filename,
                    media_type=it.media_type,
                    stored_date_iso=it.date_iso,
                    filename_time_iso=file_naive.isoformat(),
                    suggested_offset_hours=rounded,
                    reason=f"Clock differs by {diff_hours:+.1f}h from filename timestamp ({file_naive.strftime('%H:%M')}).",
                )
            )
            if len(found) >= limit:
                break
    return TimezoneDriftResponse(count=len(found), items=found)


# ---------------------------------------------------------------------------
# PhotoKit Metadata Repair Helpers
# ---------------------------------------------------------------------------


def set_asset_metadata(
    cache: LibraryCache,
    uuid: str,
    *,
    date_iso: str | None = None,
    source_uuid: str | None = None,
    copy_gps: bool = True,
    copy_albums: bool = True,
) -> SetAssetDateResponse:
    source_mode = cache.get_source_mode()
    item = cache.get_photo(uuid)
    src_item = cache.get_photo(source_uuid) if source_uuid else None

    target_date_str = date_iso or (src_item.date_iso if src_item is not None else None)
    target_dt = _parse_iso(target_date_str or "")
    if target_dt is None:
        raise ValueError("Provide a valid date_iso or a valid source_uuid with a date.")

    albums = list(src_item.albums) if (copy_albums and src_item is not None) else []
    has_gps = bool(copy_gps and src_item is not None and src_item.latitude is not None and src_item.longitude is not None)

    if source_mode == "demo" or uuid.startswith("DEMO-"):
        if item is not None:
            updated = item.model_copy(update={"date_iso": target_dt.isoformat()})
            with cache._connect() as conn:
                conn.execute("UPDATE photos SET date_iso = ? WHERE uuid = ?", (updated.date_iso, uuid))
        return SetAssetDateResponse(
            uuid=uuid,
            applied_date_iso=target_dt.isoformat(),
            gps_copied=has_gps,
            albums_copied=albums,
            simulated=True,
            message=f"Demo simulation: updated date to {target_dt.astimezone().strftime('%Y-%m-%d %H:%M:%S')}.",
        )

    import CoreLocation
    import Foundation
    import Photos

    if not ensure_photokit_authorized():
        raise PermissionError(
            "Photos permission is required to update dates. Allow Photos access for Terminal in "
            "System Settings → Privacy & Security → Photos."
        )

    def _fetch_asset(uid: str):
        for cid in (f"{uid}/L0/001", uid):
            res = Photos.PHAsset.fetchAssetsWithLocalIdentifiers_options_([cid], None)
            if res is not None and res.count() > 0:
                return res.firstObject()
        return None

    asset = _fetch_asset(uuid)
    if asset is None:
        raise FileNotFoundError(f"Asset {uuid} not found in Apple Photos via PhotoKit.")
    src_asset = _fetch_asset(source_uuid) if source_uuid else None

    ns_date = (
        src_asset.creationDate()
        if (src_asset is not None and date_iso is None and src_asset.creationDate() is not None)
        else Foundation.NSDate.dateWithTimeIntervalSince1970_(target_dt.timestamp())
    )
    ns_loc = None
    if copy_gps:
        if src_asset is not None and src_asset.location() is not None:
            ns_loc = src_asset.location()
        elif src_item is not None and src_item.latitude is not None and src_item.longitude is not None:
            ns_loc = CoreLocation.CLLocation.alloc().initWithLatitude_longitude_(
                float(src_item.latitude), float(src_item.longitude)
            )

    def change_block() -> None:
        req = Photos.PHAssetChangeRequest.changeRequestForAsset_(asset)
        if req is None:
            raise RuntimeError("PhotoKit declined editing this asset's metadata.")
        req.setCreationDate_(ns_date)
        if ns_loc is not None:
            req.setLocation_(ns_loc)
        if src_asset is not None and bool(src_asset.isFavorite()):
            req.setFavorite_(True)
        for album_name in albums:
            fetch_opts = Photos.PHFetchOptions.alloc().init()
            fetch_opts.setPredicate_(Foundation.NSPredicate.predicateWithFormat_("title == %@", album_name))
            existing = Photos.PHAssetCollection.fetchAssetCollectionsWithType_subtype_options_(
                Photos.PHAssetCollectionTypeAlbum,
                Photos.PHAssetCollectionSubtypeAlbumRegular,
                fetch_opts,
            )
            if existing is not None and existing.count() > 0:
                alb_req = Photos.PHAssetCollectionChangeRequest.changeRequestForAssetCollection_(existing.firstObject())
                if alb_req is not None:
                    alb_req.addAssets_([asset])

    ok, err = Photos.PHPhotoLibrary.sharedPhotoLibrary().performChangesAndWait_error_(change_block, None)
    if not ok:
        raise RuntimeError(f"Apple Photos metadata update failed: {err}")

    applied = datetime.fromtimestamp(float(ns_date.timeIntervalSince1970()), tz=timezone.utc)
    if item is not None:
        with cache._connect() as conn:
            conn.execute("UPDATE photos SET date_iso = ? WHERE uuid = ?", (applied.isoformat(), uuid))

    return SetAssetDateResponse(
        uuid=uuid,
        applied_date_iso=applied.isoformat(),
        gps_copied=ns_loc is not None,
        albums_copied=albums,
        simulated=False,
        message=f"Updated timestamp in Apple Photos to {applied.astimezone().strftime('%Y-%m-%d %H:%M:%S')}.",
    )


def fix_dates_batch(cache: LibraryCache, items: list[BatchDateFixItem]) -> BatchDateFixResponse:
    updated = 0
    failed = 0
    errors: list[str] = []
    simulated = cache.get_source_mode() == "demo"
    for entry in items:
        try:
            res = set_asset_metadata(cache, entry.uuid, date_iso=entry.suggested_date_iso, copy_gps=False, copy_albums=False)
            simulated = simulated or res.simulated
            updated += 1
        except Exception as exc:
            failed += 1
            errors.append(f"{entry.uuid}: {exc}")
    return BatchDateFixResponse(
        updated_count=updated,
        failed_count=failed,
        simulated=simulated,
        errors=errors,
        message=f"Fixed {updated} timestamp(s){f', {failed} failed' if failed else ''}.",
    )


def shift_timezone_batch(cache: LibraryCache, uuids: list[str], offset_hours: float) -> BatchDateFixResponse:
    delta = timedelta(hours=offset_hours)
    fix_items: list[BatchDateFixItem] = []
    for u in uuids:
        it = cache.get_photo(u)
        if it is None:
            continue
        cur = _parse_iso(it.date_iso)
        if cur is None:
            continue
        fix_items.append(BatchDateFixItem(uuid=u, suggested_date_iso=(cur + delta).isoformat()))
    return fix_dates_batch(cache, fix_items)
