from __future__ import annotations

import json
import sqlite3
from datetime import datetime, timezone
from pathlib import Path

from backend.models import (
    AlbumSuggestionsResponse,
    AlbumSummary,
    AuditLogEntry,
    BestPhotoPick,
    BucketStats,
    CleanupRuleSuggestion,
    DeleteReadinessResponse,
    FacetsResponse,
    LibrarySummary,
    MonthlyGrowthPoint,
    OnThisDayResponse,
    OnThisDayYearGroup,
    PersonProfile,
    PersonSummary,
    PersonVisibility,
    PhotoCluster,
    PhotoItem,
    PlaceSummary,
    QualityBucket,
    QualityTier,
    ScoreBreakdown,
    ScreenshotCategoryStats,
    SmartRecipe,
    SortOption,
    StorageBreakdownEntry,
    StorageBreakdownResponse,
    StorageForecastResponse,
    SuggestedAlbum,
    SuperWinnerResponse,
    TierStats,
    TogetherWithResponse,
    TriageStatus,
    UploadDuplicateMatch,
    VisualStatsResponse,
    YearStats,
)
from backend.scoring import classify_screenshot_category, compute_quality_tier

BUCKET_LABELS: dict[QualityBucket, str] = {
    "blurry": "Blurry & Low Quality",
    "large_video": "Large Videos",
    "screenshot": "Screenshots",
    "downloaded_junk": "Downloaded & Chat Junk",
    "burst_extra": "Burst Extras",
    "keeper": "Keepers & Protected",
}

BUCKET_ORDER: list[QualityBucket] = [
    "large_video",
    "blurry",
    "screenshot",
    "downloaded_junk",
    "burst_extra",
    "keeper",
]

TIER_LABELS: dict[QualityTier, str] = {
    "worst": "Worst",
    "bad": "Bad",
    "average": "Average",
    "best": "Best",
    "unscored": "Unscored",
}

TIER_ORDER: list[QualityTier] = ["worst", "bad", "average", "best", "unscored"]


