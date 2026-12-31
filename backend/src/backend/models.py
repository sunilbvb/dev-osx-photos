from __future__ import annotations

from typing import Literal

from pydantic import BaseModel, Field

QualityBucket = Literal[
    "blurry",
    "large_video",
    "screenshot",
    "downloaded_junk",
    "burst_extra",
    "keeper",
]

QualityTier = Literal["best", "average", "bad", "worst", "unscored"]
TriageStatus = Literal["pending", "keep", "trash", "protect"]
ScanMode = Literal["auto", "photos", "demo"]
SortOption = Literal["roi", "size", "worst_score", "best_score", "newest", "oldest"]


class ScoreBreakdown(BaseModel):
    """Subset of Apple Photos ML quality metrics exposed via osxphotos."""

    overall: float | None = None
    failure: float | None = None
    noise: float | None = None
    low_light: float | None = None
    curation: float | None = None
    behavioral: float | None = None


class PhotoItem(BaseModel):
    """Normalized media item returned by the API and persisted in SQLite."""

    uuid: str
    filename: str
    media_type: Literal["photo", "video"]
    date_iso: str
    size_bytes: int
    is_favorite: bool = False
    is_screenshot: bool = False
    is_burst: bool = False
    is_live_photo: bool = False
    live_video_bytes: int = 0
    is_non_camera: bool = False
    camera_make: str | None = None
    camera_model: str | None = None
    place_name: str | None = None
    latitude: float | None = None
    longitude: float | None = None
    albums: list[str] = Field(default_factory=list)
    persons: list[str] = Field(default_factory=list)
    labels: list[str] = Field(default_factory=list)
    scores: ScoreBreakdown = Field(default_factory=ScoreBreakdown)
    quality_bucket: QualityBucket = "keeper"
    quality_tier: QualityTier = "unscored"
    cleanup_reasons: list[str] = Field(default_factory=list)
    protected_reasons: list[str] = Field(default_factory=list)
    roi_score: float = 0.0
    triage_status: TriageStatus = "pending"
    has_local_preview: bool = False
    preview_path: str | None = None
    original_path: str | None = None
    ocr_text: str | None = None
    doc_category: str | None = None
    ai_verdict: str | None = None
    ai_reason: str | None = None
    ai_model: str | None = None
    ai_caption: str | None = None
    visual_tags: list[str] = Field(default_factory=list)
    face_metrics: dict[str, float] = Field(default_factory=dict)
    user_note: str = ""


class BucketStats(BaseModel):
    """Aggregate count and byte total for a single quality bucket."""

    bucket: QualityBucket
    label: str
    count: int
    total_bytes: int


class TierStats(BaseModel):
    """Aggregate count and byte total for a quality tier (best/average/bad/worst)."""

    tier: QualityTier
    label: str
    count: int
    total_bytes: int


class AlbumSummary(BaseModel):
    """Summary and quality breakdown for an existing Apple Photos album."""

    name: str
    total_count: int
    total_bytes: int
    best_count: int = 0
    average_count: int = 0
    bad_count: int = 0
    worst_count: int = 0
    unscored_count: int = 0


class AlbumListResponse(BaseModel):
    """List of existing albums and their quality stats."""

    albums: list[AlbumSummary]


class LibrarySummary(BaseModel):
    """Top-level storage and quality summary for the dashboard."""

    source_mode: Literal["photos", "demo", "unscanned"]
    library_path: str | None = None
    last_scanned_at: str | None = None
    total_items: int
    total_bytes: int
    recoverable_bytes: int
    staged_trash_count: int
    staged_trash_bytes: int
    kept_count: int
    protected_count: int
    pending_cleanup_count: int
    live_photo_count: int = 0
    live_video_bytes: int = 0
    non_camera_count: int = 0
    favorite_count: int = 0
    video_count: int = 0
    location_count: int = 0
    missing_location_count: int = 0
    un_albumed_count: int = 0
    no_people_count: int = 0
    no_date_count: int = 0
    buckets: list[BucketStats]
    tiers: list[TierStats] = Field(default_factory=list)


class ScanThresholds(BaseModel):
    """Configurable heuristics for classifying low-value or space-heavy assets."""

    overall_threshold: float = Field(default=0.25, ge=0.0, le=1.0)
    failure_threshold: float = Field(default=-0.4, ge=-1.0, le=1.0)
    min_video_mb: int = Field(default=100, ge=10, le=5000)
    protect_people: bool = True
    protect_albums: bool = True


