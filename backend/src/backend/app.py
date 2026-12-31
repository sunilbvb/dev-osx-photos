from __future__ import annotations

import csv
import io
import json
import os
import shutil
import zipfile
from pathlib import Path

from fastapi import FastAPI, HTTPException, Query, Response
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import FileResponse
from fastapi.staticfiles import StaticFiles

from backend.ai_analyzer import (
    analyze_item_with_ai,
    ask_item_visually,
    index_item_visually,
    is_apple_vision_available,
    is_mlx_vlm_available,
    pick_best_cluster_with_ai,
    probe_lmstudio,
    probe_ollama,
)
from backend.cache import LibraryCache
from backend.clustering import build_duplicate_video_clusters, build_similarity_clusters
from backend.memories import (
    build_collage_jpeg,
    export_event_pack,
    find_then_vs_now_pair,
    render_face_avatar_jpeg,
    render_status_crop_jpeg,
)
from backend.models import (
    AiAnalyzeRequest,
    AiAnalyzeResponse,
    AiClusterPickRequest,
    AiStatusResponse,
    AlbumListResponse,
    AlbumSuggestionsResponse,
    AnalyticsResponse,
    AppSettings,
    AppSettingsUpdateRequest,
    AuditLogResponse,
    BackupPlanRequest,
    BackupPlanResponse,
    BackupRunResponse,
    BestPhotosResponse,
    CacheBucketStats,
    CacheClearRequest,
    CacheClearResponse,
    CacheStatsResponse,
    CleanupRulesDryRunResponse,
    ClusterBuildRequest,
    ClusterListResponse,
    CollageRequest,
    CreateSuggestedAlbumRequest,
    CreateSuggestedAlbumResponse,
    DeletePhotosRequest,
    DeletePhotosResponse,
    DeleteReadinessRequest,
    DeleteReadinessResponse,
    DismissSuggestionRequest,
    EasyWinCard,
    EasyWinsResponse,
    EventPackRequest,
    EventPackResponse,
    ExifCheckRequest,
    ExifCheckResponse,
    ExifFileStatus,
    ExifFixRequest,
    ExifFixResponse,
    ExportZipRequest,
    FacetsResponse,
    GoalPlanRequest,
    GoalPlanResponse,
    LibrariesResponse,
    LibrarySummary,
    LiveStillExportRequest,
    LiveStillExportResponse,
    MapClusterPin,
    MapClustersResponse,
    MemoryStoryChapter,
    MemoryStoryRequest,
    MemoryStoryResponse,
    NaturalSearchRequest,
    NaturalSearchResponse,
    OnThisDayResponse,
    PeopleGalleryResponse,
    PersonAliasRequest,
    PersonBirthdayItem,
    PersonBirthdayRequest,
    PersonIosSyncRequest,
    PersonVisibilityRequest,
    RenamePersonRequest,
    RenamePersonResponse,
    TagPersonBatchRequest,
    TagPersonRequest,
    TagPersonResponse,
    UntagPersonRequest,
    PhotoAdjustRequest,
    PhotoAdjustResponse,
    PhotoCluster,
    PhotoListResponse,
    PhotoNoteRequest,
    PhotoNoteResponse,
    PhotosLibraryInfo,
    PlacesSummaryResponse,
    ScanRequest,
    ScanResponse,
    ScreenshotCategoryStats,
    SmartAlbum,
    SmartAlbumCreateRequest,
    SmartAlbumListResponse,
    SortOption,
    SpaceImpactRequest,
    SpaceImpactResponse,
    StageAlbumRequest,
    StageAlbumResponse,
    StorageBreakdownResponse,
    StorageForecastResponse,
    SuperWinnerRequest,
    SuperWinnerResponse,
    ThenNowPair,
    TogetherWithResponse,
    TrashReviewResponse,
    TriageUndoResponse,
    TriageUpdateRequest,
    TriageUpdateResponse,
    TripListResponse,
    SmartRecipe,
    SmartRecipeCreateRequest,
    SmartRecipeListResponse,
    TwinCompareResponse,
    UpcomingBirthdaysResponse,
    UploadCandidate,
    UploadCheckRequest,
    UploadCheckResponse,
    UploadCommitRequest,
    UploadCommitResponse,
    UploadPickRequest,
    UploadPickResponse,
    VaultDocsResponse,
    VideoFrameGrabRequest,
    VideoFrameGrabResponse,
    VideoTrimRequest,
    VideoTrimResponse,
    VideoRescueRequest,
    VideoRescueResponse,
    VisualAskMatch,
    VisualAskRequest,
    VisualAskResponse,
    VisualIndexJobRequest,
    VisualIndexJobStatus,
    VisualIndexRequest,
    VisualIndexResponse,
    VisualStatsResponse,
)
from backend.indexer import VisualIndexer
from backend.nl_search import natural_language_search
from backend.phase15 import (
    AskOnePhotoRequest,
    AskOnePhotoResponse,
    AutoOrganizePlanResponse,
    BackupDriftRequest,
    BackupDriftResponse,
    CloudBackupPlanResponse,
    CloudBackupRequest,
    CloudBackupRunResponse,
    CloudTargetsResponse,
    CustomRule,
    CustomRuleCreateRequest,
    CustomRuleRunResponse,
    ExactDuplicatesResponse,
    ExpenseSummaryResponse,
    FamilyPackRequest,
    FamilyPackResponse,
    MoodSearchResponse,
    QuarantineActionRequest,
    QuarantineListResponse,
    RedactResponse,
    ReelExportRequest,
    ReelExportResponse,
    WrappedResponse,
    add_to_quarantine,
    ask_about_one_photo,
    build_auto_organize_plan,
    compute_year_wrapped,
    create_custom_rule,
    delete_custom_rule,
    detect_backup_drift,
    discover_cloud_backup_targets,
    ensure_phase15_schema,
    expenses_to_csv,
    export_family_pack,
    export_memories_reel,
    extract_receipt_expenses,
    find_exact_duplicates,
    list_custom_rules,
    list_quarantine,
    plan_cloud_backup,
    redact_sensitive_photo_copy,
    release_from_quarantine,
    render_wrapped_card_png,
    run_cloud_backup,
    run_custom_rule,
    search_by_mood,
)
from backend.trips import build_trips
from backend.video_rescue import (
    extract_video_frame_jpeg,
    get_video_proxy_path,
    get_video_storyboard_jpeg,
    is_avconvert_available,
    rescue_video_to_folder,
    save_video_frame_jpeg,
    trim_video_clip,
)
from backend.video_shrink import (
    ShrinkCompareInfo,
    ShrinkConfirmRequest,
    ShrinkEstimateResponse,
    ShrinkJobStatus,
    ShrinkPreset,
    ShrinkReplaceRequest,
    VideoShrinkManager,
    build_shrink_estimate,
)
from backend.storage_rescue import (
    BatchShrinkManager,
    BatchShrinkStartRequest,
    BatchShrinkStatus,
    DeadSegmentReport,
    HeavyUncompressedResponse,
    LiveStillCandidatesResponse,
    ShrinkQueueResponse,
    SingleReplaceRequest,
    SingleReplaceResponse,
    TierRescuePlanResponse,
    TierRescueRequest,
    TrimReplaceRequest,
    build_icloud_tier_rescue_plan,
    convert_uncompressed_to_heic_replace,
    detect_dead_segments,
    list_heavy_uncompressed,
    list_live_still_candidates,
    list_old_screen_recordings,
    list_top_videos_to_shrink,
    replace_live_with_still,
    trim_and_replace_video,
)
from backend.metadata_trust import (
    BatchDateFixRequest,
    BatchDateFixResponse,
    DateRescueListResponse,
    SetAssetDateRequest,
    SetAssetDateResponse,
    ShiftTimezoneRequest,
    ShrinkHistoryResponse,
    TimezoneDriftResponse,
    detect_timezone_drift,
    ensure_phase18_schema,
    find_whatsapp_date_candidates,
    fix_dates_batch,
    get_shrink_history,
    set_asset_metadata,
    shift_timezone_batch,
)
from backend.photos_adapter import (
    adjust_photo_copy,
    delete_uuids_from_photos,
    discover_photos_libraries,
    export_live_photo_still,
    extract_face_clusters,
    get_full_image_jpeg,
    get_local_upload_media_response,
    get_local_upload_preview_jpeg,
    get_thumbnail_jpeg,
    get_video_file_path,
    import_files_to_photos,
    open_in_photos_app,
    pick_local_paths_dialog,
    read_file_exif_date,
    render_privacy_share_jpeg,
    scan_local_upload_files,
    scan_photos_library,
    stamp_exif_date_copy,
    stage_uuids_to_album,
)

DEFAULT_CACHE_PATH = Path(__file__).resolve().parents[2] / ".cache" / "dev_osx_photos.db"
DEFAULT_WEB_DIR = Path(__file__).resolve().parents[3] / "frontend" / "build" / "web"


