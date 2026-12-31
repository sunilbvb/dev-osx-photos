class ScoreBreakdown {
  final double? overall;
  final double? failure;
  final double? noise;
  final double? lowLight;
  final double? curation;
  final double? behavioral;

  const ScoreBreakdown({
    this.overall,
    this.failure,
    this.noise,
    this.lowLight,
    this.curation,
    this.behavioral,
  });

  factory ScoreBreakdown.fromJson(Map<String, dynamic> json) => ScoreBreakdown(
    overall: (json['overall'] as num?)?.toDouble(),
    failure: (json['failure'] as num?)?.toDouble(),
    noise: (json['noise'] as num?)?.toDouble(),
    lowLight: (json['low_light'] as num?)?.toDouble(),
    curation: (json['curation'] as num?)?.toDouble(),
    behavioral: (json['behavioral'] as num?)?.toDouble(),
  );
}

class PhotoItem {
  final String uuid;
  final String filename;
  final String mediaType;
  final String dateIso;
  final int sizeBytes;
  final bool isFavorite;
  final bool isScreenshot;
  final bool isBurst;
  final bool isLivePhoto;
  final int liveVideoBytes;
  final bool isNonCamera;
  final String? cameraMake;
  final String? cameraModel;
  final String? placeName;
  final double? latitude;
  final double? longitude;
  final List<String> albums;
  final List<String> persons;
  final List<String> labels;
  final ScoreBreakdown scores;
  final String qualityBucket;
  final String qualityTier;
  final List<String> cleanupReasons;
  final List<String> protectedReasons;
  final double roiScore;
  final String triageStatus;
  final bool hasLocalPreview;
  final String? ocrText;
  final String? docCategory;
  final String? aiVerdict;
  final String? aiReason;
  final String? aiModel;
  final String? aiCaption;
  final List<String> visualTags;
  final Map<String, double> faceMetrics;
  final String userNote;

  const PhotoItem({
    required this.uuid,
    required this.filename,
    required this.mediaType,
    required this.dateIso,
    required this.sizeBytes,
    required this.isFavorite,
    required this.isScreenshot,
    required this.isBurst,
    this.isLivePhoto = false,
    this.liveVideoBytes = 0,
    this.isNonCamera = false,
    this.cameraMake,
    this.cameraModel,
    this.placeName,
    this.latitude,
    this.longitude,
    required this.albums,
    required this.persons,
    required this.labels,
    required this.scores,
    required this.qualityBucket,
    this.qualityTier = 'unscored',
    required this.cleanupReasons,
    required this.protectedReasons,
    required this.roiScore,
    required this.triageStatus,
    required this.hasLocalPreview,
    this.ocrText,
    this.docCategory,
    this.aiVerdict,
    this.aiReason,
    this.aiModel,
    this.aiCaption,
    this.visualTags = const [],
    this.faceMetrics = const {},
    this.userNote = '',
  });

  factory PhotoItem.fromJson(Map<String, dynamic> json) => PhotoItem(
    uuid: json['uuid'] as String,
    filename: json['filename'] as String,
    mediaType: json['media_type'] as String,
    dateIso: json['date_iso'] as String? ?? '',
    sizeBytes: (json['size_bytes'] as num?)?.toInt() ?? 0,
    isFavorite: json['is_favorite'] as bool? ?? false,
    isScreenshot: json['is_screenshot'] as bool? ?? false,
    isBurst: json['is_burst'] as bool? ?? false,
    isLivePhoto: json['is_live_photo'] as bool? ?? false,
    liveVideoBytes: (json['live_video_bytes'] as num?)?.toInt() ?? 0,
    isNonCamera: json['is_non_camera'] as bool? ?? false,
    cameraMake: json['camera_make'] as String?,
    cameraModel: json['camera_model'] as String?,
    placeName: json['place_name'] as String?,
    latitude: (json['latitude'] as num?)?.toDouble(),
    longitude: (json['longitude'] as num?)?.toDouble(),
    albums: _stringList(json['albums']),
    persons: _stringList(json['persons']),
    labels: _stringList(json['labels']),
    scores: ScoreBreakdown.fromJson((json['scores'] as Map<String, dynamic>?) ?? const {}),
    qualityBucket: json['quality_bucket'] as String? ?? 'keeper',
    qualityTier: json['quality_tier'] as String? ?? 'unscored',
    cleanupReasons: _stringList(json['cleanup_reasons']),
    protectedReasons: _stringList(json['protected_reasons']),
    roiScore: (json['roi_score'] as num?)?.toDouble() ?? 0.0,
    triageStatus: json['triage_status'] as String? ?? 'pending',
    hasLocalPreview: json['has_local_preview'] as bool? ?? false,
    ocrText: json['ocr_text'] as String?,
    docCategory: json['doc_category'] as String?,
    aiVerdict: json['ai_verdict'] as String?,
    aiReason: json['ai_reason'] as String?,
    aiModel: json['ai_model'] as String?,
    aiCaption: json['ai_caption'] as String?,
    visualTags: _stringList(json['visual_tags']),
    faceMetrics: _doubleMap(json['face_metrics']),
    userNote: json['user_note'] as String? ?? '',
  );

  PhotoItem copyWith({
    String? triageStatus,
    List<String>? persons,
    String? ocrText,
    String? docCategory,
    String? aiVerdict,
    String? aiReason,
    String? aiModel,
    String? aiCaption,
    List<String>? visualTags,
    Map<String, double>? faceMetrics,
    String? userNote,
  }) => PhotoItem(
    uuid: uuid,
    filename: filename,
    mediaType: mediaType,
    dateIso: dateIso,
    sizeBytes: sizeBytes,
    isFavorite: isFavorite,
    isScreenshot: isScreenshot,
    isBurst: isBurst,
    isLivePhoto: isLivePhoto,
    liveVideoBytes: liveVideoBytes,
    isNonCamera: isNonCamera,
    cameraMake: cameraMake,
    cameraModel: cameraModel,
    placeName: placeName,
    latitude: latitude,
    longitude: longitude,
    albums: albums,
    persons: persons ?? this.persons,
    labels: labels,
    scores: scores,
    qualityBucket: qualityBucket,
    qualityTier: qualityTier,
    cleanupReasons: cleanupReasons,
    protectedReasons: protectedReasons,
    roiScore: roiScore,
    triageStatus: triageStatus ?? this.triageStatus,
    hasLocalPreview: hasLocalPreview,
    ocrText: ocrText ?? this.ocrText,
    docCategory: docCategory ?? this.docCategory,
    aiVerdict: aiVerdict ?? this.aiVerdict,
    aiReason: aiReason ?? this.aiReason,
    aiModel: aiModel ?? this.aiModel,
    aiCaption: aiCaption ?? this.aiCaption,
    visualTags: visualTags ?? this.visualTags,
    faceMetrics: faceMetrics ?? this.faceMetrics,
    userNote: userNote ?? this.userNote,
  );

  static List<String> _stringList(Object? raw) =>
      raw is List ? raw.map((e) => e.toString()).toList() : const [];

  static Map<String, double> _doubleMap(Object? raw) {
    if (raw is! Map) return const {};
    final out = <String, double>{};
    for (final entry in raw.entries) {
      final v = entry.value;
      if (v is num) out[entry.key.toString()] = v.toDouble();
    }
    return out;
  }
}

class BucketStats {
  final String bucket;
  final String label;
  final int count;
  final int totalBytes;

  const BucketStats({
    required this.bucket,
    required this.label,
    required this.count,
    required this.totalBytes,
  });

  factory BucketStats.fromJson(Map<String, dynamic> json) => BucketStats(
    bucket: json['bucket'] as String,
    label: json['label'] as String,
    count: (json['count'] as num?)?.toInt() ?? 0,
    totalBytes: (json['total_bytes'] as num?)?.toInt() ?? 0,
  );
}

class TierStats {
  final String tier;
  final String label;
  final int count;
  final int totalBytes;

  const TierStats({
    required this.tier,
    required this.label,
    required this.count,
    required this.totalBytes,
  });

  factory TierStats.fromJson(Map<String, dynamic> json) => TierStats(
    tier: json['tier'] as String,
    label: json['label'] as String,
    count: (json['count'] as num?)?.toInt() ?? 0,
    totalBytes: (json['total_bytes'] as num?)?.toInt() ?? 0,
  );
}

class AlbumSummary {
  final String name;
  final int totalCount;
  final int totalBytes;
  final int bestCount;
  final int averageCount;
  final int badCount;
  final int worstCount;
  final int unscoredCount;

  const AlbumSummary({
    required this.name,
    required this.totalCount,
    required this.totalBytes,
    required this.bestCount,
    required this.averageCount,
    required this.badCount,
    required this.worstCount,
    required this.unscoredCount,
  });