class ScanRequest(BaseModel):
    """Request payload for triggering a library scan."""

    mode: ScanMode = "auto"
    library_path: str | None = None
    thresholds: ScanThresholds = Field(default_factory=ScanThresholds)


class ScanResponse(BaseModel):
    """Response returned after scanning a library."""

    summary: LibrarySummary
    warning: str | None = None


class PhotoListResponse(BaseModel):
    """Paginated photo list response."""

    items: list[PhotoItem]
    total: int
    offset: int
    limit: int


class TriageUpdateRequest(BaseModel):
    """Request to update triage status for one or more media items."""

    uuids: list[str] = Field(min_length=1)
    status: TriageStatus


class TriageUpdateResponse(BaseModel):
    """Response after updating triage decisions."""

    updated_count: int
    summary: LibrarySummary


class StageAlbumRequest(BaseModel):
    """Request to stage selected or trash-marked items into an Apple Photos album."""

    album_name: str = Field(default="Review - AI Cleanup", min_length=1, max_length=120)
    uuids: list[str] | None = None


class StageAlbumResponse(BaseModel):
    """Result of staging items into an Apple Photos album."""

    album_name: str
    staged_count: int
    estimated_bytes: int
    simulated: bool
    message: str


class DeletePhotosRequest(BaseModel):
    """Request to delete marked-trash or explicit UUIDs via PhotoKit (moves to Recently Deleted)."""

    uuids: list[str] | None = None


class DeletePhotosResponse(BaseModel):
    """Result of deleting items via PhotoKit."""

    deleted_count: int
    estimated_bytes: int
    simulated: bool
    message: str
    summary: LibrarySummary


class ClusterBuildRequest(BaseModel):
    """Request to cluster visually similar / burst photos."""

    time_window_sec: int = Field(default=180, ge=10, le=86400)
    distance_threshold: float = Field(default=0.32, ge=0.05, le=1.5)
    limit: int = Field(default=600, ge=10, le=5000)
    album: str = "all"


class PhotoCluster(BaseModel):
    """Group of visually similar shots with an automatically chosen best pick."""

    cluster_id: str
    title: str
    captured_at: str
    winner_uuid: str
    extra_uuids: list[str]
    recoverable_bytes: int
    ai_pick_uuid: str | None = None
    ai_pick_reason: str | None = None
    items: list[PhotoItem] = Field(default_factory=list)


class ClusterListResponse(BaseModel):
    """List of near-duplicate / burst clusters."""

    clusters: list[PhotoCluster]
    total_recoverable_bytes: int


AiProvider = Literal["apple_vision", "lmstudio", "mlx_vlm", "ollama", "gemini", "openai"]


class AiAnalyzeRequest(BaseModel):
    """Request to run OCR + optional Local/Frontier AI analysis on specific items."""

    uuids: list[str] | None = None
    provider: AiProvider = "apple_vision"
    model: str | None = None
    api_key: str | None = None
    ollama_url: str = "http://127.0.0.1:11434"
    respect_pii_gate: bool = True
    limit: int = Field(default=20, ge=1, le=100)


class AiAnalyzeResponse(BaseModel):
    """Summary of an AI analysis batch."""

    analyzed_count: int
    skipped_pii_count: int
    provider: AiProvider
    items: list[PhotoItem]


class AiClusterPickRequest(BaseModel):
    """Request a contact-sheet Best-of-N tie-breaker for a cluster."""

    provider: AiProvider = "ollama"
    model: str | None = None
    api_key: str | None = None
    ollama_url: str = "http://127.0.0.1:11434"
    respect_pii_gate: bool = True


class AiStatusResponse(BaseModel):
    """Availability status of local Apple Vision, LM Studio, MLX-VLM, Ollama, and macOS video tools."""

    apple_vision_available: bool
    lmstudio_running: bool = False
    lmstudio_models: list[str] = Field(default_factory=list)
    mlx_vlm_available: bool = False
    ollama_running: bool
    ollama_models: list[str] = Field(default_factory=list)
    avconvert_available: bool


class VideoRescueRequest(BaseModel):
    """Request to archive or compress a large video to a target local/SSD folder."""

    dest_dir: str
    compress_1080p: bool = False


class VideoRescueResponse(BaseModel):
    """Result of archiving or compressing a video."""

    output_path: str
    original_bytes: int
    output_bytes: int
    saved_bytes: int
    compressed: bool
    simulated: bool
    message: str


class YearStats(BaseModel):
    """Storage and quality summary for a single calendar year."""

    year: str
    total_count: int
    total_bytes: int
    recoverable_bytes: int
    worst_count: int
    bad_count: int
    average_count: int
    best_count: int


