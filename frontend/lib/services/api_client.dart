import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../models/photo_models.dart';
import 'http_transport.dart';

const String _envApiBase = String.fromEnvironment('API_BASE', defaultValue: '__AUTO__');

String resolveDefaultApiBase() {
  if (_envApiBase != '__AUTO__') return _envApiBase;
  // Release web builds served by FastAPI/Caddy use same-origin `/api/...`;
  // debug web and native desktop builds talk to the local FastAPI backend.
  return (kIsWeb && kReleaseMode) ? '' : 'http://127.0.0.1:8000';
}

class ApiException implements Exception {
  final String message;

  const ApiException(this.message);

  @override
  String toString() => message;
}

class PhotosApiClient {
  final String? baseUrlOverride;

  const PhotosApiClient({this.baseUrlOverride});

  String get baseUrl => baseUrlOverride ?? resolveDefaultApiBase();

  String thumbnailUrl(String uuid) => '$baseUrl/api/photos/$uuid/thumbnail';

  String fullImageUrl(String uuid, {bool download = false}) =>
      '$baseUrl/api/photos/$uuid/full?download=${download ? 1 : 0}';

  String downloadMediaUrl(String uuid, {bool asJpeg = false}) =>
      '$baseUrl/api/photos/$uuid/download${asJpeg ? '?as_jpeg=true' : ''}';

  String videoUrl(String uuid, {bool download = true}) =>
      '$baseUrl/api/photos/$uuid/video?download=${download ? 1 : 0}';

  String videoProxyUrl(String uuid) => '$baseUrl/api/photos/$uuid/video-proxy';

  String statusCropUrl(String uuid, {String ratio = '9:16'}) =>
      '$baseUrl/api/photos/$uuid/status-crop?ratio=${Uri.encodeQueryComponent(ratio)}';

  String personFaceUrl(String uuid) => '$baseUrl/api/people/face/$uuid';

  String clusterAvatarUrl(String clusterId) =>
      '$baseUrl/api/people/cluster-avatar/${Uri.encodeComponent(clusterId)}';

  Future<Map<String, dynamic>> getFaceClusters({
    bool includeNamed = false,
    bool includeSkipped = false,
    int limit = 80,
  }) => _requestJson(
    'GET',
    '/api/people/clusters?include_named=$includeNamed&include_skipped=$includeSkipped&limit=$limit',
  );

  Future<Map<String, dynamic>> discoverFaceClusters() =>
      _requestJson('POST', '/api/people/discover-faces');

  Future<Map<String, dynamic>> nameFaceCluster({
    required String clusterId,
    required String name,
  }) => _requestJson(
    'POST',
    '/api/people/clusters/${Uri.encodeComponent(clusterId)}/name',
    body: {'name': name, 'replace_unknown': true},
  );

  Future<Map<String, dynamic>> skipFaceCluster({
    required String clusterId,
    bool skipped = true,
  }) => _requestJson(
    'POST',
    '/api/people/clusters/${Uri.encodeComponent(clusterId)}/skip?skipped=$skipped',
  );

  String storyboardUrl(String uuid) => '$baseUrl/api/photos/$uuid/storyboard';

  String uploadPreviewUrl(String filePath, {int maxEdge = 480}) =>
      '$baseUrl/api/upload/preview?path=${Uri.encodeQueryComponent(filePath)}&max_edge=$maxEdge';

  String uploadMediaUrl(String filePath) =>
      '$baseUrl/api/upload/media?path=${Uri.encodeQueryComponent(filePath)}';

  Future<LibrarySummary> getSummary() async {
    final json = await _requestJson('GET', '/api/summary');
    return LibrarySummary.fromJson(json);
  }