class LibraryCache:
    """SQLite cache storing scanned photo metadata and persistent user triage choices."""

    def __init__(self, db_path: Path) -> None:
        self.db_path = db_path
        self.db_path.parent.mkdir(parents=True, exist_ok=True)
        self._init_schema()

    def _connect(self) -> sqlite3.Connection:
        conn = sqlite3.connect(self.db_path, timeout=15.0)
        conn.row_factory = sqlite3.Row
        conn.execute("PRAGMA busy_timeout = 10000")
        return conn

    def _init_schema(self) -> None:
        with self._connect() as conn:
            conn.execute("PRAGMA journal_mode = WAL")
            conn.executescript(
                """
                CREATE TABLE IF NOT EXISTS scan_meta (
                    id INTEGER PRIMARY KEY CHECK (id = 1),
                    source_mode TEXT NOT NULL,
                    library_path TEXT,
                    last_scanned_at TEXT NOT NULL
                );

                CREATE TABLE IF NOT EXISTS photos (
                    uuid TEXT PRIMARY KEY,
                    filename TEXT NOT NULL,
                    media_type TEXT NOT NULL,
                    date_iso TEXT NOT NULL,
                    size_bytes INTEGER NOT NULL,
                    is_favorite INTEGER NOT NULL,
                    is_screenshot INTEGER NOT NULL,
                    is_burst INTEGER NOT NULL,
                    is_live_photo INTEGER NOT NULL DEFAULT 0,
                    live_video_bytes INTEGER NOT NULL DEFAULT 0,
                    is_non_camera INTEGER NOT NULL DEFAULT 0,
                    camera_make TEXT,
                    camera_model TEXT,
                    place_name TEXT,
                    latitude REAL,
                    longitude REAL,
                    albums_json TEXT NOT NULL,
                    persons_json TEXT NOT NULL,
                    labels_json TEXT NOT NULL,
                    scores_json TEXT NOT NULL,
                    quality_bucket TEXT NOT NULL,
                    quality_tier TEXT NOT NULL DEFAULT 'unscored',
                    cleanup_reasons_json TEXT NOT NULL,
                    protected_reasons_json TEXT NOT NULL,
                    roi_score REAL NOT NULL,
                    triage_status TEXT NOT NULL DEFAULT 'pending',
                    has_local_preview INTEGER NOT NULL,
                    preview_path TEXT,
                    original_path TEXT,
                    ocr_text TEXT,
                    doc_category TEXT,
                    ai_verdict TEXT,
                    ai_reason TEXT,
                    ai_model TEXT,
                    ai_caption TEXT,
                    visual_tags_json TEXT NOT NULL DEFAULT '[]',
                    face_metrics_json TEXT NOT NULL DEFAULT '{}'
                );

                CREATE TABLE IF NOT EXISTS clusters (
                    cluster_id TEXT PRIMARY KEY,
                    title TEXT NOT NULL,
                    captured_at TEXT NOT NULL,
                    winner_uuid TEXT NOT NULL,
                    extra_uuids_json TEXT NOT NULL,
                    member_uuids_json TEXT NOT NULL,
                    recoverable_bytes INTEGER NOT NULL,
                    ai_pick_uuid TEXT,
                    ai_pick_reason TEXT
                );

                CREATE TABLE IF NOT EXISTS deletion_audit (
                    id INTEGER PRIMARY KEY AUTOINCREMENT,
                    deleted_at TEXT NOT NULL,
                    deleted_count INTEGER NOT NULL,
                    total_bytes INTEGER NOT NULL,
                    simulated INTEGER NOT NULL,
                    filenames_json TEXT NOT NULL,
                    reasons_json TEXT NOT NULL
                );

                CREATE TABLE IF NOT EXISTS recipes (
                    id INTEGER PRIMARY KEY AUTOINCREMENT,
                    name TEXT NOT NULL,
                    query TEXT NOT NULL,
                    description TEXT NOT NULL DEFAULT '',
                    created_at TEXT NOT NULL
                );

                CREATE TABLE IF NOT EXISTS app_settings (
                    key TEXT PRIMARY KEY,
                    value TEXT NOT NULL
                );

                CREATE TABLE IF NOT EXISTS triage_history (
                    id INTEGER PRIMARY KEY AUTOINCREMENT,
                    created_at TEXT NOT NULL,
                    new_status TEXT NOT NULL,
                    prev_json TEXT NOT NULL
                );

                CREATE TABLE IF NOT EXISTS backup_log (
                    uuid TEXT PRIMARY KEY,
                    dest_dir TEXT NOT NULL,
                    backed_up_at TEXT NOT NULL,
                    size_bytes INTEGER NOT NULL
                );

                CREATE TABLE IF NOT EXISTS upload_log (
                    id INTEGER PRIMARY KEY AUTOINCREMENT,
                    filename TEXT NOT NULL,
                    size_bytes INTEGER NOT NULL,
                    file_path TEXT NOT NULL,
                    target_album TEXT NOT NULL DEFAULT '',
                    uploaded_at TEXT NOT NULL
                );

                CREATE TABLE IF NOT EXISTS person_prefs (
                    name TEXT PRIMARY KEY,
                    visibility TEXT NOT NULL DEFAULT 'visible',
                    alias TEXT NOT NULL DEFAULT '',
                    ios_synced INTEGER NOT NULL DEFAULT 0,
                    updated_at TEXT NOT NULL
                );

                CREATE TABLE IF NOT EXISTS smart_albums (
                    id INTEGER PRIMARY KEY AUTOINCREMENT,
                    name TEXT NOT NULL,
                    filters_json TEXT NOT NULL,
                    created_at TEXT NOT NULL
                );

                CREATE TABLE IF NOT EXISTS user_notes (
                    uuid TEXT PRIMARY KEY,
                    note TEXT NOT NULL,
                    updated_at TEXT NOT NULL
                );

                CREATE TABLE IF NOT EXISTS person_birthdays (
                    name TEXT PRIMARY KEY,
                    month INTEGER NOT NULL,
                    day INTEGER NOT NULL,
                    updated_at TEXT NOT NULL
                );

                CREATE TABLE IF NOT EXISTS dismissed_album_suggestions (
                    suggestion_id TEXT PRIMARY KEY,
                    dismissed_at TEXT NOT NULL
                );

                CREATE TABLE IF NOT EXISTS user_person_tags (
                    uuid TEXT NOT NULL,
                    name TEXT NOT NULL,
                    replace_unknown INTEGER NOT NULL DEFAULT 1,
                    updated_at TEXT NOT NULL,
                    PRIMARY KEY (uuid, name)
                );

                CREATE TABLE IF NOT EXISTS person_renames (
                    old_name TEXT PRIMARY KEY,
                    new_name TEXT NOT NULL,
                    updated_at TEXT NOT NULL
                );

                CREATE TABLE IF NOT EXISTS detected_face_clusters (
                    cluster_id TEXT PRIMARY KEY,
                    original_name TEXT NOT NULL DEFAULT '',
                    assigned_name TEXT NOT NULL DEFAULT '',
                    skipped INTEGER NOT NULL DEFAULT 0,
                    sample_uuid TEXT NOT NULL DEFAULT '',
                    face_cx REAL,
                    face_cy REAL,
                    face_size REAL,
                    photo_count INTEGER NOT NULL DEFAULT 0,
                    photo_uuids_json TEXT NOT NULL DEFAULT '[]',
                    sample_uuids_json TEXT NOT NULL DEFAULT '[]',
                    updated_at TEXT NOT NULL
                );

                CREATE INDEX IF NOT EXISTS idx_photos_bucket ON photos(quality_bucket);
                CREATE INDEX IF NOT EXISTS idx_photos_triage ON photos(triage_status);
                CREATE INDEX IF NOT EXISTS idx_photos_roi ON photos(roi_score DESC);
                CREATE INDEX IF NOT EXISTS idx_photos_media ON photos(media_type);
                """
            )
            pref_cols = {
                row["name"]
                for row in conn.execute("PRAGMA table_info(person_prefs)").fetchall()
            }
            if "ios_synced" not in pref_cols:
                conn.execute(
                    "ALTER TABLE person_prefs ADD COLUMN ios_synced INTEGER NOT NULL DEFAULT 0"
                )
            cols = {
                row["name"]
                for row in conn.execute("PRAGMA table_info(photos)").fetchall()
            }
            for col_name, col_def in (
                ("is_live_photo", "INTEGER NOT NULL DEFAULT 0"),
                ("live_video_bytes", "INTEGER NOT NULL DEFAULT 0"),
                ("is_non_camera", "INTEGER NOT NULL DEFAULT 0"),
                ("camera_make", "TEXT"),
                ("camera_model", "TEXT"),
                ("place_name", "TEXT"),
                ("latitude", "REAL"),
                ("longitude", "REAL"),
                ("original_path", "TEXT"),
                ("ocr_text", "TEXT"),
                ("doc_category", "TEXT"),
                ("ai_verdict", "TEXT"),
                ("ai_reason", "TEXT"),
                ("ai_model", "TEXT"),
                ("ai_caption", "TEXT"),
                ("visual_tags_json", "TEXT NOT NULL DEFAULT '[]'"),
                ("face_metrics_json", "TEXT NOT NULL DEFAULT '{}'"),
            ):
                if col_name not in cols:
                    conn.execute(f"ALTER TABLE photos ADD COLUMN {col_name} {col_def}")
            if "quality_tier" not in cols:
                conn.execute("ALTER TABLE photos ADD COLUMN quality_tier TEXT NOT NULL DEFAULT ''")
                self._backfill_quality_tiers(conn)
            conn.execute("CREATE INDEX IF NOT EXISTS idx_photos_tier ON photos(quality_tier)")
            conn.execute("CREATE INDEX IF NOT EXISTS idx_photos_date ON photos(date_iso)")
            conn.execute("CREATE INDEX IF NOT EXISTS idx_photos_size ON photos(size_bytes DESC)")
            conn.execute("CREATE INDEX IF NOT EXISTS idx_photos_live ON photos(is_live_photo)")
            conn.execute("CREATE INDEX IF NOT EXISTS idx_photos_non_camera ON photos(is_non_camera)")
            conn.execute("CREATE INDEX IF NOT EXISTS idx_photos_fav ON photos(is_favorite)")
            self._seed_default_recipes(conn)

    @staticmethod
    def _seed_default_recipes(conn: sqlite3.Connection) -> None:
        count = conn.execute("SELECT COUNT(*) FROM recipes").fetchone()[0]
        if count > 0:
            return
        now_iso = datetime.now(timezone.utc).isoformat()
        defaults = [
            ("Blinking / One Eye Closed", "one eye closed", "Find half-blink or asymmetric-eye shots to review & delete."),
            ("Crying / Sad Expressions", "crying photos", "Surface frowning, distressed, or teary moments."),
            ("Smiling & Laughing", "smile photos", "Quickly browse your best smiling and laughing shots."),
            ("Very Dark & Pocket Shots", "dark photos", "Catch underexposed, dim, or accidental pocket frames."),
            ("Group Shots to Check", "group shots", "Review multi-person frames for blinks or awkward expressions."),
            ("Chat / Web Junk (No EXIF)", "whatsapp junk", "Find downloaded forwards and memes without camera EXIF."),
        ]
        conn.executemany(
            "INSERT INTO recipes (name, query, description, created_at) VALUES (?, ?, ?, ?)",
            [(n, q, d, now_iso) for n, q, d in defaults],
        )

    @staticmethod
    def _backfill_quality_tiers(conn: sqlite3.Connection) -> None:
        rows = conn.execute("SELECT uuid, scores_json FROM photos WHERE quality_tier = ''").fetchall()
        updates = []
        for row in rows:
            scores = ScoreBreakdown.model_validate_json(row["scores_json"])
            updates.append((compute_quality_tier(scores), row["uuid"]))
        if updates:
            conn.executemany("UPDATE photos SET quality_tier = ? WHERE uuid = ?", updates)

    def replace_scan(
        self,
        items: list[PhotoItem],
        source_mode: str,
        library_path: str | None,
    ) -> None:
        """Persist scanned items while preserving prior user triage decisions by UUID."""
        now_iso = datetime.now(timezone.utc).isoformat()
        with self._connect() as conn:
            existing_rows = {
                row["uuid"]: row
                for row in conn.execute(
                    "SELECT uuid, triage_status, ocr_text, doc_category, ai_verdict, ai_reason, ai_model, ai_caption, visual_tags_json, face_metrics_json FROM photos"
                )
            }
            rename_map = {
                str(r["old_name"]): str(r["new_name"])
                for r in conn.execute("SELECT old_name, new_name FROM person_renames").fetchall()
            }
            user_tags_by_uuid: dict[str, list[tuple[str, bool]]] = {}
            for r in conn.execute(
                "SELECT uuid, name, replace_unknown FROM user_person_tags"
            ).fetchall():
                user_tags_by_uuid.setdefault(str(r["uuid"]), []).append(
                    (str(r["name"]), bool(r["replace_unknown"]))
                )

            conn.execute("DELETE FROM photos")
            conn.execute("DELETE FROM clusters")
            conn.execute(
                """
                INSERT INTO scan_meta (id, source_mode, library_path, last_scanned_at)
                VALUES (1, ?, ?, ?)
                ON CONFLICT(id) DO UPDATE SET
                    source_mode = excluded.source_mode,
                    library_path = excluded.library_path,
                    last_scanned_at = excluded.last_scanned_at
                """,
                (source_mode, library_path, now_iso),
            )

            rows = []
            for item in items:
                prev = existing_rows.get(item.uuid)
                status = prev["triage_status"] if prev else item.triage_status
                if item.protected_reasons and status == "pending":
                    status = "protect"
                merged_persons = [
                    rename_map.get(p, p) for p in item.persons if p
                ]
                extra_tags = user_tags_by_uuid.get(item.uuid, [])
                if extra_tags:
                    if any(rep for _, rep in extra_tags):
                        merged_persons = [p for p in merged_persons if p != "_UNKNOWN_"]
                    for tag_name, _ in extra_tags:
                        resolved_tag = rename_map.get(tag_name, tag_name)
                        if resolved_tag and resolved_tag not in merged_persons:
                            merged_persons.append(resolved_tag)
                deduped_persons = list(dict.fromkeys(merged_persons))
                rows.append(
                    (
                        item.uuid,
                        item.filename,
                        item.media_type,
                        item.date_iso,
                        item.size_bytes,
                        int(item.is_favorite),
                        int(item.is_screenshot),
                        int(item.is_burst),
                        int(item.is_live_photo),
                        item.live_video_bytes,
                        int(item.is_non_camera),
                        item.camera_make,
                        item.camera_model,
                        item.place_name,
                        item.latitude,
                        item.longitude,
                        json.dumps(item.albums),
                        json.dumps(deduped_persons),
                        json.dumps(item.labels),
                        item.scores.model_dump_json(),
                        item.quality_bucket,
                        item.quality_tier,
                        json.dumps(item.cleanup_reasons),
                        json.dumps(item.protected_reasons),
                        item.roi_score,
                        status,
                        int(item.has_local_preview),
                        item.preview_path,
                        item.original_path,
                        prev["ocr_text"] if prev else item.ocr_text,
                        prev["doc_category"] if prev else item.doc_category,
                        prev["ai_verdict"] if prev else item.ai_verdict,
                        prev["ai_reason"] if prev else item.ai_reason,
                        prev["ai_model"] if prev else item.ai_model,
                        (
                            prev["ai_caption"]
                            if prev and prev["ai_caption"]
                            else item.ai_caption
                        ),
                        (
                            json.dumps(sorted(set(json.loads(prev["visual_tags_json"] or "[]")) | set(item.visual_tags)))
                            if prev
                            else json.dumps(item.visual_tags)
                        ),
                        (
                            prev["face_metrics_json"]
                            if prev and prev["face_metrics_json"] not in (None, "", "{}")
                            else json.dumps(item.face_metrics)
                        ),
                    )
                )

            conn.executemany(
                """
                INSERT INTO photos (
                    uuid, filename, media_type, date_iso, size_bytes,
                    is_favorite, is_screenshot, is_burst,
                    is_live_photo, live_video_bytes, is_non_camera,
                    camera_make, camera_model, place_name, latitude, longitude,
                    albums_json, persons_json, labels_json, scores_json,
                    quality_bucket, quality_tier, cleanup_reasons_json, protected_reasons_json,
                    roi_score, triage_status, has_local_preview, preview_path, original_path,
                    ocr_text, doc_category, ai_verdict, ai_reason, ai_model,
                    ai_caption, visual_tags_json, face_metrics_json
                ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                """,
                rows,
            )

    def get_summary(self) -> LibrarySummary:
        """Compute aggregate dashboard stats from the cached scan."""
        with self._connect() as conn:
            meta = conn.execute("SELECT * FROM scan_meta WHERE id = 1").fetchone()
            if meta is None:
                return LibrarySummary(
                    source_mode="unscanned",
                    total_items=0,
                    total_bytes=0,
                    recoverable_bytes=0,
                    staged_trash_count=0,
                    staged_trash_bytes=0,
                    kept_count=0,
                    protected_count=0,
                    pending_cleanup_count=0,
                    buckets=[
                        BucketStats(bucket=b, label=BUCKET_LABELS[b], count=0, total_bytes=0)
                        for b in BUCKET_ORDER
                    ],
                    tiers=[
                        TierStats(tier=t, label=TIER_LABELS[t], count=0, total_bytes=0)
                        for t in TIER_ORDER
                    ],
                )

            totals = conn.execute(
                """
                SELECT
                    COUNT(*) AS total_items,
                    COALESCE(SUM(size_bytes), 0) AS total_bytes,
                    COALESCE(SUM(CASE WHEN quality_bucket != 'keeper' AND triage_status != 'keep' AND triage_status != 'protect' THEN size_bytes ELSE 0 END), 0) AS recoverable_bytes,
                    COALESCE(SUM(CASE WHEN triage_status = 'trash' THEN 1 ELSE 0 END), 0) AS trash_count,
                    COALESCE(SUM(CASE WHEN triage_status = 'trash' THEN size_bytes ELSE 0 END), 0) AS trash_bytes,
                    COALESCE(SUM(CASE WHEN triage_status = 'keep' THEN 1 ELSE 0 END), 0) AS kept_count,
                    COALESCE(SUM(CASE WHEN triage_status = 'protect' THEN 1 ELSE 0 END), 0) AS protected_count,
                    COALESCE(SUM(CASE WHEN quality_bucket != 'keeper' AND triage_status = 'pending' THEN 1 ELSE 0 END), 0) AS pending_cleanup_count,
                    COALESCE(SUM(CASE WHEN is_live_photo = 1 THEN 1 ELSE 0 END), 0) AS live_photo_count,
                    COALESCE(SUM(CASE WHEN is_live_photo = 1 THEN live_video_bytes ELSE 0 END), 0) AS live_video_bytes,
                    COALESCE(SUM(CASE WHEN is_non_camera = 1 THEN 1 ELSE 0 END), 0) AS non_camera_count,
                    COALESCE(SUM(CASE WHEN is_favorite = 1 THEN 1 ELSE 0 END), 0) AS favorite_count,
                    COALESCE(SUM(CASE WHEN media_type = 'video' THEN 1 ELSE 0 END), 0) AS video_count,
                    COALESCE(SUM(CASE WHEN (latitude IS NOT NULL AND longitude IS NOT NULL) OR (place_name IS NOT NULL AND place_name != '') THEN 1 ELSE 0 END), 0) AS location_count,
                    COALESCE(SUM(CASE WHEN (latitude IS NULL OR longitude IS NULL) AND (place_name IS NULL OR place_name = '') THEN 1 ELSE 0 END), 0) AS missing_location_count,
                    COALESCE(SUM(CASE WHEN albums_json = '[]' OR albums_json = '' THEN 1 ELSE 0 END), 0) AS un_albumed_count,
                    COALESCE(SUM(CASE WHEN persons_json = '[]' OR persons_json = '' THEN 1 ELSE 0 END), 0) AS no_people_count,
                    COALESCE(SUM(CASE WHEN date_iso = '' OR substr(date_iso, 1, 4) < '1980' THEN 1 ELSE 0 END), 0) AS no_date_count
                FROM photos
                """
            ).fetchone()

            bucket_rows = {
                row["quality_bucket"]: (row["cnt"], row["bytes"])
                for row in conn.execute(
                    """
                    SELECT quality_bucket, COUNT(*) AS cnt, COALESCE(SUM(size_bytes), 0) AS bytes
                    FROM photos
                    GROUP BY quality_bucket
                    """
                )
            }

            tier_rows = {
                row["quality_tier"]: (row["cnt"], row["bytes"])
                for row in conn.execute(
                    """
                    SELECT quality_tier, COUNT(*) AS cnt, COALESCE(SUM(size_bytes), 0) AS bytes
                    FROM photos
                    GROUP BY quality_tier
                    """
                )
            }

        buckets = [
            BucketStats(
                bucket=b,
                label=BUCKET_LABELS[b],
                count=bucket_rows.get(b, (0, 0))[0],
                total_bytes=bucket_rows.get(b, (0, 0))[1],
            )
            for b in BUCKET_ORDER
        ]
        tiers = [
            TierStats(
                tier=t,
                label=TIER_LABELS[t],
                count=tier_rows.get(t, (0, 0))[0],
                total_bytes=tier_rows.get(t, (0, 0))[1],
            )
            for t in TIER_ORDER
        ]

        return LibrarySummary(
            source_mode=meta["source_mode"],
            library_path=meta["library_path"],
            last_scanned_at=meta["last_scanned_at"],
            total_items=totals["total_items"],
            total_bytes=totals["total_bytes"],
            recoverable_bytes=totals["recoverable_bytes"],
            staged_trash_count=totals["trash_count"],
            staged_trash_bytes=totals["trash_bytes"],
            kept_count=totals["kept_count"],
            protected_count=totals["protected_count"],
            pending_cleanup_count=totals["pending_cleanup_count"],
            live_photo_count=totals["live_photo_count"],
            live_video_bytes=totals["live_video_bytes"],
            non_camera_count=totals["non_camera_count"],
            favorite_count=totals["favorite_count"],
            video_count=totals["video_count"],
            location_count=totals["location_count"],
            missing_location_count=totals["missing_location_count"],
            un_albumed_count=totals["un_albumed_count"],
            no_people_count=totals["no_people_count"],
            no_date_count=totals["no_date_count"],
            buckets=buckets,
            tiers=tiers,
        )

    def list_albums(self) -> list[AlbumSummary]:
        """Aggregate item counts, bytes, and quality tiers across existing Apple Photos albums."""
        with self._connect() as conn:
            rows = conn.execute(
                """
                SELECT
                    a.value AS album_name,
                    p.quality_tier AS quality_tier,
                    COUNT(*) AS cnt,
                    COALESCE(SUM(p.size_bytes), 0) AS bytes
                FROM photos p, json_each(p.albums_json) AS a
                GROUP BY a.value, p.quality_tier
                """
            ).fetchall()

        by_album: dict[str, dict[str, int]] = {}
        for row in rows:
            name = row["album_name"]
            entry = by_album.setdefault(
                name,
                {
                    "total_count": 0,
                    "total_bytes": 0,
                    "best": 0,
                    "average": 0,
                    "bad": 0,
                    "worst": 0,
                    "unscored": 0,
                },
            )
            cnt = int(row["cnt"])
            entry["total_count"] += cnt
            entry["total_bytes"] += int(row["bytes"])
            tier = row["quality_tier"]
            if tier in entry:
                entry[tier] += cnt

        summaries = [
            AlbumSummary(
                name=name,
                total_count=stats["total_count"],
                total_bytes=stats["total_bytes"],
                best_count=stats["best"],
                average_count=stats["average"],
                bad_count=stats["bad"],
                worst_count=stats["worst"],
                unscored_count=stats["unscored"],
            )
            for name, stats in by_album.items()
        ]
        summaries.sort(key=lambda a: (-a.total_count, a.name.lower()))
        return summaries

    def list_photos(
        self,
        *,
        bucket: str | None = None,
        quality_tier: str | None = None,
        media_type: str | None = None,
        album: str | None = None,
        person: str | None = None,
        year: str | None = None,
        live_only: bool = False,
        non_camera_only: bool = False,
        favorites_only: bool = False,
        has_location_only: bool = False,
        missing_location_only: bool = False,
        un_albumed_only: bool = False,
        no_people_only: bool = False,
        no_date_only: bool = False,
        start_date: str | None = None,
        end_date: str | None = None,
        place: str | None = None,
        triage_status: str | None = None,
        search: str | None = None,
        sort: SortOption = "roi",
        offset: int = 0,
        limit: int = 60,
    ) -> tuple[list[PhotoItem], int]:
        """Query cached items with filtering, sorting, and pagination."""
        where_clauses: list[str] = []
        params: list[object] = []

        if bucket and bucket != "all":
            if bucket == "candidates":
                where_clauses.append("quality_bucket != 'keeper'")
            else:
                where_clauses.append("quality_bucket = ?")
                params.append(bucket)

        if quality_tier and quality_tier != "all":
            where_clauses.append("quality_tier = ?")
            params.append(quality_tier)

        if media_type and media_type != "all":
            where_clauses.append("media_type = ?")
            params.append(media_type)

        if album and album != "all":
            where_clauses.append("EXISTS (SELECT 1 FROM json_each(albums_json) WHERE LOWER(value) = LOWER(?))")
            params.append(album)

        if person and person != "all":
            alias_to_primary, _ = self.get_person_alias_maps()
            resolved_person = alias_to_primary.get(person.strip().lower(), person.strip())
            where_clauses.append("EXISTS (SELECT 1 FROM json_each(persons_json) WHERE LOWER(value) = LOWER(?))")
            params.append(resolved_person)

        if year and year != "all":
            where_clauses.append("substr(date_iso, 1, 4) = ?")
            params.append(year)

        if live_only:
            where_clauses.append("is_live_photo = 1")

        if non_camera_only:
            where_clauses.append("is_non_camera = 1")

        if favorites_only:
            where_clauses.append("is_favorite = 1")

        if has_location_only:
            where_clauses.append("((latitude IS NOT NULL AND longitude IS NOT NULL) OR (place_name IS NOT NULL AND place_name != ''))")

        if missing_location_only:
            where_clauses.append("((latitude IS NULL OR longitude IS NULL) AND (place_name IS NULL OR place_name = ''))")

        if un_albumed_only:
            where_clauses.append("(albums_json = '[]' OR albums_json = '')")

        if no_people_only:
            where_clauses.append("(persons_json = '[]' OR persons_json = '')")

        if no_date_only:
            where_clauses.append("(date_iso = '' OR substr(date_iso, 1, 4) < '1980')")

        if start_date:
            where_clauses.append("substr(date_iso, 1, 10) >= ?")
            params.append(start_date[:10])

        if end_date:
            where_clauses.append("substr(date_iso, 1, 10) <= ?")
            params.append(end_date[:10])

        if place:
            where_clauses.append("COALESCE(place_name, '') LIKE ?")
            params.append(f"%{place}%")

        if triage_status and triage_status != "all":
            where_clauses.append("triage_status = ?")
            params.append(triage_status)

        if search:
            where_clauses.append(
                "(filename LIKE ? OR labels_json LIKE ? OR persons_json LIKE ? OR visual_tags_json LIKE ? OR cleanup_reasons_json LIKE ? OR albums_json LIKE ? OR COALESCE(ocr_text, '') LIKE ? OR COALESCE(ai_reason, '') LIKE ? OR COALESCE(ai_caption, '') LIKE ? OR COALESCE(place_name, '') LIKE ? OR COALESCE(camera_model, '') LIKE ? OR EXISTS (SELECT 1 FROM user_notes un WHERE un.uuid = photos.uuid AND un.note LIKE ?))"
            )
            like = f"%{search}%"
            params.extend([like, like, like, like, like, like, like, like, like, like, like, like])

        where_sql = f"WHERE {' AND '.join(where_clauses)}" if where_clauses else ""

        order_map: dict[SortOption, str] = {
            "roi": "roi_score DESC, size_bytes DESC",
            "size": "size_bytes DESC, roi_score DESC",
            "worst_score": "COALESCE(json_extract(scores_json, '$.overall'), 1.0) ASC, size_bytes DESC",
            "best_score": "COALESCE(json_extract(scores_json, '$.overall'), -1.0) DESC, size_bytes DESC",
            "newest": "date_iso DESC, filename DESC",
            "oldest": "date_iso ASC, filename ASC",
        }
        order_sql = order_map.get(sort, order_map["roi"])

        with self._connect() as conn:
            total = conn.execute(
                f"SELECT COUNT(*) FROM photos {where_sql}",
                params,
            ).fetchone()[0]

            rows = conn.execute(
                f"SELECT photos.*, COALESCE(user_notes.note, '') AS user_note FROM photos LEFT JOIN user_notes ON user_notes.uuid = photos.uuid {where_sql} ORDER BY {order_sql} LIMIT ? OFFSET ?",
                [*params, limit, offset],
            ).fetchall()

        return [self._row_to_item(r) for r in rows], total

    def get_photo(self, uuid: str) -> PhotoItem | None:
        with self._connect() as conn:
            row = conn.execute(
                "SELECT photos.*, COALESCE(user_notes.note, '') AS user_note FROM photos LEFT JOIN user_notes ON user_notes.uuid = photos.uuid WHERE photos.uuid = ?",
                (uuid,),
            ).fetchone()
            return self._row_to_item(row) if row else None

    def get_trash_uuids(self) -> list[tuple[str, int]]:
        with self._connect() as conn:
            rows = conn.execute(
                "SELECT uuid, size_bytes FROM photos WHERE triage_status = 'trash'"
            ).fetchall()
            return [(r["uuid"], r["size_bytes"]) for r in rows]

    def get_items_by_uuids(self, uuids: list[str]) -> list[PhotoItem]:
        if not uuids:
            return []
        placeholders = ",".join("?" for _ in uuids)
        with self._connect() as conn:
            rows = conn.execute(
                f"SELECT * FROM photos WHERE uuid IN ({placeholders})",
                uuids,
            ).fetchall()
            return [self._row_to_item(r) for r in rows]

    def update_triage(self, uuids: list[str], status: TriageStatus) -> int:
        if not uuids:
            return 0
        placeholders = ",".join("?" for _ in uuids)
        now = datetime.now(timezone.utc).isoformat()
        with self._connect() as conn:
            prev_rows = conn.execute(
                f"SELECT uuid, triage_status FROM photos WHERE uuid IN ({placeholders})",
                uuids,
            ).fetchall()
            prev_map = {row["uuid"]: row["triage_status"] for row in prev_rows}
            cursor = conn.execute(
                f"UPDATE photos SET triage_status = ? WHERE uuid IN ({placeholders})",
                [status, *uuids],
            )
            if prev_map:
                conn.execute(
                    "INSERT INTO triage_history (created_at, new_status, prev_json) VALUES (?, ?, ?)",
                    (now, status, json.dumps(prev_map)),
                )
            return cursor.rowcount

    def undo_last_triage(self) -> tuple[int, str | None]:
        """Restore triage_status values from the most recent update_triage batch."""
        with self._connect() as conn:
            row = conn.execute(
                "SELECT id, new_status, prev_json FROM triage_history ORDER BY id DESC LIMIT 1"
            ).fetchone()
            if row is None:
                return 0, None
            prev_map: dict[str, str] = json.loads(row["prev_json"] or "{}")
            restored = 0
            for uuid, prev_status in prev_map.items():
                cur = conn.execute(
                    "UPDATE photos SET triage_status = ? WHERE uuid = ?",
                    (prev_status, uuid),
                )
                restored += cur.rowcount
            conn.execute("DELETE FROM triage_history WHERE id = ?", (row["id"],))
            return restored, str(row["new_status"])

    def evaluate_cleanup_rules(self) -> list[CleanupRuleSuggestion]:
        """Dry-run built-in automated cleanup rules without modifying any media."""
        with self._connect() as conn:
            rows = conn.execute(
                "SELECT * FROM photos WHERE triage_status = 'pending'"
            ).fetchall()

        now = datetime.now(timezone.utc)
        old_ss: list[PhotoItem] = []
        chat_large: list[PhotoItem] = []
        low_score_unprotected: list[PhotoItem] = []
        temp_otps: list[PhotoItem] = []

        for row in rows:
            item = self._row_to_item(row)
            age_days = 0
            if item.date_iso:
                try:
                    dt = datetime.fromisoformat(item.date_iso.replace("Z", "+00:00"))
                    if dt.tzinfo is None:
                        dt = dt.replace(tzinfo=timezone.utc)
                    age_days = (now - dt).days
                except ValueError:
                    age_days = 0

            cat = classify_screenshot_category(item.ocr_text, item.filename) if item.is_screenshot else ""
            if item.is_screenshot and cat == "otp_temp":
                temp_otps.append(item)
            if item.is_screenshot and age_days >= 90 and cat not in ("receipt_keep", "id_keep", "ticket_keep"):
                old_ss.append(item)
            if item.quality_bucket == "downloaded_junk" and item.size_bytes >= 5 * 1024 * 1024:
                chat_large.append(item)
            if item.quality_bucket == "blurry" and (item.scores.overall is not None and item.scores.overall < 0.2):
                low_score_unprotected.append(item)

        def _make(rule_id: str, title: str, desc: str, items: list[PhotoItem]) -> CleanupRuleSuggestion:
            return CleanupRuleSuggestion(
                rule_id=rule_id,
                title=title,
                description=desc,
                count=len(items),
                total_bytes=sum(i.size_bytes for i in items),
                uuids=[i.uuid for i in items[:100]],
            )

        return [
            _make(
                "old_screenshots",
                "Screenshots older than 90 days",
                "Non-receipt, non-ID screenshots aged 90+ days ready for review.",
                old_ss,
            ),
            _make(
                "chat_junk_large",
                "Downloaded / chat junk ≥ 5 MB",
                "No-EXIF forwarded images and clips consuming noticeable space.",
                chat_large,
            ),
            _make(
                "temp_otps",
                "Temporary OTP / passcode screenshots",
                "Detected via OCR keywords like OTP, 2FA, or verification code.",
                temp_otps,
            ),
            _make(
                "blurry_worst",
                "Very low quality unprotected shots (< 0.20)",
                "Unprotected blurry/failed shots safe to inspect for quick deletion.",
                low_score_unprotected,
            ),
        ]

    def get_screenshot_categories(self) -> list[ScreenshotCategoryStats]:
        """Auto-categorize all screenshots into temporary junk vs important records."""
        with self._connect() as conn:
            rows = conn.execute("SELECT filename, ocr_text, size_bytes FROM photos WHERE is_screenshot = 1").fetchall()

        labels = {
            "otp_temp": ("OTP / Passcodes", True),
            "meme_chat": ("Memes & Chat", True),
            "map_nav": ("Maps & Directions", True),
            "general_screenshot": ("General Screenshots", True),
            "receipt_keep": ("Receipts & Invoices", False),
            "id_keep": ("IDs & Passports", False),
            "ticket_keep": ("Tickets & Bookings", False),
        }
        buckets: dict[str, list[int]] = {}
        for row in rows:
            cat = classify_screenshot_category(row["ocr_text"], row["filename"])
            buckets.setdefault(cat, []).append(int(row["size_bytes"] or 0))

        out: list[ScreenshotCategoryStats] = []
        for key, sizes in buckets.items():
            label, safe = labels.get(key, (key, True))
            out.append(
                ScreenshotCategoryStats(
                    category=key,
                    label=label,
                    count=len(sizes),
                    total_bytes=sum(sizes),
                    safe_to_clean=safe,
                )
            )
        out.sort(key=lambda s: s.total_bytes, reverse=True)
        return out

    def get_storage_breakdown(self) -> StorageBreakdownResponse:
        """Compute disk usage breakdown by media type, cleanup bucket, and top albums."""
        with self._connect() as conn:
            media_rows = conn.execute(
                "SELECT media_type, COUNT(*) AS cnt, COALESCE(SUM(size_bytes), 0) AS bytes FROM photos GROUP BY media_type"
            ).fetchall()
            bucket_rows = conn.execute(
                "SELECT quality_bucket, COUNT(*) AS cnt, COALESCE(SUM(size_bytes), 0) AS bytes FROM photos GROUP BY quality_bucket"
            ).fetchall()
            album_rows = conn.execute("SELECT albums_json, size_bytes FROM photos").fetchall()

        by_media = [
            StorageBreakdownEntry(
                key=str(r["media_type"]),
                label="Videos" if r["media_type"] == "video" else "Photos",
                count=int(r["cnt"]),
                total_bytes=int(r["bytes"]),
            )
            for r in media_rows
        ]
        by_media.sort(key=lambda e: e.total_bytes, reverse=True)

        by_bucket = [
            StorageBreakdownEntry(
                key=str(r["quality_bucket"]),
                label=BUCKET_LABELS.get(r["quality_bucket"], str(r["quality_bucket"])),
                count=int(r["cnt"]),
                total_bytes=int(r["bytes"]),
            )
            for r in bucket_rows
        ]
        by_bucket.sort(key=lambda e: e.total_bytes, reverse=True)

        album_totals: dict[str, list[int]] = {}
        for r in album_rows:
            sz = int(r["size_bytes"] or 0)
            for alb in json.loads(r["albums_json"] or "[]"):
                if alb:
                    entry = album_totals.setdefault(str(alb), [0, 0])
                    entry[0] += 1
                    entry[1] += sz
        top_albums = [
            StorageBreakdownEntry(key=name, label=name, count=vals[0], total_bytes=vals[1])
            for name, vals in album_totals.items()
        ]
        top_albums.sort(key=lambda e: e.total_bytes, reverse=True)
        total_bytes = sum(e.total_bytes for e in by_media)
        return StorageBreakdownResponse(
            total_bytes=total_bytes,
            by_media_type=by_media,
            by_bucket=by_bucket,
            top_albums=top_albums[:10],
        )

    def find_upload_duplicate(self, *, filename: str, size_bytes: int) -> UploadDuplicateMatch | None:
        """Check whether an incoming upload file already exists in the scanned library."""
        clean_name = filename.strip().lower()
        if not clean_name:
            return None
        with self._connect() as conn:
            exact = conn.execute(
                """
                SELECT uuid, filename, date_iso, size_bytes FROM photos
                WHERE LOWER(filename) = ? AND size_bytes = ?
                LIMIT 1
                """,
                (clean_name, size_bytes),
            ).fetchone()
            if exact is not None:
                return UploadDuplicateMatch(
                    uuid=str(exact["uuid"]),
                    filename=str(exact["filename"]),
                    date_iso=str(exact["date_iso"] or ""),
                    size_bytes=int(exact["size_bytes"] or 0),
                    match_reason="Exact match (same name & file size)",
                )
            same_name = conn.execute(
                """
                SELECT uuid, filename, date_iso, size_bytes FROM photos
                WHERE LOWER(filename) = ?
                ORDER BY date_iso DESC
                LIMIT 1
                """,
                (clean_name,),
            ).fetchone()
            if same_name is not None:
                return UploadDuplicateMatch(
                    uuid=str(same_name["uuid"]),
                    filename=str(same_name["filename"]),
                    date_iso=str(same_name["date_iso"] or ""),
                    size_bytes=int(same_name["size_bytes"] or 0),
                    match_reason="Same filename (different file size)",
                )
            uploaded_exact = conn.execute(
                """
                SELECT id, filename, uploaded_at, size_bytes, target_album FROM upload_log
                WHERE LOWER(filename) = ? AND size_bytes = ?
                ORDER BY id DESC
                LIMIT 1
                """,
                (clean_name, size_bytes),
            ).fetchone()
            if uploaded_exact is not None:
                album_note = f" → {uploaded_exact['target_album']}" if uploaded_exact["target_album"] else ""
                return UploadDuplicateMatch(
                    uuid=f"UPLOAD-{uploaded_exact['id']}",
                    filename=str(uploaded_exact["filename"]),
                    date_iso=str(uploaded_exact["uploaded_at"] or ""),
                    size_bytes=int(uploaded_exact["size_bytes"] or 0),
                    match_reason=f"Already uploaded via dev-osx-photos{album_note}",
                )
            uploaded_name = conn.execute(
                """
                SELECT id, filename, uploaded_at, size_bytes, target_album FROM upload_log
                WHERE LOWER(filename) = ?
                ORDER BY id DESC
                LIMIT 1
                """,
                (clean_name,),
            ).fetchone()
            if uploaded_name is not None:
                album_note = f" → {uploaded_name['target_album']}" if uploaded_name["target_album"] else ""
                return UploadDuplicateMatch(
                    uuid=f"UPLOAD-{uploaded_name['id']}",
                    filename=str(uploaded_name["filename"]),
                    date_iso=str(uploaded_name["uploaded_at"] or ""),
                    size_bytes=int(uploaded_name["size_bytes"] or 0),
                    match_reason=f"Previously uploaded filename{album_note} (different size)",
                )
        return None

    def record_uploaded_files(
        self,
        *,
        entries: list[tuple[str, int, str]],
        target_album: str = "",
    ) -> None:
        """Persist imported (filename, size_bytes, file_path) so immediate re-checks catch duplicates."""
        if not entries:
            return
        now = datetime.now(timezone.utc).isoformat()
        clean_album = target_album.strip()
        with self._connect() as conn:
            conn.executemany(
                """
                INSERT INTO upload_log (filename, size_bytes, file_path, target_album, uploaded_at)
                VALUES (?, ?, ?, ?, ?)
                """,
                [(name, sz, fp, clean_album, now) for name, sz, fp in entries],
            )
            conn.commit()

    def get_on_this_day(self, *, month_day: str | None = None) -> OnThisDayResponse:
        """Return photos taken on today's MM-DD across previous years."""
        today = datetime.now(timezone.utc)
        target_md = month_day or today.strftime("%m-%d")
        current_year = str(today.year)
        with self._connect() as conn:
            rows = conn.execute(
                """
                SELECT * FROM photos
                WHERE media_type = 'photo' AND substr(date_iso, 6, 5) = ?
                ORDER BY date_iso DESC
                """,
                (target_md,),
            ).fetchall()

        by_year: dict[str, list[PhotoItem]] = {}
        for row in rows:
            item = self._row_to_item(row)
            yr = item.date_iso[:4] if len(item.date_iso) >= 4 else ""
            if not yr or (month_day is None and yr == current_year):
                continue
            by_year.setdefault(yr, []).append(item)

        groups = [
            OnThisDayYearGroup(year=yr, items=items[:12])
            for yr, items in sorted(by_year.items(), reverse=True)
        ]
        total = sum(len(g.items) for g in groups)
        return OnThisDayResponse(month_day=target_md, total_items=total, groups=groups)

    def get_places_summary(self, *, limit: int = 30) -> list[PlaceSummary]:
        """Aggregate photo/video counts, bytes, and coordinates by recognized place."""
        with self._connect() as conn:
            rows = conn.execute(
                """
                SELECT place_name,
                       COUNT(*) AS cnt,
                       COALESCE(SUM(size_bytes), 0) AS total_bytes,
                       COALESCE(SUM(CASE WHEN quality_bucket != 'keeper' THEN size_bytes ELSE 0 END), 0) AS rec_bytes,
                       AVG(latitude) AS avg_lat,
                       AVG(longitude) AS avg_lon
                FROM photos
                WHERE place_name IS NOT NULL AND place_name != ''
                GROUP BY place_name
                ORDER BY total_bytes DESC
                LIMIT ?
                """,
                (limit,),
            ).fetchall()

        return [
            PlaceSummary(
                place_name=str(r["place_name"]),
                count=int(r["cnt"]),
                total_bytes=int(r["total_bytes"]),
                recoverable_bytes=int(r["rec_bytes"]),
                latitude=float(r["avg_lat"]) if r["avg_lat"] is not None else None,
                longitude=float(r["avg_lon"]) if r["avg_lon"] is not None else None,
            )
            for r in rows
        ]

    def get_storage_forecast(self) -> StorageForecastResponse:
        """Compute monthly growth trend and projected months until next iCloud tier."""
        with self._connect() as conn:
            total_row = conn.execute(
                "SELECT COALESCE(SUM(size_bytes), 0) AS total FROM photos"
            ).fetchone()
            month_rows = conn.execute(
                """
                SELECT substr(date_iso, 1, 7) AS ym,
                       COUNT(*) AS cnt,
                       COALESCE(SUM(size_bytes), 0) AS added
                FROM photos
                WHERE length(date_iso) >= 7
                GROUP BY ym
                ORDER BY ym DESC
                LIMIT 12
                """
            ).fetchall()

        current_bytes = int(total_row["total"] or 0) if total_row else 0
        trend = [
            MonthlyGrowthPoint(month=str(r["ym"]), count=int(r["cnt"]), added_bytes=int(r["added"]))
            for r in reversed(month_rows)
        ]
        recent = trend[-6:] if trend else []
        avg_monthly = int(sum(p.added_bytes for p in recent) / len(recent)) if recent else 0

        gb = 1024 ** 3
        tiers = [
            ("50 GB", 50 * gb),
            ("200 GB", 200 * gb),
            ("2 TB", 2048 * gb),
            ("6 TB", 6144 * gb),
            ("12 TB", 12288 * gb),
        ]
        next_label, next_bytes = tiers[-1]
        for label, limit_b in tiers:
            if current_bytes < limit_b:
                next_label, next_bytes = label, limit_b
                break

        months_until = None
        if avg_monthly > 0 and current_bytes < next_bytes:
            months_until = round((next_bytes - current_bytes) / avg_monthly, 1)

        return StorageForecastResponse(
            current_bytes=current_bytes,
            avg_monthly_bytes=avg_monthly,
            next_tier_label=next_label,
            next_tier_bytes=next_bytes,
            months_until_full=months_until,
            monthly_trend=trend,
        )

    def get_vault_docs(self, *, limit: int = 80) -> list[PhotoItem]:
        """Return OCR-detected sensitive documents (IDs, passports, receipts, tickets)."""
        with self._connect() as conn:
            rows = conn.execute(
                """
                SELECT * FROM photos
                WHERE (doc_category IS NOT NULL AND doc_category != '')
                   OR LOWER(COALESCE(ocr_text, '')) LIKE '%passport%'
                   OR LOWER(COALESCE(ocr_text, '')) LIKE '%receipt%'
                   OR LOWER(COALESCE(ocr_text, '')) LIKE '%invoice%'
                   OR LOWER(COALESCE(ocr_text, '')) LIKE '%ticket%'
                   OR LOWER(COALESCE(ocr_text, '')) LIKE '%aadhaar%'
                   OR LOWER(COALESCE(ocr_text, '')) LIKE '%license%'
                ORDER BY date_iso DESC
                LIMIT ?
                """,
                (limit,),
            ).fetchall()
        return [self._row_to_item(r) for r in rows]

    def get_backup_plan(self, *, dest_dir: str) -> tuple[int, int, int, list[PhotoItem]]:
        """Return (unbacked_count, unbacked_bytes, already_backed_count, unbacked_items)."""
        with self._connect() as conn:
            backed_rows = conn.execute(
                "SELECT uuid FROM backup_log WHERE dest_dir = ?",
                (dest_dir,),
            ).fetchall()
            backed = {str(r["uuid"]) for r in backed_rows}
            photo_rows = conn.execute("SELECT * FROM photos ORDER BY date_iso DESC").fetchall()

        unbacked: list[PhotoItem] = []
        for row in photo_rows:
            item = self._row_to_item(row)
            if item.uuid not in backed:
                unbacked.append(item)
        return len(unbacked), sum(i.size_bytes for i in unbacked), len(backed), unbacked

    def record_backup_items(self, *, dest_dir: str, items: list[PhotoItem]) -> None:
        if not items:
            return
        now = datetime.now(timezone.utc).isoformat()
        with self._connect() as conn:
            conn.executemany(
                """
                INSERT INTO backup_log (uuid, dest_dir, backed_up_at, size_bytes)
                VALUES (?, ?, ?, ?)
                ON CONFLICT(uuid) DO UPDATE SET dest_dir = excluded.dest_dir, backed_up_at = excluded.backed_up_at
                """,
                [(i.uuid, dest_dir, now, i.size_bytes) for i in items],
            )
            conn.commit()

    def find_together_photos(
        self,
        *,
        persons: list[str],
        limit: int = 36,
    ) -> TogetherWithResponse:
        """Find shared photos containing ALL requested people, ranked by beauty_score."""
        needles = [p.strip().lower() for p in persons if p.strip()]
        if not needles:
            return TogetherWithResponse(persons=[], total_shared=0, year_counts={}, picks=[])

        _, all_picks = self.find_best_photos(person="", limit=5000, include_videos=False)
        matched: list[BestPhotoPick] = []
        year_counts: dict[str, int] = {}
        for pick in all_picks:
            low_persons = [p.lower() for p in pick.item.persons]
            if all(any(n in lp for lp in low_persons) for n in needles):
                matched.append(pick)
                if len(pick.item.date_iso) >= 4:
                    yr = pick.item.date_iso[:4]
                    year_counts[yr] = year_counts.get(yr, 0) + 1

        sorted_years = dict(sorted(year_counts.items()))
        return TogetherWithResponse(
            persons=persons,
            total_shared=len(matched),
            year_counts=sorted_years,
            picks=matched[:limit],
        )

    def dismiss_album_suggestion(self, suggestion_id: str) -> None:
        now = datetime.now(timezone.utc).isoformat()
        with self._connect() as conn:
            conn.execute(
                """
                INSERT INTO dismissed_album_suggestions (suggestion_id, dismissed_at)
                VALUES (?, ?)
                ON CONFLICT(suggestion_id) DO UPDATE SET dismissed_at = excluded.dismissed_at
                """,
                (suggestion_id.strip(), now),
            )

    def reset_dismissed_suggestions(self) -> int:
        with self._connect() as conn:
            cur = conn.execute("DELETE FROM dismissed_album_suggestions")
            return cur.rowcount

    def _get_dismissed_suggestions(self) -> set[str]:
        with self._connect() as conn:
            rows = conn.execute("SELECT suggestion_id FROM dismissed_album_suggestions").fetchall()
        return {str(r["suggestion_id"]) for r in rows}

    def suggest_albums_for_orphans(self, *, include_dismissed: bool = False) -> AlbumSuggestionsResponse:
        """Build situation-aware album proposals (trips, events, people, themes, docs) awaiting user approval."""
        with self._connect() as conn:
            rows = conn.execute(
                "SELECT photos.*, COALESCE(user_notes.note, '') AS user_note FROM photos LEFT JOIN user_notes ON user_notes.uuid = photos.uuid WHERE photos.albums_json = '[]' AND photos.triage_status != 'trash' ORDER BY photos.date_iso DESC"
            ).fetchall()

        orphans = [self._row_to_item(r) for r in rows]
        dismissed = set() if include_dismissed else self._get_dismissed_suggestions()
        hidden_people = self.get_hidden_person_names()

        # key -> (title, reason, category, list[PhotoItem])
        groups: dict[str, tuple[str, str, str, list[PhotoItem]]] = {}

        def _add(key: str, title: str, reason: str, category: str, item: PhotoItem) -> None:
            if key in dismissed:
                return
            entry = groups.setdefault(key, (title, reason, category, []))
            entry[3].append(item)

        situation_themes: list[tuple[str, str, str, set[str]]] = [
            ("celebrations", "Celebrations & Parties", "Grouped by celebration/party labels", {"birthday", "cake", "wedding", "party", "celebration", "festival", "concert", "fireworks"}),
            ("food_dining", "Food & Dining Out", "Grouped by food, restaurant & cafe moments", {"food", "dinner", "restaurant", "cafe", "lunch", "meal", "dessert", "coffee", "pizza", "drink"}),
            ("pets_animals", "Pets & Animals", "Grouped by pet & animal scenes", {"dog", "cat", "puppy", "kitten", "pet", "animal", "bird"}),
            ("nature_outdoors", "Nature, Beaches & Hills", "Grouped by outdoor & scenic landscape labels", {"beach", "ocean", "sea", "mountain", "sunset", "sunrise", "nature", "trail", "forest", "lake", "waterfall", "sky"}),
        ]

        day_buckets: dict[str, list[PhotoItem]] = {}

        for item in orphans:
            labels_lower = {lbl.lower() for lbl in item.labels}
            named = [p for p in item.persons if p and p != "_UNKNOWN_" and p not in hidden_people]

            if item.doc_category and item.doc_category != "none":
                _add("receipts_docs", "Receipts & Important Docs", "OCR detected receipt, ID, or document text", "docs", item)
                continue
            if item.ocr_text and any(k in item.ocr_text.lower() for k in ("receipt", "invoice", "passport", "ticket", "bill", "total")):
                _add("receipts_docs", "Receipts & Important Docs", "OCR detected receipt, ticket, or billing text", "docs", item)
                continue
            if item.is_screenshot:
                _add("screenshots_inbox", "Screenshots Inbox", "Un-albumed screenshots ready to organize or review", "docs", item)
                continue

            if item.is_favorite and len(item.date_iso) >= 4:
                yr = item.date_iso[:4]
                _add(f"favorites_{yr}", f"Favorites {yr}", f"Your favorited un-albumed highlights from {yr}", "favorites", item)

            if item.place_name and len(item.date_iso) >= 7:
                ym = item.date_iso[:7]
                _add(f"trip_{item.place_name}_{ym}", f"{item.place_name} ({ym})", f"Taken in {item.place_name} during {ym}", "trip", item)

            if len(named) >= 2:
                pair = sorted(named[:2])
                _add(f"together_{pair[0]}_{pair[1]}", f"{pair[0]} & {pair[1]}", "Shared un-albumed photos together", "people", item)
            elif len(named) == 1:
                p = named[0]
                _add(f"person_{p}", f"Moments with {p}", f"Un-albumed photos featuring {p}", "people", item)

            for tkey, ttitle, treason, twords in situation_themes:
                if labels_lower & twords:
                    _add(f"theme_{tkey}", ttitle, treason, "situation", item)
                    break

            if len(item.date_iso) >= 10:
                day_buckets.setdefault(item.date_iso[:10], []).append(item)

        for day_str, day_items in day_buckets.items():
            if len(day_items) >= 2:
                places = [i.place_name for i in day_items if i.place_name]
                title = f"{places[0]} — {day_str}" if places else f"Day Highlights • {day_str}"
                reason = f"{len(day_items)} un-albumed moments captured on {day_str}"
                for it in day_items:
                    _add(f"event_{day_str}", title, reason, "event", it)

        suggestions: list[SuggestedAlbum] = []
        for sid, (title, reason, category, items) in groups.items():
            min_count = 1 if category in {"docs", "trip", "favorites"} else 2
            if len(items) < min_count:
                continue
            unique_items = list({it.uuid: it for it in items}.values())
            unique_items.sort(key=lambda x: (not x.is_favorite, -(x.scores.overall or 0.0), x.date_iso))
            serial_items = sorted(unique_items, key=lambda x: (x.date_iso, x.filename))
            dates = sorted(it.date_iso[:10] for it in unique_items if len(it.date_iso) >= 10)
            date_range = (
                f"{dates[0]} → {dates[-1]}"
                if len(dates) >= 2 and dates[0] != dates[-1]
                else (dates[0] if dates else "")
            )
            suggestions.append(
                SuggestedAlbum(
                    suggestion_id=sid,
                    title=title,
                    reason=reason,
                    category=category,
                    count=len(unique_items),
                    total_bytes=sum(i.size_bytes for i in unique_items),
                    date_range=date_range,
                    cover_uuid=unique_items[0].uuid if unique_items else None,
                    sample_uuids=[i.uuid for i in unique_items[:6]],
                    uuids=[i.uuid for i in serial_items[:200]],
                )
            )

        category_rank = {"trip": 0, "event": 1, "people": 2, "situation": 3, "favorites": 4, "docs": 5}
        suggestions.sort(key=lambda s: (category_rank.get(s.category, 9), -s.count, -s.total_bytes))
        return AlbumSuggestionsResponse(
            total_un_albumed=len(orphans),
            dismissed_count=len(self._get_dismissed_suggestions()),
            suggestions=suggestions[:30],
        )

    def evaluate_delete_readiness(self, uuids: list[str]) -> DeleteReadinessResponse:
        """Compute a 0-100 safety confidence score before deleting a batch."""
        items = self.get_items_by_uuids(uuids) if uuids else [
            self._row_to_item(r)
            for r in self._connect().execute("SELECT * FROM photos WHERE triage_status = 'trash'").fetchall()
        ]
        if not items:
            return DeleteReadinessResponse(total_count=0, safe_score=100, flagged_count=0, warnings=[])

        flagged = 0
        warnings: list[str] = []
        for item in items:
            reasons: list[str] = []
            if item.is_favorite:
                reasons.append("Favorite")
            if item.persons:
                reasons.append(f"Person ({item.persons[0]})")
            if item.albums:
                reasons.append(f"Album ({item.albums[0]})")
            if item.doc_category:
                reasons.append(f"Doc ({item.doc_category})")
            if reasons:
                flagged += 1
                if len(warnings) < 8:
                    warnings.append(f"{item.filename}: {', '.join(reasons)}")

        penalty = (flagged / len(items)) * 100.0
        safe_score = max(0, min(100, int(round(100.0 - penalty))))
        return DeleteReadinessResponse(
            total_count=len(items),
            safe_score=safe_score,
            flagged_count=flagged,
            warnings=warnings,
        )

    def pick_super_winner(self, uuids: list[str]) -> SuperWinnerResponse:
        """Rank candidate UUIDs and explain clearly why the top shot wins."""
        items = self.get_items_by_uuids(uuids)
        if not items:
            return SuperWinnerResponse(winner_uuid=None, explanation="No candidate items provided.", ranked=[])
        _, all_picks = self.find_best_photos(person="", limit=5000, include_videos=True)
        by_uuid = {p.item.uuid: p for p in all_picks}
        ranked: list[BestPhotoPick] = []
        for item in items:
            if item.uuid in by_uuid:
                ranked.append(by_uuid[item.uuid])
            else:
                base = int(round(max(0.0, min(100.0, (item.scores.overall or 0.4) * 100.0))))
                ranked.append(BestPhotoPick(item=item, beauty_score=base, highlights=["Quality Score"]))
        ranked.sort(key=lambda p: p.beauty_score, reverse=True)
        winner = ranked[0]
        runner_up = ranked[1] if len(ranked) > 1 else None
        gap = (winner.beauty_score - runner_up.beauty_score) if runner_up else winner.beauty_score
        reasons = ", ".join(winner.highlights) if winner.highlights else "best overall quality"
        explanation = (
            f"Pick {winner.item.filename} ({winner.beauty_score}/100, +{gap} pts ahead) — {reasons}."
        )
        return SuperWinnerResponse(
            winner_uuid=winner.item.uuid,
            explanation=explanation,
            ranked=ranked,
        )

    def get_hidden_person_names(self) -> set[str]:
        with self._connect() as conn:
            rows = conn.execute(
                "SELECT name FROM person_prefs WHERE visibility IN ('hidden', 'hidden_permanent')"
            ).fetchall()
        return {str(r["name"]) for r in rows}

    def set_person_visibility(self, name: str, visibility: PersonVisibility) -> None:
        now = datetime.now(timezone.utc).isoformat()
        with self._connect() as conn:
            conn.execute(
                """
                INSERT INTO person_prefs (name, visibility, alias, ios_synced, updated_at)
                VALUES (?, ?, '', 0, ?)
                ON CONFLICT(name) DO UPDATE SET
                    visibility = excluded.visibility,
                    ios_synced = CASE WHEN excluded.visibility = 'visible' THEN 0 ELSE person_prefs.ios_synced END,
                    updated_at = excluded.updated_at
                """,
                (name.strip(), visibility, now),
            )
            conn.commit()

    def set_person_ios_synced(self, name: str, ios_synced: bool) -> None:
        now = datetime.now(timezone.utc).isoformat()
        with self._connect() as conn:
            conn.execute(
                """
                INSERT INTO person_prefs (name, visibility, alias, ios_synced, updated_at)
                VALUES (?, 'hidden', '', ?, ?)
                ON CONFLICT(name) DO UPDATE SET ios_synced = excluded.ios_synced, updated_at = excluded.updated_at
                """,
                (name.strip(), 1 if ios_synced else 0, now),
            )
            conn.commit()

    @staticmethod
    def _parse_aliases(raw: str) -> list[str]:
        """Parse multiple nicknames separated by '/', ',', or '|'."""
        import re as _re

        out: list[str] = []
        seen: set[str] = set()
        for part in _re.split(r"[,/|]+", raw or ""):
            cleaned = part.strip()
            low = cleaned.lower()
            if not cleaned or cleaned == "_UNKNOWN_" or low in seen:
                continue
            seen.add(low)
            out.append(cleaned)
        return out

    @classmethod
    def _split_name_and_aliases(cls, raw: str) -> tuple[str, list[str]]:
        """Split 'Sunil / Husband / Pati' into ('Sunil', ['Husband', 'Pati'])."""
        parts = cls._parse_aliases(raw)
        if not parts:
            return "", []
        return parts[0], parts[1:]

    def get_person_alias_maps(self) -> tuple[dict[str, str], dict[str, list[str]]]:
        """Return (alias_lower -> primary_name, primary_lower -> [aliases])."""
        with self._connect() as conn:
            rows = conn.execute("SELECT name, alias FROM person_prefs WHERE alias != ''").fetchall()
        alias_to_primary: dict[str, str] = {}
        primary_to_aliases: dict[str, list[str]] = {}
        for r in rows:
            primary = str(r["name"] or "").strip()
            if not primary:
                continue
            aliases = [
                a for a in self._parse_aliases(str(r["alias"] or ""))
                if a.lower() != primary.lower()
            ]
            if aliases:
                primary_to_aliases[primary.lower()] = aliases
                for a in aliases:
                    alias_to_primary[a.lower()] = primary
        return alias_to_primary, primary_to_aliases

    def set_person_alias(self, name: str, alias: str) -> None:
        now = datetime.now(timezone.utc).isoformat()
        clean_name = name.strip()
        aliases = [a for a in self._parse_aliases(alias) if a.lower() != clean_name.lower()]
        stored = ", ".join(aliases)
        with self._connect() as conn:
            conn.execute(
                """
                INSERT INTO person_prefs (name, visibility, alias, updated_at)
                VALUES (?, 'visible', ?, ?)
                ON CONFLICT(name) DO UPDATE SET alias = excluded.alias, updated_at = excluded.updated_at
                """,
                (clean_name, stored, now),
            )
            conn.commit()

    def tag_person(
        self,
        uuids: list[str],
        name: str,
        *,
        replace_unknown: bool = True,
    ) -> tuple[int, dict[str, list[str]]]:
        """Tag one or more photos with a person name (supports 'Sunil / Husband / Pati' aliases)."""
        clean_name, extra_aliases = self._split_name_and_aliases(name)
        if not clean_name or clean_name == "_UNKNOWN_":
            raise ValueError("Please enter a real person name.")
        unique_uuids = list(dict.fromkeys(u.strip() for u in uuids if u and u.strip()))
        if not unique_uuids:
            return 0, {}

        now = datetime.now(timezone.utc).isoformat()
        updated_map: dict[str, list[str]] = {}
        with self._connect() as conn:
            placeholders = ",".join("?" for _ in unique_uuids)
            rows = conn.execute(
                f"SELECT uuid, persons_json FROM photos WHERE uuid IN ({placeholders})",
                unique_uuids,
            ).fetchall()
            for row in rows:
                uid = str(row["uuid"])
                persons = [str(p).strip() for p in json.loads(row["persons_json"] or "[]") if str(p).strip()]
                if replace_unknown:
                    persons = [p for p in persons if p != "_UNKNOWN_"]
                if clean_name not in persons:
                    persons.append(clean_name)
                deduped = list(dict.fromkeys(persons))
                conn.execute(
                    "UPDATE photos SET persons_json = ? WHERE uuid = ?",
                    (json.dumps(deduped), uid),
                )
                conn.execute(
                    """
                    INSERT INTO user_person_tags (uuid, name, replace_unknown, updated_at)
                    VALUES (?, ?, ?, ?)
                    ON CONFLICT(uuid, name) DO UPDATE SET
                        replace_unknown = excluded.replace_unknown,
                        updated_at = excluded.updated_at
                    """,
                    (uid, clean_name, 1 if replace_unknown else 0, now),
                )
                updated_map[uid] = deduped
            if extra_aliases:
                existing_row = conn.execute(
                    "SELECT alias FROM person_prefs WHERE name = ?",
                    (clean_name,),
                ).fetchone()
                merged = self._parse_aliases(
                    f"{existing_row['alias'] if existing_row else ''}, {', '.join(extra_aliases)}"
                )
                merged = [a for a in merged if a.lower() != clean_name.lower()]
                conn.execute(
                    """
                    INSERT INTO person_prefs (name, visibility, alias, updated_at)
                    VALUES (?, 'visible', ?, ?)
                    ON CONFLICT(name) DO UPDATE SET alias = excluded.alias, updated_at = excluded.updated_at
                    """,
                    (clean_name, ", ".join(merged), now),
                )
            conn.commit()
        return len(updated_map), updated_map

    def untag_person(self, uuid: str, name: str) -> list[str]:
        """Remove a person tag from a single photo inside dev-osx-photos."""
        clean_name = name.strip()
        with self._connect() as conn:
            row = conn.execute(
                "SELECT persons_json FROM photos WHERE uuid = ?",
                (uuid,),
            ).fetchone()
            if row is None:
                raise KeyError(uuid)
            persons = [str(p).strip() for p in json.loads(row["persons_json"] or "[]") if str(p).strip()]
            updated = [p for p in persons if p != clean_name]
            conn.execute(
                "UPDATE photos SET persons_json = ? WHERE uuid = ?",
                (json.dumps(updated), uuid),
            )
            conn.execute(
                "DELETE FROM user_person_tags WHERE uuid = ? AND LOWER(name) = LOWER(?)",
                (uuid, clean_name),
            )
            conn.commit()
        return updated

    def rename_person(self, old_name: str, new_name: str) -> int:
        """Rename a named person across cached photos, tags, prefs, and future re-scans."""
        old_clean = old_name.strip()
        new_clean = new_name.strip()
        if not old_clean or not new_clean:
            raise ValueError("Both old and new names are required.")
        if old_clean == "_UNKNOWN_":
            raise ValueError(
                "Cannot rename all unnamed faces at once. Open specific photos or multi-select them and use Name Person instead."
            )
        if new_clean == "_UNKNOWN_":
            raise ValueError("Please choose a valid person name.")
        if old_clean == new_clean:
            return 0

        now = datetime.now(timezone.utc).isoformat()
        updated = 0
        with self._connect() as conn:
            rows = conn.execute(
                "SELECT uuid, persons_json FROM photos WHERE persons_json LIKE ?",
                (f"%{old_clean}%",),
            ).fetchall()
            for row in rows:
                uid = str(row["uuid"])
                persons = [str(p).strip() for p in json.loads(row["persons_json"] or "[]") if str(p).strip()]
                if not any(p.lower() == old_clean.lower() for p in persons):
                    continue
                next_persons = list(
                    dict.fromkeys(
                        new_clean if p.lower() == old_clean.lower() else p
                        for p in persons
                    )
                )
                conn.execute(
                    "UPDATE photos SET persons_json = ? WHERE uuid = ?",
                    (json.dumps(next_persons), uid),
                )
                updated += 1

            # Update user_person_tags (avoid PK collisions if photo already has new_clean).
            tag_rows = conn.execute(
                "SELECT uuid, replace_unknown FROM user_person_tags WHERE LOWER(name) = LOWER(?)",
                (old_clean,),
            ).fetchall()
            for tr in tag_rows:
                conn.execute(
                    """
                    INSERT OR IGNORE INTO user_person_tags (uuid, name, replace_unknown, updated_at)
                    VALUES (?, ?, ?, ?)
                    """,
                    (str(tr["uuid"]), new_clean, int(tr["replace_unknown"]), now),
                )
            conn.execute(
                "DELETE FROM user_person_tags WHERE LOWER(name) = LOWER(?)",
                (old_clean,),
            )

            # Persist chained rename mapping so future Apple Photos re-scans keep new_clean.
            conn.execute(
                "UPDATE person_renames SET new_name = ?, updated_at = ? WHERE LOWER(new_name) = LOWER(?)",
                (new_clean, now, old_clean),
            )
            conn.execute(
                """
                INSERT INTO person_renames (old_name, new_name, updated_at)
                VALUES (?, ?, ?)
                ON CONFLICT(old_name) DO UPDATE SET
                    new_name = excluded.new_name,
                    updated_at = excluded.updated_at
                """,
                (old_clean, new_clean, now),
            )

            # Migrate person_prefs row if present (visibility / ios_synced).
            old_pref = conn.execute(
                "SELECT visibility, ios_synced FROM person_prefs WHERE name = ?",
                (old_clean,),
            ).fetchone()
            if old_pref is not None:
                conn.execute(
                    """
                    INSERT OR IGNORE INTO person_prefs (name, visibility, alias, ios_synced, updated_at)
                    VALUES (?, ?, '', ?, ?)
                    """,
                    (new_clean, str(old_pref["visibility"]), int(old_pref["ios_synced"]), now),
                )
                conn.execute("DELETE FROM person_prefs WHERE name = ?", (old_clean,))
            conn.commit()
        return updated

    def upsert_face_clusters(self, clusters: list[dict[str, object]]) -> int:
        """Persist Apple Photos ZPERSON face clusters while keeping user-assigned names & skips."""
        now = datetime.now(timezone.utc).isoformat()
        with self._connect() as conn:
            for c in clusters:
                cid = str(c["cluster_id"]).strip()
                if not cid:
                    continue
                photo_uuids = list(c.get("photo_uuids") or [])
                sample_uuids = list(c.get("sample_uuids") or photo_uuids[:6])
                conn.execute(
                    """
                    INSERT INTO detected_face_clusters (
                        cluster_id, original_name, assigned_name, skipped,
                        sample_uuid, face_cx, face_cy, face_size,
                        photo_count, photo_uuids_json, sample_uuids_json, updated_at
                    ) VALUES (?, ?, '', 0, ?, ?, ?, ?, ?, ?, ?, ?)
                    ON CONFLICT(cluster_id) DO UPDATE SET
                        original_name = excluded.original_name,
                        sample_uuid = excluded.sample_uuid,
                        face_cx = excluded.face_cx,
                        face_cy = excluded.face_cy,
                        face_size = excluded.face_size,
                        photo_count = excluded.photo_count,
                        photo_uuids_json = excluded.photo_uuids_json,
                        sample_uuids_json = excluded.sample_uuids_json,
                        updated_at = excluded.updated_at
                    """,
                    (
                        cid,
                        str(c.get("original_name") or ""),
                        str(c.get("sample_uuid") or ""),
                        c.get("face_cx"),
                        c.get("face_cy"),
                        c.get("face_size"),
                        int(c.get("photo_count") or len(photo_uuids)),
                        json.dumps(photo_uuids),
                        json.dumps(sample_uuids),
                        now,
                    ),
                )
            conn.commit()
        return len(clusters)

    def get_face_cluster(self, cluster_id: str) -> dict[str, object] | None:
        with self._connect() as conn:
            row = conn.execute(
                "SELECT * FROM detected_face_clusters WHERE cluster_id = ?",
                (cluster_id,),
            ).fetchone()
        if row is None:
            return None
        return {
            "cluster_id": str(row["cluster_id"]),
            "original_name": str(row["original_name"] or ""),
            "assigned_name": str(row["assigned_name"] or ""),
            "skipped": bool(row["skipped"]),
            "sample_uuid": str(row["sample_uuid"] or ""),
            "face_cx": row["face_cx"],
            "face_cy": row["face_cy"],
            "face_size": row["face_size"],
            "photo_count": int(row["photo_count"] or 0),
            "photo_uuids": json.loads(row["photo_uuids_json"] or "[]"),
            "sample_uuids": json.loads(row["sample_uuids_json"] or "[]"),
        }

    def list_face_clusters(
        self,
        *,
        include_named: bool = False,
        include_skipped: bool = False,
        limit: int = 80,
    ) -> dict[str, object]:
        with self._connect() as conn:
            rows = conn.execute(
                "SELECT * FROM detected_face_clusters ORDER BY photo_count DESC"
            ).fetchall()
        unnamed_count = 0
        named_count = 0
        skipped_count = 0
        items: list[dict[str, object]] = []
        for r in rows:
            orig = str(r["original_name"] or "").strip()
            assigned = str(r["assigned_name"] or "").strip()
            is_skipped = bool(r["skipped"])
            effective_name = assigned or orig
            is_named = bool(effective_name and effective_name != "_UNKNOWN_")
            if is_skipped:
                skipped_count += 1
            elif is_named:
                named_count += 1
            else:
                unnamed_count += 1

            if is_skipped and not include_skipped:
                continue
            if is_named and not include_named:
                continue
            if len(items) < limit:
                items.append(
                    {
                        "cluster_id": str(r["cluster_id"]),
                        "display_name": effective_name,
                        "is_named": is_named,
                        "skipped": is_skipped,
                        "sample_uuid": str(r["sample_uuid"] or ""),
                        "face_cx": r["face_cx"],
                        "face_cy": r["face_cy"],
                        "face_size": r["face_size"],
                        "photo_count": int(r["photo_count"] or 0),
                        "sample_uuids": json.loads(r["sample_uuids_json"] or "[]"),
                    }
                )
        return {
            "total_clusters": len(rows),
            "unnamed_count": unnamed_count,
            "named_count": named_count,
            "skipped_count": skipped_count,
            "clusters": items,
        }

    def name_face_cluster(self, cluster_id: str, name: str) -> tuple[str, int]:
        """Assign a name to a detected face cluster and tag all of its photos in one click."""
        clean_name = name.strip()
        if not clean_name or clean_name == "_UNKNOWN_":
            raise ValueError("Please enter a real person name.")
        cluster = self.get_face_cluster(cluster_id)
        if cluster is None:
            raise KeyError(cluster_id)
        now = datetime.now(timezone.utc).isoformat()
        with self._connect() as conn:
            conn.execute(
                "UPDATE detected_face_clusters SET assigned_name = ?, skipped = 0, updated_at = ? WHERE cluster_id = ?",
                (clean_name, now, cluster_id),
            )
            conn.commit()
        photo_uuids = list(cluster["photo_uuids"])
        updated_count, _ = self.tag_person(photo_uuids, clean_name, replace_unknown=True)
        return clean_name, updated_count

    def skip_face_cluster(self, cluster_id: str, *, skipped: bool = True) -> None:
        now = datetime.now(timezone.utc).isoformat()
        with self._connect() as conn:
            conn.execute(
                "UPDATE detected_face_clusters SET skipped = ?, updated_at = ? WHERE cluster_id = ?",
                (1 if skipped else 0, now, cluster_id),
            )
            conn.commit()

    def list_people_profiles(self, *, include_unknown: bool = False) -> list[PersonProfile]:
        """Build person profiles with best sample photo UUID, counts, alias, and hide state."""
        with self._connect() as conn:
            pref_rows = conn.execute(
                "SELECT name, visibility, alias, ios_synced FROM person_prefs"
            ).fetchall()
            prefs = {
                str(r["name"]): (str(r["visibility"]), str(r["alias"] or ""), bool(r["ios_synced"]))
                for r in pref_rows
            }
            photo_rows = conn.execute(
                "SELECT uuid, persons_json, size_bytes, quality_tier, scores_json, is_favorite FROM photos WHERE persons_json != '[]'"
            ).fetchall()
            cluster_rows = conn.execute(
                "SELECT cluster_id, assigned_name, original_name, photo_count FROM detected_face_clusters ORDER BY photo_count DESC"
            ).fetchall()
        cluster_by_name: dict[str, str] = {}
        for cr in cluster_rows:
            eff = str(cr["assigned_name"] or cr["original_name"] or "").strip().lower()
            if eff and eff != "_unknown_" and eff not in cluster_by_name:
                cluster_by_name[eff] = str(cr["cluster_id"])

        agg: dict[str, dict[str, object]] = {}
        for row in photo_rows:
            persons = json.loads(row["persons_json"] or "[]")
            if not persons:
                continue
            tier = str(row["quality_tier"] or "unscored")
            sz = int(row["size_bytes"] or 0)
            fav_boost = 1.0 if row["is_favorite"] else 0.0
            try:
                overall = float(json.loads(row["scores_json"] or "{}").get("overall") or 0.0)
            except Exception:
                overall = 0.0
            sample_score = overall + fav_boost
            uuid = str(row["uuid"])

            for raw_name in persons:
                name = str(raw_name).strip()
                if not name:
                    continue
                if not include_unknown and name == "_UNKNOWN_":
                    continue
                entry = agg.get(name)
                if entry is None:
                    entry = {
                        "total_count": 0,
                        "total_bytes": 0,
                        "best_count": 0,
                        "worst_count": 0,
                        "sample_uuid": uuid,
                        "sample_score": sample_score,
                    }
                    agg[name] = entry
                entry["total_count"] = int(entry["total_count"]) + 1
                entry["total_bytes"] = int(entry["total_bytes"]) + sz
                if tier == "best":
                    entry["best_count"] = int(entry["best_count"]) + 1
                elif tier == "worst":
                    entry["worst_count"] = int(entry["worst_count"]) + 1
                if sample_score > float(entry["sample_score"]):
                    entry["sample_score"] = sample_score
                    entry["sample_uuid"] = uuid

        profiles: list[PersonProfile] = []
        for name, entry in agg.items():
            vis_raw, alias_raw, ios_synced = prefs.get(name, ("visible", "", False))
            aliases = [a for a in self._parse_aliases(alias_raw) if a.lower() != name.lower()]
            vis: PersonVisibility = (
                vis_raw if vis_raw in ("visible", "hidden", "hidden_permanent") else "visible"  # type: ignore[assignment]
            )
            # Keep single-alias display_name backward compatible; for multiple nicknames keep primary name crisp.
            display = aliases[0] if len(aliases) == 1 else name
            profiles.append(
                PersonProfile(
                    name=name,
                    display_name=display,
                    aliases=aliases,
                    visibility=vis,
                    ios_synced=ios_synced,
                    total_count=int(entry["total_count"]),
                    total_bytes=int(entry["total_bytes"]),
                    best_count=int(entry["best_count"]),
                    worst_count=int(entry["worst_count"]),
                    sample_uuid=str(entry["sample_uuid"]) if entry["sample_uuid"] else None,
                    cluster_id=cluster_by_name.get(name.lower()),
                )
            )
        profiles.sort(key=lambda p: (p.visibility != "visible", -p.total_count, p.display_name.lower()))
        return profiles

    def delete_photos(self, uuids: list[str]) -> int:
        if not uuids:
            return 0
        placeholders = ",".join("?" for _ in uuids)
        with self._connect() as conn:
            cursor = conn.execute(
                f"DELETE FROM photos WHERE uuid IN ({placeholders})",
                uuids,
            )
            return cursor.rowcount

    def update_ai_metadata(
        self,
        uuid: str,
        *,
        ocr_text: str | None = None,
        doc_category: str | None = None,
        ai_verdict: str | None = None,
        ai_reason: str | None = None,
        ai_model: str | None = None,
        ai_caption: str | None = None,
        visual_tags: list[str] | None = None,
        face_metrics: dict[str, float] | None = None,
        extra_labels: list[str] | None = None,
    ) -> None:
        with self._connect() as conn:
            row = conn.execute(
                "SELECT visual_tags_json, face_metrics_json, labels_json FROM photos WHERE uuid = ?",
                (uuid,),
            ).fetchone()
            merged_tags = None
            if visual_tags is not None and row is not None:
                existing_tags = json.loads(row["visual_tags_json"] or "[]")
                merged_tags = json.dumps(sorted(set(existing_tags) | set(visual_tags)))
            merged_labels = None
            if extra_labels and row is not None:
                existing_labels = json.loads(row["labels_json"] or "[]")
                merged_labels = json.dumps(list(dict.fromkeys([*existing_labels, *extra_labels])))
            metrics_json = json.dumps(face_metrics) if face_metrics is not None else None
            conn.execute(
                """
                UPDATE photos
                SET ocr_text = COALESCE(?, ocr_text),
                    doc_category = COALESCE(?, doc_category),
                    ai_verdict = COALESCE(?, ai_verdict),
                    ai_reason = COALESCE(?, ai_reason),
                    ai_model = COALESCE(?, ai_model),
                    ai_caption = COALESCE(?, ai_caption),
                    visual_tags_json = COALESCE(?, visual_tags_json),
                    face_metrics_json = COALESCE(?, face_metrics_json),
                    labels_json = COALESCE(?, labels_json)
                WHERE uuid = ?
                """,
                (
                    ocr_text,
                    doc_category,
                    ai_verdict,
                    ai_reason,
                    ai_model,
                    ai_caption,
                    merged_tags,
                    metrics_json,
                    merged_labels,
                    uuid,
                ),
            )

    def list_facets(self) -> FacetsResponse:
        """Return distinct albums, recognized people, situations/labels, places, and years."""
        albums = [a.name for a in self.list_albums()]
        with self._connect() as conn:
            person_rows = conn.execute(
                """
                SELECT
                    p_name.value AS person_name,
                    p.quality_tier AS quality_tier,
                    COUNT(*) AS cnt,
                    COALESCE(SUM(p.size_bytes), 0) AS bytes
                FROM photos p, json_each(p.persons_json) AS p_name
                GROUP BY p_name.value, p.quality_tier
                """
            ).fetchall()
            label_rows = conn.execute(
                """
                SELECT l.value AS label_name, COUNT(*) AS cnt
                FROM photos p, json_each(p.labels_json) AS l
                GROUP BY l.value
                ORDER BY cnt DESC, l.value ASC
                LIMIT 30
                """
            ).fetchall()
            place_rows = conn.execute(
                """
                SELECT place_name, COUNT(*) AS cnt
                FROM photos
                WHERE place_name IS NOT NULL AND place_name != ''
                GROUP BY place_name
                ORDER BY cnt DESC, place_name ASC
                LIMIT 30
                """
            ).fetchall()
            year_rows = conn.execute(
                """
                SELECT DISTINCT substr(date_iso, 1, 4) AS yr
                FROM photos
                WHERE length(date_iso) >= 4
                ORDER BY yr DESC
                """
            ).fetchall()

        by_person: dict[str, dict[str, int]] = {}
        for row in person_rows:
            name = str(row["person_name"])
            if not name or name == "_UNKNOWN_":
                continue
            stats = by_person.setdefault(
                name,
                {"total_count": 0, "total_bytes": 0, "worst_count": 0, "bad_count": 0},
            )
            cnt = int(row["cnt"])
            stats["total_count"] += cnt
            stats["total_bytes"] += int(row["bytes"])
            if row["quality_tier"] == "worst":
                stats["worst_count"] += cnt
            elif row["quality_tier"] == "bad":
                stats["bad_count"] += cnt

        _, primary_to_aliases = self.get_person_alias_maps()
        persons = [
            PersonSummary(
                name=name,
                total_count=s["total_count"],
                total_bytes=s["total_bytes"],
                worst_count=s["worst_count"],
                bad_count=s["bad_count"],
                aliases=primary_to_aliases.get(name.lower(), []),
            )
            for name, s in by_person.items()
        ]
        persons.sort(key=lambda p: (-p.total_count, p.name.lower()))

        return FacetsResponse(
            albums=albums,
            persons=persons,
            situations=[str(r["label_name"]) for r in label_rows],
            places=[str(r["place_name"]) for r in place_rows],
            years=[str(r["yr"]) for r in year_rows],
        )

    def replace_clusters(self, clusters: list[PhotoCluster]) -> None:
        with self._connect() as conn:
            conn.execute("DELETE FROM clusters")
            rows = [
                (
                    c.cluster_id,
                    c.title,
                    c.captured_at,
                    c.winner_uuid,
                    json.dumps(c.extra_uuids),
                    json.dumps([item.uuid for item in c.items]),
                    c.recoverable_bytes,
                    c.ai_pick_uuid,
                    c.ai_pick_reason,
                )
                for c in clusters
            ]
            conn.executemany(
                """
                INSERT INTO clusters (
                    cluster_id, title, captured_at, winner_uuid,
                    extra_uuids_json, member_uuids_json, recoverable_bytes,
                    ai_pick_uuid, ai_pick_reason
                ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
                """,
                rows,
            )

    def list_clusters(self) -> list[PhotoCluster]:
        with self._connect() as conn:
            rows = conn.execute(
                "SELECT * FROM clusters ORDER BY recoverable_bytes DESC"
            ).fetchall()

        result: list[PhotoCluster] = []
        for row in rows:
            member_uuids = json.loads(row["member_uuids_json"])
            items = self.get_items_by_uuids(member_uuids)
            item_map = {i.uuid: i for i in items}
            ordered_items = [item_map[u] for u in member_uuids if u in item_map]
            if len(ordered_items) < 2:
                continue
            extra_uuids = [u for u in json.loads(row["extra_uuids_json"]) if u in item_map]
            recoverable = sum(item_map[u].size_bytes for u in extra_uuids)
            result.append(
                PhotoCluster(
                    cluster_id=row["cluster_id"],
                    title=row["title"],
                    captured_at=row["captured_at"],
                    winner_uuid=row["winner_uuid"] if row["winner_uuid"] in item_map else ordered_items[0].uuid,
                    extra_uuids=extra_uuids,
                    recoverable_bytes=recoverable,
                    ai_pick_uuid=row["ai_pick_uuid"],
                    ai_pick_reason=row["ai_pick_reason"],
                    items=ordered_items,
                )
            )
        return result

    def get_cluster(self, cluster_id: str) -> PhotoCluster | None:
        for cluster in self.list_clusters():
            if cluster.cluster_id == cluster_id:
                return cluster
        return None

    def update_cluster_ai_pick(self, cluster_id: str, pick_uuid: str, reason: str) -> None:
        with self._connect() as conn:
            conn.execute(
                "UPDATE clusters SET ai_pick_uuid = ?, ai_pick_reason = ? WHERE cluster_id = ?",
                (pick_uuid, reason, cluster_id),
            )

    def get_year_analytics(self) -> list[YearStats]:
        with self._connect() as conn:
            rows = conn.execute(
                """
                SELECT
                    CASE WHEN length(date_iso) >= 4 THEN substr(date_iso, 1, 4) ELSE 'Unknown' END AS yr,
                    COUNT(*) AS total_count,
                    COALESCE(SUM(size_bytes), 0) AS total_bytes,
                    COALESCE(SUM(CASE WHEN quality_bucket != 'keeper' AND triage_status != 'keep' AND triage_status != 'protect' THEN size_bytes ELSE 0 END), 0) AS recoverable_bytes,
                    COALESCE(SUM(CASE WHEN quality_tier = 'worst' THEN 1 ELSE 0 END), 0) AS worst_count,
                    COALESCE(SUM(CASE WHEN quality_tier = 'bad' THEN 1 ELSE 0 END), 0) AS bad_count,
                    COALESCE(SUM(CASE WHEN quality_tier = 'average' THEN 1 ELSE 0 END), 0) AS average_count,
                    COALESCE(SUM(CASE WHEN quality_tier = 'best' THEN 1 ELSE 0 END), 0) AS best_count
                FROM photos
                GROUP BY yr
                ORDER BY yr DESC
                """
            ).fetchall()

        return [
            YearStats(
                year=row["yr"],
                total_count=int(row["total_count"]),
                total_bytes=int(row["total_bytes"]),
                recoverable_bytes=int(row["recoverable_bytes"]),
                worst_count=int(row["worst_count"]),
                bad_count=int(row["bad_count"]),
                average_count=int(row["average_count"]),
                best_count=int(row["best_count"]),
            )
            for row in rows
        ]

    def build_goal_plan(
        self,
        *,
        target_bytes: int,
        allowed_buckets: set[str],
    ) -> tuple[list[PhotoItem], int]:
        if not allowed_buckets:
            return [], 0
        placeholders = ",".join("?" for _ in allowed_buckets)
        with self._connect() as conn:
            rows = conn.execute(
                f"""
                SELECT * FROM photos
                WHERE quality_bucket IN ({placeholders})
                  AND triage_status NOT IN ('keep', 'protect')
                ORDER BY roi_score DESC, size_bytes DESC
                """,
                list(allowed_buckets),
            ).fetchall()

        selected: list[PhotoItem] = []
        accumulated = 0
        for row in rows:
            item = self._row_to_item(row)
            selected.append(item)
            accumulated += item.size_bytes
            if accumulated >= target_bytes:
                break
        return selected, accumulated

    def list_all_photos(self) -> list[PhotoItem]:
        """Load all cached photos ordered chronologically."""
        with self._connect() as conn:
            rows = conn.execute(
                "SELECT photos.*, COALESCE(user_notes.note, '') AS user_note FROM photos LEFT JOIN user_notes ON user_notes.uuid = photos.uuid ORDER BY photos.date_iso ASC, photos.filename ASC"
            ).fetchall()
        return [self._row_to_item(r) for r in rows]

    def record_deletion_audit(
        self,
        *,
        deleted_count: int,
        total_bytes: int,
        simulated: bool,
        filenames: list[str],
        reasons: list[str],
    ) -> None:
        """Persist a permanent audit entry whenever items are deleted or simulated."""
        now_iso = datetime.now(timezone.utc).isoformat()
        with self._connect() as conn:
            conn.execute(
                """
                INSERT INTO deletion_audit (
                    deleted_at, deleted_count, total_bytes, simulated, filenames_json, reasons_json
                ) VALUES (?, ?, ?, ?, ?, ?)
                """,
                (
                    now_iso,
                    deleted_count,
                    total_bytes,
                    int(simulated),
                    json.dumps(filenames[:25]),
                    json.dumps(reasons[:10]),
                ),
            )

    def list_audit_log(self, limit: int = 50) -> tuple[list[AuditLogEntry], int, int]:
        """Return recent deletion batches and cumulative lifetime reclaimed stats."""
        with self._connect() as conn:
            totals = conn.execute(
                """
                SELECT
                    COALESCE(SUM(CASE WHEN simulated = 0 THEN deleted_count ELSE 0 END), 0) AS real_count,
                    COALESCE(SUM(CASE WHEN simulated = 0 THEN total_bytes ELSE 0 END), 0) AS real_bytes
                FROM deletion_audit
                """
            ).fetchone()
            rows = conn.execute(
                "SELECT * FROM deletion_audit ORDER BY id DESC LIMIT ?",
                (limit,),
            ).fetchall()

        entries = [
            AuditLogEntry(
                id=int(row["id"]),
                deleted_at=row["deleted_at"],
                deleted_count=int(row["deleted_count"]),
                total_bytes=int(row["total_bytes"]),
                simulated=bool(row["simulated"]),
                filenames=json.loads(row["filenames_json"]),
                reasons=json.loads(row["reasons_json"]),
            )
            for row in rows
        ]
        return entries, int(totals["real_count"]), int(totals["real_bytes"])

    def get_source_mode(self) -> str:
        with self._connect() as conn:
            row = conn.execute("SELECT source_mode FROM scan_meta WHERE id = 1").fetchone()
            return row["source_mode"] if row else "unscanned"

    def list_index_candidates(
        self,
        *,
        only_unindexed: bool = True,
        prioritize_people: bool = True,
        limit: int = 200,
    ) -> list[PhotoItem]:
        """Select local-preview photos prioritized for fast background visual indexing."""
        clauses = ["media_type = 'photo'", "has_local_preview = 1"]
        if only_unindexed:
            clauses.append(
                "(visual_tags_json = '[]' AND face_metrics_json = '{}' AND (ai_caption IS NULL OR ai_caption = ''))"
            )
        where_sql = "WHERE " + " AND ".join(clauses)
        order_sql = (
            "CASE WHEN persons_json != '[]' THEN 0 ELSE 1 END, "
            "CASE WHEN is_screenshot = 0 THEN 0 ELSE 1 END, "
            "date_iso DESC"
            if prioritize_people
            else "date_iso DESC"
        )
        limit_sql = f"LIMIT {int(limit)}" if limit > 0 else ""
        with self._connect() as conn:
            rows = conn.execute(
                f"SELECT * FROM photos {where_sql} ORDER BY {order_sql} {limit_sql}"
            ).fetchall()
        return [self._row_to_item(r) for r in rows]

    def get_visual_stats(self) -> VisualStatsResponse:
        """Aggregate indexed coverage and visual tag counts across all photos."""
        with self._connect() as conn:
            totals = conn.execute(
                """
                SELECT
                    COUNT(*) AS total_photos,
                    COALESCE(SUM(CASE WHEN visual_tags_json != '[]' OR face_metrics_json != '{}' OR (ai_caption IS NOT NULL AND ai_caption != '') THEN 1 ELSE 0 END), 0) AS indexed_photos
                FROM photos
                WHERE media_type = 'photo'
                """
            ).fetchone()
            tag_rows = conn.execute(
                """
                SELECT t.value AS tag, COUNT(*) AS cnt
                FROM photos p, json_each(p.visual_tags_json) AS t
                WHERE p.media_type = 'photo'
                GROUP BY t.value
                ORDER BY cnt DESC
                """
            ).fetchall()

        total_photos = int(totals["total_photos"]) if totals else 0
        indexed_photos = int(totals["indexed_photos"]) if totals else 0
        pct = round((indexed_photos / total_photos) * 100.0, 1) if total_photos > 0 else 0.0
        tag_counts = {str(r["tag"]): int(r["cnt"]) for r in tag_rows}
        return VisualStatsResponse(
            total_photos=total_photos,
            indexed_photos=indexed_photos,
            indexed_percent=pct,
            tag_counts=tag_counts,
        )

    def list_recipes(self) -> list[SmartRecipe]:
        with self._connect() as conn:
            rows = conn.execute("SELECT * FROM recipes ORDER BY id ASC").fetchall()
        return [
            SmartRecipe(
                id=int(r["id"]),
                name=str(r["name"]),
                query=str(r["query"]),
                description=str(r["description"] or ""),
                created_at=str(r["created_at"]),
            )
            for r in rows
        ]

    def create_recipe(self, *, name: str, query: str, description: str = "") -> SmartRecipe:
        now_iso = datetime.now(timezone.utc).isoformat()
        with self._connect() as conn:
            cur = conn.execute(
                "INSERT INTO recipes (name, query, description, created_at) VALUES (?, ?, ?, ?)",
                (name.strip(), query.strip(), description.strip(), now_iso),
            )
            rid = int(cur.lastrowid or 0)
        return SmartRecipe(id=rid, name=name.strip(), query=query.strip(), description=description.strip(), created_at=now_iso)

    def delete_recipe(self, recipe_id: int) -> bool:
        with self._connect() as conn:
            cur = conn.execute("DELETE FROM recipes WHERE id = ?", (recipe_id,))
            return cur.rowcount > 0

    def find_twins(self, uuid: str, *, window_seconds: int = 300) -> tuple[PhotoItem | None, list[PhotoItem]]:
        """Find nearby photos captured within window_seconds of uuid for side-by-side comparison."""
        target = self.get_photo(uuid)
        if target is None or not target.date_iso:
            return target, []
        try:
            target_dt = datetime.fromisoformat(target.date_iso.replace("Z", "+00:00")).replace(tzinfo=None)
        except ValueError:
            return target, []

        day_prefix = target.date_iso[:10]
        with self._connect() as conn:
            rows = conn.execute(
                "SELECT * FROM photos WHERE media_type = 'photo' AND uuid != ? AND substr(date_iso, 1, 10) = ?",
                (uuid, day_prefix),
            ).fetchall()

        nearby: list[tuple[float, PhotoItem]] = []
        for row in rows:
            cand = self._row_to_item(row)
            try:
                cdt = datetime.fromisoformat(cand.date_iso.replace("Z", "+00:00")).replace(tzinfo=None)
            except ValueError:
                continue
            delta = abs((cdt - target_dt).total_seconds())
            if delta <= window_seconds:
                nearby.append((delta, cand))
        nearby.sort(key=lambda pair: pair[0])
        return target, [item for _, item in nearby[:8]]

    def list_smart_albums(self) -> list[dict[str, object]]:
        with self._connect() as conn:
            rows = conn.execute(
                "SELECT id, name, filters_json, created_at FROM smart_albums ORDER BY id DESC"
            ).fetchall()
        out: list[dict[str, object]] = []
        for r in rows:
            try:
                filters = json.loads(r["filters_json"])
            except Exception:
                filters = {}
            out.append(
                {
                    "id": int(r["id"]),
                    "name": str(r["name"]),
                    "filters": filters if isinstance(filters, dict) else {},
                    "created_at": str(r["created_at"]),
                }
            )
        return out

    def create_smart_album(self, *, name: str, filters: dict[str, object]) -> dict[str, object]:
        now = datetime.now(timezone.utc).isoformat()
        with self._connect() as conn:
            cur = conn.execute(
                "INSERT INTO smart_albums (name, filters_json, created_at) VALUES (?, ?, ?)",
                (name.strip(), json.dumps(filters), now),
            )
            album_id = int(cur.lastrowid)
        return {"id": album_id, "name": name.strip(), "filters": filters, "created_at": now}

    def delete_smart_album(self, album_id: int) -> bool:
        with self._connect() as conn:
            cur = conn.execute("DELETE FROM smart_albums WHERE id = ?", (album_id,))
            return cur.rowcount > 0

    def get_map_clusters(self, *, limit: int = 80) -> tuple[list[dict[str, object]], int]:
        with self._connect() as conn:
            rows = conn.execute(
                """
                SELECT uuid, latitude, longitude, place_name, size_bytes
                FROM photos
                WHERE latitude IS NOT NULL AND longitude IS NOT NULL
                ORDER BY date_iso DESC
                """
            ).fetchall()
        total_geo = len(rows)
        buckets: dict[tuple[float, float], dict[str, object]] = {}
        for r in rows:
            lat = float(r["latitude"])
            lon = float(r["longitude"])
            key = (round(lat, 1), round(lon, 1))
            place = (r["place_name"] or "").strip()
            entry = buckets.get(key)
            if entry is None:
                buckets[key] = {
                    "label": place or f"{key[0]:.1f}, {key[1]:.1f}",
                    "latitude": lat,
                    "longitude": lon,
                    "count": 1,
                    "total_bytes": int(r["size_bytes"] or 0),
                    "sample_uuid": str(r["uuid"]),
                }
            else:
                entry["count"] = int(entry["count"]) + 1
                entry["total_bytes"] = int(entry["total_bytes"]) + int(r["size_bytes"] or 0)
                if place and str(entry["label"]).startswith(f"{key[0]:.1f}"):
                    entry["label"] = place
        pins = sorted(buckets.values(), key=lambda x: (-int(x["count"]), -int(x["total_bytes"])))[:limit]
        return pins, total_geo

    def compute_space_impact(self, uuids: list[str] | None = None) -> dict[str, object]:
        summary = self.get_summary()
        with self._connect() as conn:
            if uuids:
                placeholders = ",".join("?" for _ in uuids)
                row = conn.execute(
                    f"SELECT COUNT(*) AS cnt, COALESCE(SUM(size_bytes), 0) AS bytes FROM photos WHERE uuid IN ({placeholders})",
                    uuids,
                ).fetchone()
            else:
                row = conn.execute(
                    "SELECT COUNT(*) AS cnt, COALESCE(SUM(size_bytes), 0) AS bytes FROM photos WHERE triage_status = 'trash'"
                ).fetchone()
        cnt = int(row["cnt"] or 0)
        freed = int(row["bytes"] or 0)
        current_bytes = int(summary.total_bytes)
        projected_bytes = max(0, current_bytes - freed)
        tiers_gb = [50, 200, 2000, 6000, 12000]

        def _tier_for(b: int) -> int:
            gb = b / (1024**3)
            for t in tiers_gb:
                if gb <= t:
                    return t
            return tiers_gb[-1]

        cur_tier = _tier_for(current_bytes)
        proj_tier = _tier_for(projected_bytes)
        forecast = self.get_storage_forecast()
        monthly_bytes = max(1, int(forecast.avg_monthly_bytes)) if forecast.avg_monthly_bytes > 0 else int(0.8 * (1024**3))
        months_gained = round(freed / monthly_bytes, 1) if freed > 0 else 0.0
        freed_gb = freed / (1024**3)
        summary_text = (
            f"Deleting {cnt} item(s) frees {freed_gb:.2f} GB "
            f"({current_bytes / (1024**3):.2f} GB → {projected_bytes / (1024**3):.2f} GB"
            + (f", drops tier {cur_tier} GB → {proj_tier} GB" if proj_tier < cur_tier else f", delays upgrade by ~{months_gained:.1f} mo")
            + ")."
        )
        return {
            "item_count": cnt,
            "bytes_freed": freed,
            "current_library_bytes": current_bytes,
            "projected_library_bytes": projected_bytes,
            "current_icloud_tier_gb": cur_tier,
            "projected_icloud_tier_gb": proj_tier,
            "estimated_months_gained": months_gained,
            "summary_text": summary_text,
        }

    def set_photo_note(self, uuid: str, note: str) -> str:
        clean = note.strip()
        now = datetime.now(timezone.utc).isoformat()
        with self._connect() as conn:
            if not clean:
                conn.execute("DELETE FROM user_notes WHERE uuid = ?", (uuid,))
                return ""
            conn.execute(
                """
                INSERT INTO user_notes (uuid, note, updated_at)
                VALUES (?, ?, ?)
                ON CONFLICT(uuid) DO UPDATE SET note = excluded.note, updated_at = excluded.updated_at
                """,
                (uuid, clean, now),
            )
        return clean

    def set_person_birthday(self, name: str, month: int, day: int) -> None:
        now = datetime.now(timezone.utc).isoformat()
        with self._connect() as conn:
            conn.execute(
                """
                INSERT INTO person_birthdays (name, month, day, updated_at)
                VALUES (?, ?, ?, ?)
                ON CONFLICT(name) DO UPDATE SET
                    month = excluded.month,
                    day = excluded.day,
                    updated_at = excluded.updated_at
                """,
                (name.strip(), int(month), int(day), now),
            )

    def delete_person_birthday(self, name: str) -> bool:
        with self._connect() as conn:
            cur = conn.execute("DELETE FROM person_birthdays WHERE LOWER(name) = LOWER(?)", (name.strip(),))
            return cur.rowcount > 0

    def get_upcoming_birthdays(self) -> list[dict[str, object]]:
        from datetime import date

        today = date.today()
        with self._connect() as conn:
            brows = conn.execute("SELECT name, month, day FROM person_birthdays").fetchall()
            if not brows:
                return []
            prows = conn.execute(
                "SELECT uuid, persons_json FROM photos WHERE persons_json != '[]'"
            ).fetchall()

        person_meta: dict[str, dict[str, object]] = {}
        for pr in prows:
            try:
                names = json.loads(pr["persons_json"])
            except Exception:
                continue
            for n in names:
                key = str(n).lower()
                if key not in person_meta:
                    person_meta[key] = {"count": 1, "sample_uuid": str(pr["uuid"])}
                else:
                    person_meta[key]["count"] = int(person_meta[key]["count"]) + 1

        results: list[dict[str, object]] = []
        for br in brows:
            name = str(br["name"])
            month = int(br["month"])
            day = int(br["day"])
            try:
                candidate = date(today.year, month, day)
            except ValueError:
                candidate = date(today.year, month, 28)
            if candidate < today:
                try:
                    candidate = date(today.year + 1, month, day)
                except ValueError:
                    candidate = date(today.year + 1, month, 28)
            days_until = (candidate - today).days
            meta = person_meta.get(name.lower(), {"count": 0, "sample_uuid": None})
            results.append(
                {
                    "name": name,
                    "month": month,
                    "day": day,
                    "days_until": days_until,
                    "sample_uuid": meta["sample_uuid"],
                    "total_count": int(meta["count"]),
                }
            )
        results.sort(key=lambda x: (int(x["days_until"]), str(x["name"]).lower()))
        return results

    def get_easy_wins(self) -> dict[str, object]:
        summary = self.get_summary()
        bucket_map = {b.bucket: b for b in summary.buckets}
        wins: list[dict[str, object]] = []

        large_vid = bucket_map.get("large_video")
        if large_vid and large_vid.count > 0:
            wins.append(
                {
                    "id": "large_videos",
                    "title": f"Review {large_vid.count} large video(s)",
                    "description": "Big videos take the most iCloud space. Compress or delete old clips you no longer need.",
                    "item_count": large_vid.count,
                    "estimated_bytes": large_vid.total_bytes,
                    "action_label": "Open Large Videos",
                    "filter_key": "large_video",
                    "tone": "warning",
                }
            )

        blurry = bucket_map.get("blurry")
        if blurry and blurry.count > 0:
            wins.append(
                {
                    "id": "blurry",
                    "title": f"Clean up {blurry.count} blurry or low-score photo(s)",
                    "description": "Apple Photos flagged these as shaky, dark, or out of focus — quick wins with zero regret.",
                    "item_count": blurry.count,
                    "estimated_bytes": blurry.total_bytes,
                    "action_label": "Open Blurry Queue",
                    "filter_key": "blurry",
                    "tone": "warning",
                }
            )

        junk = bucket_map.get("downloaded_junk")
        if junk and junk.count > 0:
            wins.append(
                {
                    "id": "downloaded_junk",
                    "title": f"Check {junk.count} forwarded / web image(s)",
                    "description": "No camera EXIF found (likely WhatsApp forwards, memes, or saved web files).",
                    "item_count": junk.count,
                    "estimated_bytes": junk.total_bytes,
                    "action_label": "Open Chat Junk",
                    "filter_key": "downloaded_junk",
                    "tone": "info",
                }
            )

        shots = bucket_map.get("screenshot")
        if shots and shots.count > 0:
            wins.append(
                {
                    "id": "screenshots",
                    "title": f"Tidy {shots.count} screenshot(s)",
                    "description": "Clear temporary OTPs, menus, and old screen captures safely (receipts/IDs stay protected).",
                    "item_count": shots.count,
                    "estimated_bytes": shots.total_bytes,
                    "action_label": "Open Screenshots",
                    "filter_key": "screenshot",
                    "tone": "info",
                }
            )

        if summary.un_albumed_count > 0:
            wins.append(
                {
                    "id": "un_albumed",
                    "title": f"Organize {summary.un_albumed_count} un-albumed item(s)",
                    "description": "Photos not assigned to any album yet — browse them or jump to Auto-Organize Inbox.",
                    "item_count": summary.un_albumed_count,
                    "estimated_bytes": 0,
                    "action_label": "View Un-albumed",
                    "filter_key": "un_albumed",
                    "tone": "info",
                }
            )

        if summary.staged_trash_count > 0:
            wins.append(
                {
                    "id": "review_trash",
                    "title": f"Empty {summary.staged_trash_count} item(s) marked Trash",
                    "description": "Do a quick final check before moving them to Apple Photos Recently Deleted (30-day recovery).",
                    "item_count": summary.staged_trash_count,
                    "estimated_bytes": summary.staged_trash_bytes,
                    "action_label": "Review Trash",
                    "filter_key": "trash",
                    "tone": "success",
                }
            )

        wins.sort(key=lambda w: (-int(w["estimated_bytes"]), -int(w["item_count"])))

        # Friendly 0–100 health score based on recoverable clutter fraction
        if summary.total_bytes > 0:
            clutter_ratio = min(1.0, summary.recoverable_bytes / summary.total_bytes)
            health_score = int(round(100 - clutter_ratio * 65))
        else:
            health_score = 100
        health_score = max(15, min(100, health_score))
        if health_score >= 88:
            health_label = "Spotless"
        elif health_score >= 72:
            health_label = "Healthy"
        elif health_score >= 52:
            health_label = "Needs Tidy"
        else:
            health_label = "Heavy Clutter"

        return {
            "health_score": health_score,
            "health_label": health_label,
            "total_items": summary.total_items,
            "total_bytes": summary.total_bytes,
            "potential_savings_bytes": summary.recoverable_bytes,
            "wins": wins,
        }

    def get_trash_review(self) -> dict[str, object]:
        with self._connect() as conn:
            rows = conn.execute(
                "SELECT photos.*, COALESCE(user_notes.note, '') AS user_note FROM photos LEFT JOIN user_notes ON user_notes.uuid = photos.uuid WHERE photos.triage_status = 'trash' ORDER BY photos.size_bytes DESC"
            ).fetchall()
        items = [self._row_to_item(r) for r in rows]
        total_bytes = sum(i.size_bytes for i in items)
        fav_warns = sum(1 for i in items if i.is_favorite)
        person_warns = sum(1 for i in items if i.persons)
        album_warns = sum(1 for i in items if i.albums)
        impact = self.compute_space_impact([i.uuid for i in items]) if items else self.compute_space_impact(None)
        return {
            "items": items,
            "total_bytes": total_bytes,
            "favorite_warning_count": fav_warns,
            "person_warning_count": person_warns,
            "album_warning_count": album_warns,
            "impact": impact,
        }

    def get_setting(self, key: str, default: str = "") -> str:
        with self._connect() as conn:
            row = conn.execute(
                "SELECT value FROM app_settings WHERE key = ?",
                (key,),
            ).fetchone()
        return row["value"] if row is not None else default

    def set_setting(self, key: str, value: str) -> None:
        with self._connect() as conn:
            conn.execute(
                """
                INSERT INTO app_settings (key, value) VALUES (?, ?)
                ON CONFLICT(key) DO UPDATE SET value = excluded.value
                """,
                (key, value),
            )
            conn.commit()

    def find_best_photos(
        self,
        *,
        person: str = "",
        limit: int = 36,
        include_videos: bool = False,
    ) -> tuple[int, list[BestPhotoPick]]:
        """Rank status-ready, flattering photos for a person (or across all people)."""
        clauses = ["triage_status != 'trash'"]
        params: list[object] = []
        if not include_videos:
            clauses.append("media_type = 'photo'")
        needle = person.strip().lower()
        is_generic = not needle or needle == "all"
        if not is_generic:
            alias_to_primary, _ = self.get_person_alias_maps()
            resolved_needle = alias_to_primary.get(needle, needle).lower()
            # Match primary name, any nickname/alias, OR albums/places/year/filename/notes.
            clauses.append(
                "(LOWER(persons_json) LIKE ? OR LOWER(persons_json) LIKE ? OR LOWER(albums_json) LIKE ? OR "
                "LOWER(COALESCE(place_name, '')) LIKE ? OR LOWER(date_iso) LIKE ? OR "
                "LOWER(filename) LIKE ?)"
            )
            like = f"%{needle}%"
            resolved_like = f"%{resolved_needle}%"
            params.extend([like, resolved_like, like, like, like, like])
        hidden_names = self.get_hidden_person_names() if is_generic else set()
        where_sql = " AND ".join(clauses)
        with self._connect() as conn:
            rows = conn.execute(
                f"SELECT * FROM photos WHERE {where_sql}",
                params,
            ).fetchall()

        current_year = datetime.now(timezone.utc).year
        scored: list[tuple[int, str, BestPhotoPick]] = []
        for row in rows:
            item = self._row_to_item(row)
            if not is_generic:
                matches_person = any(
                    (needle in p.lower() or resolved_needle in p.lower()) and p != "_UNKNOWN_"
                    for p in item.persons
                )
                matches_album = any(needle in a.lower() for a in item.albums)
                matches_place = bool(item.place_name and needle in item.place_name.lower())
                matches_year = item.date_iso.startswith(needle)
                matches_file = needle in item.filename.lower()
                matches_note = bool(item.user_note and needle in item.user_note.lower())
                if not (matches_person or matches_album or matches_place or matches_year or matches_file or matches_note):
                    continue
            elif hidden_names:
                visible_people = [p for p in item.persons if p not in hidden_names and p != "_UNKNOWN_"]
                if not visible_people:
                    continue

            score = 45.0
            highlights: list[str] = []
            tags = {t.lower() for t in item.visual_tags}

            if item.is_favorite:
                score += 12.0
                highlights.append("Favorite")

            if item.scores.overall is not None:
                score += max(-15.0, min(28.0, item.scores.overall * 30.0))
                if item.scores.overall >= 0.55:
                    highlights.append("Sharp Quality")
            if item.scores.curation is not None:
                score += max(0.0, min(14.0, item.scores.curation * 16.0))
                if item.scores.curation >= 0.65:
                    highlights.append("Top Curation")
            if item.scores.behavioral is not None and item.scores.behavioral > 0:
                score += min(8.0, item.scores.behavioral * 8.0)

            if item.quality_tier == "best":
                score += 8.0
                if "Sharp Quality" not in highlights:
                    highlights.append("Best Tier")
            elif item.quality_tier == "bad":
                score -= 10.0
            elif item.quality_tier == "worst":
                score -= 22.0

            if "smiling" in tags:
                score += 14.0
                highlights.append("Smiling")
            if "laughing" in tags:
                score += 9.0
                highlights.append("Joyful")
            if "well_exposed" in tags or "golden_hour" in tags:
                score += 6.0
                highlights.append("Great Lighting")

            for bad_tag, penalty in (
                ("eyes_closed", 38.0),
                ("one_eye_closed", 34.0),
                ("crying_or_distressed", 34.0),
                ("awkward_face", 22.0),
                ("unflattering_face", 20.0),
                ("soft_blur", 20.0),
                ("very_dark", 18.0),
                ("underexposed", 12.0),
                ("overexposed", 14.0),
                ("frowning", 18.0),
                ("looking_away", 10.0),
            ):
                if bad_tag in tags:
                    score -= penalty

            if item.quality_bucket == "blurry":
                score -= 18.0
            elif item.quality_bucket in ("screenshot", "downloaded_junk"):
                score -= 15.0

            if len(item.date_iso) >= 4:
                try:
                    yr = int(item.date_iso[:4])
                    age = max(0, current_year - yr)
                    score += max(0.0, 5.0 - age * 0.8)
                except ValueError:
                    pass

            if not highlights and item.quality_bucket == "keeper":
                highlights.append("Clean Shot")
            if not highlights:
                highlights.append("Candidate")

            final_score = int(round(max(0.0, min(100.0, score))))
            scored.append(
                (
                    final_score,
                    item.date_iso,
                    BestPhotoPick(
                        item=item,
                        beauty_score=final_score,
                        highlights=highlights[:4],
                    ),
                )
            )

        scored.sort(key=lambda triple: (triple[0], triple[1]), reverse=True)
        return len(scored), [entry[2] for entry in scored[:limit]]

    @staticmethod
    def _row_to_item(row: sqlite3.Row) -> PhotoItem:
        keys = set(row.keys())
        return PhotoItem(
            uuid=row["uuid"],
            filename=row["filename"],
            media_type=row["media_type"],
            date_iso=row["date_iso"],
            size_bytes=row["size_bytes"],
            is_favorite=bool(row["is_favorite"]),
            is_screenshot=bool(row["is_screenshot"]),
            is_burst=bool(row["is_burst"]),
            is_live_photo=bool(row["is_live_photo"]) if "is_live_photo" in keys else False,
            live_video_bytes=int(row["live_video_bytes"]) if "live_video_bytes" in keys else 0,
            is_non_camera=bool(row["is_non_camera"]) if "is_non_camera" in keys else False,
            camera_make=row["camera_make"] if "camera_make" in keys else None,
            camera_model=row["camera_model"] if "camera_model" in keys else None,
            place_name=row["place_name"] if "place_name" in keys else None,
            latitude=row["latitude"] if "latitude" in keys else None,
            longitude=row["longitude"] if "longitude" in keys else None,
            albums=json.loads(row["albums_json"]),
            persons=json.loads(row["persons_json"]),
            labels=json.loads(row["labels_json"]),
            scores=ScoreBreakdown.model_validate_json(row["scores_json"]),
            quality_bucket=row["quality_bucket"],
            quality_tier=row["quality_tier"] or "unscored",
            cleanup_reasons=json.loads(row["cleanup_reasons_json"]),
            protected_reasons=json.loads(row["protected_reasons_json"]),
            roi_score=row["roi_score"],
            triage_status=row["triage_status"],
            has_local_preview=bool(row["has_local_preview"]),
            preview_path=row["preview_path"],
            original_path=row["original_path"],
            ocr_text=row["ocr_text"],
            doc_category=row["doc_category"],
            ai_verdict=row["ai_verdict"],
            ai_reason=row["ai_reason"],
            ai_model=row["ai_model"],
            ai_caption=row["ai_caption"] if "ai_caption" in keys else None,
            visual_tags=json.loads(row["visual_tags_json"] or "[]") if "visual_tags_json" in keys else [],
            face_metrics=json.loads(row["face_metrics_json"] or "{}") if "face_metrics_json" in keys else {},
            user_note=str(row["user_note"]) if "user_note" in keys and row["user_note"] is not None else "",
        )