class AnalyticsResponse(BaseModel):
    """Timeline analytics breakdown by year."""

    years: list[YearStats]


class GoalPlanRequest(BaseModel):
    """Request to assemble an optimal cleanup queue to reclaim a target GB amount."""

    target_gb: float = Field(default=10.0, ge=0.5, le=2000.0)
    include_large_videos: bool = True
    include_blurry: bool = True
    include_screenshots: bool = True
    include_downloaded_junk: bool = True
    include_bursts: bool = True


class GoalPlanResponse(BaseModel):
    """Ordered cleanup plan hitting or approaching the storage goal."""

    target_bytes: int
    planned_bytes: int
    item_count: int
    items: list[PhotoItem]


class TripSummary(BaseModel):
    """Chronological and location-grouped trip or event cluster."""

    trip_id: str
    title: str
    place_name: str | None = None
    start_date: str
    end_date: str
    total_count: int
    total_bytes: int
    recoverable_bytes: int
    worst_count: int = 0
    bad_count: int = 0
    best_count: int = 0


class TripListResponse(BaseModel):
    """List of detected trips and events."""

    trips: list[TripSummary]


class NaturalSearchRequest(BaseModel):
    """Natural-language query against library metadata, OCR text, and scores."""

    query: str = Field(min_length=1, max_length=300)
    limit: int = Field(default=80, ge=1, le=200)


class NaturalSearchResponse(BaseModel):
    """Matched items plus a human-readable summary of interpreted query filters."""

    query: str
    interpreted_filters: list[str]
    total: int
    items: list[PhotoItem]


class AuditLogEntry(BaseModel):
    """Recorded deletion batch for user traceability."""

    id: int
    deleted_at: str
    deleted_count: int
    total_bytes: int
    simulated: bool
    filenames: list[str]
    reasons: list[str]


class AuditLogResponse(BaseModel):
    """History of deletion batches and cumulative space reclaimed."""

    total_deleted_count: int
    total_reclaimed_bytes: int
    entries: list[AuditLogEntry]


class PersonSummary(BaseModel):
    """Recognized person facet with quality breakdown."""

    name: str
    total_count: int
    total_bytes: int
    worst_count: int = 0
    bad_count: int = 0
    aliases: list[str] = Field(default_factory=list)


class FacetsResponse(BaseModel):
    """Available library facets for album, person, situation, place, and year search."""

    albums: list[str] = Field(default_factory=list)
    persons: list[PersonSummary] = Field(default_factory=list)
    situations: list[str] = Field(default_factory=list)
    places: list[str] = Field(default_factory=list)
    years: list[str] = Field(default_factory=list)


class VisualAskRequest(BaseModel):
    """Request to visually inspect photos against a natural-language question."""

    question: str = Field(min_length=2, max_length=240)
    provider: AiProvider = "apple_vision"
    model: str | None = None
    api_key: str | None = None
    ollama_url: str = "http://127.0.0.1:11434"
    respect_pii_gate: bool = True
    person: str | None = None
    album: str | None = None
    start_date: str | None = None
    end_date: str | None = None
    limit: int = Field(default=24, ge=1, le=60)


class VisualAskMatch(BaseModel):
    """Matched photo from a visual AI / Apple Vision inspection pass."""

    item: PhotoItem
    confidence: float
    reason: str
    matched_tags: list[str] = Field(default_factory=list)


class VisualAskResponse(BaseModel):
    """Result of asking a direct visual question across candidate photos."""

    question: str
    provider: AiProvider
    inspected_count: int
    skipped_pii_count: int = 0
    matches: list[VisualAskMatch] = Field(default_factory=list)


class VisualIndexRequest(BaseModel):
    """Batch-index lighting, facial expressions, scenes, and optional VLM captions."""

    uuids: list[str] | None = None
    provider: AiProvider = "apple_vision"
    model: str | None = None
    api_key: str | None = None
    ollama_url: str = "http://127.0.0.1:11434"
    respect_pii_gate: bool = True
    only_unindexed: bool = True
    limit: int = Field(default=30, ge=1, le=100)


class VisualIndexResponse(BaseModel):
    """Summary of batch visual indexing run."""

    indexed_count: int
    skipped_pii_count: int = 0
    provider: AiProvider
    items: list[PhotoItem] = Field(default_factory=list)