  factory AlbumSummary.fromJson(Map<String, dynamic> json) => AlbumSummary(
    name: json['name'] as String,
    totalCount: (json['total_count'] as num?)?.toInt() ?? 0,
    totalBytes: (json['total_bytes'] as num?)?.toInt() ?? 0,
    bestCount: (json['best_count'] as num?)?.toInt() ?? 0,
    averageCount: (json['average_count'] as num?)?.toInt() ?? 0,
    badCount: (json['bad_count'] as num?)?.toInt() ?? 0,
    worstCount: (json['worst_count'] as num?)?.toInt() ?? 0,
    unscoredCount: (json['unscored_count'] as num?)?.toInt() ?? 0,
  );
}

class LibrarySummary {
  final String sourceMode;
  final String? libraryPath;
  final String? lastScannedAt;
  final int totalItems;
  final int totalBytes;
  final int recoverableBytes;
  final int stagedTrashCount;
  final int stagedTrashBytes;
  final int keptCount;
  final int protectedCount;
  final int pendingCleanupCount;
  final int livePhotoCount;
  final int liveVideoBytes;
  final int nonCameraCount;
  final int favoriteCount;
  final int videoCount;
  final int locationCount;
  final int missingLocationCount;
  final int unAlbumedCount;
  final int noPeopleCount;
  final int noDateCount;
  final List<BucketStats> buckets;
  final List<TierStats> tiers;

  const LibrarySummary({
    required this.sourceMode,
    this.libraryPath,
    this.lastScannedAt,
    required this.totalItems,
    required this.totalBytes,
    required this.recoverableBytes,
    required this.stagedTrashCount,
    required this.stagedTrashBytes,
    required this.keptCount,
    required this.protectedCount,
    required this.pendingCleanupCount,
    this.livePhotoCount = 0,
    this.liveVideoBytes = 0,
    this.nonCameraCount = 0,
    this.favoriteCount = 0,
    this.videoCount = 0,
    this.locationCount = 0,
    this.missingLocationCount = 0,
    this.unAlbumedCount = 0,
    this.noPeopleCount = 0,
    this.noDateCount = 0,
    required this.buckets,
    this.tiers = const [],
  });

  factory LibrarySummary.empty() => const LibrarySummary(
    sourceMode: 'unscanned',
    totalItems: 0,
    totalBytes: 0,
    recoverableBytes: 0,
    stagedTrashCount: 0,
    stagedTrashBytes: 0,
    keptCount: 0,
    protectedCount: 0,
    pendingCleanupCount: 0,
    buckets: [],
  );

  factory LibrarySummary.fromJson(Map<String, dynamic> json) => LibrarySummary(
    sourceMode: json['source_mode'] as String? ?? 'unscanned',
    libraryPath: json['library_path'] as String?,
    lastScannedAt: json['last_scanned_at'] as String?,
    totalItems: (json['total_items'] as num?)?.toInt() ?? 0,
    totalBytes: (json['total_bytes'] as num?)?.toInt() ?? 0,
    recoverableBytes: (json['recoverable_bytes'] as num?)?.toInt() ?? 0,
    stagedTrashCount: (json['staged_trash_count'] as num?)?.toInt() ?? 0,
    stagedTrashBytes: (json['staged_trash_bytes'] as num?)?.toInt() ?? 0,
    keptCount: (json['kept_count'] as num?)?.toInt() ?? 0,
    protectedCount: (json['protected_count'] as num?)?.toInt() ?? 0,
    pendingCleanupCount: (json['pending_cleanup_count'] as num?)?.toInt() ?? 0,
    livePhotoCount: (json['live_photo_count'] as num?)?.toInt() ?? 0,
    liveVideoBytes: (json['live_video_bytes'] as num?)?.toInt() ?? 0,
    nonCameraCount: (json['non_camera_count'] as num?)?.toInt() ?? 0,
    favoriteCount: (json['favorite_count'] as num?)?.toInt() ?? 0,
    videoCount: (json['video_count'] as num?)?.toInt() ?? 0,
    locationCount: (json['location_count'] as num?)?.toInt() ?? 0,
    missingLocationCount: (json['missing_location_count'] as num?)?.toInt() ?? 0,
    unAlbumedCount: (json['un_albumed_count'] as num?)?.toInt() ?? 0,
    noPeopleCount: (json['no_people_count'] as num?)?.toInt() ?? 0,
    noDateCount: (json['no_date_count'] as num?)?.toInt() ?? 0,
    buckets: (json['buckets'] as List? ?? const [])
        .map((e) => BucketStats.fromJson(e as Map<String, dynamic>))
        .toList(),
    tiers: (json['tiers'] as List? ?? const [])
        .map((e) => TierStats.fromJson(e as Map<String, dynamic>))
        .toList(),
  );
}

class ScanThresholds {
  final double overallThreshold;
  final double failureThreshold;
  final int minVideoMb;
  final bool protectPeople;
  final bool protectAlbums;

  const ScanThresholds({
    this.overallThreshold = 0.25,
    this.failureThreshold = -0.40,
    this.minVideoMb = 100,
    this.protectPeople = true,
    this.protectAlbums = true,
  });

  Map<String, dynamic> toJson() => {
    'overall_threshold': overallThreshold,
    'failure_threshold': failureThreshold,
    'min_video_mb': minVideoMb,
    'protect_people': protectPeople,
    'protect_albums': protectAlbums,
  };
}

class PhotoListPage {
  final List<PhotoItem> items;
  final int total;

  const PhotoListPage({required this.items, required this.total});
}

class ScanOutcome {
  final LibrarySummary summary;
  final String? warning;

  const ScanOutcome({required this.summary, this.warning});
}

class StageAlbumOutcome {
  final String albumName;
  final int stagedCount;
  final int estimatedBytes;
  final bool simulated;
  final String message;

  const StageAlbumOutcome({
    required this.albumName,
    required this.stagedCount,
    required this.estimatedBytes,
    required this.simulated,
    required this.message,
  });

  factory StageAlbumOutcome.fromJson(Map<String, dynamic> json) => StageAlbumOutcome(
    albumName: json['album_name'] as String,
    stagedCount: (json['staged_count'] as num?)?.toInt() ?? 0,
    estimatedBytes: (json['estimated_bytes'] as num?)?.toInt() ?? 0,
    simulated: json['simulated'] as bool? ?? false,
    message: json['message'] as String? ?? '',
  );
}

class DeleteOutcome {
  final int deletedCount;
  final int estimatedBytes;
  final bool simulated;
  final String message;
  final LibrarySummary summary;

  const DeleteOutcome({
    required this.deletedCount,
    required this.estimatedBytes,
    required this.simulated,
    required this.message,
    required this.summary,
  });

  factory DeleteOutcome.fromJson(Map<String, dynamic> json) => DeleteOutcome(
    deletedCount: (json['deleted_count'] as num?)?.toInt() ?? 0,
    estimatedBytes: (json['estimated_bytes'] as num?)?.toInt() ?? 0,
    simulated: json['simulated'] as bool? ?? false,
    message: json['message'] as String? ?? '',
    summary: LibrarySummary.fromJson(json['summary'] as Map<String, dynamic>),
  );
}

class PhotoCluster {
  final String clusterId;
  final String title;
  final String capturedAt;
  final String winnerUuid;
  final List<String> extraUuids;
  final int recoverableBytes;
  final String? aiPickUuid;
  final String? aiPickReason;
  final List<PhotoItem> items;

  const PhotoCluster({
    required this.clusterId,
    required this.title,
    required this.capturedAt,
    required this.winnerUuid,
    required this.extraUuids,
    required this.recoverableBytes,
    this.aiPickUuid,
    this.aiPickReason,
    required this.items,
  });

  factory PhotoCluster.fromJson(Map<String, dynamic> json) => PhotoCluster(
    clusterId: json['cluster_id'] as String,
    title: json['title'] as String,
    capturedAt: json['captured_at'] as String? ?? '',
    winnerUuid: json['winner_uuid'] as String,
    extraUuids: (json['extra_uuids'] as List? ?? const []).map((e) => e.toString()).toList(),
    recoverableBytes: (json['recoverable_bytes'] as num?)?.toInt() ?? 0,
    aiPickUuid: json['ai_pick_uuid'] as String?,
    aiPickReason: json['ai_pick_reason'] as String?,
    items: (json['items'] as List? ?? const [])
        .map((e) => PhotoItem.fromJson(e as Map<String, dynamic>))
        .toList(),
  );
}

class ClusterListOutcome {
  final List<PhotoCluster> clusters;
  final int totalRecoverableBytes;

  const ClusterListOutcome({required this.clusters, required this.totalRecoverableBytes});

  factory ClusterListOutcome.fromJson(Map<String, dynamic> json) => ClusterListOutcome(
    clusters: (json['clusters'] as List? ?? const [])
        .map((e) => PhotoCluster.fromJson(e as Map<String, dynamic>))
        .toList(),
    totalRecoverableBytes: (json['total_recoverable_bytes'] as num?)?.toInt() ?? 0,
  );
}