def create_app(
    cache_path: Path | None = None,
    web_dir: Path | None = None,
) -> FastAPI:
    """Create and configure the FastAPI application."""
    db_path = cache_path or Path(os.environ.get("DEV_OSX_PHOTOS_DB", DEFAULT_CACHE_PATH))
    resolved_web_dir = web_dir or Path(os.environ.get("DEV_OSX_PHOTOS_WEB_DIR", DEFAULT_WEB_DIR))
    has_web_ui = (resolved_web_dir / "index.html").is_file()
    cache = LibraryCache(db_path)
    ensure_phase15_schema(cache)
    ensure_phase18_schema(cache)
    indexer = VisualIndexer(cache)
    shrink_manager = VideoShrinkManager(cache)
    batch_shrink_manager = BatchShrinkManager(cache, shrink_manager)

    app = FastAPI(
        title="dev-osx-photos API",
        version="0.1.0",
        description="Read-only Apple Photos quality & storage-ROI analyzer with safe album staging.",
    )

    extra_origins = [
        origin.strip()
        for origin in os.environ.get("DEV_OSX_PHOTOS_CORS_ORIGINS", "").split(",")
        if origin.strip()
    ]
    app.add_middleware(
        CORSMiddleware,
        allow_origins=extra_origins,
        allow_origin_regex=r"https?://(localhost|127\.0\.0\.1)(:\d+)?",
        allow_credentials=True,
        allow_methods=["*"],
        allow_headers=["*"],
    )

    @app.get("/api/health")
    def health() -> dict[str, object]:
        return {
            "status": "ok",
            "source_mode": cache.get_source_mode(),
            "web_ui": has_web_ui,
        }

    @app.get("/api/summary", response_model=LibrarySummary)
    def summary() -> LibrarySummary:
        return cache.get_summary()

    @app.get("/api/albums", response_model=AlbumListResponse)
    def list_albums() -> AlbumListResponse:
        return AlbumListResponse(albums=cache.list_albums())

    @app.get("/api/facets", response_model=FacetsResponse)
    def list_facets() -> FacetsResponse:
        return cache.list_facets()

    @app.post("/api/scan", response_model=ScanResponse)
    def scan(request: ScanRequest) -> ScanResponse:
        try:
            items, resolved_mode, resolved_path, warning = scan_photos_library(
                mode=request.mode,
                library_path=request.library_path,
                thresholds=request.thresholds,
            )
        except RuntimeError as exc:
            raise HTTPException(status_code=400, detail=str(exc)) from exc

        cache.replace_scan(items, source_mode=resolved_mode, library_path=resolved_path)
        try:
            clusters = extract_face_clusters(
                source_mode=resolved_mode,
                library_path=resolved_path,
                demo_items=items if resolved_mode == "demo" else None,
            )
            cache.upsert_face_clusters(clusters)
        except Exception:
            pass
        return ScanResponse(summary=cache.get_summary(), warning=warning)

    @app.get("/api/photos", response_model=PhotoListResponse)
    def list_photos(
        bucket: str = Query(default="all"),
        quality_tier: str = Query(default="all"),
        media_type: str = Query(default="all"),
        album: str = Query(default="all"),
        person: str = Query(default="all"),
        year: str = Query(default="all"),
        live_only: bool = Query(default=False),
        non_camera_only: bool = Query(default=False),
        favorites_only: bool = Query(default=False),
        has_location_only: bool = Query(default=False),
        missing_location_only: bool = Query(default=False),
        un_albumed_only: bool = Query(default=False),
        no_people_only: bool = Query(default=False),
        no_date_only: bool = Query(default=False),
        start_date: str | None = Query(default=None),
        end_date: str | None = Query(default=None),
        place: str | None = Query(default=None),
        triage_status: str = Query(default="all"),
        search: str | None = Query(default=None),
        sort: SortOption = Query(default="roi"),
        offset: int = Query(default=0, ge=0),
        limit: int = Query(default=60, ge=1, le=200),
    ) -> PhotoListResponse:
        items, total = cache.list_photos(
            bucket=bucket,
            quality_tier=quality_tier,
            media_type=media_type,
            album=album,
            person=person,
            year=year,
            live_only=live_only is True,
            non_camera_only=non_camera_only is True,
            favorites_only=favorites_only is True,
            has_location_only=has_location_only is True,
            missing_location_only=missing_location_only is True,
            un_albumed_only=un_albumed_only is True,
            no_people_only=no_people_only is True,
            no_date_only=no_date_only is True,
            start_date=start_date,
            end_date=end_date,
            place=place,
            triage_status=triage_status,
            search=search,
            sort=sort,
            offset=offset,
            limit=limit,
        )
        return PhotoListResponse(items=items, total=total, offset=offset, limit=limit)

    @app.get("/api/photos/{uuid}/thumbnail")
    def thumbnail(uuid: str) -> Response:
        item = cache.get_photo(uuid)
        if item is None:
            raise HTTPException(status_code=404, detail=f"Unknown photo UUID: {uuid}")
        jpeg_bytes = get_thumbnail_jpeg(item, cache.get_source_mode())
        return Response(
            content=jpeg_bytes,
            media_type="image/jpeg",
            headers={"Cache-Control": "public, max-age=3600"},
        )

    @app.get("/api/photos/{uuid}/full")
    def full_image(uuid: str, download: bool = Query(default=False)) -> Response:
        item = cache.get_photo(uuid)
        if item is None:
            raise HTTPException(status_code=404, detail=f"Unknown photo UUID: {uuid}")
        jpeg_bytes = get_full_image_jpeg(item, cache.get_source_mode(), download=download)
        return Response(
            content=jpeg_bytes,
            media_type="image/jpeg",
            headers={"Cache-Control": "public, max-age=3600"},
        )

    @app.get("/api/photos/{uuid}/download")
    def download_media(uuid: str, as_jpeg: bool = Query(default=False)) -> Response:
        """Download the original photo or video as a browser attachment (fetching from iCloud if needed)."""
        item = cache.get_photo(uuid)
        if item is None:
            raise HTTPException(status_code=404, detail=f"Unknown photo UUID: {uuid}")

        source_mode = cache.get_source_mode()
        safe_name = item.filename.replace('"', "")

        if item.media_type == "video":
            try:
                video_path, media_type = get_video_file_path(item, source_mode, download=True)
            except FileNotFoundError as exc:
                raise HTTPException(status_code=404, detail=str(exc)) from exc
            return FileResponse(
                path=video_path,
                media_type=media_type,
                filename=safe_name,
                headers={"Content-Disposition": f'attachment; filename="{safe_name}"'},
            )

        # Photo: serve exact original file on disk when available (unless JPEG conversion requested).
        if not as_jpeg and source_mode != "demo" and not item.uuid.startswith("DEMO-"):
            if item.original_path and Path(item.original_path).is_file():
                orig_path = Path(item.original_path)
                return FileResponse(
                    path=orig_path,
                    filename=safe_name,
                    headers={"Content-Disposition": f'attachment; filename="{safe_name}"'},
                )

        jpeg_bytes = get_full_image_jpeg(item, source_mode, download=True)
        jpg_name = f"{Path(safe_name).stem}.jpg"
        return Response(
            content=jpeg_bytes,
            media_type="image/jpeg",
            headers={"Content-Disposition": f'attachment; filename="{jpg_name}"'},
        )

    @app.post("/api/photos/{uuid}/open")
    def open_photo(uuid: str) -> dict[str, object]:
        item = cache.get_photo(uuid)
        if item is None:
            raise HTTPException(status_code=404, detail=f"Unknown photo UUID: {uuid}")
        try:
            simulated, message = open_in_photos_app(
                uuid=item.uuid,
                source_mode=cache.get_source_mode(),
                original_path=item.original_path,
            )
        except Exception as exc:
            raise HTTPException(status_code=500, detail=str(exc)) from exc
        return {"uuid": item.uuid, "simulated": simulated, "message": message}

    @app.get("/api/photos/{uuid}/video")
    def stream_video(uuid: str, download: bool = Query(default=True)) -> FileResponse:
        item = cache.get_photo(uuid)
        if item is None:
            raise HTTPException(status_code=404, detail=f"Unknown photo UUID: {uuid}")
        try:
            video_path, media_type = get_video_file_path(
                item,
                cache.get_source_mode(),
                download=download,
            )
        except ValueError as exc:
            raise HTTPException(status_code=400, detail=str(exc)) from exc
        except FileNotFoundError as exc:
            raise HTTPException(status_code=404, detail=str(exc)) from exc

        return FileResponse(path=video_path, media_type=media_type, filename=item.filename)

    @app.get("/api/photos/{uuid}/storyboard")
    def video_storyboard(uuid: str) -> Response:
        item = cache.get_photo(uuid)
        if item is None:
            raise HTTPException(status_code=404, detail=f"Unknown photo UUID: {uuid}")
        jpeg_bytes = get_video_storyboard_jpeg(item, cache.get_source_mode())
        return Response(
            content=jpeg_bytes,
            media_type="image/jpeg",
            headers={"Cache-Control": "public, max-age=3600"},
        )

    @app.get("/api/photos/{uuid}/video-proxy")
    def stream_video_proxy(uuid: str) -> FileResponse:
        item = cache.get_photo(uuid)
        if item is None:
            raise HTTPException(status_code=404, detail=f"Unknown photo UUID: {uuid}")
        try:
            proxy_path, media_type, is_proxy = get_video_proxy_path(item, cache.get_source_mode())
        except ValueError as exc:
            raise HTTPException(status_code=400, detail=str(exc)) from exc
        except FileNotFoundError as exc:
            raise HTTPException(status_code=404, detail=str(exc)) from exc
        return FileResponse(
            path=proxy_path,
            media_type=media_type,
            filename=item.filename,
            headers={"X-Video-Proxy": "1" if is_proxy else "0"},
        )

    @app.post("/api/photos/{uuid}/export-still", response_model=LiveStillExportResponse)
    def export_still(uuid: str, request: LiveStillExportRequest) -> LiveStillExportResponse:
        item = cache.get_photo(uuid)
        if item is None:
            raise HTTPException(status_code=404, detail=f"Unknown photo UUID: {uuid}")
        try:
            out_path, saved_est, simulated, message = export_live_photo_still(
                item,
                source_mode=cache.get_source_mode(),
                dest_dir=Path(request.dest_dir),
            )
        except ValueError as exc:
            raise HTTPException(status_code=400, detail=str(exc)) from exc
        return LiveStillExportResponse(
            output_path=str(out_path),
            saved_bytes_estimate=saved_est,
            simulated=simulated,
            message=message,
        )

    @app.get("/api/videos/duplicates", response_model=ClusterListResponse)
    def duplicate_videos() -> ClusterListResponse:
        items, _ = cache.list_photos(bucket="all", media_type="video", sort="size", limit=500)
        clusters = build_duplicate_video_clusters(items)
        return ClusterListResponse(
            clusters=clusters,
            total_recoverable_bytes=sum(c.recoverable_bytes for c in clusters),
        )

    @app.get("/api/photos/{uuid}/status-crop")
    def status_crop(
        uuid: str,
        ratio: str = Query(default="9:16"),
        download: bool = Query(default=False),
    ) -> Response:
        item = cache.get_photo(uuid)
        if item is None:
            raise HTTPException(status_code=404, detail=f"Unknown photo UUID: {uuid}")
        jpeg_bytes, face_centered = render_status_crop_jpeg(
            item,
            source_mode=cache.get_source_mode(),
            ratio=ratio,
            download=download,
        )
        return Response(
            content=jpeg_bytes,
            media_type="image/jpeg",
            headers={
                "X-Face-Centered": "1" if face_centered else "0",
                "Cache-Control": "public, max-age=1800",
            },
        )

    @app.post("/api/memories/collage")
    def create_collage(request: CollageRequest) -> Response:
        _, picks = cache.find_best_photos(person=request.person, limit=request.limit)
        try:
            jpeg_bytes = build_collage_jpeg(
                picks,
                source_mode=cache.get_source_mode(),
                title=request.title,
                ratio=request.ratio,
            )
        except ValueError as exc:
            raise HTTPException(status_code=400, detail=str(exc)) from exc
        return Response(content=jpeg_bytes, media_type="image/jpeg")

    @app.post("/api/memories/event-pack", response_model=EventPackResponse)
    def create_event_pack(request: EventPackRequest) -> EventPackResponse:
        _, picks = cache.find_best_photos(person=request.person, limit=request.limit)
        if not picks:
            raise HTTPException(status_code=404, detail="No matching photos found for this event pack.")
        out_dir, count, simulated = export_event_pack(
            picks,
            source_mode=cache.get_source_mode(),
            person=request.person,
            theme=request.theme,
            dest_dir=Path(request.dest_dir),
            crop_ratio=request.crop_ratio,
        )
        return EventPackResponse(
            output_dir=str(out_dir),
            exported_count=count,
            simulated=simulated,
            message=f"Exported {count} curated photo(s) + collage to {out_dir}.",
        )

    @app.get("/api/people/then-now")
    def then_vs_now(person: str = Query(default="")) -> dict[str, object]:
        _, picks = cache.find_best_photos(person=person, limit=120)
        pair: ThenNowPair | None = find_then_vs_now_pair(picks)
        return {"pair": pair.model_dump() if pair is not None else None}

    @app.post("/api/triage/undo", response_model=TriageUndoResponse)
    def undo_triage() -> TriageUndoResponse:
        undone, prev_status = cache.undo_last_triage()
        return TriageUndoResponse(
            undone_count=undone,
            previous_status=prev_status,
            summary=cache.get_summary(),
        )

    @app.get("/api/cleanup/rules/dry-run", response_model=CleanupRulesDryRunResponse)
    def cleanup_rules_dry_run() -> CleanupRulesDryRunResponse:
        return CleanupRulesDryRunResponse(rules=cache.evaluate_cleanup_rules())

    @app.get("/api/screenshots/categories", response_model=list[ScreenshotCategoryStats])
    def screenshot_categories() -> list[ScreenshotCategoryStats]:
        return cache.get_screenshot_categories()

    @app.get("/api/analytics/storage-breakdown", response_model=StorageBreakdownResponse)
    def storage_breakdown() -> StorageBreakdownResponse:
        return cache.get_storage_breakdown()

    @app.get("/api/libraries", response_model=LibrariesResponse)
    def list_libraries() -> LibrariesResponse:
        libs = [
            PhotosLibraryInfo(name=name, path=path, is_default=is_default)
            for name, path, is_default in discover_photos_libraries()
        ]
        return LibrariesResponse(libraries=libs)

    @app.post("/api/upload/exif-check", response_model=ExifCheckResponse)
    def upload_exif_check(request: ExifCheckRequest) -> ExifCheckResponse:
        statuses: list[ExifFileStatus] = []
        for raw in request.file_paths:
            p = Path(raw).expanduser()
            if not p.is_file():
                continue
            dt = read_file_exif_date(p)
            statuses.append(
                ExifFileStatus(
                    file_path=str(p),
                    filename=p.name,
                    date_original=dt,
                    has_exif_date=dt is not None,
                )
            )
        return ExifCheckResponse(files=statuses)

    @app.post("/api/upload/exif-fix", response_model=ExifFixResponse)
    def upload_exif_fix(request: ExifFixRequest) -> ExifFixResponse:
        src = Path(request.file_path).expanduser()
        if not src.is_file():
            raise HTTPException(status_code=404, detail=f"File not found: {src}")
        out_path, applied = stamp_exif_date_copy(src, request.date_iso)
        return ExifFixResponse(
            output_path=str(out_path),
            date_applied=applied,
            message=f"Saved copy with EXIF date {applied} to {out_path}.",
        )

    @app.post("/api/photos/{uuid}/trim", response_model=VideoTrimResponse)
    def trim_video(uuid: str, request: VideoTrimRequest) -> VideoTrimResponse:
        item = cache.get_photo(uuid)
        if item is None:
            raise HTTPException(status_code=404, detail=f"Unknown photo UUID: {uuid}")
        try:
            out_path, simulated, msg = trim_video_clip(
                item,
                source_mode=cache.get_source_mode(),
                start_sec=request.start_sec,
                duration_sec=request.duration_sec,
            )
        except ValueError as exc:
            raise HTTPException(status_code=400, detail=str(exc)) from exc
        except FileNotFoundError as exc:
            raise HTTPException(status_code=404, detail=str(exc)) from exc
        except Exception as exc:
            raise HTTPException(status_code=500, detail=str(exc)) from exc
        return VideoTrimResponse(
            output_path=str(out_path),
            duration_sec=request.duration_sec,
            simulated=simulated,
            message=msg,
        )

    @app.post("/api/upload/pick", response_model=UploadPickResponse)
    def upload_pick(request: UploadPickRequest) -> UploadPickResponse:
        try:
            folder_path, file_paths, cancelled = pick_local_paths_dialog(mode=request.mode)
        except Exception as exc:
            raise HTTPException(status_code=500, detail=str(exc)) from exc
        return UploadPickResponse(
            mode=request.mode,
            cancelled=cancelled,
            folder_path=folder_path,
            file_paths=file_paths,
        )

    @app.get("/api/upload/preview")
    def upload_preview(
        path: str = Query(...),
        max_edge: int = Query(default=480, ge=120, le=2400),
    ) -> Response:
        try:
            jpeg_bytes = get_local_upload_preview_jpeg(path, max_edge=max_edge)
        except ValueError as exc:
            raise HTTPException(status_code=400, detail=str(exc)) from exc
        except FileNotFoundError as exc:
            raise HTTPException(status_code=404, detail=str(exc)) from exc
        return Response(
            content=jpeg_bytes,
            media_type="image/jpeg",
            headers={"Cache-Control": "public, max-age=3600"},
        )

    @app.get("/api/upload/media")
    def upload_media(path: str = Query(...)) -> Response:
        try:
            kind, payload, media_type, filename = get_local_upload_media_response(path)
        except ValueError as exc:
            raise HTTPException(status_code=400, detail=str(exc)) from exc
        except FileNotFoundError as exc:
            raise HTTPException(status_code=404, detail=str(exc)) from exc
        if kind == "file":
            return FileResponse(path=payload, media_type=media_type, filename=filename)
        return Response(content=payload, media_type=media_type)

    @app.post("/api/upload/check", response_model=UploadCheckResponse)
    def upload_check(request: UploadCheckRequest) -> UploadCheckResponse:
        try:
            source_dir, found, unsupported = scan_local_upload_files(
                folder_path=request.folder_path,
                file_paths=request.file_paths,
            )
        except FileNotFoundError as exc:
            raise HTTPException(status_code=404, detail=str(exc)) from exc

        candidates: list[UploadCandidate] = []
        new_count = 0
        dup_count = 0
        for path_obj, media_kind in found:
            size_bytes = path_obj.stat().st_size
            dup = cache.find_upload_duplicate(filename=path_obj.name, size_bytes=size_bytes)
            if dup is not None:
                dup_count += 1
                status = "duplicate"
            else:
                new_count += 1
                status = "new"
            candidates.append(
                UploadCandidate(
                    file_path=str(path_obj),
                    filename=path_obj.name,
                    size_bytes=size_bytes,
                    media_type=media_kind,  # type: ignore[arg-type]
                    status=status,  # type: ignore[arg-type]
                    duplicate=dup,
                )
            )
        return UploadCheckResponse(
            source_dir=source_dir,
            new_count=new_count,
            duplicate_count=dup_count,
            unsupported_count=unsupported,
            candidates=candidates,
        )

    @app.post("/api/upload/commit", response_model=UploadCommitResponse)
    def upload_commit(request: UploadCommitRequest) -> UploadCommitResponse:
        try:
            imported, skipped, replaced, failed, deleted_local, simulated, errors, msg = import_files_to_photos(
                actions=[a.model_dump() for a in request.actions],
                source_mode=cache.get_source_mode(),
                target_album=request.target_album,
                delete_local_after_import=request.delete_local_after_import,
            )
        except PermissionError as exc:
            raise HTTPException(status_code=403, detail=str(exc)) from exc
        except Exception as exc:
            raise HTTPException(status_code=500, detail=str(exc)) from exc
        if imported > 0:
            recorded: list[tuple[str, int, str]] = []
            for act in request.actions:
                if act.action == "skip":
                    continue
                p = Path(act.file_path).expanduser()
                if p.is_file():
                    recorded.append((p.name, p.stat().st_size, str(p)))
            cache.record_uploaded_files(
                entries=recorded,
                target_album=request.target_album or "",
            )
        return UploadCommitResponse(
            imported_count=imported,
            skipped_count=skipped,
            replaced_count=replaced,
            failed_count=failed,
            deleted_local_count=deleted_local,
            simulated=simulated,
            message=msg,
            errors=errors,
        )

    @app.get("/api/memories/on-this-day", response_model=OnThisDayResponse)
    def on_this_day(month_day: str | None = Query(default=None)) -> OnThisDayResponse:
        return cache.get_on_this_day(month_day=month_day)

    @app.get("/api/places/summary", response_model=PlacesSummaryResponse)
    def places_summary(limit: int = Query(default=30, ge=1, le=100)) -> PlacesSummaryResponse:
        return PlacesSummaryResponse(places=cache.get_places_summary(limit=limit))

    @app.get("/api/analytics/forecast", response_model=StorageForecastResponse)
    def storage_forecast() -> StorageForecastResponse:
        return cache.get_storage_forecast()

    @app.get("/api/vault/docs", response_model=VaultDocsResponse)
    def vault_docs(limit: int = Query(default=80, ge=1, le=200)) -> VaultDocsResponse:
        items = cache.get_vault_docs(limit=limit)
        return VaultDocsResponse(
            total_count=len(items),
            total_bytes=sum(i.size_bytes for i in items),
            items=items,
        )

    @app.post("/api/vault/backup", response_model=BackupRunResponse)
    def backup_vault_docs(request: BackupPlanRequest) -> BackupRunResponse:
        items = cache.get_vault_docs(limit=request.limit)
        dest = Path(request.dest_dir).expanduser().resolve()
        dest.mkdir(parents=True, exist_ok=True)
        simulated = cache.get_source_mode() == "demo"
        copied = 0
        copied_bytes = 0
        for item in items:
            out_file = dest / f"{item.uuid[:8]}_{item.filename}"
            if simulated or not item.original_path or not Path(item.original_path).is_file():
                out_file.write_bytes(get_thumbnail_jpeg(item, cache.get_source_mode()))
            else:
                shutil.copy2(item.original_path, out_file)
            copied += 1
            copied_bytes += item.size_bytes
        return BackupRunResponse(
            dest_dir=str(dest),
            backed_up_count=copied,
            backed_up_bytes=copied_bytes,
            simulated=simulated,
            message=f"Backed up {copied} protected document(s) to {dest}.",
        )

    @app.post("/api/backup/plan", response_model=BackupPlanResponse)
    def backup_plan(request: BackupPlanRequest) -> BackupPlanResponse:
        dest = str(Path(request.dest_dir).expanduser().resolve())
        unbacked_cnt, unbacked_bytes, already_cnt, _ = cache.get_backup_plan(dest_dir=dest)
        return BackupPlanResponse(
            dest_dir=dest,
            unbacked_count=unbacked_cnt,
            unbacked_bytes=unbacked_bytes,
            already_backed_count=already_cnt,
        )

    @app.post("/api/backup/run", response_model=BackupRunResponse)
    def backup_run(request: BackupPlanRequest) -> BackupRunResponse:
        dest = Path(request.dest_dir).expanduser().resolve()
        dest_str = str(dest)
        _, _, _, unbacked = cache.get_backup_plan(dest_dir=dest_str)
        batch = unbacked[: request.limit]
        simulated = cache.get_source_mode() == "demo"
        dest.mkdir(parents=True, exist_ok=True)

        copied_items = []
        for item in batch:
            ym = item.date_iso[:7] if len(item.date_iso) >= 7 else "unknown"
            year, month = (ym.split("-", 1) if "-" in ym else (ym, "00"))
            target_dir = dest / year / month
            target_dir.mkdir(parents=True, exist_ok=True)
            out_file = target_dir / item.filename
            if simulated or not item.original_path or not Path(item.original_path).is_file():
                out_file.write_bytes(get_thumbnail_jpeg(item, cache.get_source_mode()))
            else:
                shutil.copy2(item.original_path, out_file)
            copied_items.append(item)

        cache.record_backup_items(dest_dir=dest_str, items=copied_items)
        return BackupRunResponse(
            dest_dir=dest_str,
            backed_up_count=len(copied_items),
            backed_up_bytes=sum(i.size_bytes for i in copied_items),
            simulated=simulated,
            message=f"Incrementally backed up {len(copied_items)} new item(s) to {dest_str} (organized by YYYY/MM/).",
        )

    @app.post("/api/export/zip")
    def export_zip(request: ExportZipRequest) -> Response:
        if request.uuids:
            items = cache.get_items_by_uuids(request.uuids[: request.limit])
            bundle_name = f"selected_{len(items)}"
        elif request.person:
            _, picks = cache.find_best_photos(person=request.person, limit=request.limit)
            items = [p.item for p in picks]
            bundle_name = f"best_{request.person.strip().replace(' ', '_')}"
        elif request.album:
            items, _ = cache.list_photos(bucket="all", album=request.album, limit=request.limit)
            bundle_name = f"album_{request.album.strip().replace(' ', '_')}"
        else:
            items, _ = cache.list_photos(bucket="keeper", limit=request.limit)
            bundle_name = "highlights"

        if not items:
            raise HTTPException(status_code=404, detail="No matching items found to export.")

        buf = io.BytesIO()
        manifest = []
        with zipfile.ZipFile(buf, mode="w", compression=zipfile.ZIP_DEFLATED) as zf:
            for idx, item in enumerate(items, start=1):
                data = get_full_image_jpeg(item, cache.get_source_mode(), download=False)
                entry_name = f"{idx:02d}_{Path(item.filename).stem}.jpg"
                zf.writestr(entry_name, data)
                manifest.append(
                    {
                        "file": entry_name,
                        "original_filename": item.filename,
                        "date_iso": item.date_iso,
                        "persons": item.persons,
                        "albums": item.albums,
                    }
                )
            zf.writestr("manifest.json", json.dumps(manifest, indent=2))

        return Response(
            content=buf.getvalue(),
            media_type="application/zip",
            headers={"Content-Disposition": f'attachment; filename="{bundle_name}.zip"'},
        )

    @app.post("/api/photos/{uuid}/rescue", response_model=VideoRescueResponse)
    def rescue_video(uuid: str, request: VideoRescueRequest) -> VideoRescueResponse:
        item = cache.get_photo(uuid)
        if item is None:
            raise HTTPException(status_code=404, detail=f"Unknown photo UUID: {uuid}")
        try:
            out_path, orig_bytes, out_bytes, simulated, message = rescue_video_to_folder(
                item,
                source_mode=cache.get_source_mode(),
                dest_dir=Path(request.dest_dir),
                compress_1080p=request.compress_1080p,
            )
        except ValueError as exc:
            raise HTTPException(status_code=400, detail=str(exc)) from exc
        except FileNotFoundError as exc:
            raise HTTPException(status_code=404, detail=str(exc)) from exc
        except Exception as exc:
            raise HTTPException(status_code=500, detail=str(exc)) from exc

        return VideoRescueResponse(
            output_path=str(out_path),
            original_bytes=orig_bytes,
            output_bytes=out_bytes,
            saved_bytes=max(0, orig_bytes - out_bytes),
            compressed=request.compress_1080p,
            simulated=simulated,
            message=message,
        )

    @app.post("/api/triage", response_model=TriageUpdateResponse)
    def triage(request: TriageUpdateRequest) -> TriageUpdateResponse:
        updated = cache.update_triage(request.uuids, request.status)
        return TriageUpdateResponse(updated_count=updated, summary=cache.get_summary())

    @app.post("/api/stage", response_model=StageAlbumResponse)
    def stage(request: StageAlbumRequest) -> StageAlbumResponse:
        if request.uuids is not None:
            items = cache.get_items_by_uuids(request.uuids)
            target_uuids = [item.uuid for item in items]
            estimated_bytes = sum(item.size_bytes for item in items)
        else:
            trash_pairs = cache.get_trash_uuids()
            target_uuids = [u for u, _ in trash_pairs]
            estimated_bytes = sum(sz for _, sz in trash_pairs)

        if not target_uuids:
            raise HTTPException(
                status_code=400,
                detail="No items marked as trash to stage.",
            )

        try:
            staged_count, simulated, message = stage_uuids_to_album(
                uuids=target_uuids,
                album_name=request.album_name,
                source_mode=cache.get_source_mode(),
            )
        except Exception as exc:
            raise HTTPException(
                status_code=500,
                detail=f"Failed to stage album in Photos.app: {exc}",
            ) from exc

        return StageAlbumResponse(
            album_name=request.album_name,
            staged_count=staged_count,
            estimated_bytes=estimated_bytes,
            simulated=simulated,
            message=message,
        )

    @app.post("/api/delete", response_model=DeletePhotosResponse)
    def delete_photos(request: DeletePhotosRequest) -> DeletePhotosResponse:
        if request.uuids is not None:
            items = cache.get_items_by_uuids(request.uuids)
            target_uuids = [item.uuid for item in items]
            estimated_bytes = sum(item.size_bytes for item in items)
        else:
            trash_pairs = cache.get_trash_uuids()
            target_uuids = [u for u, _ in trash_pairs]
            items = cache.get_items_by_uuids(target_uuids)
            estimated_bytes = sum(sz for _, sz in trash_pairs)

        if not target_uuids:
            raise HTTPException(
                status_code=400,
                detail="No items selected or marked as trash to delete.",
            )

        try:
            deleted_count, simulated, message = delete_uuids_from_photos(
                uuids=target_uuids,
                source_mode=cache.get_source_mode(),
            )
        except PermissionError as exc:
            raise HTTPException(status_code=403, detail=str(exc)) from exc
        except Exception as exc:
            raise HTTPException(
                status_code=500,
                detail=f"Failed to delete items in Apple Photos: {exc}",
            ) from exc

        if deleted_count > 0:
            reason_summary = sorted({r for item in items for r in item.cleanup_reasons})
            cache.record_deletion_audit(
                deleted_count=deleted_count,
                total_bytes=estimated_bytes,
                simulated=simulated,
                filenames=[item.filename for item in items],
                reasons=reason_summary,
            )
            cache.delete_photos(target_uuids)

        return DeletePhotosResponse(
            deleted_count=deleted_count,
            estimated_bytes=estimated_bytes,
            simulated=simulated,
            message=message,
            summary=cache.get_summary(),
        )

    @app.get("/api/clusters", response_model=ClusterListResponse)
    def get_clusters() -> ClusterListResponse:
        clusters = cache.list_clusters()
        return ClusterListResponse(
            clusters=clusters,
            total_recoverable_bytes=sum(c.recoverable_bytes for c in clusters),
        )

    @app.post("/api/clusters/build", response_model=ClusterListResponse)
    def build_clusters(request: ClusterBuildRequest) -> ClusterListResponse:
        items, _ = cache.list_photos(
            bucket="all",
            media_type="photo",
            album=request.album,
            sort="newest",
            offset=0,
            limit=request.limit,
        )
        clusters = build_similarity_clusters(
            items,
            source_mode=cache.get_source_mode(),
            time_window_sec=request.time_window_sec,
            distance_threshold=request.distance_threshold,
        )
        cache.replace_clusters(clusters)
        return ClusterListResponse(
            clusters=clusters,
            total_recoverable_bytes=sum(c.recoverable_bytes for c in clusters),
        )

    @app.post("/api/clusters/{cluster_id}/trash-extras", response_model=TriageUpdateResponse)
    def trash_cluster_extras(cluster_id: str) -> TriageUpdateResponse:
        cluster = cache.get_cluster(cluster_id)
        if cluster is None:
            raise HTTPException(status_code=404, detail=f"Unknown cluster: {cluster_id}")
        keep_uuid = cluster.ai_pick_uuid or cluster.winner_uuid
        to_trash = [
            item.uuid
            for item in cluster.items
            if item.uuid != keep_uuid and item.triage_status != "protect"
        ]
        updated = cache.update_triage(to_trash, "trash")
        return TriageUpdateResponse(updated_count=updated, summary=cache.get_summary())

    @app.post("/api/clusters/{cluster_id}/ai-pick", response_model=PhotoCluster)
    def ai_pick_cluster(cluster_id: str, request: AiClusterPickRequest) -> PhotoCluster:
        cluster = cache.get_cluster(cluster_id)
        if cluster is None:
            raise HTTPException(status_code=404, detail=f"Unknown cluster: {cluster_id}")
        try:
            pick_uuid, reason = pick_best_cluster_with_ai(
                cluster,
                source_mode=cache.get_source_mode(),
                provider=request.provider,
                model=request.model,
                api_key=request.api_key,
                ollama_url=request.ollama_url,
                respect_pii_gate=request.respect_pii_gate,
            )
        except PermissionError as exc:
            raise HTTPException(status_code=403, detail=str(exc)) from exc
        except ValueError as exc:
            raise HTTPException(status_code=400, detail=str(exc)) from exc
        except Exception as exc:
            raise HTTPException(status_code=502, detail=f"AI provider error: {exc}") from exc

        cache.update_cluster_ai_pick(cluster_id, pick_uuid, reason)
        updated_cluster = cache.get_cluster(cluster_id)
        if updated_cluster is None:
            raise HTTPException(status_code=404, detail=f"Cluster missing after update: {cluster_id}")
        return updated_cluster

    @app.get("/api/ai/status", response_model=AiStatusResponse)
    def ai_status(ollama_url: str = Query(default="http://127.0.0.1:11434")) -> AiStatusResponse:
        ollama_ok, ollama_models = probe_ollama(ollama_url)
        lms_ok, lms_models = probe_lmstudio()
        return AiStatusResponse(
            apple_vision_available=is_apple_vision_available(),
            lmstudio_running=lms_ok,
            lmstudio_models=lms_models,
            ollama_running=ollama_ok,
            ollama_models=ollama_models,
            mlx_vlm_available=is_mlx_vlm_available(),
            avconvert_available=is_avconvert_available(),
        )

    @app.post("/api/ai/analyze", response_model=AiAnalyzeResponse)
    def ai_analyze(request: AiAnalyzeRequest) -> AiAnalyzeResponse:
        if request.uuids:
            targets = cache.get_items_by_uuids(request.uuids)
        else:
            targets, _ = cache.list_photos(
                bucket="candidates",
                media_type="photo",
                triage_status="pending",
                sort="roi",
                offset=0,
                limit=request.limit,
            )

        updated_items = []
        skipped_pii = 0
        source_mode = cache.get_source_mode()
        for item in targets[: request.limit]:
            try:
                updated, pii_blocked = analyze_item_with_ai(
                    item,
                    source_mode=source_mode,
                    provider=request.provider,
                    model=request.model,
                    api_key=request.api_key,
                    ollama_url=request.ollama_url,
                    respect_pii_gate=request.respect_pii_gate,
                )
            except ValueError as exc:
                raise HTTPException(status_code=400, detail=str(exc)) from exc
            except Exception as exc:
                raise HTTPException(status_code=502, detail=f"AI analysis error: {exc}") from exc

            if pii_blocked:
                skipped_pii += 1
            cache.update_ai_metadata(
                updated.uuid,
                ocr_text=updated.ocr_text,
                doc_category=updated.doc_category,
                ai_verdict=updated.ai_verdict,
                ai_reason=updated.ai_reason,
                ai_model=updated.ai_model,
            )
            updated_items.append(updated)

        return AiAnalyzeResponse(
            analyzed_count=len(updated_items),
            skipped_pii_count=skipped_pii,
            provider=request.provider,
            items=updated_items,
        )

    @app.post("/api/ai/ask-photos", response_model=VisualAskResponse)
    def ask_photos(request: VisualAskRequest) -> VisualAskResponse:
        targets, _ = cache.list_photos(
            bucket="all",
            media_type="photo",
            album=request.album or "all",
            person=request.person or "all",
            start_date=request.start_date,
            end_date=request.end_date,
            sort="worst_score",
            offset=0,
            limit=request.limit * 2,
        )
        q_lower = request.question.lower()
        face_query = any(w in q_lower for w in ("eye", "blink", "face", "ugly", "awkward", "wink", "smile"))
        if face_query:
            targets.sort(
                key=lambda it: (
                    0 if (it.visual_tags or it.persons) else 1,
                    0 if not it.is_screenshot else 1,
                    it.scores.overall if it.scores.overall is not None else 0.5,
                )
            )
        else:
            targets.sort(
                key=lambda it: (
                    0 if not it.is_screenshot else 1,
                    it.scores.overall if it.scores.overall is not None else 0.5,
                )
            )

        selected = targets[: request.limit]
        source_mode = cache.get_source_mode()
        matches: list[VisualAskMatch] = []
        skipped_pii = 0

        for item in selected:
            try:
                updated, match, pii_blocked = ask_item_visually(
                    item,
                    question=request.question,
                    source_mode=source_mode,
                    provider=request.provider,
                    model=request.model,
                    api_key=request.api_key,
                    ollama_url=request.ollama_url,
                    respect_pii_gate=request.respect_pii_gate,
                )
            except ValueError as exc:
                raise HTTPException(status_code=400, detail=str(exc)) from exc
            except Exception as exc:
                raise HTTPException(status_code=502, detail=f"Visual inspection error: {exc}") from exc

            if pii_blocked:
                skipped_pii += 1
            if updated.visual_tags or updated.face_metrics or updated.ai_reason:
                cache.update_ai_metadata(
                    updated.uuid,
                    ai_verdict=updated.ai_verdict,
                    ai_reason=updated.ai_reason,
                    ai_model=updated.ai_model,
                    visual_tags=updated.visual_tags,
                    face_metrics=updated.face_metrics,
                    extra_labels=updated.labels,
                )
            if match is not None:
                matches.append(match)

        matches.sort(key=lambda m: (m.confidence, m.item.roi_score), reverse=True)
        return VisualAskResponse(
            question=request.question,
            provider=request.provider,
            inspected_count=len(selected),
            skipped_pii_count=skipped_pii,
            matches=matches,
        )

    @app.post("/api/ai/index-library", response_model=VisualIndexResponse)
    def index_library_visually(request: VisualIndexRequest) -> VisualIndexResponse:
        if request.uuids:
            targets = cache.get_items_by_uuids(request.uuids)
        else:
            targets, _ = cache.list_photos(
                bucket="all",
                media_type="photo",
                sort="newest",
                offset=0,
                limit=request.limit * 2,
            )
            if request.only_unindexed:
                targets = [t for t in targets if not t.ai_caption and not t.visual_tags]

        selected = targets[: request.limit]
        source_mode = cache.get_source_mode()
        indexed_items = []
        skipped_pii = 0

        for item in selected:
            try:
                updated, pii_blocked = index_item_visually(
                    item,
                    source_mode=source_mode,
                    provider=request.provider,
                    model=request.model,
                    api_key=request.api_key,
                    ollama_url=request.ollama_url,
                    respect_pii_gate=request.respect_pii_gate,
                )
            except ValueError as exc:
                raise HTTPException(status_code=400, detail=str(exc)) from exc
            except Exception as exc:
                raise HTTPException(status_code=502, detail=f"Visual indexing error: {exc}") from exc

            if pii_blocked:
                skipped_pii += 1
            cache.update_ai_metadata(
                updated.uuid,
                ocr_text=updated.ocr_text,
                doc_category=updated.doc_category,
                ai_reason=updated.ai_reason,
                ai_model=updated.ai_model,
                ai_caption=updated.ai_caption,
                visual_tags=updated.visual_tags,
                face_metrics=updated.face_metrics,
                extra_labels=updated.labels,
            )
            indexed_items.append(updated)

        return VisualIndexResponse(
            indexed_count=len(indexed_items),
            skipped_pii_count=skipped_pii,
            provider=request.provider,
            items=indexed_items,
        )

    @app.get("/api/analytics", response_model=AnalyticsResponse)
    def analytics() -> AnalyticsResponse:
        return AnalyticsResponse(years=cache.get_year_analytics())

    @app.post("/api/goal-plan", response_model=GoalPlanResponse)
    def goal_plan(request: GoalPlanRequest) -> GoalPlanResponse:
        allowed: set[str] = set()
        if request.include_large_videos:
            allowed.add("large_video")
        if request.include_blurry:
            allowed.add("blurry")
        if request.include_screenshots:
            allowed.add("screenshot")
        if request.include_downloaded_junk:
            allowed.add("downloaded_junk")
        if request.include_bursts:
            allowed.add("burst_extra")

        target_bytes = int(request.target_gb * (1024**3))
        items, planned_bytes = cache.build_goal_plan(
            target_bytes=target_bytes,
            allowed_buckets=allowed,
        )
        return GoalPlanResponse(
            target_bytes=target_bytes,
            planned_bytes=planned_bytes,
            item_count=len(items),
            items=items,
        )

    @app.get("/api/trips", response_model=TripListResponse)
    def list_trips() -> TripListResponse:
        return TripListResponse(trips=build_trips(cache.list_all_photos()))

    @app.post("/api/search/nl", response_model=NaturalSearchResponse)
    def search_natural_language(request: NaturalSearchRequest) -> NaturalSearchResponse:
        return natural_language_search(cache, request.query, limit=request.limit)

    @app.get("/api/audit-log", response_model=AuditLogResponse)
    def audit_log() -> AuditLogResponse:
        entries, total_deleted, total_reclaimed = cache.list_audit_log()
        return AuditLogResponse(
            total_deleted_count=total_deleted,
            total_reclaimed_bytes=total_reclaimed,
            entries=entries,
        )

    @app.get("/api/settings", response_model=AppSettings)
    def get_settings() -> AppSettings:
        return AppSettings(
            skip_delete_confirm=cache.get_setting("skip_delete_confirm", "false") == "true",
            view_mode=cache.get_setting("view_mode", "grid") or "grid",
            default_sort=cache.get_setting("default_sort", "roi") or "roi",
            show_info_panel=cache.get_setting("show_info_panel", "true") != "false",
        )

    @app.post("/api/settings", response_model=AppSettings)
    def update_settings(request: AppSettingsUpdateRequest) -> AppSettings:
        if request.skip_delete_confirm is not None:
            cache.set_setting(
                "skip_delete_confirm",
                "true" if request.skip_delete_confirm else "false",
            )
        if request.view_mode in {"grid", "compact", "list"}:
            cache.set_setting("view_mode", request.view_mode)
        if request.default_sort in {"roi", "size", "worst_score", "best_score", "newest", "oldest"}:
            cache.set_setting("default_sort", request.default_sort)
        if request.show_info_panel is not None:
            cache.set_setting("show_info_panel", "true" if request.show_info_panel else "false")
        return AppSettings(
            skip_delete_confirm=cache.get_setting("skip_delete_confirm", "false") == "true",
            view_mode=cache.get_setting("view_mode", "grid") or "grid",
            default_sort=cache.get_setting("default_sort", "roi") or "roi",
            show_info_panel=cache.get_setting("show_info_panel", "true") != "false",
        )

    @app.get("/api/smart-albums", response_model=SmartAlbumListResponse)
    def list_smart_albums() -> SmartAlbumListResponse:
        rows = cache.list_smart_albums()
        return SmartAlbumListResponse(albums=[SmartAlbum(**r) for r in rows])

    @app.post("/api/smart-albums", response_model=SmartAlbum)
    def create_smart_album(request: SmartAlbumCreateRequest) -> SmartAlbum:
        row = cache.create_smart_album(name=request.name, filters=request.filters)
        return SmartAlbum(**row)

    @app.delete("/api/smart-albums/{album_id}")
    def delete_smart_album(album_id: int) -> dict[str, object]:
        if not cache.delete_smart_album(album_id):
            raise HTTPException(status_code=404, detail=f"Unknown smart album id: {album_id}")
        return {"deleted": True, "id": album_id}

    @app.post("/api/delete/impact", response_model=SpaceImpactResponse)
    def delete_impact(request: SpaceImpactRequest) -> SpaceImpactResponse:
        data = cache.compute_space_impact(request.uuids or None)
        return SpaceImpactResponse(**data)

    @app.get("/api/places/map", response_model=MapClustersResponse)
    def places_map(limit: int = Query(default=80, ge=1, le=200)) -> MapClustersResponse:
        pins, total = cache.get_map_clusters(limit=limit)
        return MapClustersResponse(pins=[MapClusterPin(**p) for p in pins], total_geotagged=total)

    @app.post("/api/photos/{uuid}/adjust", response_model=PhotoAdjustResponse)
    def adjust_photo(uuid: str, request: PhotoAdjustRequest) -> PhotoAdjustResponse:
        item = cache.get_photo(uuid)
        if item is None:
            raise HTTPException(status_code=404, detail=f"Unknown photo UUID: {uuid}")
        if item.media_type != "photo":
            raise HTTPException(status_code=400, detail="Only photos can be adjusted.")
        try:
            out_path, w, h, msg = adjust_photo_copy(
                item,
                source_mode=cache.get_source_mode(),
                action=request.action,
                angle_deg=request.angle_deg,
            )
        except Exception as exc:
            raise HTTPException(status_code=500, detail=str(exc)) from exc
        return PhotoAdjustResponse(
            output_path=out_path,
            width=w,
            height=h,
            action=request.action,
            message=msg,
        )

    @app.get("/api/photos/{uuid}/frame")
    def preview_video_frame(uuid: str, timestamp_sec: float = Query(default=1.0, ge=0.0, le=36000.0)) -> Response:
        item = cache.get_photo(uuid)
        if item is None:
            raise HTTPException(status_code=404, detail=f"Unknown photo UUID: {uuid}")
        if item.media_type != "video":
            raise HTTPException(status_code=400, detail="Only videos support frame extraction.")
        data, _ = extract_video_frame_jpeg(
            item,
            source_mode=cache.get_source_mode(),
            timestamp_sec=timestamp_sec,
        )
        return Response(content=data, media_type="image/jpeg")

    @app.post("/api/photos/{uuid}/grab-frame", response_model=VideoFrameGrabResponse)
    def grab_video_frame(uuid: str, request: VideoFrameGrabRequest) -> VideoFrameGrabResponse:
        item = cache.get_photo(uuid)
        if item is None:
            raise HTTPException(status_code=404, detail=f"Unknown photo UUID: {uuid}")
        if item.media_type != "video":
            raise HTTPException(status_code=400, detail="Only videos support frame extraction.")
        out_path, simulated, msg = save_video_frame_jpeg(
            item,
            source_mode=cache.get_source_mode(),
            timestamp_sec=request.timestamp_sec,
        )
        return VideoFrameGrabResponse(
            output_path=out_path,
            timestamp_sec=request.timestamp_sec,
            simulated=simulated,
            message=msg,
        )

    @app.post("/api/photos/{uuid}/note", response_model=PhotoNoteResponse)
    def save_photo_note(uuid: str, request: PhotoNoteRequest) -> PhotoNoteResponse:
        item = cache.get_photo(uuid)
        if item is None:
            raise HTTPException(status_code=404, detail=f"Unknown photo UUID: {uuid}")
        saved = cache.set_photo_note(uuid, request.note)
        return PhotoNoteResponse(uuid=uuid, note=saved)

    @app.get("/api/photos/{uuid}/share-clean")
    def share_clean_photo(uuid: str, max_edge: int = Query(default=1600, ge=400, le=3200)) -> Response:
        item = cache.get_photo(uuid)
        if item is None:
            raise HTTPException(status_code=404, detail=f"Unknown photo UUID: {uuid}")
        if item.media_type != "photo":
            raise HTTPException(status_code=400, detail="Clean JPEG share is for photos only.")
        data = render_privacy_share_jpeg(item, source_mode=cache.get_source_mode(), max_edge=max_edge)
        safe_stem = Path(item.filename).stem.replace('"', "")
        return Response(
            content=data,
            media_type="image/jpeg",
            headers={"Content-Disposition": f'attachment; filename="{safe_stem}_clean_share.jpg"'},
        )

    @app.get("/api/easy-wins", response_model=EasyWinsResponse)
    def easy_wins() -> EasyWinsResponse:
        data = cache.get_easy_wins()
        return EasyWinsResponse(
            health_score=int(data["health_score"]),
            health_label=str(data["health_label"]),
            total_items=int(data["total_items"]),
            total_bytes=int(data["total_bytes"]),
            potential_savings_bytes=int(data["potential_savings_bytes"]),
            wins=[EasyWinCard(**w) for w in data["wins"]],
        )

    @app.get("/api/trash/review", response_model=TrashReviewResponse)
    def trash_review() -> TrashReviewResponse:
        data = cache.get_trash_review()
        return TrashReviewResponse(
            items=data["items"],
            total_bytes=int(data["total_bytes"]),
            favorite_warning_count=int(data["favorite_warning_count"]),
            person_warning_count=int(data["person_warning_count"]),
            album_warning_count=int(data["album_warning_count"]),
            impact=SpaceImpactResponse(**data["impact"]),
        )

    @app.get("/api/people/birthdays", response_model=UpcomingBirthdaysResponse)
    def upcoming_birthdays() -> UpcomingBirthdaysResponse:
        rows = cache.get_upcoming_birthdays()
        return UpcomingBirthdaysResponse(birthdays=[PersonBirthdayItem(**r) for r in rows])

    @app.post("/api/people/birthday", response_model=PersonBirthdayItem)
    def save_person_birthday(request: PersonBirthdayRequest) -> PersonBirthdayItem:
        cache.set_person_birthday(request.name, request.month, request.day)
        rows = cache.get_upcoming_birthdays()
        match = next((r for r in rows if str(r["name"]).lower() == request.name.strip().lower()), None)
        if match is None:
            raise HTTPException(status_code=500, detail="Could not load saved birthday.")
        return PersonBirthdayItem(**match)

    @app.delete("/api/people/birthday/{name}")
    def delete_person_birthday(name: str) -> dict[str, object]:
        if not cache.delete_person_birthday(name):
            raise HTTPException(status_code=404, detail=f"No birthday saved for: {name}")
        return {"deleted": True, "name": name}

    @app.get("/api/audit-log/export")
    def export_audit_log_csv() -> Response:
        entries, _, _ = cache.list_audit_log(limit=500)
        buf = io.StringIO()
        writer = csv.writer(buf)
        writer.writerow(["id", "deleted_at", "deleted_count", "total_bytes", "simulated", "filenames", "reasons"])
        for entry in entries:
            writer.writerow(
                [
                    entry.id,
                    entry.deleted_at,
                    entry.deleted_count,
                    entry.total_bytes,
                    entry.simulated,
                    "; ".join(entry.filenames),
                    "; ".join(entry.reasons),
                ]
            )
        return Response(
            content=buf.getvalue(),
            media_type="text/csv; charset=utf-8",
            headers={"Content-Disposition": 'attachment; filename="dev-osx-photos-audit-log.csv"'},
        )

    @app.get("/api/visual-stats", response_model=VisualStatsResponse)
    def visual_stats() -> VisualStatsResponse:
        return cache.get_visual_stats()

    @app.post("/api/ai/index-job/start", response_model=VisualIndexJobStatus)
    def start_index_job(request: VisualIndexJobRequest) -> VisualIndexJobStatus:
        return indexer.start(
            provider=request.provider,
            model=request.model,
            api_key=request.api_key,
            ollama_url=request.ollama_url,
            respect_pii_gate=request.respect_pii_gate,
            only_unindexed=request.only_unindexed,
            prioritize_people=request.prioritize_people,
            limit=request.limit,
        )

    @app.get("/api/ai/index-job/status", response_model=VisualIndexJobStatus)
    def index_job_status() -> VisualIndexJobStatus:
        return indexer.status()

    @app.get("/api/jobs")
    def list_background_jobs() -> dict[str, object]:
        idx_status = indexer.status()
        batch_status = batch_shrink_manager.get_status()
        shrink_jobs = shrink_manager.list_jobs()
        active_shrink_states = {"queued", "downloading", "compressing", "awaiting_verify", "replacing"}
        active_shrinks = sum(1 for j in shrink_jobs if j.state in active_shrink_states)
        running_count = (
            (1 if idx_status.running else 0)
            + (1 if batch_status.running else 0)
            + active_shrinks
        )
        return {
            "running_count": running_count,
            "visual_indexer": idx_status.model_dump(),
            "batch_shrink": batch_status.model_dump(),
            "video_shrinks": [j.model_dump() for j in shrink_jobs],
        }

    @app.get("/api/logs/recent")
    def get_recent_logs(
        lines: int = Query(default=100, ge=1, le=500),
        query: str | None = Query(default=None),
    ) -> dict[str, object]:
        """Return recent lines from the backend runtime log (.run/backend.log), optionally filtered."""
        log_path = Path(__file__).resolve().parents[3] / ".run" / "backend.log"
        if not log_path.is_file():
            return {"log_path": ".run/backend.log", "exists": False, "line_count": 0, "lines": []}
        try:
            raw_lines = log_path.read_text(encoding="utf-8", errors="replace").splitlines()
        except Exception as exc:
            raise HTTPException(status_code=500, detail=f"Could not read log file: {exc}") from exc
        if query and query.strip():
            needle = query.strip().lower()
            raw_lines = [ln for ln in raw_lines if needle in ln.lower()]
        tail = raw_lines[-lines:]
        return {
            "log_path": ".run/backend.log",
            "exists": True,
            "query": query,
            "line_count": len(tail),
            "lines": tail,
        }

    @app.get("/api/library/diagnostics")
    def library_diagnostics() -> dict[str, object]:
        """Single read-only diagnostic snapshot: missing previews, indexing %, face clusters, shrink stats & active jobs."""
        summary = cache.get_summary()
        visual = cache.get_visual_stats()
        clusters = cache.list_face_clusters(include_named=False, include_skipped=False, limit=1)
        shrink_hist = get_shrink_history(cache, limit=5)
        idx_status = indexer.status()
        batch_status = batch_shrink_manager.get_status()
        shrink_jobs = shrink_manager.list_jobs()
        active_shrinks = sum(
            1
            for j in shrink_jobs
            if j.state in {"queued", "downloading", "compressing", "awaiting_verify", "replacing"}
        )

        with cache._connect() as conn:
            miss_prev_row = conn.execute(
                "SELECT COUNT(*) FROM photos WHERE preview_path IS NULL OR preview_path = ''"
            ).fetchone()
            miss_orig_row = conn.execute(
                "SELECT COUNT(*) FROM photos WHERE original_path IS NULL OR original_path = ''"
            ).fetchone()
            sample_rows = conn.execute(
                "SELECT uuid, filename, albums_json, date_iso FROM photos WHERE preview_path IS NULL OR preview_path = '' LIMIT 20"
            ).fetchall()

        missing_samples = [
            {
                "uuid": str(r["uuid"]),
                "filename": str(r["filename"]),
                "albums": json.loads(r["albums_json"] or "[]"),
                "date_iso": str(r["date_iso"] or ""),
            }
            for r in sample_rows
        ]
        return {
            "source_mode": summary.source_mode,
            "last_scanned_at": summary.last_scanned_at,
            "total_items": summary.total_items,
            "total_bytes": summary.total_bytes,
            "missing_preview_count": int(miss_prev_row[0]) if miss_prev_row else 0,
            "missing_preview_samples": missing_samples,
            "missing_original_count": int(miss_orig_row[0]) if miss_orig_row else 0,
            "visual_indexing": {
                "indexed_photos": visual.indexed_photos,
                "total_photos": visual.total_photos,
                "indexed_percent": visual.indexed_percent,
            },
            "face_clusters": {
                "total_clusters": clusters["total_clusters"],
                "unnamed_count": clusters["unnamed_count"],
                "named_count": clusters["named_count"],
                "skipped_count": clusters["skipped_count"],
            },
            "shrink_summary": {
                "count": shrink_hist.count,
                "total_original_bytes": shrink_hist.total_original_bytes,
                "total_saved_bytes": shrink_hist.total_saved_bytes,
                "recent_entries": [e.model_dump() for e in shrink_hist.entries],
            },
            "active_jobs_count": (
                (1 if idx_status.running else 0)
                + (1 if batch_status.running else 0)
                + active_shrinks
            ),
        }

    @app.post("/api/ai/index-job/stop", response_model=VisualIndexJobStatus)
    def stop_index_job() -> VisualIndexJobStatus:
        return indexer.stop()

    @app.get("/api/people/gallery", response_model=PeopleGalleryResponse)
    def people_gallery(include_unknown: bool = Query(default=False)) -> PeopleGalleryResponse:
        profiles = cache.list_people_profiles(include_unknown=include_unknown)
        vis = sum(1 for p in profiles if p.visibility == "visible")
        hid = sum(1 for p in profiles if p.visibility != "visible")
        synced = sum(1 for p in profiles if p.visibility != "visible" and p.ios_synced)
        return PeopleGalleryResponse(
            visible_count=vis,
            hidden_count=hid,
            ios_synced_count=synced,
            people=profiles,
        )

    @app.post("/api/people/ios-sync")
    def set_person_ios_sync(request: PersonIosSyncRequest) -> dict[str, object]:
        cache.set_person_ios_synced(request.name, request.ios_synced)
        return {"name": request.name, "ios_synced": request.ios_synced}

    @app.post("/api/people/visibility")
    def set_person_visibility(request: PersonVisibilityRequest) -> dict[str, object]:
        cache.set_person_visibility(request.name, request.visibility)
        return {"name": request.name, "visibility": request.visibility}

    @app.post("/api/people/alias")
    def set_person_alias(request: PersonAliasRequest) -> dict[str, object]:
        cache.set_person_alias(request.name, request.alias)
        return {"name": request.name, "alias": request.alias}

    @app.post("/api/people/rename", response_model=RenamePersonResponse)
    def rename_person(request: RenamePersonRequest) -> RenamePersonResponse:
        try:
            count = cache.rename_person(request.old_name, request.new_name)
        except ValueError as exc:
            raise HTTPException(status_code=400, detail=str(exc)) from exc
        return RenamePersonResponse(
            old_name=request.old_name.strip(),
            new_name=request.new_name.strip(),
            updated_count=count,
            message=f'Renamed "{request.old_name.strip()}" → "{request.new_name.strip()}" across {count} item(s).',
        )

    @app.post("/api/photos/tag-person-batch", response_model=TagPersonResponse)
    def tag_person_batch(request: TagPersonBatchRequest) -> TagPersonResponse:
        try:
            count, _ = cache.tag_person(
                request.uuids,
                request.name,
                replace_unknown=request.replace_unknown,
            )
        except ValueError as exc:
            raise HTTPException(status_code=400, detail=str(exc)) from exc
        clean = request.name.strip()
        return TagPersonResponse(
            name=clean,
            updated_count=count,
            message=f'Named "{clean}" on {count} item(s).',
        )

    @app.post("/api/photos/{uuid}/tag-person", response_model=TagPersonResponse)
    def tag_person_photo(uuid: str, request: TagPersonRequest) -> TagPersonResponse:
        if cache.get_photo(uuid) is None:
            raise HTTPException(status_code=404, detail=f"Unknown photo UUID: {uuid}")
        try:
            count, updated = cache.tag_person(
                [uuid],
                request.name,
                replace_unknown=request.replace_unknown,
            )
        except ValueError as exc:
            raise HTTPException(status_code=400, detail=str(exc)) from exc
        clean = request.name.strip()
        return TagPersonResponse(
            name=clean,
            updated_count=count,
            persons=updated.get(uuid, []),
            message=f'Named "{clean}" on this item.',
        )

    @app.post("/api/photos/{uuid}/untag-person", response_model=TagPersonResponse)
    def untag_person_photo(uuid: str, request: UntagPersonRequest) -> TagPersonResponse:
        try:
            persons = cache.untag_person(uuid, request.name)
        except KeyError as exc:
            raise HTTPException(status_code=404, detail=f"Unknown photo UUID: {uuid}") from exc
        clean = request.name.strip()
        return TagPersonResponse(
            name=clean,
            updated_count=1,
            persons=persons,
            message=f'Removed "{clean}" from this item.',
        )

    @app.get("/api/people/face/{uuid}")
    def person_face_avatar(uuid: str) -> Response:
        item = cache.get_photo(uuid)
        if item is None:
            raise HTTPException(status_code=404, detail=f"Unknown photo UUID: {uuid}")
        faces_dir = cache.db_path.parent / "faces"
        faces_dir.mkdir(parents=True, exist_ok=True)
        cached_face = faces_dir / f"{uuid}.jpg"
        if cached_face.is_file():
            return Response(
                content=cached_face.read_bytes(),
                media_type="image/jpeg",
                headers={"Cache-Control": "public, max-age=86400"},
            )
        data = render_face_avatar_jpeg(item, source_mode=cache.get_source_mode(), size=256)
        cached_face.write_bytes(data)
        return Response(
            content=data,
            media_type="image/jpeg",
            headers={"Cache-Control": "public, max-age=86400"},
        )

    @app.get("/api/people/clusters")
    def people_face_clusters(
        include_named: bool = Query(default=False),
        include_skipped: bool = Query(default=False),
        limit: int = Query(default=80, ge=1, le=300),
    ) -> dict[str, object]:
        return cache.list_face_clusters(
            include_named=include_named is True,
            include_skipped=include_skipped is True,
            limit=limit,
        )

    @app.post("/api/people/discover-faces")
    def discover_people_faces() -> dict[str, object]:
        source_mode = cache.get_source_mode()
        lib_path = cache.get_library_path() if hasattr(cache, "get_library_path") else None
        try:
            clusters = extract_face_clusters(
                source_mode=source_mode,
                library_path=lib_path,
                demo_items=cache.list_all_photos() if source_mode == "demo" else None,
            )
        except Exception as exc:
            raise HTTPException(status_code=500, detail=f"Could not read face clusters: {exc}") from exc
        count = cache.upsert_face_clusters(clusters)
        listing = cache.list_face_clusters(include_named=False, include_skipped=False, limit=80)
        return {
            "discovered_clusters": count,
            **listing,
        }

    @app.get("/api/people/cluster-avatar/{cluster_id}")
    def people_cluster_avatar(cluster_id: str) -> Response:
        cluster = cache.get_face_cluster(cluster_id)
        if cluster is None:
            raise HTTPException(status_code=404, detail=f"Unknown face cluster: {cluster_id}")
        sample_uuid = str(cluster.get("sample_uuid") or "")
        item = cache.get_photo(sample_uuid)
        if item is None:
            raise HTTPException(status_code=404, detail=f"Sample photo not found for cluster: {cluster_id}")
        faces_dir = cache.db_path.parent / "faces"
        faces_dir.mkdir(parents=True, exist_ok=True)
        safe_id = "".join(ch if ch.isalnum() or ch in "-_" else "_" for ch in cluster_id)
        cached_face = faces_dir / f"cluster_{safe_id}.jpg"
        if cached_face.is_file():
            return Response(
                content=cached_face.read_bytes(),
                media_type="image/jpeg",
                headers={"Cache-Control": "public, max-age=86400"},
            )
        data = render_face_avatar_jpeg(
            item,
            source_mode=cache.get_source_mode(),
            size=256,
            face_cx=cluster.get("face_cx") if isinstance(cluster.get("face_cx"), (int, float)) else None,
            face_cy=cluster.get("face_cy") if isinstance(cluster.get("face_cy"), (int, float)) else None,
            face_size=cluster.get("face_size") if isinstance(cluster.get("face_size"), (int, float)) else None,
        )
        cached_face.write_bytes(data)
        return Response(
            content=data,
            media_type="image/jpeg",
            headers={"Cache-Control": "public, max-age=86400"},
        )

    @app.post("/api/people/clusters/{cluster_id}/name")
    def name_people_cluster(cluster_id: str, request: TagPersonRequest) -> dict[str, object]:
        try:
            clean_name, updated_count = cache.name_face_cluster(cluster_id, request.name)
        except KeyError as exc:
            raise HTTPException(status_code=404, detail=f"Unknown face cluster: {cluster_id}") from exc
        except ValueError as exc:
            raise HTTPException(status_code=400, detail=str(exc)) from exc
        return {
            "cluster_id": cluster_id,
            "name": clean_name,
            "updated_count": updated_count,
            "message": f'Named "{clean_name}" across {updated_count} photo(s)!',
        }

    @app.post("/api/people/clusters/{cluster_id}/skip")
    def skip_people_cluster(cluster_id: str, skipped: bool = Query(default=True)) -> dict[str, object]:
        cache.skip_face_cluster(cluster_id, skipped=skipped is True)
        return {"cluster_id": cluster_id, "skipped": skipped is True}

    @app.get("/api/people/together", response_model=TogetherWithResponse)
    def people_together(
        persons: str = Query(default=""),
        limit: int = Query(default=36, ge=1, le=120),
    ) -> TogetherWithResponse:
        names = [p.strip() for p in persons.split(",") if p.strip()]
        return cache.find_together_photos(persons=names, limit=limit)

    @app.get("/api/albums/suggestions", response_model=AlbumSuggestionsResponse)
    def album_suggestions(include_dismissed: bool = Query(default=False)) -> AlbumSuggestionsResponse:
        return cache.suggest_albums_for_orphans(include_dismissed=include_dismissed is True)

    @app.post("/api/albums/suggestions/create", response_model=CreateSuggestedAlbumResponse)
    def create_suggested_album(request: CreateSuggestedAlbumRequest) -> CreateSuggestedAlbumResponse:
        name = request.album_name.strip()
        added, simulated, msg = stage_uuids_to_album(
            uuids=request.uuids,
            album_name=name,
            source_mode=cache.get_source_mode(),
        )
        if added > 0 and request.suggestion_id:
            cache.dismiss_album_suggestion(request.suggestion_id)
        return CreateSuggestedAlbumResponse(
            album_name=name,
            added_count=added,
            simulated=simulated,
            message=msg,
        )

    @app.post("/api/albums/suggestions/dismiss")
    def dismiss_suggested_album(request: DismissSuggestionRequest) -> dict[str, object]:
        cache.dismiss_album_suggestion(request.suggestion_id)
        return {"dismissed": True, "suggestion_id": request.suggestion_id}

    @app.post("/api/albums/suggestions/reset-dismissed")
    def reset_dismissed_album_suggestions() -> dict[str, object]:
        restored = cache.reset_dismissed_suggestions()
        return {"restored": restored}

    # --- Phase 15: Next-Gen Photo OS ---

    @app.get("/api/memories/wrapped", response_model=WrappedResponse)
    def year_wrapped(year: str = Query(default="2025")) -> WrappedResponse:
        return compute_year_wrapped(cache, year)

    @app.get("/api/memories/wrapped/card")
    def year_wrapped_card(year: str = Query(default="2025")) -> Response:
        wrapped = compute_year_wrapped(cache, year)
        png = render_wrapped_card_png(wrapped)
        return Response(
            content=png,
            media_type="image/png",
            headers={"Content-Disposition": f'attachment; filename="wrapped_{year}.png"'},
        )

    @app.get("/api/quarantine", response_model=QuarantineListResponse)
    def quarantine_list() -> QuarantineListResponse:
        return list_quarantine(cache)

    @app.post("/api/quarantine/add", response_model=QuarantineListResponse)
    def quarantine_add(request: QuarantineActionRequest) -> QuarantineListResponse:
        return add_to_quarantine(cache, request.uuids, request.days, request.reason)

    @app.post("/api/quarantine/release", response_model=QuarantineListResponse)
    def quarantine_release(request: QuarantineActionRequest) -> QuarantineListResponse:
        return release_from_quarantine(cache, request.uuids)

    @app.get("/api/cleanup/custom-rules", response_model=list[CustomRule])
    def custom_rules_list() -> list[CustomRule]:
        return list_custom_rules(cache)

    @app.post("/api/cleanup/custom-rules", response_model=CustomRule)
    def custom_rules_create(request: CustomRuleCreateRequest) -> CustomRule:
        return create_custom_rule(cache, request.name, request.conditions)

    @app.delete("/api/cleanup/custom-rules/{rule_id}")
    def custom_rules_delete(rule_id: int) -> dict[str, object]:
        if not delete_custom_rule(cache, rule_id):
            raise HTTPException(status_code=404, detail=f"Unknown rule id: {rule_id}")
        return {"deleted": True, "id": rule_id}

    @app.post("/api/cleanup/custom-rules/{rule_id}/run", response_model=CustomRuleRunResponse)
    def custom_rules_run(rule_id: int) -> CustomRuleRunResponse:
        res = run_custom_rule(cache, rule_id)
        if res is None:
            raise HTTPException(status_code=404, detail=f"Unknown rule id: {rule_id}")
        return res

    @app.get("/api/receipts/expenses", response_model=ExpenseSummaryResponse)
    def receipt_expenses() -> ExpenseSummaryResponse:
        return extract_receipt_expenses(cache)

    @app.get("/api/receipts/expenses/export")
    def receipt_expenses_csv() -> Response:
        csv_text = expenses_to_csv(extract_receipt_expenses(cache))
        return Response(
            content=csv_text.encode("utf-8"),
            media_type="text/csv; charset=utf-8",
            headers={"Content-Disposition": 'attachment; filename="receipt_expenses.csv"'},
        )

    @app.post("/api/photos/{uuid}/redact", response_model=RedactResponse)
    def redact_photo(uuid: str) -> RedactResponse:
        item = cache.get_photo(uuid)
        if item is None:
            raise HTTPException(status_code=404, detail=f"Unknown photo UUID: {uuid}")
        if item.media_type != "photo":
            raise HTTPException(status_code=400, detail="Only photos can be redacted.")
        return redact_sensitive_photo_copy(item, source_mode=cache.get_source_mode())

    @app.get("/api/duplicates/exact", response_model=ExactDuplicatesResponse)
    def exact_duplicates(limit_groups: int = Query(default=40, ge=1, le=200)) -> ExactDuplicatesResponse:
        return find_exact_duplicates(cache, limit_groups=limit_groups)

    @app.get("/api/live-photos/heavy")
    def heavy_live_photos(limit: int = Query(default=40, ge=1, le=200)) -> dict[str, object]:
        items, _ = cache.list_photos(bucket="all", live_only=True, sort="size", limit=limit)
        items.sort(key=lambda i: -i.live_video_bytes)
        return {
            "count": len(items),
            "total_live_video_bytes": sum(i.live_video_bytes for i in items),
            "items": [i.model_dump() for i in items],
        }

    @app.post("/api/share/family-pack", response_model=FamilyPackResponse)
    def family_pack(request: FamilyPackRequest) -> FamilyPackResponse:
        return export_family_pack(cache, request)

    @app.post("/api/backup/drift", response_model=BackupDriftResponse)
    def backup_drift(request: BackupDriftRequest) -> BackupDriftResponse:
        return detect_backup_drift(cache, request.backup_dir)

    @app.post("/api/memories/reel", response_model=ReelExportResponse)
    def memories_reel(request: ReelExportRequest) -> ReelExportResponse:
        return export_memories_reel(cache, request)

    @app.post("/api/photos/{uuid}/ask", response_model=AskOnePhotoResponse)
    def ask_one_photo(uuid: str, request: AskOnePhotoRequest) -> AskOnePhotoResponse:
        item = cache.get_photo(uuid)
        if item is None:
            raise HTTPException(status_code=404, detail=f"Unknown photo UUID: {uuid}")
        return ask_about_one_photo(item, request.question)

    @app.get("/api/search/moods", response_model=MoodSearchResponse)
    def search_mood(mood: str = Query(default="warm_sunset"), limit: int = Query(default=80, ge=1, le=200)) -> MoodSearchResponse:
        return search_by_mood(cache, mood, limit=limit)

    @app.post("/api/organize/auto-plan", response_model=AutoOrganizePlanResponse)
    def auto_organize_plan() -> AutoOrganizePlanResponse:
        return build_auto_organize_plan(cache)

    @app.get("/api/cloud-backup/targets", response_model=CloudTargetsResponse)
    def cloud_targets() -> CloudTargetsResponse:
        return discover_cloud_backup_targets()

    @app.post("/api/cloud-backup/plan", response_model=CloudBackupPlanResponse)
    def cloud_backup_plan(request: CloudBackupRequest) -> CloudBackupPlanResponse:
        return plan_cloud_backup(cache, request)

    @app.post("/api/cloud-backup/run", response_model=CloudBackupRunResponse)
    def cloud_backup_run(request: CloudBackupRequest) -> CloudBackupRunResponse:
        return run_cloud_backup(cache, request)

    # --- 1-Click Smart Video Shrink & Replace in iCloud ---

    @app.get("/api/photos/{uuid}/shrink-estimate", response_model=ShrinkEstimateResponse)
    def video_shrink_estimate(uuid: str, preset: ShrinkPreset = Query(default="balanced")) -> ShrinkEstimateResponse:
        item = cache.get_photo(uuid)
        if item is None:
            raise HTTPException(status_code=404, detail=f"Unknown photo UUID: {uuid}")
        if item.media_type != "video":
            raise HTTPException(status_code=400, detail="Only video items can be shrunk.")
        return build_shrink_estimate(item, cache.get_source_mode(), preset)

    @app.post("/api/photos/{uuid}/shrink-replace", response_model=ShrinkJobStatus)
    def video_shrink_start(uuid: str, request: ShrinkReplaceRequest) -> ShrinkJobStatus:
        item = cache.get_photo(uuid)
        if item is None:
            raise HTTPException(status_code=404, detail=f"Unknown photo UUID: {uuid}")
        if item.media_type != "video":
            raise HTTPException(status_code=400, detail="Only video items can be shrunk.")
        return shrink_manager.start(
            item,
            preset=request.preset,
            replace_original=request.replace_original,
            verify_before_replace=request.verify_before_replace,
        )

    @app.get("/api/photos/{uuid}/shrink-status", response_model=ShrinkJobStatus)
    def video_shrink_status(uuid: str) -> ShrinkJobStatus:
        return shrink_manager.get_status(uuid)

    @app.post("/api/photos/{uuid}/shrink-confirm-replace", response_model=ShrinkJobStatus)
    def video_shrink_confirm(uuid: str, request: ShrinkConfirmRequest) -> ShrinkJobStatus:
        try:
            return shrink_manager.confirm_replace(uuid, replace_original=request.replace_original)
        except ValueError as exc:
            raise HTTPException(status_code=400, detail=str(exc)) from exc
        except FileNotFoundError as exc:
            raise HTTPException(status_code=404, detail=str(exc)) from exc

    @app.post("/api/photos/{uuid}/shrink-discard", response_model=ShrinkJobStatus)
    def video_shrink_discard(uuid: str) -> ShrinkJobStatus:
        return shrink_manager.discard_pending(uuid)

    @app.get("/api/photos/{uuid}/shrink-compare", response_model=ShrinkCompareInfo)
    def video_shrink_compare(uuid: str) -> ShrinkCompareInfo:
        info = shrink_manager.get_compare_info(uuid)
        if info is None:
            raise HTTPException(status_code=404, detail="No compressed video comparison ready for this item.")
        return info

    @app.get("/api/photos/{uuid}/shrink-compare-frame")
    def video_shrink_compare_frame(
        uuid: str,
        side: str = Query(default="before"),
        timestamp_sec: float = Query(default=1.0, ge=0.0),
    ) -> Response:
        item = cache.get_photo(uuid)
        if item is None:
            raise HTTPException(status_code=404, detail=f"Unknown photo UUID: {uuid}")
        if side not in {"before", "after"}:
            raise HTTPException(status_code=400, detail="side must be 'before' or 'after'.")
        try:
            jpg = shrink_manager.get_compare_frame(item, side, timestamp_sec=timestamp_sec)  # type: ignore[arg-type]
        except FileNotFoundError as exc:
            raise HTTPException(status_code=404, detail=str(exc)) from exc
        except Exception as exc:
            raise HTTPException(status_code=500, detail=str(exc)) from exc
        return Response(content=jpg, media_type="image/jpeg", headers={"Cache-Control": "no-store"})

    # --- Phase 17: 1-Click Storage Rescue Suite ---

    @app.get("/api/shrink/top-videos", response_model=ShrinkQueueResponse)
    def shrink_top_videos(
        min_mb: float = Query(default=100.0, ge=0.0),
        limit: int = Query(default=10, ge=1, le=50),
    ) -> ShrinkQueueResponse:
        return list_top_videos_to_shrink(cache, min_mb=min_mb, limit=limit)

    @app.post("/api/shrink/batch/start", response_model=BatchShrinkStatus)
    def shrink_batch_start(request: BatchShrinkStartRequest) -> BatchShrinkStatus:
        return batch_shrink_manager.start(
            request.uuids,
            preset=request.preset,
            replace_original=request.replace_original,
        )

    @app.get("/api/shrink/batch/status", response_model=BatchShrinkStatus)
    def shrink_batch_status() -> BatchShrinkStatus:
        return batch_shrink_manager.get_status()

    @app.post("/api/shrink/batch/stop", response_model=BatchShrinkStatus)
    def shrink_batch_stop() -> BatchShrinkStatus:
        return batch_shrink_manager.stop()

    @app.get("/api/videos/screen-recordings", response_model=ShrinkQueueResponse)
    def old_screen_recordings(
        min_age_days: int = Query(default=90, ge=0, le=3650),
        limit: int = Query(default=30, ge=1, le=100),
    ) -> ShrinkQueueResponse:
        return list_old_screen_recordings(cache, min_age_days=min_age_days, limit=limit)

    @app.post("/api/videos/screen-recordings/batch-shrink", response_model=BatchShrinkStatus)
    def batch_shrink_screen_recordings(
        min_age_days: int = Query(default=90, ge=0, le=3650),
        limit: int = Query(default=30, ge=1, le=100),
        replace_original: bool = Query(default=True),
    ) -> BatchShrinkStatus:
        q = list_old_screen_recordings(cache, min_age_days=min_age_days, limit=limit)
        return batch_shrink_manager.start(
            [x.uuid for x in q.items],
            preset="max_savings",
            replace_original=replace_original,
        )

    @app.get("/api/live-photos/shrink-candidates", response_model=LiveStillCandidatesResponse)
    def live_shrink_candidates(limit: int = Query(default=30, ge=1, le=100)) -> LiveStillCandidatesResponse:
        return list_live_still_candidates(cache, limit=limit)

    @app.post("/api/photos/{uuid}/live-to-still-replace", response_model=SingleReplaceResponse)
    def live_to_still_replace_route(uuid: str, request: SingleReplaceRequest) -> SingleReplaceResponse:
        item = cache.get_photo(uuid)
        if item is None:
            raise HTTPException(status_code=404, detail=f"Unknown photo UUID: {uuid}")
        try:
            return replace_live_with_still(
                item,
                source_mode=cache.get_source_mode(),
                replace_original=request.replace_original,
            )
        except ValueError as exc:
            raise HTTPException(status_code=400, detail=str(exc)) from exc
        except Exception as exc:
            raise HTTPException(status_code=500, detail=str(exc)) from exc

    @app.get("/api/photos/heavy-uncompressed", response_model=HeavyUncompressedResponse)
    def heavy_uncompressed(
        min_mb: float = Query(default=3.0, ge=0.0),
        limit: int = Query(default=30, ge=1, le=100),
    ) -> HeavyUncompressedResponse:
        return list_heavy_uncompressed(cache, min_mb=min_mb, limit=limit)

    @app.post("/api/photos/{uuid}/convert-heic-replace", response_model=SingleReplaceResponse)
    def convert_heic_replace_route(uuid: str, request: SingleReplaceRequest) -> SingleReplaceResponse:
        item = cache.get_photo(uuid)
        if item is None:
            raise HTTPException(status_code=404, detail=f"Unknown photo UUID: {uuid}")
        try:
            return convert_uncompressed_to_heic_replace(
                item,
                source_mode=cache.get_source_mode(),
                quality=request.quality,
                replace_original=request.replace_original,
            )
        except ValueError as exc:
            raise HTTPException(status_code=400, detail=str(exc)) from exc
        except Exception as exc:
            raise HTTPException(status_code=500, detail=str(exc)) from exc

    @app.post("/api/photos/{uuid}/detect-dead-segments", response_model=DeadSegmentReport)
    def detect_dead_segments_route(uuid: str) -> DeadSegmentReport:
        item = cache.get_photo(uuid)
        if item is None:
            raise HTTPException(status_code=404, detail=f"Unknown photo UUID: {uuid}")
        try:
            return detect_dead_segments(item, source_mode=cache.get_source_mode())
        except ValueError as exc:
            raise HTTPException(status_code=400, detail=str(exc)) from exc
        except Exception as exc:
            raise HTTPException(status_code=500, detail=str(exc)) from exc

    @app.post("/api/photos/{uuid}/trim-replace", response_model=SingleReplaceResponse)
    def trim_replace_route(uuid: str, request: TrimReplaceRequest) -> SingleReplaceResponse:
        item = cache.get_photo(uuid)
        if item is None:
            raise HTTPException(status_code=404, detail=f"Unknown photo UUID: {uuid}")
        try:
            return trim_and_replace_video(
                item,
                source_mode=cache.get_source_mode(),
                start_sec=request.start_sec,
                end_sec=request.end_sec,
                replace_original=request.replace_original,
            )
        except ValueError as exc:
            raise HTTPException(status_code=400, detail=str(exc)) from exc
        except Exception as exc:
            raise HTTPException(status_code=500, detail=str(exc)) from exc

    @app.post("/api/rescue/tier-plan", response_model=TierRescuePlanResponse)
    def icloud_tier_rescue_plan(request: TierRescueRequest) -> TierRescuePlanResponse:
        return build_icloud_tier_rescue_plan(
            cache,
            target_gb=request.target_gb,
            include_duplicates=request.include_duplicates,
        )

    # --- Phase 18: Metadata Trust, Shrink History, WhatsApp Date Rescue & Timezone Drift ---

    @app.get("/api/shrink/history", response_model=ShrinkHistoryResponse)
    def shrink_history(limit: int = Query(default=50, ge=1, le=200)) -> ShrinkHistoryResponse:
        return get_shrink_history(cache, limit=limit)

    @app.post("/api/photos/{uuid}/set-date", response_model=SetAssetDateResponse)
    def set_photo_date(uuid: str, request: SetAssetDateRequest) -> SetAssetDateResponse:
        try:
            return set_asset_metadata(
                cache,
                uuid,
                date_iso=request.date_iso,
                source_uuid=request.source_uuid,
                copy_gps=request.copy_gps,
                copy_albums=request.copy_albums,
            )
        except ValueError as exc:
            raise HTTPException(status_code=400, detail=str(exc)) from exc
        except FileNotFoundError as exc:
            raise HTTPException(status_code=404, detail=str(exc)) from exc
        except Exception as exc:
            raise HTTPException(status_code=500, detail=str(exc)) from exc

    @app.get("/api/metadata/whatsapp-date-candidates", response_model=DateRescueListResponse)
    def whatsapp_date_candidates(limit: int = Query(default=50, ge=1, le=200)) -> DateRescueListResponse:
        return find_whatsapp_date_candidates(cache, limit=limit)

    @app.post("/api/metadata/fix-dates-batch", response_model=BatchDateFixResponse)
    def metadata_fix_dates_batch(request: BatchDateFixRequest) -> BatchDateFixResponse:
        return fix_dates_batch(cache, request.items)

    @app.get("/api/metadata/timezone-drift", response_model=TimezoneDriftResponse)
    def metadata_timezone_drift(limit: int = Query(default=50, ge=1, le=200)) -> TimezoneDriftResponse:
        return detect_timezone_drift(cache, limit=limit)

    @app.post("/api/metadata/shift-timezone", response_model=BatchDateFixResponse)
    def metadata_shift_timezone(request: ShiftTimezoneRequest) -> BatchDateFixResponse:
        return shift_timezone_batch(cache, request.uuids, request.offset_hours)

    @app.post("/api/memories/story", response_model=MemoryStoryResponse)
    def create_memory_story(request: MemoryStoryRequest) -> MemoryStoryResponse:
        _, picks = cache.find_best_photos(person=request.person, limit=request.limit)
        picks.sort(key=lambda p: p.item.date_iso)
        chapters = [
            MemoryStoryChapter(
                caption=(
                    f"{p.item.date_iso[:10]} — "
                    f"{', '.join(p.highlights[:2]) if p.highlights else 'Highlight'}"
                    f"{f' in {p.item.place_name}' if p.item.place_name else ''}"
                ),
                item=p.item,
                beauty_score=p.beauty_score,
            )
            for p in picks
        ]
        summary = (
            f"{len(chapters)} curated highlight(s)"
            f"{f' featuring {request.person}' if request.person.strip() else ''} "
            "ordered chronologically from best available scores."
        )
        return MemoryStoryResponse(title=request.title, summary=summary, chapters=chapters)

    def _collect_cache_stats() -> CacheStatsResponse:
        root = cache.db_path.parent
        defs = [
            ("thumbs", "Thumbnails Cache", root / "thumbs"),
            ("videos", "Video Proxies (720p MP4)", root / "videos"),
            ("storyboards", "Video Storyboards", root / "storyboards"),
        ]
        buckets: list[CacheBucketStats] = []
        total = 0
        for key, label, folder in defs:
            cnt = 0
            sz = 0
            if folder.is_dir():
                for f in folder.rglob("*"):
                    if f.is_file():
                        cnt += 1
                        sz += f.stat().st_size
            total += sz
            buckets.append(CacheBucketStats(bucket=key, label=label, file_count=cnt, total_bytes=sz))
        return CacheStatsResponse(total_bytes=total, buckets=buckets)

    @app.get("/api/cache/stats", response_model=CacheStatsResponse)
    def cache_stats() -> CacheStatsResponse:
        return _collect_cache_stats()

    @app.post("/api/cache/clear", response_model=CacheClearResponse)
    def clear_cache(request: CacheClearRequest) -> CacheClearResponse:
        root = cache.db_path.parent
        allowed = {"thumbs", "videos", "storyboards"}
        cleared = 0
        reclaimed = 0
        for name in request.buckets:
            if name not in allowed:
                continue
            folder = root / name
            if not folder.is_dir():
                continue
            for f in list(folder.rglob("*")):
                if f.is_file():
                    reclaimed += f.stat().st_size
                    f.unlink(missing_ok=True)
                    cleared += 1
        return CacheClearResponse(
            cleared_files=cleared,
            reclaimed_bytes=reclaimed,
            stats=_collect_cache_stats(),
        )

    @app.post("/api/delete/readiness", response_model=DeleteReadinessResponse)
    def delete_readiness(request: DeleteReadinessRequest) -> DeleteReadinessResponse:
        return cache.evaluate_delete_readiness(request.uuids)

    @app.post("/api/photos/super-winner", response_model=SuperWinnerResponse)
    def super_winner(request: SuperWinnerRequest) -> SuperWinnerResponse:
        return cache.pick_super_winner(request.uuids)

    @app.get("/api/people/best", response_model=BestPhotosResponse)
    def best_photos_for_person(
        person: str = Query(default=""),
        limit: int = Query(default=36, ge=1, le=120),
        include_videos: bool = Query(default=False),
    ) -> BestPhotosResponse:
        total, picks = cache.find_best_photos(
            person=person,
            limit=limit,
            include_videos=include_videos,
        )
        return BestPhotosResponse(
            person=person.strip() or "All People",
            total_candidates=total,
            picks=picks,
        )

    @app.get("/api/recipes", response_model=SmartRecipeListResponse)
    def list_recipes() -> SmartRecipeListResponse:
        return SmartRecipeListResponse(recipes=cache.list_recipes())

    @app.post("/api/recipes", response_model=SmartRecipe)
    def create_recipe(request: SmartRecipeCreateRequest) -> SmartRecipe:
        return cache.create_recipe(
            name=request.name,
            query=request.query,
            description=request.description,
        )

    @app.delete("/api/recipes/{recipe_id}")
    def delete_recipe(recipe_id: int) -> dict[str, object]:
        deleted = cache.delete_recipe(recipe_id)
        if not deleted:
            raise HTTPException(status_code=404, detail=f"Unknown recipe id: {recipe_id}")
        return {"deleted": True, "id": recipe_id}

    @app.get("/api/photos/{uuid}/twins", response_model=TwinCompareResponse)
    def get_photo_twins(uuid: str, window_seconds: int = Query(default=300, ge=10, le=3600)) -> TwinCompareResponse:
        target, twins = cache.find_twins(uuid, window_seconds=window_seconds)
        if target is None:
            raise HTTPException(status_code=404, detail=f"Unknown photo UUID: {uuid}")
        pool = [target, *twins]

        def _rank_key(item):
            tags = set(item.visual_tags)
            blink_penalty = -0.6 if ({"one_eye_closed", "eyes_closed", "crying_or_distressed"} & tags) else 0.0
            smile_bonus = 0.25 if ({"smiling", "laughing"} & tags) else 0.0
            fav_bonus = 0.35 if item.is_favorite else 0.0
            overall = item.scores.overall if item.scores.overall is not None else 0.0
            return overall + blink_penalty + smile_bonus + fav_bonus

        best = max(pool, key=_rank_key)
        return TwinCompareResponse(target=target, twins=twins, recommended_keep_uuid=best.uuid)

    if has_web_ui:
        app.mount("/", StaticFiles(directory=resolved_web_dir, html=True), name="web-ui")

    return app


app = create_app()