class VisualStatsResponse(BaseModel):
    """Live coverage and tag counts across the indexed library."""

    total_photos: int
    indexed_photos: int
    indexed_percent: float = 0.0
    tag_counts: dict[str, int] = Field(default_factory=dict)


class VisualIndexJobRequest(BaseModel):
    """Request to start background visual indexing of local thumbnails."""

    provider: AiProvider = "apple_vision"
    model: str | None = None
    api_key: str | None = None
    ollama_url: str = "http://127.0.0.1:11434"
    respect_pii_gate: bool = True
    only_unindexed: bool = True
    prioritize_people: bool = True
    limit: int = Field(default=200, ge=0, le=50000)


class VisualIndexJobStatus(BaseModel):
    """Live progress snapshot for background visual indexing."""

    running: bool
    total: int
    processed: int
    indexed: int
    errors: int
    current_filename: str | None = None
    percent: float = 0.0
    eta_seconds: float | None = None
    provider: AiProvider = "apple_vision"
    last_finished_at: str | None = None
    visual_stats: VisualStatsResponse | None = None


class SmartRecipe(BaseModel):
    """Saved one-click natural-language cleanup query."""

    id: int
    name: str
    query: str
    description: str = ""
    created_at: str


class SmartRecipeCreateRequest(BaseModel):
    """Create a new saved smart cleanup recipe."""

    name: str = Field(min_length=2, max_length=80)
    query: str = Field(min_length=2, max_length=240)
    description: str = ""


class SmartRecipeListResponse(BaseModel):
    """List of saved smart cleanup recipes."""

    recipes: list[SmartRecipe] = Field(default_factory=list)


class TwinCompareResponse(BaseModel):
    """Closest same-moment twin photos for quick Keep-vs-Delete comparison."""

    target: PhotoItem
    twins: list[PhotoItem] = Field(default_factory=list)
    recommended_keep_uuid: str | None = None


class AppSettings(BaseModel):
    """Persistent user preferences stored in the local SQLite cache."""

    skip_delete_confirm: bool = False
    view_mode: str = "grid"
    default_sort: str = "roi"
    show_info_panel: bool = True


class AppSettingsUpdateRequest(BaseModel):
    """Partial update for persistent user preferences."""

    skip_delete_confirm: bool | None = None
    view_mode: str | None = None
    default_sort: str | None = None
    show_info_panel: bool | None = None


class BestPhotoPick(BaseModel):
    """A high-aesthetic, status-ready photo pick with its score and reasons."""

    item: PhotoItem
    beauty_score: int
    highlights: list[str] = Field(default_factory=list)


class BestPhotosResponse(BaseModel):
    """Ranked best/status-ready photos for a person or the whole library."""

    person: str
    total_candidates: int
    picks: list[BestPhotoPick] = Field(default_factory=list)


class ThenNowPair(BaseModel):
    """Pair of top-ranked photos of the same person taken years apart."""

    earlier: BestPhotoPick
    recent: BestPhotoPick
    years_apart: int


class CollageRequest(BaseModel):
    """Request to build a shareable grid collage JPEG from top-ranked photos."""

    person: str = ""
    title: str = "Best Moments"
    ratio: str = "1:1"
    limit: int = Field(default=9, ge=1, le=9)


class EventPackRequest(BaseModel):
    """Export top non-duplicate photos of a person into a shareable local folder."""

    person: str = ""
    theme: str = "Birthday"
    dest_dir: str = "~/Desktop/dev-osx-photos-packs"
    limit: int = Field(default=12, ge=1, le=30)
    crop_ratio: str | None = None


class EventPackResponse(BaseModel):
    """Result of exporting a birthday/event highlight pack."""

    output_dir: str
    exported_count: int
    simulated: bool
    message: str


class LiveStillExportRequest(BaseModel):
    """Export only the still frame of a Live Photo to reclaim paired MOV space safely."""

    dest_dir: str = "~/Desktop/dev-osx-photos-stills"


class LiveStillExportResponse(BaseModel):
    """Result of exporting a Live Photo still image."""

    output_path: str
    saved_bytes_estimate: int
    simulated: bool
    message: str


class TriageUndoResponse(BaseModel):
    """Result of undoing the most recent triage status update."""

    undone_count: int
    previous_status: str | None = None
    summary: LibrarySummary


class CleanupRuleSuggestion(BaseModel):
    """Dry-run summary of a built-in automated cleanup rule."""

    rule_id: str
    title: str
    description: str
    count: int
    total_bytes: int
    uuids: list[str] = Field(default_factory=list)