class AiConfig {
  final String provider;
  final String model;
  final String apiKey;
  final String ollamaUrl;
  final bool respectPiiGate;

  const AiConfig({
    this.provider = 'apple_vision',
    this.model = '',
    this.apiKey = '',
    this.ollamaUrl = 'http://127.0.0.1:11434',
    this.respectPiiGate = true,
  });
}

class AiStatus {
  final bool appleVisionAvailable;
  final bool lmstudioRunning;
  final List<String> lmstudioModels;
  final bool ollamaRunning;
  final List<String> ollamaModels;
  final bool mlxVlmAvailable;
  final bool avconvertAvailable;

  const AiStatus({
    required this.appleVisionAvailable,
    this.lmstudioRunning = false,
    this.lmstudioModels = const [],
    required this.ollamaRunning,
    required this.ollamaModels,
    this.mlxVlmAvailable = false,
    required this.avconvertAvailable,
  });

  factory AiStatus.fromJson(Map<String, dynamic> json) => AiStatus(
    appleVisionAvailable: json['apple_vision_available'] as bool? ?? false,
    lmstudioRunning: json['lmstudio_running'] as bool? ?? false,
    lmstudioModels: (json['lmstudio_models'] as List? ?? const []).map((e) => e.toString()).toList(),
    ollamaRunning: json['ollama_running'] as bool? ?? false,
    ollamaModels: (json['ollama_models'] as List? ?? const []).map((e) => e.toString()).toList(),
    mlxVlmAvailable: json['mlx_vlm_available'] as bool? ?? false,
    avconvertAvailable: json['avconvert_available'] as bool? ?? false,
  );
}

class AiAnalyzeOutcome {
  final int analyzedCount;
  final int skippedPiiCount;
  final String provider;
  final List<PhotoItem> items;

  const AiAnalyzeOutcome({
    required this.analyzedCount,
    required this.skippedPiiCount,
    required this.provider,
    required this.items,
  });

  factory AiAnalyzeOutcome.fromJson(Map<String, dynamic> json) => AiAnalyzeOutcome(
    analyzedCount: (json['analyzed_count'] as num?)?.toInt() ?? 0,
    skippedPiiCount: (json['skipped_pii_count'] as num?)?.toInt() ?? 0,
    provider: json['provider'] as String? ?? 'apple_vision',
    items: (json['items'] as List? ?? const [])
        .map((e) => PhotoItem.fromJson(e as Map<String, dynamic>))
        .toList(),
  );
}

class VideoRescueOutcome {
  final String outputPath;
  final int originalBytes;
  final int outputBytes;
  final int savedBytes;
  final bool compressed;
  final bool simulated;
  final String message;

  const VideoRescueOutcome({
    required this.outputPath,
    required this.originalBytes,
    required this.outputBytes,
    required this.savedBytes,
    required this.compressed,
    required this.simulated,
    required this.message,
  });

  factory VideoRescueOutcome.fromJson(Map<String, dynamic> json) => VideoRescueOutcome(
    outputPath: json['output_path'] as String,
    originalBytes: (json['original_bytes'] as num?)?.toInt() ?? 0,
    outputBytes: (json['output_bytes'] as num?)?.toInt() ?? 0,
    savedBytes: (json['saved_bytes'] as num?)?.toInt() ?? 0,
    compressed: json['compressed'] as bool? ?? false,
    simulated: json['simulated'] as bool? ?? false,
    message: json['message'] as String? ?? '',
  );
}

class YearStats {
  final String year;
  final int totalCount;
  final int totalBytes;
  final int recoverableBytes;
  final int worstCount;
  final int badCount;
  final int averageCount;
  final int bestCount;

  const YearStats({
    required this.year,
    required this.totalCount,
    required this.totalBytes,
    required this.recoverableBytes,
    required this.worstCount,
    required this.badCount,
    required this.averageCount,
    required this.bestCount,
  });

  factory YearStats.fromJson(Map<String, dynamic> json) => YearStats(
    year: json['year'] as String,
    totalCount: (json['total_count'] as num?)?.toInt() ?? 0,
    totalBytes: (json['total_bytes'] as num?)?.toInt() ?? 0,
    recoverableBytes: (json['recoverable_bytes'] as num?)?.toInt() ?? 0,
    worstCount: (json['worst_count'] as num?)?.toInt() ?? 0,
    badCount: (json['bad_count'] as num?)?.toInt() ?? 0,
    averageCount: (json['average_count'] as num?)?.toInt() ?? 0,
    bestCount: (json['best_count'] as num?)?.toInt() ?? 0,
  );
}

class GoalPlanOutcome {
  final int targetBytes;
  final int plannedBytes;
  final int itemCount;
  final List<PhotoItem> items;

  const GoalPlanOutcome({
    required this.targetBytes,
    required this.plannedBytes,
    required this.itemCount,
    required this.items,
  });

  factory GoalPlanOutcome.fromJson(Map<String, dynamic> json) => GoalPlanOutcome(
    targetBytes: (json['target_bytes'] as num?)?.toInt() ?? 0,
    plannedBytes: (json['planned_bytes'] as num?)?.toInt() ?? 0,
    itemCount: (json['item_count'] as num?)?.toInt() ?? 0,
    items: (json['items'] as List? ?? const [])
        .map((e) => PhotoItem.fromJson(e as Map<String, dynamic>))
        .toList(),
  );
}

class TripSummary {
  final String tripId;
  final String title;
  final String? placeName;
  final String startDate;
  final String endDate;
  final int totalCount;
  final int totalBytes;
  final int recoverableBytes;
  final int worstCount;
  final int badCount;
  final int bestCount;

  const TripSummary({
    required this.tripId,
    required this.title,
    this.placeName,
    required this.startDate,
    required this.endDate,
    required this.totalCount,
    required this.totalBytes,
    required this.recoverableBytes,
    this.worstCount = 0,
    this.badCount = 0,
    this.bestCount = 0,
  });

  factory TripSummary.fromJson(Map<String, dynamic> json) => TripSummary(
    tripId: json['trip_id'] as String,
    title: json['title'] as String,
    placeName: json['place_name'] as String?,
    startDate: json['start_date'] as String? ?? '',
    endDate: json['end_date'] as String? ?? '',
    totalCount: (json['total_count'] as num?)?.toInt() ?? 0,
    totalBytes: (json['total_bytes'] as num?)?.toInt() ?? 0,
    recoverableBytes: (json['recoverable_bytes'] as num?)?.toInt() ?? 0,
    worstCount: (json['worst_count'] as num?)?.toInt() ?? 0,
    badCount: (json['bad_count'] as num?)?.toInt() ?? 0,
    bestCount: (json['best_count'] as num?)?.toInt() ?? 0,
  );
}

class NaturalSearchOutcome {
  final String query;
  final List<String> interpretedFilters;
  final int total;
  final List<PhotoItem> items;

  const NaturalSearchOutcome({
    required this.query,
    required this.interpretedFilters,
    required this.total,
    required this.items,
  });

  factory NaturalSearchOutcome.fromJson(Map<String, dynamic> json) => NaturalSearchOutcome(
    query: json['query'] as String? ?? '',
    interpretedFilters: (json['interpreted_filters'] as List? ?? const [])
        .map((e) => e.toString())
        .toList(),
    total: (json['total'] as num?)?.toInt() ?? 0,
    items: (json['items'] as List? ?? const [])
        .map((e) => PhotoItem.fromJson(e as Map<String, dynamic>))
        .toList(),
  );
}

class AuditLogEntry {
  final int id;
  final String deletedAt;
  final int deletedCount;
  final int totalBytes;
  final bool simulated;
  final List<String> filenames;
  final List<String> reasons;

  const AuditLogEntry({
    required this.id,
    required this.deletedAt,
    required this.deletedCount,
    required this.totalBytes,
    required this.simulated,
    required this.filenames,
    required this.reasons,
  });

  factory AuditLogEntry.fromJson(Map<String, dynamic> json) => AuditLogEntry(
    id: (json['id'] as num?)?.toInt() ?? 0,
    deletedAt: json['deleted_at'] as String? ?? '',
    deletedCount: (json['deleted_count'] as num?)?.toInt() ?? 0,
    totalBytes: (json['total_bytes'] as num?)?.toInt() ?? 0,
    simulated: json['simulated'] as bool? ?? false,
    filenames: (json['filenames'] as List? ?? const []).map((e) => e.toString()).toList(),
    reasons: (json['reasons'] as List? ?? const []).map((e) => e.toString()).toList(),
  );
}

class AuditLogOutcome {
  final int totalDeletedCount;
  final int totalReclaimedBytes;
  final List<AuditLogEntry> entries;

  const AuditLogOutcome({
    required this.totalDeletedCount,
    required this.totalReclaimedBytes,
    required this.entries,
  });