  Future<List<AlbumSummary>> listAlbums() async {
    final json = await _requestJson('GET', '/api/albums');
    final raw = (json['albums'] as List? ?? const []);
    return raw.map((e) => AlbumSummary.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<LibraryFacets> getFacets() async {
    final json = await _requestJson('GET', '/api/facets');
    return LibraryFacets.fromJson(json);
  }

  Future<ScanOutcome> scanLibrary({
    String mode = 'auto',
    String? libraryPath,
    ScanThresholds thresholds = const ScanThresholds(),
  }) async {
    final json = await _requestJson(
      'POST',
      '/api/scan',
      body: {
        'mode': mode,
        'library_path': ?libraryPath,
        'thresholds': thresholds.toJson(),
      },
    );
    return ScanOutcome(
      summary: LibrarySummary.fromJson(json['summary'] as Map<String, dynamic>),
      warning: json['warning'] as String?,
    );
  }

  Future<PhotoListPage> listPhotos({
    String bucket = 'all',
    String qualityTier = 'all',
    String mediaType = 'all',
    String album = 'all',
    String person = 'all',
    String year = 'all',
    bool liveOnly = false,
    bool nonCameraOnly = false,
    bool favoritesOnly = false,
    bool hasLocationOnly = false,
    bool missingLocationOnly = false,
    bool unAlbumedOnly = false,
    bool noPeopleOnly = false,
    bool noDateOnly = false,
    String? startDate,
    String? endDate,
    String? place,
    String triageStatus = 'all',
    String search = '',
    String sort = 'roi',
    int offset = 0,
    int limit = 60,
  }) async {
    final query = <String, String>{
      'bucket': bucket,
      'quality_tier': qualityTier,
      'media_type': mediaType,
      'album': album,
      'person': person,
      'year': year,
      if (liveOnly) 'live_only': 'true',
      if (nonCameraOnly) 'non_camera_only': 'true',
      if (favoritesOnly) 'favorites_only': 'true',
      if (hasLocationOnly) 'has_location_only': 'true',
      if (missingLocationOnly) 'missing_location_only': 'true',
      if (unAlbumedOnly) 'un_albumed_only': 'true',
      if (noPeopleOnly) 'no_people_only': 'true',
      if (noDateOnly) 'no_date_only': 'true',
      if (startDate != null && startDate.isNotEmpty) 'start_date': startDate,
      if (endDate != null && endDate.isNotEmpty) 'end_date': endDate,
      if (place != null && place.isNotEmpty) 'place': place,
      'triage_status': triageStatus,
      'sort': sort,
      'offset': '$offset',
      'limit': '$limit',
      if (search.trim().isNotEmpty) 'search': search.trim(),
    };
    final uri = Uri(path: '/api/photos', queryParameters: query);
    final json = await _requestJson('GET', uri.toString());
    final rawItems = (json['items'] as List? ?? const []);
    return PhotoListPage(
      items: rawItems.map((e) => PhotoItem.fromJson(e as Map<String, dynamic>)).toList(),
      total: (json['total'] as num?)?.toInt() ?? 0,
    );
  }

  Future<LibrarySummary> updateTriage({
    required List<String> uuids,
    required String status,
  }) async {
    final json = await _requestJson(
      'POST',
      '/api/triage',
      body: {'uuids': uuids, 'status': status},
    );
    return LibrarySummary.fromJson(json['summary'] as Map<String, dynamic>);
  }

  Future<StageAlbumOutcome> stageToAlbum({required String albumName}) async {
    final json = await _requestJson(
      'POST',
      '/api/stage',
      body: {'album_name': albumName},
    );
    return StageAlbumOutcome.fromJson(json);
  }

  Future<String> openInPhotos(String uuid) async {
    final json = await _requestJson('POST', '/api/photos/$uuid/open');
    return json['message']?.toString() ?? 'Opened in Apple Photos.';
  }

  Future<DeleteOutcome> deletePhotos({List<String>? uuids}) async {
    final json = await _requestJson(
      'POST',
      '/api/delete',
      body: {
        'uuids': ?uuids,
      },
    );
    return DeleteOutcome.fromJson(json);
  }

  Future<ClusterListOutcome> getClusters() async {
    final json = await _requestJson('GET', '/api/clusters');
    return ClusterListOutcome.fromJson(json);
  }

  Future<ClusterListOutcome> buildClusters({
    int timeWindowSec = 180,
    double distanceThreshold = 0.32,
    int limit = 600,
    String album = 'all',
  }) async {
    final json = await _requestJson(
      'POST',
      '/api/clusters/build',
      body: {
        'time_window_sec': timeWindowSec,
        'distance_threshold': distanceThreshold,
        'limit': limit,
        'album': album,
      },
    );
    return ClusterListOutcome.fromJson(json);
  }

  Future<LibrarySummary> trashClusterExtras(String clusterId) async {
    final json = await _requestJson('POST', '/api/clusters/$clusterId/trash-extras');
    return LibrarySummary.fromJson(json['summary'] as Map<String, dynamic>);
  }

  Future<PhotoCluster> aiPickCluster(String clusterId, AiConfig config) async {
    final json = await _requestJson(
      'POST',
      '/api/clusters/$clusterId/ai-pick',
      body: {
        'provider': config.provider,
        if (config.model.isNotEmpty) 'model': config.model,
        if (config.apiKey.isNotEmpty) 'api_key': config.apiKey,
        'ollama_url': config.ollamaUrl,
        'respect_pii_gate': config.respectPiiGate,
      },
    );
    return PhotoCluster.fromJson(json);
  }

  Future<AiStatus> getAiStatus({String ollamaUrl = 'http://127.0.0.1:11434'}) async {
    final uri = Uri(path: '/api/ai/status', queryParameters: {'ollama_url': ollamaUrl});
    final json = await _requestJson('GET', uri.toString());
    return AiStatus.fromJson(json);
  }

  Future<AiAnalyzeOutcome> analyzeWithAi({
    required AiConfig config,
    List<String>? uuids,
    int limit = 12,
  }) async {
    final json = await _requestJson(
      'POST',
      '/api/ai/analyze',
      body: {
        'uuids': ?uuids,
        'provider': config.provider,
        if (config.model.isNotEmpty) 'model': config.model,
        if (config.apiKey.isNotEmpty) 'api_key': config.apiKey,
        'ollama_url': config.ollamaUrl,
        'respect_pii_gate': config.respectPiiGate,
        'limit': limit,
      },
    );
    return AiAnalyzeOutcome.fromJson(json);
  }

  Future<VideoRescueOutcome> rescueVideo({
    required String uuid,
    required String destDir,
    required bool compress1080p,
  }) async {
    final json = await _requestJson(
      'POST',
      '/api/photos/$uuid/rescue',
      body: {
        'dest_dir': destDir,
        'compress_1080p': compress1080p,
      },
    );
    return VideoRescueOutcome.fromJson(json);
  }

  Future<List<YearStats>> getAnalytics() async {
    final json = await _requestJson('GET', '/api/analytics');
    final raw = (json['years'] as List? ?? const []);
    return raw.map((e) => YearStats.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<GoalPlanOutcome> buildGoalPlan({
    required double targetGb,
    bool includeLargeVideos = true,
    bool includeBlurry = true,
    bool includeScreenshots = true,
    bool includeDownloadedJunk = true,
    bool includeBursts = true,
  }) async {
    final json = await _requestJson(
      'POST',
      '/api/goal-plan',
      body: {
        'target_gb': targetGb,
        'include_large_videos': includeLargeVideos,
        'include_blurry': includeBlurry,
        'include_screenshots': includeScreenshots,
        'include_downloaded_junk': includeDownloadedJunk,
        'include_bursts': includeBursts,
      },
    );
    return GoalPlanOutcome.fromJson(json);
  }

  Future<List<TripSummary>> listTrips() async {
    final json = await _requestJson('GET', '/api/trips');
    final raw = (json['trips'] as List? ?? const []);
    return raw.map((e) => TripSummary.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<NaturalSearchOutcome> searchNaturalLanguage(String query, {int limit = 80}) async {
    final json = await _requestJson(
      'POST',
      '/api/search/nl',
      body: {'query': query, 'limit': limit},
    );
    return NaturalSearchOutcome.fromJson(json);
  }

  Future<AuditLogOutcome> getAuditLog() async {
    final json = await _requestJson('GET', '/api/audit-log');
    return AuditLogOutcome.fromJson(json);
  }

  Future<bool> getSkipDeleteConfirm() async {
    final json = await _requestJson('GET', '/api/settings');
    return json['skip_delete_confirm'] as bool? ?? false;
  }

  Future<bool> setSkipDeleteConfirm(bool value) async {
    final json = await _requestJson(
      'POST',
      '/api/settings',
      body: {'skip_delete_confirm': value},
    );
    return json['skip_delete_confirm'] as bool? ?? false;
  }

  String auditLogExportUrl() => '$baseUrl/api/audit-log/export';

  Future<VisualStats> getVisualStats() async {
    final json = await _requestJson('GET', '/api/visual-stats');
    return VisualStats.fromJson(json);
  }

  Future<VisualIndexJobStatus> startIndexJob({
    required AiConfig config,
    bool onlyUnindexed = true,
    bool prioritizePeople = true,
    int limit = 200,
  }) async {
    final json = await _requestJson(
      'POST',
      '/api/ai/index-job/start',
      body: {
        'provider': config.provider,
        if (config.model.isNotEmpty) 'model': config.model,
        if (config.apiKey.isNotEmpty) 'api_key': config.apiKey,
        'ollama_url': config.ollamaUrl,
        'respect_pii_gate': config.respectPiiGate,
        'only_unindexed': onlyUnindexed,
        'prioritize_people': prioritizePeople,
        'limit': limit,
      },
    );
    return VisualIndexJobStatus.fromJson(json);
  }

  Future<VisualIndexJobStatus> getIndexJobStatus() async {
    final json = await _requestJson('GET', '/api/ai/index-job/status');
    return VisualIndexJobStatus.fromJson(json);
  }

  Future<VisualIndexJobStatus> stopIndexJob() async {
    final json = await _requestJson('POST', '/api/ai/index-job/stop');
    return VisualIndexJobStatus.fromJson(json);
  }

  Future<List<SmartRecipe>> listRecipes() async {
    final json = await _requestJson('GET', '/api/recipes');
    final raw = (json['recipes'] as List? ?? const []);
    return raw.map((e) => SmartRecipe.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<SmartRecipe> createRecipe({
    required String name,
    required String query,
    String description = '',
  }) async {
    final json = await _requestJson(
      'POST',
      '/api/recipes',
      body: {
        'name': name,
        'query': query,
        'description': description,
      },
    );
    return SmartRecipe.fromJson(json);
  }

  Future<void> deleteRecipe(int recipeId) async {
    await _requestJson('DELETE', '/api/recipes/$recipeId');
  }

  Future<TwinCompareOutcome> getPhotoTwins(String uuid, {int windowSeconds = 300}) async {
    final uri = Uri(
      path: '/api/photos/$uuid/twins',
      queryParameters: {'window_seconds': '$windowSeconds'},
    );
    final json = await _requestJson('GET', uri.toString());
    return TwinCompareOutcome.fromJson(json);
  }

  Future<BestPhotosOutcome> getBestPhotos({
    String person = '',
    int limit = 36,
    bool includeVideos = false,
  }) async {
    final uri = Uri(
      path: '/api/people/best',
      queryParameters: {
        if (person.trim().isNotEmpty) 'person': person.trim(),
        'limit': '$limit',
        if (includeVideos) 'include_videos': 'true',
      },
    );
    final json = await _requestJson('GET', uri.toString());
    return BestPhotosOutcome.fromJson(json);
  }

  Future<ThenNowPair?> getThenVsNow(String person) async {
    final uri = Uri(
      path: '/api/people/then-now',
      queryParameters: {if (person.trim().isNotEmpty) 'person': person.trim()},
    );
    final json = await _requestJson('GET', uri.toString());
    final raw = json['pair'];
    if (raw is Map<String, dynamic>) {
      return ThenNowPair.fromJson(raw);
    }
    return null;
  }

  Future<EventPackOutcome> createEventPack({
    required String person,
    required String theme,
    String? cropRatio,
    int limit = 12,
  }) async {
    final json = await _requestJson(
      'POST',
      '/api/memories/event-pack',
      body: {
        'person': person,
        'theme': theme,
        'limit': limit,
        if (cropRatio != null && cropRatio.isNotEmpty) 'crop_ratio': cropRatio,
      },
    );
    return EventPackOutcome.fromJson(json);
  }

  Future<String> exportLiveStill(String uuid) async {
    final json = await _requestJson(
      'POST',
      '/api/photos/$uuid/export-still',
      body: const {},
    );
    return json['message']?.toString() ?? 'Exported still image.';
  }

  Future<ClusterListOutcome> getDuplicateVideos() async {
    final json = await _requestJson('GET', '/api/videos/duplicates');
    return ClusterListOutcome.fromJson(json);
  }

  Future<({int undoneCount, String? previousStatus, LibrarySummary summary})> undoLastTriage() async {
    final json = await _requestJson('POST', '/api/triage/undo');
    return (
      undoneCount: (json['undone_count'] as num?)?.toInt() ?? 0,
      previousStatus: json['previous_status'] as String?,
      summary: LibrarySummary.fromJson(json['summary'] as Map<String, dynamic>),
    );
  }

  Future<List<CleanupRuleSuggestion>> getCleanupRulesDryRun() async {
    final json = await _requestJson('GET', '/api/cleanup/rules/dry-run');
    final raw = (json['rules'] as List? ?? const []);
    return raw.map((e) => CleanupRuleSuggestion.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<List<ScreenshotCategoryStats>> getScreenshotCategories() async {
    final res = await sendHttpRequest(
      method: 'GET',
      url: '$baseUrl/api/screenshots/categories',
    );
    if (res.statusCode < 200 || res.statusCode >= 300 || res.body.isEmpty) {
      return const [];
    }
    final decoded = jsonDecode(res.body);
    if (decoded is! List) return const [];
    return decoded
        .whereType<Map<String, dynamic>>()
        .map(ScreenshotCategoryStats.fromJson)
        .toList();
  }

  Future<StorageBreakdown> getStorageBreakdown() async {
    final json = await _requestJson('GET', '/api/analytics/storage-breakdown');
    return StorageBreakdown.fromJson(json);
  }

  Future<({bool cancelled, String? folderPath, List<String> filePaths})> pickUploadPaths(
    String mode,
  ) async {
    final json = await _requestJson(
      'POST',
      '/api/upload/pick',
      body: {'mode': mode},
    );
    return (
      cancelled: json['cancelled'] as bool? ?? false,
      folderPath: json['folder_path'] as String?,
      filePaths: (json['file_paths'] as List? ?? const []).map((e) => e.toString()).toList(),
    );
  }

  Future<UploadCheckOutcome> checkUploadFolder(String folderPath) async {
    final json = await _requestJson(
      'POST',
      '/api/upload/check',
      body: {'folder_path': folderPath},
    );
    return UploadCheckOutcome.fromJson(json);
  }

  Future<UploadCheckOutcome> checkUploadFiles(List<String> filePaths) async {
    final json = await _requestJson(
      'POST',
      '/api/upload/check',
      body: {'file_paths': filePaths},
    );
    return UploadCheckOutcome.fromJson(json);
  }

  Future<UploadCommitOutcome> commitUpload({
    required List<Map<String, dynamic>> actions,
    String? targetAlbum,
    bool deleteLocalAfterImport = false,
  }) async {
    final json = await _requestJson(
      'POST',
      '/api/upload/commit',
      body: {
        'actions': actions,
        if (targetAlbum != null && targetAlbum.trim().isNotEmpty)
          'target_album': targetAlbum.trim(),
        if (deleteLocalAfterImport) 'delete_local_after_import': true,
      },
    );
    return UploadCommitOutcome.fromJson(json);
  }

  Future<OnThisDayOutcome> getOnThisDay() async {
    final json = await _requestJson('GET', '/api/memories/on-this-day');
    return OnThisDayOutcome.fromJson(json);
  }

  Future<List<PlaceSummary>> getPlacesSummary({int limit = 30}) async {
    final json = await _requestJson('GET', '/api/places/summary?limit=$limit');
    final raw = (json['places'] as List? ?? const []);
    return raw.map((e) => PlaceSummary.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<StorageForecast> getStorageForecast() async {
    final json = await _requestJson('GET', '/api/analytics/forecast');
    return StorageForecast.fromJson(json);
  }

  Future<VaultDocsOutcome> getVaultDocs({int limit = 80}) async {
    final json = await _requestJson('GET', '/api/vault/docs?limit=$limit');
    return VaultDocsOutcome.fromJson(json);
  }

  Future<BackupRunOutcome> backupVaultDocs(String destDir) async {
    final json = await _requestJson(
      'POST',
      '/api/vault/backup',
      body: {'dest_dir': destDir},
    );
    return BackupRunOutcome.fromJson(json);
  }

  Future<BackupPlanOutcome> getBackupPlan(String destDir) async {
    final json = await _requestJson(
      'POST',
      '/api/backup/plan',
      body: {'dest_dir': destDir},
    );
    return BackupPlanOutcome.fromJson(json);
  }

  Future<BackupRunOutcome> runIncrementalBackup(String destDir, {int limit = 200}) async {
    final json = await _requestJson(
      'POST',
      '/api/backup/run',
      body: {'dest_dir': destDir, 'limit': limit},
    );
    return BackupRunOutcome.fromJson(json);
  }

  Future<TogetherWithOutcome> getTogetherPhotos(List<String> persons, {int limit = 36}) async {
    final uri = Uri(
      path: '/api/people/together',
      queryParameters: {
        'persons': persons.join(','),
        'limit': '$limit',
      },
    );
    final json = await _requestJson('GET', uri.toString());
    return TogetherWithOutcome.fromJson(json);
  }

  Future<AlbumSuggestionsOutcome> getAlbumSuggestions({bool includeDismissed = false}) async {
    final json = await _requestJson(
      'GET',
      '/api/albums/suggestions${includeDismissed ? '?include_dismissed=true' : ''}',
    );
    return AlbumSuggestionsOutcome.fromJson(json);
  }

  Future<({String albumName, int addedCount, bool simulated, String message})>
      createSuggestedAlbum({
    required String suggestionId,
    required String albumName,
    required List<String> uuids,
  }) async {
    final json = await _requestJson(
      'POST',
      '/api/albums/suggestions/create',
      body: {
        'suggestion_id': suggestionId,
        'album_name': albumName,
        'uuids': uuids,
      },
    );
    return (
      albumName: json['album_name'] as String? ?? albumName,
      addedCount: (json['added_count'] as num?)?.toInt() ?? 0,
      simulated: json['simulated'] as bool? ?? false,
      message: json['message'] as String? ?? 'Album created.',
    );
  }

  Future<void> dismissSuggestedAlbum(String suggestionId) async {
    await _requestJson(
      'POST',
      '/api/albums/suggestions/dismiss',
      body: {'suggestion_id': suggestionId},
    );
  }

  Future<int> resetDismissedSuggestions() async {
    final json = await _requestJson('POST', '/api/albums/suggestions/reset-dismissed');
    return (json['restored'] as num?)?.toInt() ?? 0;
  }

  Future<MemoryStoryOutcome> createMemoryStory({
    String person = '',
    String title = 'Memory Highlights',
    int limit = 8,
  }) async {
    final json = await _requestJson(
      'POST',
      '/api/memories/story',
      body: {'person': person, 'title': title, 'limit': limit},
    );
    return MemoryStoryOutcome.fromJson(json);
  }

  Future<CacheStats> getCacheStats() async {
    final json = await _requestJson('GET', '/api/cache/stats');
    return CacheStats.fromJson(json);
  }

  Future<({int clearedFiles, int reclaimedBytes, CacheStats stats})> clearCache(
    List<String> buckets,
  ) async {
    final json = await _requestJson(
      'POST',
      '/api/cache/clear',
      body: {'buckets': buckets},
    );
    return (
      clearedFiles: (json['cleared_files'] as num?)?.toInt() ?? 0,
      reclaimedBytes: (json['reclaimed_bytes'] as num?)?.toInt() ?? 0,
      stats: CacheStats.fromJson(json['stats'] as Map<String, dynamic>),
    );
  }

  Future<DeleteReadiness> getDeleteReadiness({List<String> uuids = const []}) async {
    final json = await _requestJson(
      'POST',
      '/api/delete/readiness',
      body: {'uuids': uuids},
    );
    return DeleteReadiness.fromJson(json);
  }

  Future<PeopleGalleryOutcome> getPeopleGallery({bool includeUnknown = false}) async {
    final uri = Uri(
      path: '/api/people/gallery',
      queryParameters: {if (includeUnknown) 'include_unknown': 'true'},
    );
    final json = await _requestJson('GET', uri.toString());
    return PeopleGalleryOutcome.fromJson(json);
  }

  Future<void> setPersonVisibility(String name, String visibility) async {
    await _requestJson(
      'POST',
      '/api/people/visibility',
      body: {'name': name, 'visibility': visibility},
    );
  }

  Future<void> setPersonAlias(String name, String alias) async {
    await _requestJson(
      'POST',
      '/api/people/alias',
      body: {'name': name, 'alias': alias},
    );
  }

  Future<int> renamePerson({
    required String oldName,
    required String newName,
  }) async {
    final json = await _requestJson(
      'POST',
      '/api/people/rename',
      body: {'old_name': oldName, 'new_name': newName},
    );
    return (json['updated_count'] as num?)?.toInt() ?? 0;
  }

  Future<List<String>> tagPersonOnPhoto({
    required String uuid,
    required String name,
    bool replaceUnknown = true,
  }) async {
    final json = await _requestJson(
      'POST',
      '/api/photos/$uuid/tag-person',
      body: {'name': name, 'replace_unknown': replaceUnknown},
    );
    final raw = (json['persons'] as List? ?? const []);
    return raw.map((e) => e.toString()).toList();
  }

  Future<List<String>> untagPersonOnPhoto({
    required String uuid,
    required String name,
  }) async {
    final json = await _requestJson(
      'POST',
      '/api/photos/$uuid/untag-person',
      body: {'name': name},
    );
    final raw = (json['persons'] as List? ?? const []);
    return raw.map((e) => e.toString()).toList();
  }

  Future<int> tagPersonBatch({
    required List<String> uuids,
    required String name,
    bool replaceUnknown = true,
  }) async {
    final json = await _requestJson(
      'POST',
      '/api/photos/tag-person-batch',
      body: {
        'uuids': uuids,
        'name': name,
        'replace_unknown': replaceUnknown,
      },
    );
    return (json['updated_count'] as num?)?.toInt() ?? 0;
  }

  Future<void> setPersonIosSynced(String name, bool iosSynced) async {
    await _requestJson(
      'POST',
      '/api/people/ios-sync',
      body: {'name': name, 'ios_synced': iosSynced},
    );
  }

  Future<VisualAskOutcome> askPhotosVisually({
    required String question,
    required AiConfig config,
    String? person,
    String? album,
    String? startDate,
    String? endDate,
    int limit = 24,
  }) async {
    final json = await _requestJson(
      'POST',
      '/api/ai/ask-photos',
      body: {
        'question': question,
        'provider': config.provider,
        if (config.model.isNotEmpty) 'model': config.model,
        if (config.apiKey.isNotEmpty) 'api_key': config.apiKey,
        'ollama_url': config.ollamaUrl,
        'respect_pii_gate': config.respectPiiGate,
        if (person != null && person != 'all') 'person': person,
        if (album != null && album != 'all') 'album': album,
        if (startDate != null && startDate.isNotEmpty) 'start_date': startDate,
        if (endDate != null && endDate.isNotEmpty) 'end_date': endDate,
        'limit': limit,
      },
    );
    return VisualAskOutcome.fromJson(json);
  }

  Future<VisualIndexOutcome> indexVisualLibrary({
    required AiConfig config,
    List<String>? uuids,
    bool onlyUnindexed = true,
    int limit = 30,
  }) async {
    final json = await _requestJson(
      'POST',
      '/api/ai/index-library',
      body: {
        'uuids': ?uuids,
        'provider': config.provider,
        if (config.model.isNotEmpty) 'model': config.model,
        if (config.apiKey.isNotEmpty) 'api_key': config.apiKey,
        'ollama_url': config.ollamaUrl,
        'respect_pii_gate': config.respectPiiGate,
        'only_unindexed': onlyUnindexed,
        'limit': limit,
      },
    );
    return VisualIndexOutcome.fromJson(json);
  }

  String videoFrameUrl(String uuid, double timestampSec) =>
      '$baseUrl/api/photos/$uuid/frame?timestamp_sec=${timestampSec.toStringAsFixed(2)}';

  String cleanShareUrl(String uuid, {int maxEdge = 1600}) =>
      '$baseUrl/api/photos/$uuid/share-clean?max_edge=$maxEdge';

  String wrappedCardUrl(String year) =>
      '$baseUrl/api/memories/wrapped/card?year=${Uri.encodeComponent(year)}';

  String expensesExportUrl() => '$baseUrl/api/receipts/expenses/export';

  Future<Map<String, dynamic>> getWrapped(String year) =>
      _requestJson('GET', '/api/memories/wrapped?year=${Uri.encodeComponent(year)}');

  Future<Map<String, dynamic>> getQuarantine() =>
      _requestJson('GET', '/api/quarantine');

  Future<Map<String, dynamic>> addToQuarantine(List<String> uuids, {int days = 14, String reason = 'Cool-down'}) =>
      _requestJson('POST', '/api/quarantine/add', body: {'uuids': uuids, 'days': days, 'reason': reason});

  Future<Map<String, dynamic>> releaseQuarantine(List<String> uuids) =>
      _requestJson('POST', '/api/quarantine/release', body: {'uuids': uuids});

  Future<List<Map<String, dynamic>>> listCustomRules() async {
    final res = await sendHttpRequest(method: 'GET', url: '$baseUrl/api/cleanup/custom-rules');
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw ApiException('Failed to load rules (${res.statusCode})');
    }
    final parsed = jsonDecode(res.body);
    return parsed is List ? parsed.cast<Map<String, dynamic>>() : const [];
  }

  Future<Map<String, dynamic>> createCustomRule(String name, Map<String, dynamic> conditions) =>
      _requestJson('POST', '/api/cleanup/custom-rules', body: {'name': name, 'conditions': conditions});

  Future<void> deleteCustomRule(int id) async {
    await _requestJson('DELETE', '/api/cleanup/custom-rules/$id');
  }

  Future<Map<String, dynamic>> runCustomRule(int id) =>
      _requestJson('POST', '/api/cleanup/custom-rules/$id/run');

  Future<Map<String, dynamic>> getReceiptExpenses() =>
      _requestJson('GET', '/api/receipts/expenses');

  Future<Map<String, dynamic>> redactPhoto(String uuid) =>
      _requestJson('POST', '/api/photos/$uuid/redact');

  Future<Map<String, dynamic>> getExactDuplicates() =>
      _requestJson('GET', '/api/duplicates/exact');

  Future<Map<String, dynamic>> getHeavyLivePhotos() =>
      _requestJson('GET', '/api/live-photos/heavy');

  Future<Map<String, dynamic>> exportFamilyPack({required String recipient, String person = '', String album = '', int limit = 40}) =>
      _requestJson('POST', '/api/share/family-pack', body: {'recipient': recipient, 'person': person, 'album': album, 'limit': limit});

  Future<Map<String, dynamic>> checkBackupDrift(String backupDir) =>
      _requestJson('POST', '/api/backup/drift', body: {'backup_dir': backupDir});

  Future<Map<String, dynamic>> exportMemoriesReel({required String title, String album = '', String person = '', String year = '', int limit = 12}) =>
      _requestJson('POST', '/api/memories/reel', body: {'title': title, 'album': album, 'person': person, 'year': year, 'limit': limit});

  Future<String> askOnePhoto({required String uuid, required String question}) async {
    final json = await _requestJson('POST', '/api/photos/$uuid/ask', body: {'question': question});
    return json['answer'] as String? ?? 'No answer returned.';
  }

  Future<Map<String, dynamic>> searchMood(String mood) =>
      _requestJson('GET', '/api/search/moods?mood=${Uri.encodeComponent(mood)}');

  Future<Map<String, dynamic>> getAutoOrganizePlan() =>
      _requestJson('POST', '/api/organize/auto-plan');

  Future<List<Map<String, dynamic>>> getCloudTargets() async {
    final json = await _requestJson('GET', '/api/cloud-backup/targets');
    return (json['targets'] as List? ?? const []).cast<Map<String, dynamic>>();
  }

  Future<Map<String, dynamic>> planCloudBackup(String targetDir, {int limit = 200, bool includeVideos = true}) =>
      _requestJson('POST', '/api/cloud-backup/plan', body: {'target_dir': targetDir, 'limit': limit, 'include_videos': includeVideos});

  Future<Map<String, dynamic>> runCloudBackup(String targetDir, {int limit = 200, bool includeVideos = true}) =>
      _requestJson('POST', '/api/cloud-backup/run', body: {'target_dir': targetDir, 'limit': limit, 'include_videos': includeVideos});

  Future<List<Map<String, dynamic>>> listLibraries() async {
    final json = await _requestJson('GET', '/api/libraries');
    return (json['libraries'] as List? ?? const []).cast<Map<String, dynamic>>();
  }

  Future<Map<String, dynamic>> getVideoShrinkEstimate(String uuid, {String preset = 'balanced'}) =>
      _requestJson('GET', '/api/photos/$uuid/shrink-estimate?preset=${Uri.encodeComponent(preset)}');

  Future<Map<String, dynamic>> startVideoShrink({
    required String uuid,
    String preset = 'balanced',
    bool replaceOriginal = true,
    bool verifyBeforeReplace = false,
  }) =>
      _requestJson(
        'POST',
        '/api/photos/$uuid/shrink-replace',
        body: {
          'preset': preset,
          'replace_original': replaceOriginal,
          'verify_before_replace': verifyBeforeReplace,
        },
      );

  Future<Map<String, dynamic>> getVideoShrinkStatus(String uuid) =>
      _requestJson('GET', '/api/photos/$uuid/shrink-status');

  Future<Map<String, dynamic>> confirmVideoShrinkReplace(
    String uuid, {
    bool replaceOriginal = true,
  }) =>
      _requestJson(
        'POST',
        '/api/photos/$uuid/shrink-confirm-replace',
        body: {'replace_original': replaceOriginal},
      );

  Future<Map<String, dynamic>> discardVideoShrink(String uuid) =>
      _requestJson('POST', '/api/photos/$uuid/shrink-discard');

  Future<Map<String, dynamic>> getVideoShrinkCompare(String uuid) =>
      _requestJson('GET', '/api/photos/$uuid/shrink-compare');

  String videoShrinkCompareFrameUrl(
    String uuid, {
    required String side,
    double timestampSec = 1.0,
    int cacheBust = 0,
  }) =>
      '$baseUrl/api/photos/$uuid/shrink-compare-frame?side=$side&timestamp_sec=${timestampSec.toStringAsFixed(1)}&v=$cacheBust';

  Future<Map<String, dynamic>> getTopVideosToShrink({double minMb = 100, int limit = 10}) =>
      _requestJson('GET', '/api/shrink/top-videos?min_mb=$minMb&limit=$limit');

  Future<Map<String, dynamic>> startBatchShrink({
    required List<String> uuids,
    String preset = 'balanced',
    bool replaceOriginal = true,
  }) =>
      _requestJson(
        'POST',
        '/api/shrink/batch/start',
        body: {'uuids': uuids, 'preset': preset, 'replace_original': replaceOriginal},
      );

  Future<Map<String, dynamic>> getBatchShrinkStatus() =>
      _requestJson('GET', '/api/shrink/batch/status');

  Future<Map<String, dynamic>> getBackgroundJobs() => _requestJson('GET', '/api/jobs');

  Future<Map<String, dynamic>> stopBatchShrink() =>
      _requestJson('POST', '/api/shrink/batch/stop');

  Future<Map<String, dynamic>> getOldScreenRecordings({int minAgeDays = 90, int limit = 30}) =>
      _requestJson('GET', '/api/videos/screen-recordings?min_age_days=$minAgeDays&limit=$limit');

  Future<Map<String, dynamic>> startBatchShrinkScreenRecordings({
    int minAgeDays = 90,
    int limit = 30,
    bool replaceOriginal = true,
  }) =>
      _requestJson(
        'POST',
        '/api/videos/screen-recordings/batch-shrink?min_age_days=$minAgeDays&limit=$limit&replace_original=$replaceOriginal',
      );

  Future<Map<String, dynamic>> getLiveShrinkCandidates({int limit = 30}) =>
      _requestJson('GET', '/api/live-photos/shrink-candidates?limit=$limit');

  Future<Map<String, dynamic>> replaceLiveWithStill(
    String uuid, {
    bool replaceOriginal = true,
  }) =>
      _requestJson(
        'POST',
        '/api/photos/$uuid/live-to-still-replace',
        body: {'replace_original': replaceOriginal},
      );

  Future<Map<String, dynamic>> getHeavyUncompressed({double minMb = 3.0, int limit = 30}) =>
      _requestJson('GET', '/api/photos/heavy-uncompressed?min_mb=$minMb&limit=$limit');

  Future<Map<String, dynamic>> convertUncompressedToHeic(
    String uuid, {
    int quality = 85,
    bool replaceOriginal = true,
  }) =>
      _requestJson(
        'POST',
        '/api/photos/$uuid/convert-heic-replace',
        body: {'quality': quality, 'replace_original': replaceOriginal},
      );

  Future<Map<String, dynamic>> detectDeadSegments(String uuid) =>
      _requestJson('POST', '/api/photos/$uuid/detect-dead-segments');

  Future<Map<String, dynamic>> trimAndReplaceVideo(
    String uuid, {
    required double startSec,
    required double endSec,
    bool replaceOriginal = true,
  }) =>
      _requestJson(
        'POST',
        '/api/photos/$uuid/trim-replace',
        body: {'start_sec': startSec, 'end_sec': endSec, 'replace_original': replaceOriginal},
      );

  Future<Map<String, dynamic>> getTierRescuePlan({
    double targetGb = 50.0,
    bool includeDuplicates = true,
  }) =>
      _requestJson(
        'POST',
        '/api/rescue/tier-plan',
        body: {'target_gb': targetGb, 'include_duplicates': includeDuplicates},
      );

  Future<Map<String, dynamic>> getShrinkHistory({int limit = 50}) =>
      _requestJson('GET', '/api/shrink/history?limit=$limit');

  Future<Map<String, dynamic>> setAssetDate({
    required String uuid,
    String? dateIso,
    String? sourceUuid,
    bool copyGps = true,
    bool copyAlbums = true,
  }) =>
      _requestJson(
        'POST',
        '/api/photos/$uuid/set-date',
        body: {
          'date_iso': ?dateIso,
          'source_uuid': ?sourceUuid,
          'copy_gps': copyGps,
          'copy_albums': copyAlbums,
        },
      );

  Future<Map<String, dynamic>> getWhatsappDateCandidates({int limit = 50}) =>
      _requestJson('GET', '/api/metadata/whatsapp-date-candidates?limit=$limit');

  Future<Map<String, dynamic>> fixDatesBatch(List<Map<String, String>> items) =>
      _requestJson('POST', '/api/metadata/fix-dates-batch', body: {'items': items});

  Future<Map<String, dynamic>> getTimezoneDrift({int limit = 50}) =>
      _requestJson('GET', '/api/metadata/timezone-drift?limit=$limit');

  Future<Map<String, dynamic>> shiftTimezoneBatch({
    required List<String> uuids,
    required double offsetHours,
  }) =>
      _requestJson(
        'POST',
        '/api/metadata/shift-timezone',
        body: {'uuids': uuids, 'offset_hours': offsetHours},
      );

  Future<String> savePhotoNote({required String uuid, required String note}) async {
    final json = await _requestJson(
      'POST',
      '/api/photos/$uuid/note',
      body: {'note': note},
    );
    return json['note'] as String? ?? '';
  }

  Future<EasyWinsOutcome> getEasyWins() async {
    final json = await _requestJson('GET', '/api/easy-wins');
    return EasyWinsOutcome.fromJson(json);
  }

  Future<TrashReviewOutcome> getTrashReview() async {
    final json = await _requestJson('GET', '/api/trash/review');
    return TrashReviewOutcome.fromJson(json);
  }

  Future<List<PersonBirthday>> getUpcomingBirthdays() async {
    final json = await _requestJson('GET', '/api/people/birthdays');
    return (json['birthdays'] as List? ?? const [])
        .map((e) => PersonBirthday.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<PersonBirthday> savePersonBirthday({
    required String name,
    required int month,
    required int day,
  }) async {
    final json = await _requestJson(
      'POST',
      '/api/people/birthday',
      body: {'name': name, 'month': month, 'day': day},
    );
    return PersonBirthday.fromJson(json);
  }

  Future<void> deletePersonBirthday(String name) async {
    await _requestJson('DELETE', '/api/people/birthday/${Uri.encodeComponent(name)}');
  }

  Future<AppPreferences> getPreferences() async {
    final json = await _requestJson('GET', '/api/settings');
    return AppPreferences.fromJson(json);
  }

  Future<AppPreferences> updatePreferences({
    bool? skipDeleteConfirm,
    String? viewMode,
    String? defaultSort,
    bool? showInfoPanel,
  }) async {
    final json = await _requestJson(
      'POST',
      '/api/settings',
      body: {
        'skip_delete_confirm': ?skipDeleteConfirm,
        'view_mode': ?viewMode,
        'default_sort': ?defaultSort,
        'show_info_panel': ?showInfoPanel,
      },
    );
    return AppPreferences.fromJson(json);
  }

  Future<List<SmartAlbum>> listSmartAlbums() async {
    final json = await _requestJson('GET', '/api/smart-albums');
    return (json['albums'] as List? ?? const [])
        .map((e) => SmartAlbum.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<SmartAlbum> createSmartAlbum({
    required String name,
    required Map<String, dynamic> filters,
  }) async {
    final json = await _requestJson(
      'POST',
      '/api/smart-albums',
      body: {'name': name, 'filters': filters},
    );
    return SmartAlbum.fromJson(json);
  }

  Future<void> deleteSmartAlbum(int id) async {
    await _requestJson('DELETE', '/api/smart-albums/$id');
  }

  Future<SpaceImpactOutcome> getDeleteImpact({List<String> uuids = const []}) async {
    final json = await _requestJson(
      'POST',
      '/api/delete/impact',
      body: {'uuids': uuids},
    );
    return SpaceImpactOutcome.fromJson(json);
  }

  Future<MapClustersOutcome> getMapClusters({int limit = 80}) async {
    final json = await _requestJson('GET', '/api/places/map?limit=$limit');
    return MapClustersOutcome.fromJson(json);
  }

  Future<PhotoAdjustOutcome> adjustPhoto({
    required String uuid,
    required String action,
    double angleDeg = 0.0,
  }) async {
    final json = await _requestJson(
      'POST',
      '/api/photos/$uuid/adjust',
      body: {'action': action, 'angle_deg': angleDeg},
    );
    return PhotoAdjustOutcome.fromJson(json);
  }

  Future<VideoFrameOutcome> grabVideoFrame({
    required String uuid,
    required double timestampSec,
  }) async {
    final json = await _requestJson(
      'POST',
      '/api/photos/$uuid/grab-frame',
      body: {'timestamp_sec': timestampSec},
    );
    return VideoFrameOutcome.fromJson(json);
  }

  Future<void> downloadSelectedZip(List<String> uuids) async {
    final res = await sendHttpRequest(
      method: 'POST',
      url: '$baseUrl/api/export/zip',
      headers: const {'Content-Type': 'application/json'},
      body: jsonEncode({'uuids': uuids, 'limit': uuids.length.clamp(1, 200)}),
    );
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw ApiException('ZIP export failed (${res.statusCode})');
    }
  }

  Future<Map<String, dynamic>> _requestJson(
    String method,
    String path, {
    Map<String, dynamic>? body,
  }) async {
    final res = await sendHttpRequest(
      method: method,
      url: '$baseUrl$path',
      headers: body != null ? const {'Content-Type': 'application/json'} : null,
      body: body != null ? jsonEncode(body) : null,
    );

    Map<String, dynamic> decoded = const {};
    if (res.body.isNotEmpty) {
      final parsed = jsonDecode(res.body);
      if (parsed is Map<String, dynamic>) {
        decoded = parsed;
      }
    }

    if (res.statusCode < 200 || res.statusCode >= 300) {
      final detail = decoded['detail']?.toString() ?? 'Request failed (${res.statusCode})';
      throw ApiException(detail);
    }

    return decoded;
  }
}