class CleanupRulesDryRunResponse(BaseModel):
    """Dry-run preview of all suggested automated cleanup rules."""

    rules: list[CleanupRuleSuggestion] = Field(default_factory=list)


class ScreenshotCategoryStats(BaseModel):
    """Count and bytes for an auto-classified screenshot category."""

    category: str
    label: str
    count: int
    total_bytes: int
    safe_to_clean: bool


class StorageBreakdownEntry(BaseModel):
    """Single slice in the disk usage treemap / visual breakdown."""

    key: str
    label: str
    count: int
    total_bytes: int


class StorageBreakdownResponse(BaseModel):
    """Visual disk usage breakdown by media type and cleanup bucket."""

    total_bytes: int
    by_media_type: list[StorageBreakdownEntry] = Field(default_factory=list)
    by_bucket: list[StorageBreakdownEntry] = Field(default_factory=list)
    top_albums: list[StorageBreakdownEntry] = Field(default_factory=list)


UploadResolution = Literal["skip", "keep_both", "replace"]


class UploadDuplicateMatch(BaseModel):
    """Existing Apple Photos item that matches a candidate file to upload."""

    uuid: str
    filename: str
    date_iso: str = ""
    size_bytes: int = 0
    match_reason: str = "exact"


class UploadCandidate(BaseModel):
    """A local photo/video scanned for upload and checked against existing library items."""

    file_path: str
    filename: str
    size_bytes: int
    media_type: Literal["photo", "video"]
    status: Literal["new", "duplicate"] = "new"
    duplicate: UploadDuplicateMatch | None = None


class UploadCheckRequest(BaseModel):
    """Scan a local folder or list of files before importing into Apple Photos / iCloud."""

    folder_path: str | None = None
    file_paths: list[str] = Field(default_factory=list)


class UploadPickRequest(BaseModel):
    """Open the native macOS Finder dialog to choose files or a folder for upload."""

    mode: Literal["files", "folder"] = "files"


class UploadPickResponse(BaseModel):
    """Result returned by the native macOS Finder file/folder picker."""

    mode: Literal["files", "folder"]
    cancelled: bool = False
    folder_path: str | None = None
    file_paths: list[str] = Field(default_factory=list)


class UploadCheckResponse(BaseModel):
    """Pre-upload dry-run summary showing new vs already-existing items."""

    source_dir: str | None = None
    new_count: int = 0
    duplicate_count: int = 0
    unsupported_count: int = 0
    candidates: list[UploadCandidate] = Field(default_factory=list)


class UploadFileAction(BaseModel):
    """User-chosen action for a single candidate file."""

    file_path: str
    action: UploadResolution = "skip"
    replace_uuid: str | None = None


class UploadCommitRequest(BaseModel):
    """Execute user-approved imports into Apple Photos / iCloud Photos."""

    actions: list[UploadFileAction] = Field(default_factory=list)
    target_album: str | None = None
    delete_local_after_import: bool = False


class UploadCommitResponse(BaseModel):
    """Summary of an upload/import batch."""

    imported_count: int = 0
    skipped_count: int = 0
    replaced_count: int = 0
    failed_count: int = 0
    deleted_local_count: int = 0
    simulated: bool = False
    message: str
    errors: list[str] = Field(default_factory=list)


class OnThisDayYearGroup(BaseModel):
    """Photos taken on today's month-day in a previous year."""

    year: str
    items: list[PhotoItem] = Field(default_factory=list)


class OnThisDayResponse(BaseModel):
    """On This Day throwback feed grouped by past year."""

    month_day: str
    total_items: int = 0
    groups: list[OnThisDayYearGroup] = Field(default_factory=list)


class PlaceSummary(BaseModel):
    """Aggregated location summary for trip/map exploration."""

    place_name: str
    count: int
    total_bytes: int
    recoverable_bytes: int
    latitude: float | None = None
    longitude: float | None = None


class PlacesSummaryResponse(BaseModel):
    """All recognized places sorted by photo count and size."""

    places: list[PlaceSummary] = Field(default_factory=list)


class MonthlyGrowthPoint(BaseModel):
    """Single month storage addition point."""

    month: str
    count: int
    added_bytes: int


class StorageForecastResponse(BaseModel):
    """Monthly growth trend and projected months until next iCloud storage tier."""

    current_bytes: int
    avg_monthly_bytes: int
    next_tier_label: str
    next_tier_bytes: int
    months_until_full: float | None = None
    monthly_trend: list[MonthlyGrowthPoint] = Field(default_factory=list)