  factory AuditLogOutcome.fromJson(Map<String, dynamic> json) => AuditLogOutcome(
    totalDeletedCount: (json['total_deleted_count'] as num?)?.toInt() ?? 0,
    totalReclaimedBytes: (json['total_reclaimed_bytes'] as num?)?.toInt() ?? 0,
    entries: (json['entries'] as List? ?? const [])
        .map((e) => AuditLogEntry.fromJson(e as Map<String, dynamic>))
        .toList(),
  );
}

class PersonSummary {
  final String name;
  final int totalCount;
  final int totalBytes;
  final int worstCount;
  final int badCount;
  final List<String> aliases;

  const PersonSummary({
    required this.name,
    required this.totalCount,
    required this.totalBytes,
    this.worstCount = 0,
    this.badCount = 0,
    this.aliases = const [],
  });

  factory PersonSummary.fromJson(Map<String, dynamic> json) => PersonSummary(
    name: json['name'] as String? ?? '',
    totalCount: (json['total_count'] as num?)?.toInt() ?? 0,
    totalBytes: (json['total_bytes'] as num?)?.toInt() ?? 0,
    worstCount: (json['worst_count'] as num?)?.toInt() ?? 0,
    badCount: (json['bad_count'] as num?)?.toInt() ?? 0,
    aliases: (json['aliases'] as List? ?? const []).map((e) => e.toString()).toList(),
  );
}

class LibraryFacets {
  final List<String> albums;
  final List<PersonSummary> persons;
  final List<String> situations;
  final List<String> places;
  final List<String> years;

  const LibraryFacets({
    this.albums = const [],
    this.persons = const [],
    this.situations = const [],
    this.places = const [],
    this.years = const [],
  });

  factory LibraryFacets.fromJson(Map<String, dynamic> json) => LibraryFacets(
    albums: (json['albums'] as List? ?? const []).map((e) => e.toString()).toList(),
    persons: (json['persons'] as List? ?? const [])
        .map((e) => PersonSummary.fromJson(e as Map<String, dynamic>))
        .toList(),
    situations: (json['situations'] as List? ?? const []).map((e) => e.toString()).toList(),
    places: (json['places'] as List? ?? const []).map((e) => e.toString()).toList(),
    years: (json['years'] as List? ?? const []).map((e) => e.toString()).toList(),
  );
}

class VisualAskMatch {
  final PhotoItem item;
  final double confidence;
  final String reason;
  final List<String> matchedTags;

  const VisualAskMatch({
    required this.item,
    required this.confidence,
    required this.reason,
    this.matchedTags = const [],
  });

  factory VisualAskMatch.fromJson(Map<String, dynamic> json) => VisualAskMatch(
    item: PhotoItem.fromJson(json['item'] as Map<String, dynamic>),
    confidence: (json['confidence'] as num?)?.toDouble() ?? 0.0,
    reason: json['reason'] as String? ?? '',
    matchedTags: (json['matched_tags'] as List? ?? const []).map((e) => e.toString()).toList(),
  );
}

class VisualAskOutcome {
  final String question;
  final String provider;
  final int inspectedCount;
  final int skippedPiiCount;
  final List<VisualAskMatch> matches;

  const VisualAskOutcome({
    required this.question,
    required this.provider,
    required this.inspectedCount,
    this.skippedPiiCount = 0,
    required this.matches,
  });

  factory VisualAskOutcome.fromJson(Map<String, dynamic> json) => VisualAskOutcome(
    question: json['question'] as String? ?? '',
    provider: json['provider'] as String? ?? 'apple_vision',
    inspectedCount: (json['inspected_count'] as num?)?.toInt() ?? 0,
    skippedPiiCount: (json['skipped_pii_count'] as num?)?.toInt() ?? 0,
    matches: (json['matches'] as List? ?? const [])
        .map((e) => VisualAskMatch.fromJson(e as Map<String, dynamic>))
        .toList(),
  );
}

class VisualIndexOutcome {
  final int indexedCount;
  final int skippedPiiCount;
  final String provider;
  final List<PhotoItem> items;

  const VisualIndexOutcome({
    required this.indexedCount,
    this.skippedPiiCount = 0,
    required this.provider,
    required this.items,
  });

  factory VisualIndexOutcome.fromJson(Map<String, dynamic> json) => VisualIndexOutcome(
    indexedCount: (json['indexed_count'] as num?)?.toInt() ?? 0,
    skippedPiiCount: (json['skipped_pii_count'] as num?)?.toInt() ?? 0,
    provider: json['provider'] as String? ?? 'apple_vision',
    items: (json['items'] as List? ?? const [])
        .map((e) => PhotoItem.fromJson(e as Map<String, dynamic>))
        .toList(),
  );
}

class VisualStats {
  final int totalPhotos;
  final int indexedPhotos;
  final double indexedPercent;
  final Map<String, int> tagCounts;

  const VisualStats({
    this.totalPhotos = 0,
    this.indexedPhotos = 0,
    this.indexedPercent = 0.0,
    this.tagCounts = const {},
  });

  factory VisualStats.fromJson(Map<String, dynamic> json) {
    final rawTags = json['tag_counts'];
    final tags = <String, int>{};
    if (rawTags is Map) {
      for (final entry in rawTags.entries) {
        final v = entry.value;
        if (v is num) tags[entry.key.toString()] = v.toInt();
      }
    }
    return VisualStats(
      totalPhotos: (json['total_photos'] as num?)?.toInt() ?? 0,
      indexedPhotos: (json['indexed_photos'] as num?)?.toInt() ?? 0,
      indexedPercent: (json['indexed_percent'] as num?)?.toDouble() ?? 0.0,
      tagCounts: tags,
    );
  }
}

class VisualIndexJobStatus {
  final bool running;
  final int total;
  final int processed;
  final int indexed;
  final int errors;
  final String? currentFilename;
  final double percent;
  final double? etaSeconds;
  final String provider;
  final String? lastFinishedAt;
  final VisualStats? visualStats;

  const VisualIndexJobStatus({
    this.running = false,
    this.total = 0,
    this.processed = 0,
    this.indexed = 0,
    this.errors = 0,
    this.currentFilename,
    this.percent = 0.0,
    this.etaSeconds,
    this.provider = 'apple_vision',
    this.lastFinishedAt,
    this.visualStats,
  });

  factory VisualIndexJobStatus.fromJson(Map<String, dynamic> json) => VisualIndexJobStatus(
    running: json['running'] as bool? ?? false,
    total: (json['total'] as num?)?.toInt() ?? 0,
    processed: (json['processed'] as num?)?.toInt() ?? 0,
    indexed: (json['indexed'] as num?)?.toInt() ?? 0,
    errors: (json['errors'] as num?)?.toInt() ?? 0,
    currentFilename: json['current_filename'] as String?,
    percent: (json['percent'] as num?)?.toDouble() ?? 0.0,
    etaSeconds: (json['eta_seconds'] as num?)?.toDouble(),
    provider: json['provider'] as String? ?? 'apple_vision',
    lastFinishedAt: json['last_finished_at'] as String?,
    visualStats: json['visual_stats'] is Map<String, dynamic>
        ? VisualStats.fromJson(json['visual_stats'] as Map<String, dynamic>)
        : null,
  );
}

class SmartRecipe {
  final int id;
  final String name;
  final String query;
  final String description;
  final String createdAt;

  const SmartRecipe({
    required this.id,
    required this.name,
    required this.query,
    this.description = '',
    this.createdAt = '',
  });

  factory SmartRecipe.fromJson(Map<String, dynamic> json) => SmartRecipe(
    id: (json['id'] as num?)?.toInt() ?? 0,
    name: json['name'] as String? ?? '',
    query: json['query'] as String? ?? '',
    description: json['description'] as String? ?? '',
    createdAt: json['created_at'] as String? ?? '',
  );
}

class TwinCompareOutcome {
  final PhotoItem target;
  final List<PhotoItem> twins;
  final String? recommendedKeepUuid;

  const TwinCompareOutcome({
    required this.target,
    this.twins = const [],
    this.recommendedKeepUuid,
  });

  factory TwinCompareOutcome.fromJson(Map<String, dynamic> json) => TwinCompareOutcome(
    target: PhotoItem.fromJson(json['target'] as Map<String, dynamic>),
    twins: (json['twins'] as List? ?? const [])
        .map((e) => PhotoItem.fromJson(e as Map<String, dynamic>))
        .toList(),
    recommendedKeepUuid: json['recommended_keep_uuid'] as String?,
  );
}

class BestPhotoPick {
  final PhotoItem item;
  final int beautyScore;
  final List<String> highlights;

  const BestPhotoPick({
    required this.item,
    required this.beautyScore,
    this.highlights = const [],
  });

  factory BestPhotoPick.fromJson(Map<String, dynamic> json) => BestPhotoPick(
    item: PhotoItem.fromJson(json['item'] as Map<String, dynamic>),
    beautyScore: (json['beauty_score'] as num?)?.toInt() ?? 0,
    highlights: (json['highlights'] as List? ?? const []).map((e) => e.toString()).toList(),
  );
}