class BackupPlanRequest(BaseModel):
    """Dry-run plan for incremental SSD/folder backup."""

    dest_dir: str = "~/Desktop/dev-osx-photos-backup"
    limit: int = Field(default=500, ge=1, le=50000)


class BackupPlanResponse(BaseModel):
    """Summary of items not yet backed up to the target destination."""

    dest_dir: str
    unbacked_count: int
    unbacked_bytes: int
    already_backed_count: int


class BackupRunResponse(BaseModel):
    """Result of executing an incremental backup batch."""

    dest_dir: str
    backed_up_count: int
    backed_up_bytes: int
    simulated: bool
    message: str


class VaultDocsResponse(BaseModel):
    """Protected OCR-detected sensitive documents (IDs, passports, receipts, tickets)."""

    total_count: int
    total_bytes: int
    items: list[PhotoItem] = Field(default_factory=list)


class ExportZipRequest(BaseModel):
    """Create a downloadable ZIP bundle for an album, Best Moments person, or selected UUIDs."""

    album: str | None = None
    person: str | None = None
    uuids: list[str] = Field(default_factory=list)
    limit: int = Field(default=24, ge=1, le=200)


class TogetherWithResponse(BaseModel):
    """Shared photos containing all requested people, ranked by quality + timeline."""

    persons: list[str] = Field(default_factory=list)
    total_shared: int = 0
    year_counts: dict[str, int] = Field(default_factory=dict)
    picks: list[BestPhotoPick] = Field(default_factory=list)


class SuggestedAlbum(BaseModel):
    """Situation-aware album proposal awaiting user approval before creation."""

    suggestion_id: str
    title: str
    reason: str
    category: str = "situation"  # trip | event | people | situation | favorites | docs
    count: int
    total_bytes: int
    date_range: str = ""
    cover_uuid: str | None = None
    sample_uuids: list[str] = Field(default_factory=list)
    uuids: list[str] = Field(default_factory=list)


class AlbumSuggestionsResponse(BaseModel):
    """Auto-Organize Inbox suggestions for orphan (un-albumed) photos."""

    total_un_albumed: int = 0
    dismissed_count: int = 0
    suggestions: list[SuggestedAlbum] = Field(default_factory=list)


class CreateSuggestedAlbumRequest(BaseModel):
    """User-confirmed request to create a suggested album in Apple Photos."""

    suggestion_id: str = ""
    album_name: str = Field(min_length=1, max_length=120)
    uuids: list[str] = Field(min_length=1)


class CreateSuggestedAlbumResponse(BaseModel):
    """Outcome of creating an approved album via PhotoKit."""

    album_name: str
    added_count: int
    simulated: bool
    message: str


class DismissSuggestionRequest(BaseModel):
    """Hide a suggested album so it stops appearing."""

    suggestion_id: str = Field(min_length=1, max_length=200)


class MemoryStoryRequest(BaseModel):
    """Generate a curated chronological memory recap story."""

    person: str = ""
    title: str = "Memory Highlights"
    limit: int = Field(default=10, ge=1, le=20)


class MemoryStoryChapter(BaseModel):
    """One highlight moment inside a generated memory story."""

    caption: str
    item: PhotoItem
    beauty_score: int


class MemoryStoryResponse(BaseModel):
    """Generated memory story with title, summary, and chronological chapters."""

    title: str
    summary: str
    chapters: list[MemoryStoryChapter] = Field(default_factory=list)


class CacheBucketStats(BaseModel):
    """Disk usage summary for one local cache directory."""

    bucket: str
    label: str
    file_count: int
    total_bytes: int


class CacheStatsResponse(BaseModel):
    """Disk usage across all local .cache/ directories."""

    total_bytes: int
    buckets: list[CacheBucketStats] = Field(default_factory=list)


class CacheClearRequest(BaseModel):
    """Clear one or more local cache buckets safely (never touches Apple Photos)."""

    buckets: list[str] = Field(default_factory=lambda: ["videos", "storyboards"])


class CacheClearResponse(BaseModel):
    """Result of clearing local cache buckets."""

    cleared_files: int
    reclaimed_bytes: int
    stats: CacheStatsResponse


class DeleteReadinessRequest(BaseModel):
    """Check safety score and guardrail warnings before deleting a batch."""

    uuids: list[str] = Field(default_factory=list)


class DeleteReadinessResponse(BaseModel):
    """Confidence score (0-100) and risk warnings for a pending delete batch."""

    total_count: int
    safe_score: int
    flagged_count: int
    warnings: list[str] = Field(default_factory=list)


class SuperWinnerRequest(BaseModel):
    """Compare candidate UUIDs and explain which single shot is the best keeper."""

    uuids: list[str] = Field(default_factory=list)


class SuperWinnerResponse(BaseModel):
    """Recommended best shot among near-identical candidates with explanation."""

    winner_uuid: str | None = None
    explanation: str
    ranked: list[BestPhotoPick] = Field(default_factory=list)


class ExifCheckRequest(BaseModel):
    """Inspect capture dates on candidate upload files."""

    file_paths: list[str] = Field(default_factory=list)


class ExifFileStatus(BaseModel):
    """EXIF capture-date status for one upload candidate."""

    file_path: str
    filename: str
    date_original: str | None = None
    has_exif_date: bool = False


class ExifCheckResponse(BaseModel):
    """EXIF capture-date inspection results."""

    files: list[ExifFileStatus] = Field(default_factory=list)


class ExifFixRequest(BaseModel):
    """Stamp a capture date (YYYY-MM-DD HH:MM:SS) onto a JPEG copy before import."""

    file_path: str
    date_iso: str


class ExifFixResponse(BaseModel):
    """Result of stamping EXIF date metadata onto a copy."""

    output_path: str
    date_applied: str
    message: str


class VideoTrimRequest(BaseModel):
    """Trim a short highlight clip from a video for Status/Reels sharing."""

    start_sec: float = Field(default=0.0, ge=0.0)
    duration_sec: float = Field(default=10.0, ge=1.0, le=60.0)


class VideoTrimResponse(BaseModel):
    """Result of trimming a video highlight clip."""

    output_path: str
    duration_sec: float
    simulated: bool
    message: str


class PhotosLibraryInfo(BaseModel):
    """Discovered macOS .photoslibrary bundle."""

    name: str
    path: str
    is_default: bool = False


class LibrariesResponse(BaseModel):
    """Available .photoslibrary bundles discovered in ~/Pictures."""

    libraries: list[PhotosLibraryInfo] = Field(default_factory=list)


PersonVisibility = Literal["visible", "hidden", "hidden_permanent"]


class PersonProfile(BaseModel):
    """Recognized person with cropped face sample UUID, counts, alias, and hide state."""

    name: str
    display_name: str
    aliases: list[str] = Field(default_factory=list)
    visibility: PersonVisibility = "visible"
    ios_synced: bool = False
    total_count: int = 0
    total_bytes: int = 0
    best_count: int = 0
    worst_count: int = 0
    sample_uuid: str | None = None
    cluster_id: str | None = None


class PeopleGalleryResponse(BaseModel):
    """Visible and hidden people profiles for the People & Faces gallery."""

    visible_count: int = 0
    hidden_count: int = 0
    ios_synced_count: int = 0
    people: list[PersonProfile] = Field(default_factory=list)


class PersonIosSyncRequest(BaseModel):
    """Track whether a hidden person has been mirrored manually on iPhone/iPad Photos."""

    name: str = Field(min_length=1, max_length=120)
    ios_synced: bool


class PersonVisibilityRequest(BaseModel):
    """Set a person's visibility (visible, hidden, or hidden_permanent)."""

    name: str = Field(min_length=1, max_length=120)
    visibility: PersonVisibility


class PersonAliasRequest(BaseModel):
    """Set a custom display name / alias for a person inside dev-osx-photos."""

    name: str = Field(min_length=1, max_length=120)
    alias: str = ""


class TagPersonRequest(BaseModel):
    """Assign a person name to a photo directly inside dev-osx-photos."""

    name: str = Field(min_length=1, max_length=120)
    replace_unknown: bool = True


class TagPersonBatchRequest(BaseModel):
    """Assign a person name to multiple selected photos at once."""

    uuids: list[str] = Field(min_length=1, max_length=500)
    name: str = Field(min_length=1, max_length=120)
    replace_unknown: bool = True


class TagPersonResponse(BaseModel):
    """Result of naming/tagging one or more photos."""

    name: str
    updated_count: int
    persons: list[str] = Field(default_factory=list)
    message: str


class UntagPersonRequest(BaseModel):
    """Remove a person tag from a photo inside dev-osx-photos."""

    name: str = Field(min_length=1, max_length=120)


class RenamePersonRequest(BaseModel):
    """Rename a named person everywhere inside dev-osx-photos (read-only Photos.sqlite)."""

    old_name: str = Field(min_length=1, max_length=120)
    new_name: str = Field(min_length=1, max_length=120)