class BestPhotosOutcome {
  final String person;
  final int totalCandidates;
  final List<BestPhotoPick> picks;

  const BestPhotosOutcome({
    required this.person,
    this.totalCandidates = 0,
    this.picks = const [],
  });

  factory BestPhotosOutcome.fromJson(Map<String, dynamic> json) => BestPhotosOutcome(
    person: json['person'] as String? ?? 'All People',
    totalCandidates: (json['total_candidates'] as num?)?.toInt() ?? 0,
    picks: (json['picks'] as List? ?? const [])
        .map((e) => BestPhotoPick.fromJson(e as Map<String, dynamic>))
        .toList(),
  );
}

class ThenNowPair {
  final BestPhotoPick earlier;
  final BestPhotoPick recent;
  final int yearsApart;

  const ThenNowPair({
    required this.earlier,
    required this.recent,
    required this.yearsApart,
  });

  factory ThenNowPair.fromJson(Map<String, dynamic> json) => ThenNowPair(
    earlier: BestPhotoPick.fromJson(json['earlier'] as Map<String, dynamic>),
    recent: BestPhotoPick.fromJson(json['recent'] as Map<String, dynamic>),
    yearsApart: (json['years_apart'] as num?)?.toInt() ?? 0,
  );
}

class EventPackOutcome {
  final String outputDir;
  final int exportedCount;
  final bool simulated;
  final String message;

  const EventPackOutcome({
    required this.outputDir,
    required this.exportedCount,
    required this.simulated,
    required this.message,
  });

  factory EventPackOutcome.fromJson(Map<String, dynamic> json) => EventPackOutcome(
    outputDir: json['output_dir'] as String? ?? '',
    exportedCount: (json['exported_count'] as num?)?.toInt() ?? 0,
    simulated: json['simulated'] as bool? ?? false,
    message: json['message'] as String? ?? '',
  );
}

class CleanupRuleSuggestion {
  final String ruleId;
  final String title;
  final String description;
  final int count;
  final int totalBytes;
  final List<String> uuids;

  const CleanupRuleSuggestion({
    required this.ruleId,
    required this.title,
    required this.description,
    required this.count,
    required this.totalBytes,
    this.uuids = const [],
  });

  factory CleanupRuleSuggestion.fromJson(Map<String, dynamic> json) => CleanupRuleSuggestion(
    ruleId: json['rule_id'] as String? ?? '',
    title: json['title'] as String? ?? '',
    description: json['description'] as String? ?? '',
    count: (json['count'] as num?)?.toInt() ?? 0,
    totalBytes: (json['total_bytes'] as num?)?.toInt() ?? 0,
    uuids: (json['uuids'] as List? ?? const []).map((e) => e.toString()).toList(),
  );
}

class ScreenshotCategoryStats {
  final String category;
  final String label;
  final int count;
  final int totalBytes;
  final bool safeToClean;

  const ScreenshotCategoryStats({
    required this.category,
    required this.label,
    required this.count,
    required this.totalBytes,
    required this.safeToClean,
  });

  factory ScreenshotCategoryStats.fromJson(Map<String, dynamic> json) => ScreenshotCategoryStats(
    category: json['category'] as String? ?? '',
    label: json['label'] as String? ?? '',
    count: (json['count'] as num?)?.toInt() ?? 0,
    totalBytes: (json['total_bytes'] as num?)?.toInt() ?? 0,
    safeToClean: json['safe_to_clean'] as bool? ?? true,
  );
}

class StorageBreakdownEntry {
  final String key;
  final String label;
  final int count;
  final int totalBytes;

  const StorageBreakdownEntry({
    required this.key,
    required this.label,
    required this.count,
    required this.totalBytes,
  });

  factory StorageBreakdownEntry.fromJson(Map<String, dynamic> json) => StorageBreakdownEntry(
    key: json['key'] as String? ?? '',
    label: json['label'] as String? ?? '',
    count: (json['count'] as num?)?.toInt() ?? 0,
    totalBytes: (json['total_bytes'] as num?)?.toInt() ?? 0,
  );
}

class StorageBreakdown {
  final int totalBytes;
  final List<StorageBreakdownEntry> byMediaType;
  final List<StorageBreakdownEntry> byBucket;
  final List<StorageBreakdownEntry> topAlbums;

  const StorageBreakdown({
    this.totalBytes = 0,
    this.byMediaType = const [],
    this.byBucket = const [],
    this.topAlbums = const [],
  });

  factory StorageBreakdown.fromJson(Map<String, dynamic> json) => StorageBreakdown(
    totalBytes: (json['total_bytes'] as num?)?.toInt() ?? 0,
    byMediaType: (json['by_media_type'] as List? ?? const [])
        .map((e) => StorageBreakdownEntry.fromJson(e as Map<String, dynamic>))
        .toList(),
    byBucket: (json['by_bucket'] as List? ?? const [])
        .map((e) => StorageBreakdownEntry.fromJson(e as Map<String, dynamic>))
        .toList(),
    topAlbums: (json['top_albums'] as List? ?? const [])
        .map((e) => StorageBreakdownEntry.fromJson(e as Map<String, dynamic>))
        .toList(),
  );
}

class UploadDuplicateMatch {
  final String uuid;
  final String filename;
  final String dateIso;
  final int sizeBytes;
  final String matchReason;

  const UploadDuplicateMatch({
    required this.uuid,
    required this.filename,
    this.dateIso = '',
    this.sizeBytes = 0,
    this.matchReason = 'Exact match',
  });

  factory UploadDuplicateMatch.fromJson(Map<String, dynamic> json) => UploadDuplicateMatch(
    uuid: json['uuid'] as String? ?? '',
    filename: json['filename'] as String? ?? '',
    dateIso: json['date_iso'] as String? ?? '',
    sizeBytes: (json['size_bytes'] as num?)?.toInt() ?? 0,
    matchReason: json['match_reason'] as String? ?? 'Exact match',
  );
}

class UploadCandidate {
  final String filePath;
  final String filename;
  final int sizeBytes;
  final String mediaType;
  final String status; // 'new' | 'duplicate'
  final UploadDuplicateMatch? duplicate;

  const UploadCandidate({
    required this.filePath,
    required this.filename,
    required this.sizeBytes,
    required this.mediaType,
    required this.status,
    this.duplicate,
  });

  bool get isDuplicate => status == 'duplicate';

  factory UploadCandidate.fromJson(Map<String, dynamic> json) => UploadCandidate(
    filePath: json['file_path'] as String? ?? '',
    filename: json['filename'] as String? ?? '',
    sizeBytes: (json['size_bytes'] as num?)?.toInt() ?? 0,
    mediaType: json['media_type'] as String? ?? 'photo',
    status: json['status'] as String? ?? 'new',
    duplicate: json['duplicate'] is Map<String, dynamic>
        ? UploadDuplicateMatch.fromJson(json['duplicate'] as Map<String, dynamic>)
        : null,
  );
}

class UploadCheckOutcome {
  final String? sourceDir;
  final int newCount;
  final int duplicateCount;
  final int unsupportedCount;
  final List<UploadCandidate> candidates;

  const UploadCheckOutcome({
    this.sourceDir,
    this.newCount = 0,
    this.duplicateCount = 0,
    this.unsupportedCount = 0,
    this.candidates = const [],
  });

  factory UploadCheckOutcome.fromJson(Map<String, dynamic> json) => UploadCheckOutcome(
    sourceDir: json['source_dir'] as String?,
    newCount: (json['new_count'] as num?)?.toInt() ?? 0,
    duplicateCount: (json['duplicate_count'] as num?)?.toInt() ?? 0,
    unsupportedCount: (json['unsupported_count'] as num?)?.toInt() ?? 0,
    candidates: (json['candidates'] as List? ?? const [])
        .map((e) => UploadCandidate.fromJson(e as Map<String, dynamic>))
        .toList(),
  );
}

class UploadCommitOutcome {
  final int importedCount;
  final int skippedCount;
  final int replacedCount;
  final int failedCount;
  final bool simulated;
  final String message;
  final List<String> errors;

  const UploadCommitOutcome({
    this.importedCount = 0,
    this.skippedCount = 0,
    this.replacedCount = 0,
    this.failedCount = 0,
    this.simulated = false,
    this.message = '',
    this.errors = const [],
  });

  factory UploadCommitOutcome.fromJson(Map<String, dynamic> json) => UploadCommitOutcome(
    importedCount: (json['imported_count'] as num?)?.toInt() ?? 0,
    skippedCount: (json['skipped_count'] as num?)?.toInt() ?? 0,
    replacedCount: (json['replaced_count'] as num?)?.toInt() ?? 0,
    failedCount: (json['failed_count'] as num?)?.toInt() ?? 0,
    simulated: json['simulated'] as bool? ?? false,
    message: json['message'] as String? ?? '',
    errors: (json['errors'] as List? ?? const []).map((e) => e.toString()).toList(),
  );
}