class RenamePersonResponse(BaseModel):
    """Result of renaming a person across cached photos and future re-scans."""

    old_name: str
    new_name: str
    updated_count: int
    message: str


class SmartAlbum(BaseModel):
    """User-saved filter combination pinned like a macOS Photos Smart Album."""

    id: int
    name: str
    filters: dict[str, object] = Field(default_factory=dict)
    created_at: str


class SmartAlbumCreateRequest(BaseModel):
    """Create a new saved Smart Album preset."""

    name: str = Field(min_length=1, max_length=80)
    filters: dict[str, object] = Field(default_factory=dict)


class SmartAlbumListResponse(BaseModel):
    """All saved Smart Albums."""

    albums: list[SmartAlbum] = Field(default_factory=list)


class SpaceImpactRequest(BaseModel):
    """Simulate deleting specific UUIDs (or all staged trash if empty)."""

    uuids: list[str] = Field(default_factory=list)


class SpaceImpactResponse(BaseModel):
    """What-If space impact simulation before deleting items."""

    item_count: int = 0
    bytes_freed: int = 0
    current_library_bytes: int = 0
    projected_library_bytes: int = 0
    current_icloud_tier_gb: int = 200
    projected_icloud_tier_gb: int = 200
    estimated_months_gained: float = 0.0
    summary_text: str = ""


class MapClusterPin(BaseModel):
    """Geotagged cluster pin plotted on the World Map view."""

    label: str
    latitude: float
    longitude: float
    count: int
    total_bytes: int
    sample_uuid: str


class MapClustersResponse(BaseModel):
    """Clustered GPS pins for the interactive World Map."""

    pins: list[MapClusterPin] = Field(default_factory=list)
    total_geotagged: int = 0


AdjustAction = Literal["rotate_left", "rotate_right", "auto_enhance", "straighten"]


class PhotoAdjustRequest(BaseModel):
    """Non-destructive photo adjustment saved to a new JPEG copy."""

    action: AdjustAction
    angle_deg: float = Field(default=0.0, ge=-15.0, le=15.0)


class PhotoAdjustResponse(BaseModel):
    """Result of saving an adjusted JPEG copy."""

    output_path: str
    width: int
    height: int
    action: str
    message: str


class VideoFrameGrabRequest(BaseModel):
    """Extract a high-res JPEG still frame from a video at a timestamp."""

    timestamp_sec: float = Field(default=1.0, ge=0.0, le=36000.0)


class VideoFrameGrabResponse(BaseModel):
    """Result of saving an extracted video still frame."""

    output_path: str
    timestamp_sec: float
    simulated: bool
    message: str


class PhotoNoteRequest(BaseModel):
    """Save or clear a personal memory note/caption for a photo or video."""

    note: str = Field(default="", max_length=1000)


class PhotoNoteResponse(BaseModel):
    """Persisted personal note response."""

    uuid: str
    note: str


class PersonBirthdayRequest(BaseModel):
    """Save a birthday (month 1-12, day 1-31) for a recognized person."""

    name: str = Field(min_length=1, max_length=120)
    month: int = Field(ge=1, le=12)
    day: int = Field(ge=1, le=31)


class PersonBirthdayItem(BaseModel):
    """Person birthday with days remaining until the next celebration."""

    name: str
    month: int
    day: int
    days_until: int
    sample_uuid: str | None = None
    total_count: int = 0


class UpcomingBirthdaysResponse(BaseModel):
    """List of saved birthdays ordered by soonest first."""

    birthdays: list[PersonBirthdayItem] = Field(default_factory=list)


class EasyWinCard(BaseModel):
    """Plain-English one-click cleanup or organization suggestion."""

    id: str
    title: str
    description: str
    item_count: int
    estimated_bytes: int
    action_label: str
    filter_key: str
    tone: Literal["info", "warning", "success"] = "info"


class EasyWinsResponse(BaseModel):
    """Friendly Library Health Score and prioritized Easy Wins."""

    health_score: int = 100
    health_label: str = "Great"
    total_items: int = 0
    total_bytes: int = 0
    potential_savings_bytes: int = 0
    wins: list[EasyWinCard] = Field(default_factory=list)


class TrashReviewResponse(BaseModel):
    """Everything marked Trash alongside safety flags and space impact."""

    items: list[PhotoItem] = Field(default_factory=list)
    total_bytes: int = 0
    favorite_warning_count: int = 0
    person_warning_count: int = 0
    album_warning_count: int = 0
    impact: SpaceImpactResponse = Field(default_factory=SpaceImpactResponse)