class OnThisDayGroup {
  final String year;
  final List<PhotoItem> items;

  const OnThisDayGroup({required this.year, this.items = const []});

  factory OnThisDayGroup.fromJson(Map<String, dynamic> json) => OnThisDayGroup(
    year: json['year'] as String? ?? '',
    items: (json['items'] as List? ?? const [])
        .map((e) => PhotoItem.fromJson(e as Map<String, dynamic>))
        .toList(),
  );
}

class OnThisDayOutcome {
  final String monthDay;
  final int totalItems;
  final List<OnThisDayGroup> groups;

  const OnThisDayOutcome({
    this.monthDay = '',
    this.totalItems = 0,
    this.groups = const [],
  });

  factory OnThisDayOutcome.fromJson(Map<String, dynamic> json) => OnThisDayOutcome(
    monthDay: json['month_day'] as String? ?? '',
    totalItems: (json['total_items'] as num?)?.toInt() ?? 0,
    groups: (json['groups'] as List? ?? const [])
        .map((e) => OnThisDayGroup.fromJson(e as Map<String, dynamic>))
        .toList(),
  );
}

class PlaceSummary {
  final String placeName;
  final int count;
  final int totalBytes;
  final int recoverableBytes;
  final double? latitude;
  final double? longitude;

  const PlaceSummary({
    required this.placeName,
    required this.count,
    required this.totalBytes,
    this.recoverableBytes = 0,
    this.latitude,
    this.longitude,
  });

  factory PlaceSummary.fromJson(Map<String, dynamic> json) => PlaceSummary(
    placeName: json['place_name'] as String? ?? '',
    count: (json['count'] as num?)?.toInt() ?? 0,
    totalBytes: (json['total_bytes'] as num?)?.toInt() ?? 0,
    recoverableBytes: (json['recoverable_bytes'] as num?)?.toInt() ?? 0,
    latitude: (json['latitude'] as num?)?.toDouble(),
    longitude: (json['longitude'] as num?)?.toDouble(),
  );
}

class MonthlyGrowthPoint {
  final String month;
  final int count;
  final int addedBytes;

  const MonthlyGrowthPoint({
    required this.month,
    required this.count,
    required this.addedBytes,
  });

  factory MonthlyGrowthPoint.fromJson(Map<String, dynamic> json) => MonthlyGrowthPoint(
    month: json['month'] as String? ?? '',
    count: (json['count'] as num?)?.toInt() ?? 0,
    addedBytes: (json['added_bytes'] as num?)?.toInt() ?? 0,
  );
}

class StorageForecast {
  final int currentBytes;
  final int avgMonthlyBytes;
  final String nextTierLabel;
  final int nextTierBytes;
  final double? monthsUntilFull;
  final List<MonthlyGrowthPoint> monthlyTrend;

  const StorageForecast({
    this.currentBytes = 0,
    this.avgMonthlyBytes = 0,
    this.nextTierLabel = '200 GB',
    this.nextTierBytes = 0,
    this.monthsUntilFull,
    this.monthlyTrend = const [],
  });

  factory StorageForecast.fromJson(Map<String, dynamic> json) => StorageForecast(
    currentBytes: (json['current_bytes'] as num?)?.toInt() ?? 0,
    avgMonthlyBytes: (json['avg_monthly_bytes'] as num?)?.toInt() ?? 0,
    nextTierLabel: json['next_tier_label'] as String? ?? '200 GB',
    nextTierBytes: (json['next_tier_bytes'] as num?)?.toInt() ?? 0,
    monthsUntilFull: (json['months_until_full'] as num?)?.toDouble(),
    monthlyTrend: (json['monthly_trend'] as List? ?? const [])
        .map((e) => MonthlyGrowthPoint.fromJson(e as Map<String, dynamic>))
        .toList(),
  );
}

class BackupPlanOutcome {
  final String destDir;
  final int unbackedCount;
  final int unbackedBytes;
  final int alreadyBackedCount;

  const BackupPlanOutcome({
    required this.destDir,
    this.unbackedCount = 0,
    this.unbackedBytes = 0,
    this.alreadyBackedCount = 0,
  });

  factory BackupPlanOutcome.fromJson(Map<String, dynamic> json) => BackupPlanOutcome(
    destDir: json['dest_dir'] as String? ?? '',
    unbackedCount: (json['unbacked_count'] as num?)?.toInt() ?? 0,
    unbackedBytes: (json['unbacked_bytes'] as num?)?.toInt() ?? 0,
    alreadyBackedCount: (json['already_backed_count'] as num?)?.toInt() ?? 0,
  );
}

class BackupRunOutcome {
  final String destDir;
  final int backedUpCount;
  final int backedUpBytes;
  final bool simulated;
  final String message;

  const BackupRunOutcome({
    required this.destDir,
    this.backedUpCount = 0,
    this.backedUpBytes = 0,
    this.simulated = false,
    this.message = '',
  });

  factory BackupRunOutcome.fromJson(Map<String, dynamic> json) => BackupRunOutcome(
    destDir: json['dest_dir'] as String? ?? '',
    backedUpCount: (json['backed_up_count'] as num?)?.toInt() ?? 0,
    backedUpBytes: (json['backed_up_bytes'] as num?)?.toInt() ?? 0,
    simulated: json['simulated'] as bool? ?? false,
    message: json['message'] as String? ?? '',
  );
}

class VaultDocsOutcome {
  final int totalCount;
  final int totalBytes;
  final List<PhotoItem> items;

  const VaultDocsOutcome({
    this.totalCount = 0,
    this.totalBytes = 0,
    this.items = const [],
  });

  factory VaultDocsOutcome.fromJson(Map<String, dynamic> json) => VaultDocsOutcome(
    totalCount: (json['total_count'] as num?)?.toInt() ?? 0,
    totalBytes: (json['total_bytes'] as num?)?.toInt() ?? 0,
    items: (json['items'] as List? ?? const [])
        .map((e) => PhotoItem.fromJson(e as Map<String, dynamic>))
        .toList(),
  );
}

class TogetherWithOutcome {
  final List<String> persons;
  final int totalShared;
  final Map<String, int> yearCounts;
  final List<BestPhotoPick> picks;

  const TogetherWithOutcome({
    this.persons = const [],
    this.totalShared = 0,
    this.yearCounts = const {},
    this.picks = const [],
  });

  factory TogetherWithOutcome.fromJson(Map<String, dynamic> json) {
    final rawYears = json['year_counts'];
    final years = <String, int>{};
    if (rawYears is Map) {
      for (final e in rawYears.entries) {
        if (e.value is num) years[e.key.toString()] = (e.value as num).toInt();
      }
    }
    return TogetherWithOutcome(
      persons: (json['persons'] as List? ?? const []).map((e) => e.toString()).toList(),
      totalShared: (json['total_shared'] as num?)?.toInt() ?? 0,
      yearCounts: years,
      picks: (json['picks'] as List? ?? const [])
          .map((e) => BestPhotoPick.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}

class SuggestedAlbum {
  final String suggestionId;
  final String title;
  final String reason;
  final String category;
  final int count;
  final int totalBytes;
  final String dateRange;
  final String? coverUuid;
  final List<String> sampleUuids;
  final List<String> uuids;

  const SuggestedAlbum({
    required this.suggestionId,
    required this.title,
    required this.reason,
    this.category = 'situation',
    required this.count,
    required this.totalBytes,
    this.dateRange = '',
    this.coverUuid,
    this.sampleUuids = const [],
    this.uuids = const [],
  });

  factory SuggestedAlbum.fromJson(Map<String, dynamic> json) => SuggestedAlbum(
    suggestionId: json['suggestion_id'] as String? ?? '',
    title: json['title'] as String? ?? '',
    reason: json['reason'] as String? ?? '',
    category: json['category'] as String? ?? 'situation',
    count: (json['count'] as num?)?.toInt() ?? 0,
    totalBytes: (json['total_bytes'] as num?)?.toInt() ?? 0,
    dateRange: json['date_range'] as String? ?? '',
    coverUuid: json['cover_uuid'] as String?,
    sampleUuids: (json['sample_uuids'] as List? ?? const []).map((e) => e.toString()).toList(),
    uuids: (json['uuids'] as List? ?? const []).map((e) => e.toString()).toList(),
  );
}

class AlbumSuggestionsOutcome {
  final int totalUnAlbumed;
  final int dismissedCount;
  final List<SuggestedAlbum> suggestions;

  const AlbumSuggestionsOutcome({
    this.totalUnAlbumed = 0,
    this.dismissedCount = 0,
    this.suggestions = const [],
  });

  factory AlbumSuggestionsOutcome.fromJson(Map<String, dynamic> json) => AlbumSuggestionsOutcome(
    totalUnAlbumed: (json['total_un_albumed'] as num?)?.toInt() ?? 0,
    dismissedCount: (json['dismissed_count'] as num?)?.toInt() ?? 0,
    suggestions: (json['suggestions'] as List? ?? const [])
        .map((e) => SuggestedAlbum.fromJson(e as Map<String, dynamic>))
        .toList(),
  );
}

class MemoryStoryChapter {
  final String caption;
  final PhotoItem item;
  final int beautyScore;

  const MemoryStoryChapter({
    required this.caption,
    required this.item,
    required this.beautyScore,
  });

  factory MemoryStoryChapter.fromJson(Map<String, dynamic> json) => MemoryStoryChapter(
    caption: json['caption'] as String? ?? '',
    item: PhotoItem.fromJson(json['item'] as Map<String, dynamic>),
    beautyScore: (json['beauty_score'] as num?)?.toInt() ?? 0,
  );
}

class MemoryStoryOutcome {
  final String title;
  final String summary;
  final List<MemoryStoryChapter> chapters;

  const MemoryStoryOutcome({
    required this.title,
    required this.summary,
    this.chapters = const [],
  });

  factory MemoryStoryOutcome.fromJson(Map<String, dynamic> json) => MemoryStoryOutcome(
    title: json['title'] as String? ?? '',
    summary: json['summary'] as String? ?? '',
    chapters: (json['chapters'] as List? ?? const [])
        .map((e) => MemoryStoryChapter.fromJson(e as Map<String, dynamic>))
        .toList(),
  );
}

class CacheBucketStats {
  final String bucket;
  final String label;
  final int fileCount;
  final int totalBytes;

  const CacheBucketStats({
    required this.bucket,
    required this.label,
    required this.fileCount,
    required this.totalBytes,
  });

  factory CacheBucketStats.fromJson(Map<String, dynamic> json) => CacheBucketStats(
    bucket: json['bucket'] as String? ?? '',
    label: json['label'] as String? ?? '',
    fileCount: (json['file_count'] as num?)?.toInt() ?? 0,
    totalBytes: (json['total_bytes'] as num?)?.toInt() ?? 0,
  );
}

class CacheStats {
  final int totalBytes;
  final List<CacheBucketStats> buckets;

  const CacheStats({this.totalBytes = 0, this.buckets = const []});

  factory CacheStats.fromJson(Map<String, dynamic> json) => CacheStats(
    totalBytes: (json['total_bytes'] as num?)?.toInt() ?? 0,
    buckets: (json['buckets'] as List? ?? const [])
        .map((e) => CacheBucketStats.fromJson(e as Map<String, dynamic>))
        .toList(),
  );
}

class DeleteReadiness {
  final int totalCount;
  final int safeScore;
  final int flaggedCount;
  final List<String> warnings;

  const DeleteReadiness({
    this.totalCount = 0,
    this.safeScore = 100,
    this.flaggedCount = 0,
    this.warnings = const [],
  });

  factory DeleteReadiness.fromJson(Map<String, dynamic> json) => DeleteReadiness(
    totalCount: (json['total_count'] as num?)?.toInt() ?? 0,
    safeScore: (json['safe_score'] as num?)?.toInt() ?? 100,
    flaggedCount: (json['flagged_count'] as num?)?.toInt() ?? 0,
    warnings: (json['warnings'] as List? ?? const []).map((e) => e.toString()).toList(),
  );
}

class PersonProfile {
  final String name;
  final String displayName;
  final List<String> aliases;
  final String visibility; // 'visible' | 'hidden' | 'hidden_permanent'
  final bool iosSynced;
  final int totalCount;
  final int totalBytes;
  final int bestCount;
  final int worstCount;
  final String? sampleUuid;
  final String? clusterId;

  const PersonProfile({
    required this.name,
    required this.displayName,
    this.aliases = const [],
    this.visibility = 'visible',
    this.iosSynced = false,
    this.totalCount = 0,
    this.totalBytes = 0,
    this.bestCount = 0,
    this.worstCount = 0,
    this.sampleUuid,
    this.clusterId,
  });

  bool get isHidden => visibility != 'visible';
  bool get isPermanent => visibility == 'hidden_permanent';

  factory PersonProfile.fromJson(Map<String, dynamic> json) => PersonProfile(
    name: json['name'] as String? ?? '',
    displayName: json['display_name'] as String? ?? (json['name'] as String? ?? ''),
    aliases: (json['aliases'] as List? ?? const []).map((e) => e.toString()).toList(),
    visibility: json['visibility'] as String? ?? 'visible',
    iosSynced: json['ios_synced'] as bool? ?? false,
    totalCount: (json['total_count'] as num?)?.toInt() ?? 0,
    totalBytes: (json['total_bytes'] as num?)?.toInt() ?? 0,
    bestCount: (json['best_count'] as num?)?.toInt() ?? 0,
    worstCount: (json['worst_count'] as num?)?.toInt() ?? 0,
    sampleUuid: json['sample_uuid'] as String?,
    clusterId: json['cluster_id'] as String?,
  );
}

class PeopleGalleryOutcome {
  final int visibleCount;
  final int hiddenCount;
  final int iosSyncedCount;
  final List<PersonProfile> people;

  const PeopleGalleryOutcome({
    this.visibleCount = 0,
    this.hiddenCount = 0,
    this.iosSyncedCount = 0,
    this.people = const [],
  });

  factory PeopleGalleryOutcome.fromJson(Map<String, dynamic> json) => PeopleGalleryOutcome(
    visibleCount: (json['visible_count'] as num?)?.toInt() ?? 0,
    hiddenCount: (json['hidden_count'] as num?)?.toInt() ?? 0,
    iosSyncedCount: (json['ios_synced_count'] as num?)?.toInt() ?? 0,
    people: (json['people'] as List? ?? const [])
        .map((e) => PersonProfile.fromJson(e as Map<String, dynamic>))
        .toList(),
  );
}

String formatBytes(int bytes) {
  if (bytes <= 0) return '0 MB';
  const kb = 1024;
  const mb = kb * 1024;
  const gb = mb * 1024;
  if (bytes >= gb) return '${(bytes / gb).toStringAsFixed(2)} GB';
  if (bytes >= mb) return '${(bytes / mb).toStringAsFixed(1)} MB';
  return '${(bytes / kb).toStringAsFixed(0)} KB';
}

String formatShortDate(String iso) {
  if (iso.isEmpty) return 'Unknown date';
  return iso.length >= 10 ? iso.substring(0, 10) : iso;
}

String bucketTitle(String bucket) => switch (bucket) {
  'candidates' => 'All Cleanup Candidates',
  'large_video' => 'Large Videos',
  'blurry' => 'Blurry & Low Quality',
  'screenshot' => 'Screenshots',
  'downloaded_junk' => 'Downloaded & Chat Junk',
  'burst_extra' => 'Burst Extras',
  'keeper' => 'Keepers & Protected',
  _ => 'All Media',
};

String qualityTierLabel(String tier) => switch (tier) {
  'best' => 'Best',
  'average' => 'Average',
  'bad' => 'Bad',
  'worst' => 'Worst',
  'unscored' => 'Unscored',
  _ => 'All Quality',
};

String formatMonthHeader(String iso) {
  if (iso.length < 7) return 'Unknown Date';
  const months = [
    '',
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];
  final year = iso.substring(0, 4);
  final monthNum = int.tryParse(iso.substring(5, 7)) ?? 0;
  if (monthNum >= 1 && monthNum <= 12) return '${months[monthNum]} $year';
  return year;
}

class AppPreferences {
  final bool skipDeleteConfirm;
  final String viewMode;
  final String defaultSort;
  final bool showInfoPanel;

  const AppPreferences({
    this.skipDeleteConfirm = false,
    this.viewMode = 'grid',
    this.defaultSort = 'roi',
    this.showInfoPanel = true,
  });

  factory AppPreferences.fromJson(Map<String, dynamic> json) => AppPreferences(
    skipDeleteConfirm: json['skip_delete_confirm'] as bool? ?? false,
    viewMode: json['view_mode'] as String? ?? 'grid',
    defaultSort: json['default_sort'] as String? ?? 'roi',
    showInfoPanel: json['show_info_panel'] as bool? ?? true,
  );
}

class SmartAlbum {
  final int id;
  final String name;
  final Map<String, dynamic> filters;
  final String createdAt;

  const SmartAlbum({
    required this.id,
    required this.name,
    required this.filters,
    required this.createdAt,
  });

  factory SmartAlbum.fromJson(Map<String, dynamic> json) => SmartAlbum(
    id: (json['id'] as num?)?.toInt() ?? 0,
    name: json['name'] as String? ?? '',
    filters: (json['filters'] as Map?)?.cast<String, dynamic>() ?? const {},
    createdAt: json['created_at'] as String? ?? '',
  );
}

class SpaceImpactOutcome {
  final int itemCount;
  final int bytesFreed;
  final int currentLibraryBytes;
  final int projectedLibraryBytes;
  final int currentIcloudTierGb;
  final int projectedIcloudTierGb;
  final double estimatedMonthsGained;
  final String summaryText;

  const SpaceImpactOutcome({
    required this.itemCount,
    required this.bytesFreed,
    required this.currentLibraryBytes,
    required this.projectedLibraryBytes,
    required this.currentIcloudTierGb,
    required this.projectedIcloudTierGb,
    required this.estimatedMonthsGained,
    required this.summaryText,
  });

  factory SpaceImpactOutcome.fromJson(Map<String, dynamic> json) => SpaceImpactOutcome(
    itemCount: (json['item_count'] as num?)?.toInt() ?? 0,
    bytesFreed: (json['bytes_freed'] as num?)?.toInt() ?? 0,
    currentLibraryBytes: (json['current_library_bytes'] as num?)?.toInt() ?? 0,
    projectedLibraryBytes: (json['projected_library_bytes'] as num?)?.toInt() ?? 0,
    currentIcloudTierGb: (json['current_icloud_tier_gb'] as num?)?.toInt() ?? 200,
    projectedIcloudTierGb: (json['projected_icloud_tier_gb'] as num?)?.toInt() ?? 200,
    estimatedMonthsGained: (json['estimated_months_gained'] as num?)?.toDouble() ?? 0.0,
    summaryText: json['summary_text'] as String? ?? '',
  );
}

class MapClusterPin {
  final String label;
  final double latitude;
  final double longitude;
  final int count;
  final int totalBytes;
  final String sampleUuid;

  const MapClusterPin({
    required this.label,
    required this.latitude,
    required this.longitude,
    required this.count,
    required this.totalBytes,
    required this.sampleUuid,
  });

  factory MapClusterPin.fromJson(Map<String, dynamic> json) => MapClusterPin(
    label: json['label'] as String? ?? '',
    latitude: (json['latitude'] as num?)?.toDouble() ?? 0.0,
    longitude: (json['longitude'] as num?)?.toDouble() ?? 0.0,
    count: (json['count'] as num?)?.toInt() ?? 0,
    totalBytes: (json['total_bytes'] as num?)?.toInt() ?? 0,
    sampleUuid: json['sample_uuid'] as String? ?? '',
  );
}

class MapClustersOutcome {
  final List<MapClusterPin> pins;
  final int totalGeotagged;

  const MapClustersOutcome({required this.pins, required this.totalGeotagged});

  factory MapClustersOutcome.fromJson(Map<String, dynamic> json) => MapClustersOutcome(
    pins: (json['pins'] as List? ?? const [])
        .map((e) => MapClusterPin.fromJson(e as Map<String, dynamic>))
        .toList(),
    totalGeotagged: (json['total_geotagged'] as num?)?.toInt() ?? 0,
  );
}

class PhotoAdjustOutcome {
  final String outputPath;
  final int width;
  final int height;
  final String action;
  final String message;

  const PhotoAdjustOutcome({
    required this.outputPath,
    required this.width,
    required this.height,
    required this.action,
    required this.message,
  });

  factory PhotoAdjustOutcome.fromJson(Map<String, dynamic> json) => PhotoAdjustOutcome(
    outputPath: json['output_path'] as String? ?? '',
    width: (json['width'] as num?)?.toInt() ?? 0,
    height: (json['height'] as num?)?.toInt() ?? 0,
    action: json['action'] as String? ?? '',
    message: json['message'] as String? ?? '',
  );
}

class VideoFrameOutcome {
  final String outputPath;
  final double timestampSec;
  final bool simulated;
  final String message;

  const VideoFrameOutcome({
    required this.outputPath,
    required this.timestampSec,
    required this.simulated,
    required this.message,
  });

  factory VideoFrameOutcome.fromJson(Map<String, dynamic> json) => VideoFrameOutcome(
    outputPath: json['output_path'] as String? ?? '',
    timestampSec: (json['timestamp_sec'] as num?)?.toDouble() ?? 0.0,
    simulated: json['simulated'] as bool? ?? false,
    message: json['message'] as String? ?? '',
  );
}

String formatRelativeDate(String iso) {
  if (iso.isEmpty) return 'Unknown date';
  final parsed = DateTime.tryParse(iso);
  if (parsed == null) return formatShortDate(iso);
  final now = DateTime.now();
  final diff = now.difference(parsed).inDays;
  if (diff <= 0) return 'Today';
  if (diff == 1) return 'Yesterday';
  if (diff < 7) return '$diff days ago';
  if (diff < 30) return '${(diff / 7).floor()}w ago';
  if (diff < 365) return '${(diff / 30).floor()}mo ago';
  final yrs = (diff / 365).floor();
  return yrs == 1 ? '1y ago' : '${yrs}y ago';
}

class EasyWinCard {
  final String id;
  final String title;
  final String description;
  final int itemCount;
  final int estimatedBytes;
  final String actionLabel;
  final String filterKey;
  final String tone;

  const EasyWinCard({
    required this.id,
    required this.title,
    required this.description,
    required this.itemCount,
    required this.estimatedBytes,
    required this.actionLabel,
    required this.filterKey,
    this.tone = 'info',
  });

  factory EasyWinCard.fromJson(Map<String, dynamic> json) => EasyWinCard(
    id: json['id'] as String? ?? '',
    title: json['title'] as String? ?? '',
    description: json['description'] as String? ?? '',
    itemCount: (json['item_count'] as num?)?.toInt() ?? 0,
    estimatedBytes: (json['estimated_bytes'] as num?)?.toInt() ?? 0,
    actionLabel: json['action_label'] as String? ?? 'Open',
    filterKey: json['filter_key'] as String? ?? 'all',
    tone: json['tone'] as String? ?? 'info',
  );
}

class EasyWinsOutcome {
  final int healthScore;
  final String healthLabel;
  final int totalItems;
  final int totalBytes;
  final int potentialSavingsBytes;
  final List<EasyWinCard> wins;

  const EasyWinsOutcome({
    required this.healthScore,
    required this.healthLabel,
    required this.totalItems,
    required this.totalBytes,
    required this.potentialSavingsBytes,
    required this.wins,
  });

  factory EasyWinsOutcome.fromJson(Map<String, dynamic> json) => EasyWinsOutcome(
    healthScore: (json['health_score'] as num?)?.toInt() ?? 100,
    healthLabel: json['health_label'] as String? ?? 'Great',
    totalItems: (json['total_items'] as num?)?.toInt() ?? 0,
    totalBytes: (json['total_bytes'] as num?)?.toInt() ?? 0,
    potentialSavingsBytes: (json['potential_savings_bytes'] as num?)?.toInt() ?? 0,
    wins: (json['wins'] as List? ?? const [])
        .map((e) => EasyWinCard.fromJson(e as Map<String, dynamic>))
        .toList(),
  );
}

class PersonBirthday {
  final String name;
  final int month;
  final int day;
  final int daysUntil;
  final String? sampleUuid;
  final int totalCount;

  const PersonBirthday({
    required this.name,
    required this.month,
    required this.day,
    required this.daysUntil,
    this.sampleUuid,
    this.totalCount = 0,
  });

  factory PersonBirthday.fromJson(Map<String, dynamic> json) => PersonBirthday(
    name: json['name'] as String? ?? '',
    month: (json['month'] as num?)?.toInt() ?? 1,
    day: (json['day'] as num?)?.toInt() ?? 1,
    daysUntil: (json['days_until'] as num?)?.toInt() ?? 0,
    sampleUuid: json['sample_uuid'] as String?,
    totalCount: (json['total_count'] as num?)?.toInt() ?? 0,
  );
}

class TrashReviewOutcome {
  final List<PhotoItem> items;
  final int totalBytes;
  final int favoriteWarningCount;
  final int personWarningCount;
  final int albumWarningCount;
  final SpaceImpactOutcome impact;

  const TrashReviewOutcome({
    required this.items,
    required this.totalBytes,
    required this.favoriteWarningCount,
    required this.personWarningCount,
    required this.albumWarningCount,
    required this.impact,
  });

  factory TrashReviewOutcome.fromJson(Map<String, dynamic> json) => TrashReviewOutcome(
    items: (json['items'] as List? ?? const [])
        .map((e) => PhotoItem.fromJson(e as Map<String, dynamic>))
        .toList(),
    totalBytes: (json['total_bytes'] as num?)?.toInt() ?? 0,
    favoriteWarningCount: (json['favorite_warning_count'] as num?)?.toInt() ?? 0,
    personWarningCount: (json['person_warning_count'] as num?)?.toInt() ?? 0,
    albumWarningCount: (json['album_warning_count'] as num?)?.toInt() ?? 0,
    impact: SpaceImpactOutcome.fromJson(
      (json['impact'] as Map<String, dynamic>?) ?? const {},
    ),
  );
}
