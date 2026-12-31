import 'dart:async';

import 'package:flutter/services.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../models/photo_models.dart';
import '../services/api_client.dart';
import '../services/file_download.dart';
import '../widgets/ai_settings_dialog.dart';
import '../widgets/album_suggestions_view.dart';
import '../widgets/analytics_goal_view.dart';
import '../widgets/background_jobs_dialog.dart';
import '../widgets/best_moments_view.dart';
import '../widgets/clusters_view.dart';
import '../widgets/command_palette_dialog.dart';
import '../widgets/delete_photos_dialog.dart';
import '../widgets/discover_backup_view.dart';
import '../widgets/easy_wins_view.dart';
import '../widgets/multi_compare_dialog.dart';
import '../widgets/people_faces_view.dart';
import '../widgets/photo_card.dart';
import '../widgets/photo_detail_dialog.dart';
import '../widgets/power_hub_view.dart';
import '../widgets/storage_rescue_view.dart';
import '../widgets/quick_clean_view.dart';
import '../widgets/shortcuts_dialog.dart';
import '../widgets/skeleton_grid.dart';
import '../widgets/slideshow_dialog.dart';
import '../widgets/stage_album_dialog.dart';
import '../widgets/status_crop_dialog.dart';
import '../widgets/studio_view.dart';
import '../widgets/thresholds_dialog.dart';
import '../widgets/trash_review_dialog.dart';
import '../widgets/upload_photos_view.dart';
import '../widgets/video_shrink_dialog.dart';
import '../widgets/world_map_view.dart';

class DashboardPage extends StatefulWidget {
  final ThemeMode themeMode;
  final VoidCallback onCycleTheme;
  final PhotosApiClient? apiClient;

  const DashboardPage({
    required this.themeMode,
    required this.onCycleTheme,
    this.apiClient,
    super.key,
  });

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  late final PhotosApiClient _api = widget.apiClient ?? const PhotosApiClient();
  final TextEditingController _searchController = TextEditingController();
  final TextEditingController _albumSearchController = TextEditingController();
  String _albumSearchQuery = '';

  LibrarySummary _summary = LibrarySummary.empty();
  List<AlbumSummary> _albums = const [];
  LibraryFacets _facets = const LibraryFacets();
  List<PhotoItem> _items = const [];
  int _totalFiltered = 0;

  String _activeSection = 'triage'; // triage | clusters | analytics
  String _bucket = 'candidates';
  String _qualityTier = 'all';
  String _mediaType = 'all';
  String _selectedAlbum = 'all';
  String _selectedPerson = 'all';
  String _selectedYear = 'all';
  String? _startDateFilter;
  String? _endDateFilter;
  bool _liveOnly = false;
  bool _nonCameraOnly = false;
  bool _favoritesOnly = false;
  bool _hasLocationOnly = false;
  bool _missingLocationOnly = false;
  bool _unAlbumedOnly = false;
  bool _noPeopleOnly = false;
  bool _noDateOnly = false;
  String _viewMode = 'grid'; // grid | compact | list
  bool _showInfoPanel = true;
  bool _showMoreFilters = false;
  int? _lastSelectedIndex;
  int _sessionReviewedCount = 0;
  int _sessionTrashBytes = 0;
  List<SmartAlbum> _smartAlbums = const [];
  MapClustersOutcome? _mapData;
  bool _mapLoading = false;
  EasyWinsOutcome? _easyWins;
  List<PersonBirthday> _birthdays = const [];
  bool _easyLoading = false;
  List<PhotoItem> _quickCleanQueue = const [];
  SpaceImpactOutcome? _spaceImpact;
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  bool _sidebarCollapsed = false;
  int _backendRunningJobs = 0;
  TripSummary? _activeTrip;
  bool _nlSearchActive = false;
  List<String> _nlInterpreted = const [];
  bool _askingVisually = false;
  String _triageFilter = 'all';
  String _sort = 'roi';
  String? _sortBeforeAlbum;
  String _searchQuery = '';
  ScanThresholds _thresholds = const ScanThresholds();
  AiConfig _aiConfig = const AiConfig();

  bool _selectMode = false;
  final Set<String> _selectedUuids = {};

  List<PhotoCluster> _clusters = const [];
  int _clustersRecoverableBytes = 0;
  bool _clustersLoading = false;
  bool _clustersBuilding = false;

  List<YearStats> _yearStats = const [];
  List<TripSummary> _trips = const [];
  AuditLogOutcome? _auditLog;
  GoalPlanOutcome? _goalPlan;
  VisualStats? _visualStats;
  VisualIndexJobStatus? _indexJob;
  List<SmartRecipe> _recipes = const [];
  StorageBreakdown? _storageBreakdown;
  List<CleanupRuleSuggestion> _cleanupRules = const [];
  List<ScreenshotCategoryStats> _screenshotCategories = const [];
  bool _analyticsLoading = false;

  BestPhotosOutcome? _bestPhotos;
  ThenNowPair? _thenNowPair;
  String _bestPersonQuery = '';
  bool _bestIncludeVideos = false;
  bool _bestLoading = false;

  OnThisDayOutcome? _onThisDay;
  List<PlaceSummary> _places = const [];
  StorageForecast? _forecast;
  VaultDocsOutcome? _vaultDocs;
  BackupPlanOutcome? _backupPlan;
  bool _discoverLoading = false;

  TogetherWithOutcome? _together;
  AlbumSuggestionsOutcome? _albumSuggestions;
  MemoryStoryOutcome? _memoryStory;
  CacheStats? _cacheStats;
  DeleteReadiness? _deleteReadiness;
  bool _studioLoading = false;

  PeopleGalleryOutcome? _peopleGallery;
  Map<String, dynamic>? _faceClusters;
  bool _discoveringFaces = false;
  bool _includeUnknownPeople = false;
  bool _peopleLoading = false;

  bool _loading = true;
  bool _loadingMore = false;
  int _fetchPhotosSeq = 0;
  static const int _pageSize = 120;
  bool _scanning = false;
  bool _analyzingBatch = false;
  bool _skipDeleteConfirm = false;
  String? _connectionError;
  Timer? _searchDebounce;
  Timer? _indexPollTimer;

  @override
  void initState() {
    super.initState();
    _loadInitial();
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _indexPollTimer?.cancel();
    _searchController.dispose();
    _albumSearchController.dispose();
    super.dispose();
  }

  Future<void> _loadInitial() async {
    setState(() {
      _loading = true;
      _connectionError = null;
    });
    try {
      final summary = await _api.getSummary();
      if (!mounted) return;
      _summary = summary;
      try {
        final prefs = await _api.getPreferences();
        _skipDeleteConfirm = prefs.skipDeleteConfirm;
        if (prefs.viewMode == 'grid' ||
            prefs.viewMode == 'compact' ||
            prefs.viewMode == 'list') {
          _viewMode = prefs.viewMode;
        }
        _sort = prefs.defaultSort;
        _showInfoPanel = prefs.showInfoPanel;
      } catch (_) {}
      try {
        _smartAlbums = await _api.listSmartAlbums();
      } catch (_) {}
      if (!mounted) return;
      if (summary.sourceMode != 'unscanned') {
        await Future.wait([_fetchAlbums(), _fetchFacets(), _fetchPhotos()]);
      } else {
        setState(() => _loading = false);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _connectionError = e.toString();
      });
    }
  }

  Future<void> _fetchAlbums() async {
    try {
      final albums = await _api.listAlbums();
      if (!mounted) return;
      setState(() => _albums = albums);
    } catch (_) {}
  }

  Future<void> _fetchFacets() async {
    try {
      final facets = await _api.getFacets();
      if (!mounted) return;
      setState(() => _facets = facets);
    } catch (_) {}
  }

  Future<void> _fetchPhotos({bool append = false}) async {
    final seq = ++_fetchPhotosSeq;
    final offset = append ? _items.length : 0;
    setState(() {
      if (append) {
        _loadingMore = true;
      } else {
        _loading = true;
      }
    });
    try {
      if (_nlSearchActive && _searchQuery.trim().isNotEmpty) {
        final nl = await _api.searchNaturalLanguage(_searchQuery.trim(), limit: _pageSize);
        if (!mounted || seq != _fetchPhotosSeq) return;
        setState(() {
          _items = nl.items;
          _totalFiltered = nl.total;
          _nlInterpreted = nl.interpretedFilters;
          _selectedUuids.removeWhere((u) => !_items.any((i) => i.uuid == u));
          _loading = false;
          _loadingMore = false;
          _connectionError = null;
        });
        return;
      }

      final page = await _api.listPhotos(
        bucket: _bucket,
        qualityTier: _qualityTier,
        mediaType: _mediaType,
        album: _selectedAlbum,
        person: _selectedPerson,
        year: _selectedYear,
        liveOnly: _liveOnly,
        nonCameraOnly: _nonCameraOnly,
        favoritesOnly: _favoritesOnly,
        hasLocationOnly: _hasLocationOnly,
        missingLocationOnly: _missingLocationOnly,
        unAlbumedOnly: _unAlbumedOnly,
        noPeopleOnly: _noPeopleOnly,
        noDateOnly: _noDateOnly,
        startDate: _startDateFilter ?? _activeTrip?.startDate,
        endDate: _endDateFilter ?? _activeTrip?.endDate,
        place: _activeTrip?.placeName,
        triageStatus: _triageFilter,
        search: _searchQuery,
        sort: _sort,
        offset: offset,
        limit: _pageSize,
      );
      if (!mounted || seq != _fetchPhotosSeq) return;
      setState(() {
        if (append) {
          final existing = _items.map((e) => e.uuid).toSet();
          final merged = [
            ..._items,
            ...page.items.where((e) => !existing.contains(e.uuid)),
          ];
          _items = merged;
        } else {
          _items = page.items;
        }
        _totalFiltered = page.total;
        _nlInterpreted = const [];
        _selectedUuids.removeWhere((u) => !_items.any((i) => i.uuid == u));
        _loading = false;
        _loadingMore = false;
        _connectionError = null;
      });
    } catch (e) {
      if (!mounted || seq != _fetchPhotosSeq) return;
      setState(() {
        _loading = false;
        _loadingMore = false;
        _connectionError = e.toString();
      });
    }
  }

  Future<void> _fetchClusters() async {
    setState(() => _clustersLoading = true);
    try {
      final res = await _api.getClusters();
      if (!mounted) return;
      setState(() {
        _clusters = res.clusters;
        _clustersRecoverableBytes = res.totalRecoverableBytes;
        _clustersLoading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _clustersLoading = false);
    }
  }

  Future<void> _buildClusters() async {
    if (_clustersBuilding) return;
    setState(() => _clustersBuilding = true);
    try {
      final res = await _api.buildClusters(album: _selectedAlbum);
      if (!mounted) return;
      setState(() {
        _clusters = res.clusters;
        _clustersRecoverableBytes = res.totalRecoverableBytes;
        _clustersBuilding = false;
      });
      showFToast(
        context: context,
        icon: const Icon(FLucideIcons.layers),
        title: Text('Found ${res.clusters.length} duplicate/burst cluster(s)'),
        description: Text('Recoverable: ${formatBytes(res.totalRecoverableBytes)}'),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _clustersBuilding = false);
      showFToast(
        context: context,
        variant: .destructive,
        title: const Text('Clustering failed'),
        description: Text(e.toString()),
      );
    }
  }

  Future<void> _trashClusterExtras(String clusterId) async {
    try {
      final updated = await _api.trashClusterExtras(clusterId);
      if (!mounted) return;
      setState(() => _summary = updated);
      await _fetchClusters();
      if (!mounted) return;
      showFToast(
        context: context,
        icon: const Icon(FLucideIcons.trash2),
        title: const Text('Marked cluster extras as Trash'),
      );
    } catch (e) {
      if (!mounted) return;
      showFToast(
        context: context,
        variant: .destructive,
        title: const Text('Failed to trash cluster extras'),
        description: Text(e.toString()),
      );
    }
  }

  Future<void> _aiPickCluster(String clusterId) async {
    try {
      final updated = await _api.aiPickCluster(clusterId, _aiConfig);
      if (!mounted) return;
      setState(() {
        _clusters = _clusters
            .map((c) => c.clusterId == clusterId ? updated : c)
            .toList();
      });
      showFToast(
        context: context,
        icon: const Icon(FLucideIcons.sparkles),
        title: const Text('AI Contact-Sheet Pick Updated'),
        description: updated.aiPickReason != null ? Text(updated.aiPickReason!) : null,
      );
    } catch (e) {
      if (!mounted) return;
      showFToast(
        context: context,
        variant: .destructive,
        title: const Text('AI Pick failed'),
        description: Text(e.toString()),
      );
    }
  }

  Future<void> _fetchAnalytics() async {
    setState(() => _analyticsLoading = true);
    try {
      final results = await Future.wait<Object?>([
        _api.getAnalytics(),
        _api.listTrips(),
        _api.getAuditLog(),
        _api.getVisualStats(),
        _api.getIndexJobStatus(),
        _api.listRecipes(),
        _api.getStorageBreakdown(),
        _api.getCleanupRulesDryRun(),
        _api.getScreenshotCategories(),
      ]);
      if (!mounted) return;
      final job = results[4]! as VisualIndexJobStatus;
      setState(() {
        _yearStats = results[0]! as List<YearStats>;
        _trips = results[1]! as List<TripSummary>;
        _auditLog = results[2]! as AuditLogOutcome;
        _visualStats = results[3]! as VisualStats;
        _indexJob = job;
        _recipes = results[5]! as List<SmartRecipe>;
        _storageBreakdown = results[6]! as StorageBreakdown;
        _cleanupRules = results[7]! as List<CleanupRuleSuggestion>;
        _screenshotCategories = results[8]! as List<ScreenshotCategoryStats>;
        _analyticsLoading = false;
      });
      if (job.running) _ensureIndexPolling();
    } catch (_) {
      if (mounted) setState(() => _analyticsLoading = false);
    }
  }

  void _ensureIndexPolling() {
    _indexPollTimer?.cancel();
    _indexPollTimer = Timer.periodic(const Duration(seconds: 2), (_) async {
      try {
        final status = await _api.getIndexJobStatus();
        if (!mounted) return;
        setState(() {
          _indexJob = status;
          if (status.visualStats != null) _visualStats = status.visualStats;
        });
        if (!status.running) {
          _indexPollTimer?.cancel();
          _indexPollTimer = null;
          showFToast(
            context: context,
            icon: const Icon(FLucideIcons.sparkles),
            title: const Text('Visual indexing complete'),
            description: Text(
              'Indexed ${status.indexed} photo(s)'
              '${status.errors > 0 ? ' (${status.errors} errors)' : ''}.',
            ),
          );
          _fetchPhotos();
        }
      } catch (_) {}
    });
  }

  Future<void> _startIndexJob(int limit) async {
    try {
      final status = await _api.startIndexJob(
        config: _aiConfig,
        limit: limit,
      );
      if (!mounted) return;
      setState(() {
        _indexJob = status;
        if (status.visualStats != null) _visualStats = status.visualStats;
      });
      if (status.running) {
        _ensureIndexPolling();
      }
      showFToast(
        context: context,
        icon: const Icon(FLucideIcons.sparkles),
        title: Text(
          limit == 0
              ? 'Started full visual indexing job'
              : 'Started visual indexing job (up to $limit photos)',
        ),
      );
    } catch (e) {
      if (!mounted) return;
      showFToast(
        context: context,
        variant: .destructive,
        title: const Text('Could not start visual indexer'),
        description: Text(e.toString()),
      );
    }
  }

  Future<void> _stopIndexJob() async {
    try {
      final status = await _api.stopIndexJob();
      if (!mounted) return;
      _indexPollTimer?.cancel();
      _indexPollTimer = null;
      setState(() => _indexJob = status);
      showFToast(
        context: context,
        icon: const Icon(FLucideIcons.square),
        title: const Text('Stopped visual indexing job'),
      );
    } catch (e) {
      if (!mounted) return;
      showFToast(
        context: context,
        variant: .destructive,
        title: const Text('Could not stop indexer'),
        description: Text(e.toString()),
      );
    }
  }

  void _runRecipeQuery(String query) {
    setState(() {
      _activeSection = 'triage';
      _nlSearchActive = true;
      _searchQuery = query;
      _searchController.text = query;
    });
    _fetchPhotos();
  }

  Future<void> _deleteRecipe(int recipeId) async {
    try {
      await _api.deleteRecipe(recipeId);
      if (!mounted) return;
      setState(() => _recipes = _recipes.where((r) => r.id != recipeId).toList());
      showFToast(
        context: context,
        icon: const Icon(FLucideIcons.trash2),
        title: const Text('Deleted recipe'),
      );
    } catch (e) {
      if (!mounted) return;
      showFToast(
        context: context,
        variant: .destructive,
        title: const Text('Could not delete recipe'),
        description: Text(e.toString()),
      );
    }
  }

  Future<void> _saveCurrentAsRecipe() async {
    final q = _searchQuery.trim();
    if (q.length < 2) return;
    final nameCtrl = TextEditingController(text: q.length > 36 ? q.substring(0, 36) : q);
    final descCtrl = TextEditingController();
    showFDialog<void>(
      context: context,
      builder: (ctx, _, _) => FDialog(
        constraints: const BoxConstraints(minWidth: 360, maxWidth: 460),
        builder: (context, _) => Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: .min,
            crossAxisAlignment: .stretch,
            spacing: 12,
            children: [
              Text('Save Smart Cleanup Recipe', style: context.theme.typography.display.sm.copyWith(fontWeight: .w600)),
              Text('Query: "$q"', style: context.theme.typography.body.xs.copyWith(color: context.theme.colors.mutedForeground)),
              FTextField(
                control: .managed(controller: nameCtrl),
                label: const Text('Recipe Name'),
                hint: 'e.g. Blurry Vacation Shots',
              ),
              FTextField(
                control: .managed(controller: descCtrl),
                label: const Text('Description (optional)'),
                hint: 'What this recipe finds',
              ),
              Row(
                mainAxisAlignment: .end,
                spacing: 8,
                children: [
                  FButton(
                    variant: .outline,
                    size: .sm,
                    mainAxisSize: .min,
                    onPress: () => Navigator.of(ctx).pop(),
                    child: const Text('Cancel'),
                  ),
                  FButton(
                    variant: .primary,
                    size: .sm,
                    mainAxisSize: .min,
                    onPress: () async {
                      final name = nameCtrl.text.trim();
                      if (name.length < 2) return;
                      Navigator.of(ctx).pop();
                      try {
                        final created = await _api.createRecipe(
                          name: name,
                          query: q,
                          description: descCtrl.text.trim(),
                        );
                        if (!mounted) return;
                        setState(() => _recipes = [..._recipes, created]);
                        showFToast(
                          context: this.context,
                          icon: const Icon(FLucideIcons.check),
                          title: Text('Saved recipe "${created.name}"'),
                        );
                      } catch (e) {
                        if (!mounted) return;
                        showFToast(
                          context: this.context,
                          variant: .destructive,
                          title: const Text('Could not save recipe'),
                          description: Text(e.toString()),
                        );
                      }
                    },
                    child: const Text('Save Recipe'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _exportAuditCsv() async {
    final url = _api.auditLogExportUrl();
    await Clipboard.setData(ClipboardData(text: url));
    if (!mounted) return;
    showFToast(
      context: context,
      icon: const Icon(FLucideIcons.download),
      title: const Text('Audit CSV URL copied to clipboard'),
      description: Text(url),
    );
  }

  Future<void> _generateGoalPlan(
    double targetGb,
    bool videos,
    bool blurry,
    bool screenshots,
    bool downloadedJunk,
    bool bursts,
  ) async {
    try {
      final plan = await _api.buildGoalPlan(
        targetGb: targetGb,
        includeLargeVideos: videos,
        includeBlurry: blurry,
        includeScreenshots: screenshots,
        includeDownloadedJunk: downloadedJunk,
        includeBursts: bursts,
      );
      if (!mounted) return;
      setState(() => _goalPlan = plan);
    } catch (e) {
      if (!mounted) return;
      showFToast(
        context: context,
        variant: .destructive,
        title: const Text('Could not build goal plan'),
        description: Text(e.toString()),
      );
    }
  }

  Future<void> _runScan(String mode) async {
    if (_scanning) return;
    setState(() => _scanning = true);
    try {
      final outcome = await _api.scanLibrary(mode: mode, thresholds: _thresholds);
      if (!mounted) return;
      _summary = outcome.summary;
      _clusters = const [];
      _goalPlan = null;
      await Future.wait([_fetchAlbums(), _fetchFacets(), _fetchPhotos()]);
      if (!mounted) return;
      showFToast(
        context: context,
        icon: Icon(
          outcome.warning != null ? FLucideIcons.circleAlert : FLucideIcons.check,
        ),
        title: Text(
          outcome.summary.sourceMode == 'photos'
              ? 'Scanned Apple Photos (${outcome.summary.totalItems} items)'
              : 'Loaded Demo Library (${outcome.summary.totalItems} items)',
        ),
        description: outcome.warning != null ? Text(outcome.warning!) : null,
      );
    } catch (e) {
      if (!mounted) return;
      showFToast(
        context: context,
        variant: .destructive,
        icon: const Icon(FLucideIcons.circleAlert),
        title: const Text('Scan failed'),
        description: Text(e.toString()),
      );
    } finally {
      if (mounted) setState(() => _scanning = false);
    }
  }

  Future<void> _setTriage(String uuid, String status) async {
    await _setBatchTriage([uuid], status);
  }

  Future<void> _setBatchTriage(List<String> uuids, String status) async {
    if (uuids.isEmpty) return;
    try {
      final updatedSummary = await _api.updateTriage(uuids: uuids, status: status);
      if (!mounted) return;
      final changed = uuids.toSet();
      setState(() {
        _summary = updatedSummary;
        _sessionReviewedCount += uuids.length;
        if (status == 'trash') {
          for (final it in _items) {
            if (changed.contains(it.uuid) && it.triageStatus != 'trash') {
              _sessionTrashBytes += it.sizeBytes;
            }
          }
        }
        _items = _items
            .map((item) => changed.contains(item.uuid) ? item.copyWith(triageStatus: status) : item)
            .toList();
      });
    } catch (e) {
      if (!mounted) return;
      showFToast(
        context: context,
        variant: .destructive,
        title: const Text('Failed to update triage'),
        description: Text(e.toString()),
      );
    }
  }

  Future<PhotoItem> _analyzeSingleItem(PhotoItem item) async {
    final res = await _api.analyzeWithAi(config: _aiConfig, uuids: [item.uuid], limit: 1);
    final updated = res.items.isNotEmpty ? res.items.first : item;
    if (mounted) {
      setState(() {
        _items = _items.map((i) => i.uuid == updated.uuid ? updated : i).toList();
      });
    }
    return updated;
  }

  Future<void> _analyzeBatch({List<String>? uuids}) async {
    if (_analyzingBatch) return;
    setState(() => _analyzingBatch = true);
    try {
      final targets = uuids ??
          _items.where((i) => i.mediaType == 'photo').take(12).map((e) => e.uuid).toList();
      if (targets.isEmpty) return;
      final res = await _api.analyzeWithAi(
        config: _aiConfig,
        uuids: targets,
        limit: targets.length.clamp(1, 50),
      );
      if (!mounted) return;
      final byUuid = {for (final i in res.items) i.uuid: i};
      setState(() {
        _items = _items.map((i) => byUuid[i.uuid] ?? i).toList();
        _analyzingBatch = false;
      });
      showFToast(
        context: context,
        icon: const Icon(FLucideIcons.sparkles),
        title: Text('Analyzed ${res.analyzedCount} item(s) (${res.provider})'),
        description: res.skippedPiiCount > 0
            ? Text('${res.skippedPiiCount} item(s) protected by PII gate.')
            : null,
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _analyzingBatch = false);
      showFToast(
        context: context,
        variant: .destructive,
        title: const Text('AI analysis failed'),
        description: Text(e.toString()),
      );
    }
  }

  Future<void> _undoLastTriage() async {
    try {
      final res = await _api.undoLastTriage();
      if (!mounted) return;
      setState(() => _summary = res.summary);
      await _fetchPhotos();
      if (!mounted) return;
      showFToast(
        context: context,
        icon: const Icon(FLucideIcons.rotateCcw),
        title: Text(
          res.undoneCount > 0
              ? 'Undid last triage (${res.undoneCount} item(s))'
              : 'Nothing to undo yet',
        ),
      );
    } catch (e) {
      if (!mounted) return;
      showFToast(
        context: context,
        variant: .destructive,
        title: const Text('Undo failed'),
        description: Text(e.toString()),
      );
    }
  }

  Future<void> _findDuplicateVideos() async {
    setState(() => _clustersBuilding = true);
    try {
      final res = await _api.getDuplicateVideos();
      if (!mounted) return;
      setState(() {
        _clusters = res.clusters;
        _clustersRecoverableBytes = res.totalRecoverableBytes;
        _clustersBuilding = false;
      });
      showFToast(
        context: context,
        icon: const Icon(FLucideIcons.video),
        title: Text('Found ${res.clusters.length} duplicate video cluster(s)'),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _clustersBuilding = false);
      showFToast(
        context: context,
        variant: .destructive,
        title: const Text('Duplicate video scan failed'),
        description: Text(e.toString()),
      );
    }
  }

  Future<void> _exportEventPack() async {
    final rawPerson = _bestPersonQuery.trim();
    final person = (rawPerson == '_UNKNOWN_') ? '' : rawPerson;
    try {
      final res = await _api.createEventPack(
        person: person,
        theme: person.isEmpty ? 'Highlights' : 'Birthday',
        limit: 12,
      );
      if (!mounted) return;
      showFToast(
        context: context,
        icon: const Icon(FLucideIcons.check),
        title: Text('Exported ${res.exportedCount} photo(s) + collage'),
        description: Text(res.outputDir),
      );
    } catch (e) {
      if (!mounted) return;
      showFToast(
        context: context,
        variant: .destructive,
        title: const Text('Event pack export failed'),
        description: Text(e.toString()),
      );
    }
  }

  void _openStatusCrop(PhotoItem item) {
    showFDialog<void>(
      context: context,
      builder: (ctx, _, _) => StatusCropDialog(
        item: item,
        statusCropUrlBuilder: _api.statusCropUrl,
      ),
    );
  }

  void _openBackgroundJobs() {
    showFDialog<void>(
      context: context,
      builder: (ctx, _, _) => BackgroundJobsDialog(
        api: _api,
        scanning: _scanning,
        clustering: _clustersBuilding,
        analyzingBatch: _analyzingBatch,
        onStartIndexAll: () => _startIndexJob(50000),
        onOpenStorageRescue: () => _switchSection('storage_rescue'),
        onStopIndexer: _stopIndexJob,
        onRunningCountChanged: (count) {
          if (mounted && _backendRunningJobs != count) {
            setState(() => _backendRunningJobs = count);
          }
        },
      ),
    );
  }

  void _openCommandPalette() {
    const outfitColors = <(String, Color)>[
      ('Orange', Color(0xFFF97316)),
      ('Red', Color(0xFFEF4444)),
      ('Yellow', Color(0xFFEAB308)),
      ('Green', Color(0xFF22C55E)),
      ('Blue', Color(0xFF3B82F6)),
      ('Pink', Color(0xFFEC4899)),
      ('Purple', Color(0xFFA855F7)),
      ('Black', Color(0xFF1F2937)),
      ('White', Color(0xFFF8FAFC)),
      ('Brown', Color(0xFF92400E)),
      ('Grey', Color(0xFF6B7280)),
    ];

    void runSmartSearch(String query) {
      final q = query.trim();
      if (q.isEmpty) return;
      _runRecipeQuery(q);
    }

    final actions = <CommandAction>[
      // Core views & workflows
      CommandAction(
        label: 'Easy Wins (Home)',
        subtitle: 'Health score, space savers & birthdays',
        icon: FLucideIcons.sparkles,
        keywords: 'home health score cleanup easy wins',
        onRun: () => _switchSection('home'),
      ),
      CommandAction(
        label: 'Quick Clean Deck',
        subtitle: 'Card-by-card fast Keep / Trash / Protect triage',
        icon: Icons.bolt,
        keywords: 'deck swipe triage fast clean',
        onRun: () => _switchSection('quick_clean'),
      ),
      CommandAction(
        label: 'Album Suggestions',
        subtitle: 'Review & create smart albums from un-albumed photos',
        icon: FLucideIcons.folderPlus,
        keywords: 'organize smart album proposal suggest',
        onRun: () => _switchSection('album_suggestions'),
      ),
      CommandAction(
        label: 'Library Triage',
        subtitle: 'Browse all photos & videos with smart filters',
        icon: FLucideIcons.image,
        keywords: 'all photos videos grid filter',
        onRun: () => _switchSection('triage'),
      ),
      CommandAction(
        label: 'People & Faces Gallery',
        subtitle: 'Name, rename, tag or hide people inside dev-osx-photos',
        icon: FLucideIcons.user,
        keywords: 'people faces name rename tag hide person',
        onRun: () => _switchSection('people'),
      ),
      CommandAction(
        label: 'Best Moments & Status Picks',
        subtitle: 'Find sharpest smiling photos for any person',
        icon: FLucideIcons.sparkles,
        keywords: 'birthday whatsapp status profile best photos',
        onRun: () => _switchSection('best'),
      ),
      CommandAction(
        label: 'Storage Rescue & Date Fix',
        subtitle: 'iCloud tier plan, batch shrink, Live -> Still, PNG -> HEIC, WhatsApp dates',
        icon: Icons.bolt,
        keywords: 'shrink compress video heic live still whatsapp timezone date rescue history',
        onRun: () => _switchSection('storage_rescue'),
      ),
      CommandAction(
        label: 'Upload to iCloud Photos',
        subtitle: 'Import local folders safely with duplicate check',
        icon: FLucideIcons.upload,
        keywords: 'import upload icloud folder duplicate',
        onRun: () => _switchSection('upload'),
      ),
      CommandAction(
        label: 'Duplicates & Bursts',
        subtitle: 'Cluster similar photos and duplicate videos',
        icon: FLucideIcons.layers,
        keywords: 'duplicate similar burst cluster video',
        onRun: () => _switchSection('clusters'),
      ),
      CommandAction(
        label: 'Timeline & Storage Rescue Goal',
        subtitle: 'Disk usage breakdown, rules, indexer & recipes',
        icon: FLucideIcons.hardDrive,
        keywords: 'analytics chart disk space goal rules',
        onRun: () => _switchSection('analytics'),
      ),
      CommandAction(
        label: 'Discover & Backup',
        subtitle: 'On This Day, places map, forecast & SSD backup',
        icon: FLucideIcons.compass,
        keywords: 'on this day map places vault backup',
        onRun: () => _switchSection('discover'),
      ),
      CommandAction(
        label: 'Studio & Tools',
        subtitle: 'Together view, memory stories & cache tools',
        icon: FLucideIcons.wandSparkles,
        keywords: 'studio story together cache',
        onRun: () => _switchSection('studio'),
      ),
      CommandAction(
        label: 'Power Hub (Phase 15)',
        subtitle: 'Year Wrapped, Receipts, Moods & Cloud Backup',
        icon: FLucideIcons.sparkles,
        keywords: 'wrapped receipts expenses mood cloud backup',
        onRun: () => _switchSection('power_hub'),
      ),
      CommandAction(
        label: 'Index All Photos (Visual & Outfit Colors)',
        subtitle: 'Tag blinks, expressions, lighting & shirt colors locally',
        icon: Icons.visibility_outlined,
        keywords: 'index all scan vision eye closed outfit shirt color',
        onRun: () => _startIndexJob(50000),
      ),
      CommandAction(
        label: 'AI / Local LM Studio Settings',
        subtitle: 'Configure LM Studio, Ollama, MLX or cloud vision models',
        icon: FLucideIcons.slidersHorizontal,
        keywords: 'ai model lmstudio lm studio ollama gemini openai settings',
        onRun: _openAiSettingsDialog,
      ),
      CommandAction(
        label: 'Background Processes & Jobs',
        subtitle: _backendRunningJobs > 0 || (_indexJob?.running ?? false)
            ? 'View live progress & stop running background tasks (Cmd + J)'
            : 'Monitor visual indexer, video shrinks, batch jobs & recent runs (Cmd + J)',
        icon: FLucideIcons.activity,
        keywords:
            'background process processes job jobs task tasks queue activity running progress status monitor indexer shrink batch',
        onRun: _openBackgroundJobs,
      ),
      CommandAction(
        label: 'Toggle Sidebar',
        subtitle: 'Collapse or expand the left navigation sidebar (Cmd + B)',
        icon: FLucideIcons.panelLeft,
        keywords: 'sidebar collapse expand hide show nav menu',
        onRun: _toggleSidebar,
      ),
      CommandAction(
        label: 'Undo Last Triage',
        subtitle: 'Restore previous status of last triaged item(s)',
        icon: FLucideIcons.rotateCcw,
        keywords: 'undo revert restore',
        onRun: _undoLastTriage,
      ),
      // Outfit & Shirt Color quick searches
      for (final (colorLabel, swatch) in outfitColors)
        CommandAction(
          label: 'Outfit Color: $colorLabel Shirt / T-Shirt',
          subtitle: _selectedPerson != 'all' && _selectedPerson != '_UNKNOWN_'
              ? 'Search "$_selectedPerson ${colorLabel.toLowerCase()} shirt"'
              : 'Search "${colorLabel.toLowerCase()} t shirt" across indexed photos',
          icon: FLucideIcons.shirt,
          keywords:
              'outfit shirt tshirt t-shirt tee kurta saree dress top jacket wearing cloth color ${colorLabel.toLowerCase()} ${colorLabel == 'Grey' ? 'gray' : ''}',
          swatch: swatch,
          onRun: () {
            final colorWord = colorLabel.toLowerCase();
            final q = _selectedPerson != 'all' && _selectedPerson != '_UNKNOWN_'
                ? '$_selectedPerson $colorWord shirt'
                : '$colorWord shirt';
            runSmartSearch(q);
          },
        ),
      // All named people (no 15-item cap)
      for (final p in _facets.persons.where((x) => x.name != '_UNKNOWN_'))
        CommandAction(
          label: 'Best Photos of ${p.name}',
          subtitle: p.aliases.isNotEmpty
              ? '${p.totalCount} photo(s) • Also: ${p.aliases.join(', ')}'
              : '${p.totalCount} photo(s) recognized • also try "${p.name} orange shirt"',
          icon: FLucideIcons.user,
          keywords: 'person face ${p.name} ${p.aliases.join(' ')} outfit shirt color birthday status',
          onRun: () {
            _switchSection('best');
            _fetchBestPhotos(p.name);
          },
        ),
      // All albums (no 12-item cap)
      for (final a in _albums)
        CommandAction(
          label: 'Album: ${a.name}',
          subtitle: '${a.totalCount} item(s) • ${formatBytes(a.totalBytes)} (serial order)',
          icon: FLucideIcons.folder,
          keywords: 'album folder ${a.name}',
          onRun: () => _selectFilter(album: a.name, bucket: 'all'),
        ),
      for (final r in _recipes)
        CommandAction(
          label: 'Recipe: ${r.name}',
          subtitle: r.query,
          icon: FLucideIcons.search,
          keywords: 'recipe filter ${r.query}',
          onRun: () => _runRecipeQuery(r.query),
        ),
    ];
    showFDialog<void>(
      context: context,
      builder: (ctx, _, _) => CommandPaletteDialog(
        actions: actions,
        onSearchQuery: runSmartSearch,
        searchLoader: (q) => _api.searchNaturalLanguage(q, limit: 8),
        thumbnailUrlBuilder: _api.thumbnailUrl,
        onOpenPhoto: (items, idx) => _openDetailForList(items, idx),
      ),
    );
  }

  Future<void> _openLibrarySwitcher() async {
    try {
      final libs = await _api.listLibraries();
      if (!mounted) return;
      showFDialog<void>(
        context: context,
        builder: (ctx, _, _) => FDialog(
          constraints: const BoxConstraints(minWidth: 380, maxWidth: 520),
          builder: (context, _) => Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: .min,
              crossAxisAlignment: .stretch,
              spacing: 12,
              children: [
                Text('Switch Apple Photos Library', style: context.theme.typography.display.sm.copyWith(fontWeight: .w700)),
                if (libs.isEmpty)
                  Text('No .photoslibrary bundles discovered in ~/Pictures/.', style: context.theme.typography.body.xs)
                else
                  for (final lib in libs)
                    FButton(
                      variant: lib['is_default'] == true ? .primary : .outline,
                      size: .sm,
                      onPress: () async {
                        Navigator.of(ctx).pop();
                        await _api.scanLibrary(mode: 'photos', libraryPath: lib['path']?.toString());
                        await _loadInitial();
                      },
                      child: Text('${lib['name']}${lib['is_default'] == true ? ' (Default)' : ''}'),
                    ),
                FButton(variant: .ghost, size: .sm, onPress: () => Navigator.of(ctx).pop(), child: const Text('Close')),
              ],
            ),
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      showFToast(
        context: context,
        variant: .destructive,
        title: const Text('Could not list libraries'),
        description: Text(e.toString()),
      );
    }
  }

  void _openShortcutsDialog() {
    showFDialog<void>(
      context: context,
      builder: (ctx, _, _) => const ShortcutsDialog(),
    );
  }

  void _downloadItem(PhotoItem item) {
    final url = _api.downloadMediaUrl(item.uuid);
    triggerBrowserDownload(url, filename: item.filename);
    showFToast(
      context: context,
      icon: const Icon(FLucideIcons.download),
      title: Text('Downloading ${item.filename}'),
      description: Text(
        item.mediaType == 'video'
            ? 'Fetching original video from local disk or iCloud.'
            : 'Saving full original photo.',
      ),
    );
  }

  void _openDetailForList(List<PhotoItem> items, int index) {
    if (items.isEmpty) return;
    final mutableItems = List<PhotoItem>.from(items);
    showFDialog<void>(
      context: context,
      builder: (context, _, _) => PhotoDetailDialog(
        items: mutableItems,
        initialIndex: index,
        isDemo: _summary.sourceMode == 'demo',
        aiConfig: _aiConfig,
        thumbnailUrlBuilder: _api.thumbnailUrl,
        fullImageUrlBuilder: _api.fullImageUrl,
        videoUrlBuilder: _api.videoUrl,
        videoProxyUrlBuilder: _api.videoProxyUrl,
        storyboardUrlBuilder: _api.storyboardUrl,
        statusCropUrlBuilder: _api.statusCropUrl,
        onSetTriage: _setTriage,
        onDeleteItem: _confirmDeleteSingle,
        onOpenInPhotos: _openInPhotos,
        onDownloadItem: _downloadItem,
        onAnalyzeItem: _analyzeSingleItem,
        onRescueVideo: (item, destDir, compress) =>
            _api.rescueVideo(uuid: item.uuid, destDir: destDir, compress1080p: compress),
        onLoadTwins: (uuid) => _api.getPhotoTwins(uuid),
        onExportLiveStill: _api.exportLiveStill,
        onAdjustPhoto: (uuid, action) => _api.adjustPhoto(uuid: uuid, action: action),
        framePreviewUrlBuilder: _api.videoFrameUrl,
        onGrabVideoFrame: (uuid, sec) => _api.grabVideoFrame(uuid: uuid, timestampSec: sec),
        initialShowInfo: _showInfoPanel,
        onToggleShowInfo: (val) {
          _showInfoPanel = val;
          _api.updatePreferences(showInfoPanel: val).catchError((_) => const AppPreferences());
        },
        onFilterAlbum: (album) => _selectFilter(album: album, bucket: 'all', mediaType: 'all'),
        onFilterPerson: (person) => _selectFilter(person: person, bucket: 'all'),
        knownPeople: _facets.persons
            .where((p) => p.name != '_UNKNOWN_')
            .map((p) => p.name)
            .toList(),
        onTagPerson: _tagPersonOnPhoto,
        onUntagPerson: _untagPersonOnPhoto,
        onSaveNote: (uuid, note) async {
          final saved = await _api.savePhotoNote(uuid: uuid, note: note);
          if (mounted) {
            setState(() {
              _items = _items.map((i) => i.uuid == uuid ? i.copyWith(userNote: saved) : i).toList();
            });
          }
          return saved;
        },
        onShareClean: (item) {
          final url = _api.cleanShareUrl(item.uuid);
          triggerBrowserDownload(url, filename: '${item.filename.split('.').first}_clean_share.jpg');
          showFToast(
            context: context,
            icon: const Icon(FLucideIcons.shieldCheck),
            title: Text('Downloading clean copy of ${item.filename}'),
            description: const Text('GPS and camera metadata stripped for safe sharing.'),
          );
        },
        onAskPhoto: (uuid, q) => _api.askOnePhoto(uuid: uuid, question: q),
        onRedactPhoto: (uuid) async {
          final res = await _api.redactPhoto(uuid);
          return res['message']?.toString() ?? 'Redacted copy saved.';
        },
        onQuarantinePhoto: (uuid) async {
          await _api.addToQuarantine([uuid], days: 14, reason: 'Moved from viewer');
        },
        onShrinkVideo: (item) {
          showFDialog<void>(
            context: context,
            builder: (ctx, _, _) => VideoShrinkDialog(
              item: item,
              api: _api,
              onCompleted: _fetchPhotos,
            ),
          );
        },
      ),
    );
  }

  Future<void> _openInPhotos(String uuid) async {
    try {
      final msg = await _api.openInPhotos(uuid);
      if (!mounted) return;
      showFToast(
        context: context,
        icon: const Icon(Icons.open_in_new),
        title: Text(msg),
      );
    } catch (e) {
      if (!mounted) return;
      showFToast(
        context: context,
        variant: .destructive,
        icon: const Icon(FLucideIcons.circleAlert),
        title: const Text('Could not open in Photos'),
        description: Text(e.toString()),
      );
    }
  }

  Future<void> _setSkipDeleteConfirm(bool value) async {
    setState(() => _skipDeleteConfirm = value);
    try {
      await _api.setSkipDeleteConfirm(value);
    } catch (_) {}
    if (!mounted) return;
    showFToast(
      context: context,
      icon: Icon(value ? FLucideIcons.zap : FLucideIcons.shieldCheck),
      title: Text(
        value
            ? 'Quick Delete enabled (skipping app confirmation)'
            : 'App delete confirmation re-enabled',
      ),
      description: value
          ? const Text('Items still move to Photos Recently Deleted. Click the pill to turn prompts back on.')
          : null,
    );
  }

  Future<bool> _confirmDeleteSingle(PhotoItem item) async {
    if (_skipDeleteConfirm) {
      try {
        await _executeDelete(uuids: [item.uuid]);
        return true;
      } catch (_) {
        return false;
      }
    }
    final result = await showFDialog<bool>(
      context: context,
      builder: (context, _, _) => DeletePhotosDialog(
        count: 1,
        totalBytes: item.sizeBytes,
        isDemo: _summary.sourceMode == 'demo',
        singleFilename: item.filename,
        initialSkipFuture: _skipDeleteConfirm,
        onConfirm: (skipFuture) async {
          if (skipFuture != _skipDeleteConfirm) {
            await _setSkipDeleteConfirm(skipFuture);
          }
          await _executeDelete(uuids: [item.uuid]);
        },
      ),
    );
    return result ?? false;
  }

  void _openBatchDeleteDialog({List<String>? explicitUuids}) {
    if (_skipDeleteConfirm) {
      _executeDelete(uuids: explicitUuids).catchError((_) {});
      return;
    }
    final targetCount = explicitUuids != null ? explicitUuids.length : _summary.stagedTrashCount;
    final targetBytes = explicitUuids != null
        ? _items.where((i) => explicitUuids.contains(i.uuid)).fold(0, (s, i) => s + i.sizeBytes)
        : _summary.stagedTrashBytes;

    showFDialog<bool>(
      context: context,
      builder: (context, _, _) => DeletePhotosDialog(
        count: targetCount,
        totalBytes: targetBytes,
        isDemo: _summary.sourceMode == 'demo',
        initialSkipFuture: _skipDeleteConfirm,
        onConfirm: (skipFuture) async {
          if (skipFuture != _skipDeleteConfirm) {
            await _setSkipDeleteConfirm(skipFuture);
          }
          await _executeDelete(uuids: explicitUuids);
        },
      ),
    );
  }

  Future<void> _executeDelete({List<String>? uuids}) async {
    try {
      final result = await _api.deletePhotos(uuids: uuids);
      if (!mounted) return;
      setState(() {
        _summary = result.summary;
        if (uuids != null) {
          final removed = uuids.toSet();
          _items = _items.where((i) => !removed.contains(i.uuid)).toList();
          _selectedUuids.removeAll(removed);
          _totalFiltered = (_totalFiltered - removed.length).clamp(0, _totalFiltered);
        } else {
          _items = _items.where((i) => i.triageStatus != 'trash').toList();
        }
      });
      if (uuids == null) {
        await _fetchPhotos();
      }
      if (!mounted) return;
      showFToast(
        context: context,
        icon: const Icon(FLucideIcons.trash2),
        title: Text('Deleted ${result.deletedCount} item(s) (${formatBytes(result.estimatedBytes)})'),
        description: Text(result.message),
      );
    } catch (e) {
      if (!mounted) return;
      showFToast(
        context: context,
        variant: .destructive,
        icon: const Icon(FLucideIcons.circleAlert),
        title: const Text('Delete failed'),
        description: Text(e.toString()),
      );
      rethrow;
    }
  }

  void _openStageDialog() {
    showFDialog<void>(
      context: context,
      builder: (context, _, _) => StageAlbumDialog(
        trashCount: _summary.stagedTrashCount,
        trashBytes: _summary.stagedTrashBytes,
        isDemo: _summary.sourceMode == 'demo',
        onConfirm: (albumName) async {
          final result = await _api.stageToAlbum(albumName: albumName);
          if (!mounted) return;
          showFToast(
            context: this.context,
            icon: const Icon(FLucideIcons.folderPlus),
            title: Text('Staged ${result.stagedCount} item(s) to "${result.albumName}"'),
            description: Text(result.message),
          );
        },
      ),
    );
  }

  void _openThresholdsDialog() {
    showFDialog<void>(
      context: context,
      builder: (context, _, _) => ThresholdsDialog(
        initial: _thresholds,
        onApplyAndRescan: (updated) async {
          _thresholds = updated;
          final mode = _summary.sourceMode == 'unscanned' ? 'auto' : _summary.sourceMode;
          await _runScan(mode);
        },
      ),
    );
  }

  void _openAiSettingsDialog() {
    showFDialog<void>(
      context: context,
      builder: (context, _, _) => AiSettingsDialog(
        initial: _aiConfig,
        apiClient: _api,
        onSave: (updated) {
          setState(() => _aiConfig = updated);
          showFToast(
            context: context,
            icon: const Icon(FLucideIcons.sparkles),
            title: Text('AI provider set to ${updated.provider}'),
          );
        },
      ),
    );
  }

  void _switchSection(String section) {
    setState(() => _activeSection = section);
    if (section == 'clusters' && _clusters.isEmpty && _summary.sourceMode != 'unscanned') {
      _fetchClusters();
    } else if (section == 'analytics' && _summary.sourceMode != 'unscanned') {
      _fetchAnalytics();
    } else if (section == 'best' && _summary.sourceMode != 'unscanned') {
      _fetchBestPhotos(_bestPersonQuery);
    } else if (section == 'discover' && _summary.sourceMode != 'unscanned') {
      _fetchDiscoverData();
    } else if (section == 'studio' && _summary.sourceMode != 'unscanned') {
      _fetchStudioData();
    } else if (section == 'people' && _summary.sourceMode != 'unscanned') {
      _fetchPeopleGallery();
    } else if (section == 'map' && _summary.sourceMode != 'unscanned') {
      _fetchMapData();
    } else if (section == 'easy' && _summary.sourceMode != 'unscanned') {
      _fetchEasyWins();
    } else if (section == 'quick_clean' && _summary.sourceMode != 'unscanned') {
      _fetchQuickCleanQueue();
    } else if (section == 'suggestions' && _summary.sourceMode != 'unscanned') {
      _fetchAlbumSuggestions();
    }
  }

  Future<void> _fetchAlbumSuggestions() async {
    setState(() => _studioLoading = true);
    try {
      final res = await _api.getAlbumSuggestions();
      if (!mounted) return;
      setState(() {
        _albumSuggestions = res;
        _studioLoading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _studioLoading = false);
    }
  }

  Future<void> _fetchEasyWins() async {
    setState(() => _easyLoading = true);
    try {
      final results = await Future.wait([
        _api.getEasyWins(),
        _api.getUpcomingBirthdays(),
      ]);
      if (!mounted) return;
      setState(() {
        _easyWins = results[0] as EasyWinsOutcome;
        _birthdays = results[1] as List<PersonBirthday>;
        _easyLoading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _easyLoading = false);
    }
  }

  Future<void> _fetchQuickCleanQueue() async {
    try {
      final page = await _api.listPhotos(
        bucket: 'candidates',
        triageStatus: 'pending',
        sort: 'roi',
        limit: 60,
      );
      if (!mounted) return;
      setState(() => _quickCleanQueue = page.items);
    } catch (_) {}
  }

  Future<void> _openTrashReviewDialog() async {
    try {
      final review = await _api.getTrashReview();
      if (!mounted) return;
      showFDialog<void>(
        context: context,
        builder: (ctx, _, _) => TrashReviewDialog(
          review: review,
          thumbnailUrlBuilder: _api.thumbnailUrl,
          onRestoreItem: (uuid) async {
            await _setTriage(uuid, 'pending');
            if (ctx.mounted) Navigator.of(ctx).pop();
            if (mounted) _openTrashReviewDialog();
          },
          onConfirmDeleteAll: () => _openBatchDeleteDialog(),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      showFToast(
        context: context,
        variant: .destructive,
        title: const Text('Could not load Trash Review'),
        description: Text(e.toString()),
      );
    }
  }

  Future<void> _fetchMapData() async {
    setState(() => _mapLoading = true);
    try {
      final res = await _api.getMapClusters(limit: 120);
      if (!mounted) return;
      setState(() {
        _mapData = res;
        _mapLoading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _mapLoading = false);
    }
  }

  Future<void> _refreshSpaceImpact() async {
    final selected = _selectedUuids.toList();
    if (selected.isEmpty) {
      if (_spaceImpact != null) setState(() => _spaceImpact = null);
      return;
    }
    try {
      final impact = await _api.getDeleteImpact(uuids: selected);
      if (!mounted) return;
      setState(() => _spaceImpact = impact);
    } catch (_) {}
  }

  void _toggleSelectionAt(int idx) {
    final item = _items[idx];
    final pressed = HardwareKeyboard.instance;
    final isShift = pressed.isShiftPressed;
    setState(() {
      if (isShift && _lastSelectedIndex != null) {
        final lo = _lastSelectedIndex! < idx ? _lastSelectedIndex! : idx;
        final hi = _lastSelectedIndex! > idx ? _lastSelectedIndex! : idx;
        for (int i = lo; i <= hi; i++) {
          _selectedUuids.add(_items[i].uuid);
        }
      } else if (_selectedUuids.contains(item.uuid)) {
        _selectedUuids.remove(item.uuid);
      } else {
        _selectedUuids.add(item.uuid);
      }
      _lastSelectedIndex = idx;
    });
    _refreshSpaceImpact();
  }

  Map<String, dynamic> _currentFiltersMap() => {
    'bucket': _bucket,
    'quality_tier': _qualityTier,
    'media_type': _mediaType,
    'album': _selectedAlbum,
    'person': _selectedPerson,
    'year': _selectedYear,
    'live_only': _liveOnly,
    'non_camera_only': _nonCameraOnly,
    'favorites_only': _favoritesOnly,
    'has_location_only': _hasLocationOnly,
    'missing_location_only': _missingLocationOnly,
    'un_albumed_only': _unAlbumedOnly,
    'no_people_only': _noPeopleOnly,
    'no_date_only': _noDateOnly,
    'triage_status': _triageFilter,
    'sort': _sort,
    if (_startDateFilter != null) 'start_date': _startDateFilter,
    if (_endDateFilter != null) 'end_date': _endDateFilter,
    if (_searchQuery.trim().isNotEmpty) 'search': _searchQuery.trim(),
  };

  void _applySmartAlbum(SmartAlbum alb) {
    final f = alb.filters;
    _searchController.text = (f['search'] as String?) ?? '';
    setState(() {
      _activeSection = 'triage';
      _bucket = (f['bucket'] as String?) ?? 'all';
      _qualityTier = (f['quality_tier'] as String?) ?? 'all';
      _mediaType = (f['media_type'] as String?) ?? 'all';
      _selectedAlbum = (f['album'] as String?) ?? 'all';
      _selectedPerson = (f['person'] as String?) ?? 'all';
      _selectedYear = (f['year'] as String?) ?? 'all';
      _liveOnly = f['live_only'] as bool? ?? false;
      _nonCameraOnly = f['non_camera_only'] as bool? ?? false;
      _favoritesOnly = f['favorites_only'] as bool? ?? false;
      _hasLocationOnly = f['has_location_only'] as bool? ?? false;
      _missingLocationOnly = f['missing_location_only'] as bool? ?? false;
      _unAlbumedOnly = f['un_albumed_only'] as bool? ?? false;
      _noPeopleOnly = f['no_people_only'] as bool? ?? false;
      _noDateOnly = f['no_date_only'] as bool? ?? false;
      _triageFilter = (f['triage_status'] as String?) ?? 'all';
      _sort = (f['sort'] as String?) ?? 'roi';
      _startDateFilter = f['start_date'] as String?;
      _endDateFilter = f['end_date'] as String?;
      _searchQuery = (f['search'] as String?) ?? '';
      _nlSearchActive = false;
      _nlInterpreted = const [];
    });
    _fetchPhotos();
  }

  Future<void> _saveCurrentAsSmartAlbum() async {
    final ctrl = TextEditingController();
    showFDialog<void>(
      context: context,
      builder: (ctx, _, _) => FDialog(
        constraints: const BoxConstraints(minWidth: 360, maxWidth: 460),
        builder: (context, _) => Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: .min,
            crossAxisAlignment: .stretch,
            spacing: 12,
            children: [
              Text('Save as Smart Album', style: context.theme.typography.display.sm.copyWith(fontWeight: .w600)),
              FTextField(
                control: .managed(controller: ctrl),
                label: const Text('Smart Album Name'),
                hint: 'e.g. Heavy Videos > 100 MB',
              ),
              Row(
                mainAxisAlignment: .end,
                spacing: 8,
                children: [
                  FButton(
                    variant: .outline,
                    size: .sm,
                    mainAxisSize: .min,
                    onPress: () => Navigator.of(ctx).pop(),
                    child: const Text('Cancel'),
                  ),
                  FButton(
                    variant: .primary,
                    size: .sm,
                    mainAxisSize: .min,
                    onPress: () async {
                      final name = ctrl.text.trim();
                      if (name.isEmpty) return;
                      Navigator.of(ctx).pop();
                      try {
                        final created = await _api.createSmartAlbum(
                          name: name,
                          filters: _currentFiltersMap(),
                        );
                        if (!mounted) return;
                        setState(() => _smartAlbums = [created, ..._smartAlbums]);
                        showFToast(
                          context: this.context,
                          icon: const Icon(FLucideIcons.bookmarkPlus),
                          title: Text('Pinned Smart Album "${created.name}"'),
                        );
                      } catch (e) {
                        if (!mounted) return;
                        showFToast(
                          context: this.context,
                          variant: .destructive,
                          title: const Text('Could not save Smart Album'),
                          description: Text(e.toString()),
                        );
                      }
                    },
                    child: const Text('Pin Smart Album'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _openMultiCompare() {
    final selected = _items.where((i) => _selectedUuids.contains(i.uuid)).take(4).toList();
    if (selected.length < 2) {
      showFToast(
        context: context,
        icon: const Icon(FLucideIcons.info),
        title: const Text('Select 2 to 4 items to compare side by side'),
      );
      return;
    }
    showFDialog<void>(
      context: context,
      builder: (ctx, _, _) => MultiCompareDialog(
        items: selected,
        fullImageUrlBuilder: _api.fullImageUrl,
        thumbnailUrlBuilder: _api.thumbnailUrl,
        onSetTriage: _setTriage,
      ),
    );
  }

  void _openSlideshow() {
    if (_items.isEmpty) return;
    showFDialog<void>(
      context: context,
      builder: (ctx, _, _) => SlideshowDialog(
        items: _items,
        title: _selectedAlbum != 'all' ? _selectedAlbum : bucketTitle(_bucket),
        fullImageUrlBuilder: _api.fullImageUrl,
        thumbnailUrlBuilder: _api.thumbnailUrl,
      ),
    );
  }

  Future<void> _fetchPeopleGallery({bool? includeUnknown}) async {
    final showUnknown = includeUnknown ?? _includeUnknownPeople;
    setState(() {
      _includeUnknownPeople = showUnknown;
      _peopleLoading = true;
    });
    try {
      final results = await Future.wait<Object?>([
        _api.getPeopleGallery(includeUnknown: showUnknown),
        _api.getFaceClusters(includeNamed: false, includeSkipped: false, limit: 80),
      ]);
      if (!mounted) return;
      setState(() {
        _peopleGallery = results[0] as PeopleGalleryOutcome;
        _faceClusters = results[1] as Map<String, dynamic>;
        _peopleLoading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _peopleLoading = false);
    }
  }

  Future<void> _discoverFaceClusters() async {
    setState(() => _discoveringFaces = true);
    try {
      final res = await _api.discoverFaceClusters();
      if (!mounted) return;
      setState(() {
        _faceClusters = res;
        _discoveringFaces = false;
      });
      final unnamed = (res['unnamed_count'] as num?)?.toInt() ?? 0;
      final total = (res['discovered_clusters'] as num?)?.toInt() ?? 0;
      showFToast(
        context: context,
        icon: const Icon(FLucideIcons.check),
        title: Text('Discovered $total face cluster(s)'),
        description: Text('$unnamed unnamed person(s) ready to name with cropped face bubbles.'),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _discoveringFaces = false);
      showFToast(
        context: context,
        variant: .destructive,
        title: const Text('Could not discover faces'),
        description: Text(e.toString()),
      );
    }
  }

  Future<void> _nameFaceCluster(String clusterId, String name) async {
    try {
      final res = await _api.nameFaceCluster(clusterId: clusterId, name: name);
      if (!mounted) return;
      await Future.wait([_fetchPeopleGallery(), _fetchFacets(), _fetchPhotos()]);
      if (!mounted) return;
      showFToast(
        context: context,
        icon: const Icon(FLucideIcons.check),
        title: Text(res['message']?.toString() ?? 'Named "$name"!'),
      );
    } catch (e) {
      if (!mounted) return;
      showFToast(
        context: context,
        variant: .destructive,
        title: const Text('Could not name face'),
        description: Text(e.toString()),
      );
    }
  }

  Future<void> _skipFaceCluster(String clusterId) async {
    try {
      await _api.skipFaceCluster(clusterId: clusterId, skipped: true);
      if (!mounted) return;
      final next = await _api.getFaceClusters(includeNamed: false, includeSkipped: false, limit: 80);
      if (!mounted) return;
      setState(() => _faceClusters = next);
    } catch (_) {}
  }

  Future<void> _setPersonIosSynced(String name, bool iosSynced) async {
    try {
      await _api.setPersonIosSynced(name, iosSynced);
      if (!mounted) return;
      await _fetchPeopleGallery();
    } catch (e) {
      if (!mounted) return;
      showFToast(
        context: context,
        variant: .destructive,
        title: const Text('Could not update iOS checklist'),
        description: Text(e.toString()),
      );
    }
  }

  Future<void> _setPersonAliases(String name, String aliases) async {
    try {
      await _api.setPersonAlias(name, aliases);
      if (!mounted) return;
      await Future.wait([_fetchPeopleGallery(), _fetchFacets()]);
      if (!mounted) return;
      showFToast(
        context: context,
        icon: const Icon(FLucideIcons.check),
        title: Text(
          aliases.trim().isEmpty
              ? 'Cleared nicknames for "$name"'
              : 'Saved nicknames for "$name"',
        ),
        description: aliases.trim().isEmpty ? null : Text('Also searchable as: $aliases'),
      );
    } catch (e) {
      if (!mounted) return;
      showFToast(
        context: context,
        variant: .destructive,
        title: const Text('Could not save nicknames'),
        description: Text(e.toString()),
      );
    }
  }

  Future<void> _renamePerson(String oldName, String newName) async {
    try {
      final count = await _api.renamePerson(oldName: oldName, newName: newName);
      if (!mounted) return;
      await Future.wait([_fetchPeopleGallery(), _fetchFacets(), _fetchPhotos()]);
      if (!mounted) return;
      showFToast(
        context: context,
        icon: const Icon(FLucideIcons.check),
        title: Text('Renamed "$oldName" → "$newName"'),
        description: Text('Updated $count item(s) across gallery, sidebar, Best Moments & search.'),
      );
    } catch (e) {
      if (!mounted) return;
      showFToast(
        context: context,
        variant: .destructive,
        title: const Text('Could not rename person'),
        description: Text(e.toString()),
      );
    }
  }

  Future<List<String>> _tagPersonOnPhoto(
    String uuid,
    String name,
    bool replaceUnknown,
  ) async {
    final updated = await _api.tagPersonOnPhoto(
      uuid: uuid,
      name: name,
      replaceUnknown: replaceUnknown,
    );
    if (mounted) {
      setState(() {
        _items = _items
            .map((i) => i.uuid == uuid ? i.copyWith(persons: updated) : i)
            .toList();
      });
      Future.wait([_fetchFacets(), _fetchPeopleGallery()]);
    }
    return updated;
  }

  Future<List<String>> _untagPersonOnPhoto(String uuid, String name) async {
    final updated = await _api.untagPersonOnPhoto(uuid: uuid, name: name);
    if (mounted) {
      setState(() {
        _items = _items
            .map((i) => i.uuid == uuid ? i.copyWith(persons: updated) : i)
            .toList();
      });
      Future.wait([_fetchFacets(), _fetchPeopleGallery()]);
    }
    return updated;
  }

  void _openBatchTagPersonDialog(List<String> uuids) {
    final ctrl = TextEditingController();
    var replaceUnknown = true;
    final known = _facets.persons
        .where((p) => p.name != '_UNKNOWN_')
        .map((p) => p.name)
        .toList();
    showFDialog<void>(
      context: context,
      builder: (ctx, _, _) => StatefulBuilder(
        builder: (ctx, setModalState) => FDialog(
          constraints: const BoxConstraints(minWidth: 360, maxWidth: 480),
          builder: (dCtx, _) => Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: .min,
              crossAxisAlignment: .stretch,
              spacing: 12,
              children: [
                Text(
                  'Name Person (${uuids.length} selected)',
                  style: dCtx.theme.typography.display.sm.copyWith(fontWeight: .w700),
                ),
                Text(
                  'Adds this name to all selected photos/videos inside dev-osx-photos and persists across re-scans (Photos.sqlite stays read-only).',
                  style: dCtx.theme.typography.body.xs.copyWith(color: dCtx.theme.colors.mutedForeground),
                ),
                FTextField(
                  control: .managed(controller: ctrl),
                  hint: 'e.g. Anjali, Mom, Kartik',
                ),
                if (known.isNotEmpty)
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final p in known.take(10))
                        FButton(
                          variant: .outline,
                          size: .xs,
                          mainAxisSize: .min,
                          onPress: () => setModalState(() => ctrl.text = p),
                          child: Text(p),
                        ),
                    ],
                  ),
                FCheckbox(
                  label: const Text('Replace "Unnamed Face" (_UNKNOWN_) tags'),
                  value: replaceUnknown,
                  onChange: (val) => setModalState(() => replaceUnknown = val),
                ),
                Row(
                  mainAxisAlignment: .end,
                  spacing: 8,
                  children: [
                    FButton(
                      variant: .outline,
                      size: .sm,
                      mainAxisSize: .min,
                      onPress: () => Navigator.of(ctx).pop(),
                      child: const Text('Cancel'),
                    ),
                    FButton(
                      variant: .primary,
                      size: .sm,
                      mainAxisSize: .min,
                      onPress: () async {
                        final name = ctrl.text.trim();
                        if (name.isEmpty || name == '_UNKNOWN_') return;
                        Navigator.of(ctx).pop();
                        try {
                          final count = await _api.tagPersonBatch(
                            uuids: uuids,
                            name: name,
                            replaceUnknown: replaceUnknown,
                          );
                          if (!mounted) return;
                          await Future.wait([_fetchPhotos(), _fetchFacets(), _fetchPeopleGallery()]);
                          if (!mounted) return;
                          showFToast(
                            context: context,
                            icon: const Icon(FLucideIcons.check),
                            title: Text('Named "$name" on $count item(s)'),
                          );
                        } catch (e) {
                          if (!mounted) return;
                          showFToast(
                            context: context,
                            variant: .destructive,
                            title: const Text('Could not tag person'),
                            description: Text(e.toString()),
                          );
                        }
                      },
                      child: const Text('Save Name'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _setPersonVisibility(String name, String visibility) async {
    try {
      await _api.setPersonVisibility(name, visibility);
      if (!mounted) return;
      await _fetchPeopleGallery();
      if (!mounted) return;
      final label = switch (visibility) {
        'hidden' => 'Hidden "$name" in dev-osx-photos',
        'hidden_permanent' => 'Permanently hid "$name" in dev-osx-photos',
        _ => 'Restored "$name"',
      };
      showFToast(
        context: context,
        icon: Icon(visibility == 'visible' ? FLucideIcons.eye : FLucideIcons.eyeOff),
        title: Text(label),
        description: visibility == 'visible'
            ? null
            : const Text('Tip: click Open on any card to mirror "Feature Less" in Photos.app for iOS.'),
      );
    } catch (e) {
      if (!mounted) return;
      showFToast(
        context: context,
        variant: .destructive,
        title: const Text('Could not update visibility'),
        description: Text(e.toString()),
      );
    }
  }

  Future<void> _fetchStudioData() async {
    setState(() => _studioLoading = true);
    try {
      final results = await Future.wait<Object?>([
        _api.getAlbumSuggestions(),
        _api.getCacheStats(),
        _api.getDeleteReadiness(),
      ]);
      if (!mounted) return;
      setState(() {
        _albumSuggestions = results[0]! as AlbumSuggestionsOutcome;
        _cacheStats = results[1]! as CacheStats;
        _deleteReadiness = results[2]! as DeleteReadiness;
        _studioLoading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _studioLoading = false);
    }
  }

  Future<void> _loadTogether(List<String> persons) async {
    try {
      final res = await _api.getTogetherPhotos(persons);
      if (!mounted) return;
      setState(() => _together = res);
    } catch (e) {
      if (!mounted) return;
      showFToast(
        context: context,
        variant: .destructive,
        title: const Text('Could not load shared memories'),
        description: Text(e.toString()),
      );
    }
  }

  Future<void> _generateStory(String person, String title) async {
    try {
      final res = await _api.createMemoryStory(person: person, title: title);
      if (!mounted) return;
      setState(() => _memoryStory = res);
    } catch (e) {
      if (!mounted) return;
      showFToast(
        context: context,
        variant: .destructive,
        title: const Text('Story generation failed'),
        description: Text(e.toString()),
      );
    }
  }

  Future<void> _clearCacheBuckets(List<String> buckets) async {
    try {
      final res = await _api.clearCache(buckets);
      if (!mounted) return;
      setState(() => _cacheStats = res.stats);
      showFToast(
        context: context,
        icon: const Icon(FLucideIcons.check),
        title: Text('Cleared ${res.clearedFiles} cache file(s) (${formatBytes(res.reclaimedBytes)})'),
      );
    } catch (e) {
      if (!mounted) return;
      showFToast(
        context: context,
        variant: .destructive,
        title: const Text('Cache clear failed'),
        description: Text(e.toString()),
      );
    }
  }

  Future<void> _fetchDiscoverData() async {
    setState(() => _discoverLoading = true);
    try {
      final results = await Future.wait<Object?>([
        _api.getOnThisDay(),
        _api.getPlacesSummary(),
        _api.getStorageForecast(),
        _api.getVaultDocs(),
      ]);
      if (!mounted) return;
      setState(() {
        _onThisDay = results[0]! as OnThisDayOutcome;
        _places = results[1]! as List<PlaceSummary>;
        _forecast = results[2]! as StorageForecast;
        _vaultDocs = results[3]! as VaultDocsOutcome;
        _discoverLoading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _discoverLoading = false);
    }
  }

  Future<void> _checkBackupPlan(String destDir) async {
    try {
      final plan = await _api.getBackupPlan(destDir);
      if (!mounted) return;
      setState(() => _backupPlan = plan);
    } catch (e) {
      if (!mounted) return;
      showFToast(
        context: context,
        variant: .destructive,
        title: const Text('Backup plan failed'),
        description: Text(e.toString()),
      );
    }
  }

  Future<void> _runIncrementalBackup(String destDir) async {
    try {
      final res = await _api.runIncrementalBackup(destDir);
      if (!mounted) return;
      showFToast(
        context: context,
        icon: const Icon(FLucideIcons.hardDrive),
        title: Text('Backed up ${res.backedUpCount} item(s)'),
        description: Text(res.message),
      );
      await _checkBackupPlan(destDir);
    } catch (e) {
      if (!mounted) return;
      showFToast(
        context: context,
        variant: .destructive,
        title: const Text('Backup failed'),
        description: Text(e.toString()),
      );
    }
  }

  Future<void> _backupVaultDocs(String destDir) async {
    try {
      final res = await _api.backupVaultDocs(destDir);
      if (!mounted) return;
      showFToast(
        context: context,
        icon: const Icon(FLucideIcons.shieldCheck),
        title: Text('Vault backup complete (${res.backedUpCount} doc(s))'),
        description: Text(res.message),
      );
    } catch (e) {
      if (!mounted) return;
      showFToast(
        context: context,
        variant: .destructive,
        title: const Text('Vault backup failed'),
        description: Text(e.toString()),
      );
    }
  }

  Future<void> _fetchBestPhotos(String person, {bool? includeVideos}) async {
    final useVideos = includeVideos ?? _bestIncludeVideos;
    setState(() {
      _bestPersonQuery = person;
      _bestIncludeVideos = useVideos;
      _bestLoading = true;
    });
    try {
      final res = await _api.getBestPhotos(
        person: person,
        limit: 36,
        includeVideos: useVideos,
      );
      ThenNowPair? pair;
      try {
        pair = await _api.getThenVsNow(person);
      } catch (_) {}
      if (!mounted) return;
      setState(() {
        _bestPhotos = res;
        _thenNowPair = pair;
        _bestLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _bestLoading = false);
      showFToast(
        context: context,
        variant: .destructive,
        title: const Text('Could not load Best Moments'),
        description: Text(e.toString()),
      );
    }
  }

  Future<void> _askPhotosVisually({String? overrideQuestion}) async {
    final q = (overrideQuestion ?? _searchQuery).trim();
    if (q.length < 2) {
      showFToast(
        context: context,
        icon: const Icon(FLucideIcons.circleAlert),
        title: const Text('Enter a visual question first (e.g. "one eye closed")'),
      );
      return;
    }
    if (_askingVisually) return;
    setState(() {
      _askingVisually = true;
      _nlSearchActive = true;
      if (overrideQuestion != null) {
        _searchQuery = q;
        _searchController.text = q;
      }
    });
    try {
      final outcome = await _api.askPhotosVisually(
        question: q,
        config: _aiConfig,
        person: _selectedPerson,
        album: _selectedAlbum,
        startDate: _startDateFilter ?? _activeTrip?.startDate,
        endDate: _endDateFilter ?? _activeTrip?.endDate,
        limit: 24,
      );
      if (!mounted) return;
      setState(() {
        _items = outcome.matches.map((m) => m.item).toList();
        _totalFiltered = _items.length;
        _nlInterpreted = [
          'visual_ask:${outcome.provider}',
          'inspected:${outcome.inspectedCount}',
          if (outcome.skippedPiiCount > 0) 'pii_skipped:${outcome.skippedPiiCount}',
        ];
        _askingVisually = false;
      });
      await _fetchFacets();
      if (!mounted) return;
      showFToast(
        context: context,
        icon: const Icon(FLucideIcons.sparkles),
        title: Text('Visual AI checked ${outcome.inspectedCount} photo(s)'),
        description: Text('Found ${outcome.matches.length} matching "${outcome.question}".'),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _askingVisually = false);
      showFToast(
        context: context,
        variant: .destructive,
        title: const Text('Visual AI search failed'),
        description: Text(e.toString()),
      );
    }
  }

  void _openDateFilterDialog() {
    showFDialog<void>(
      context: context,
      builder: (ctx, _, _) => _DateFilterDialog(
        initialStart: _startDateFilter ?? '',
        initialEnd: _endDateFilter ?? '',
        onClear: () => _selectFilter(clearDates: true),
        onApply: (start, end) => _selectFilter(
          startDate: start,
          endDate: end,
          clearDates: start == null && end == null,
        ),
      ),
    );
  }

  bool get _hasActiveFilters =>
      _bucket != 'all' ||
      _qualityTier != 'all' ||
      _mediaType != 'all' ||
      _selectedAlbum != 'all' ||
      _selectedPerson != 'all' ||
      _selectedYear != 'all' ||
      _startDateFilter != null ||
      _endDateFilter != null ||
      _liveOnly ||
      _nonCameraOnly ||
      _favoritesOnly ||
      _hasLocationOnly ||
      _missingLocationOnly ||
      _unAlbumedOnly ||
      _noPeopleOnly ||
      _noDateOnly ||
      _activeTrip != null ||
      _triageFilter != 'all' ||
      _nlSearchActive ||
      _searchQuery.trim().isNotEmpty ||
      _sort != 'roi';

  void _resetAllFilters() {
    _searchDebounce?.cancel();
    _searchController.clear();
    setState(() {
      _activeSection = 'triage';
      _bucket = 'all';
      _qualityTier = 'all';
      _mediaType = 'all';
      _selectedAlbum = 'all';
      _selectedPerson = 'all';
      _selectedYear = 'all';
      _startDateFilter = null;
      _endDateFilter = null;
      _liveOnly = false;
      _nonCameraOnly = false;
      _favoritesOnly = false;
      _hasLocationOnly = false;
      _missingLocationOnly = false;
      _unAlbumedOnly = false;
      _noPeopleOnly = false;
      _noDateOnly = false;
      _activeTrip = null;
      _triageFilter = 'all';
      _nlSearchActive = false;
      _nlInterpreted = const [];
      _searchQuery = '';
      _sort = 'roi';
    });
    _fetchPhotos();
  }

  void _selectFilter({
    String? bucket,
    String? qualityTier,
    String? mediaType,
    String? album,
    String? person,
    String? year,
    String? startDate,
    String? endDate,
    bool clearDates = false,
    bool? liveOnly,
    bool? nonCameraOnly,
    bool? favoritesOnly,
    bool? hasLocationOnly,
    bool? missingLocationOnly,
    bool? unAlbumedOnly,
    bool? noPeopleOnly,
    bool? noDateOnly,
    TripSummary? trip,
    bool clearTrip = false,
    String? triageFilter,
    bool disableNlSearch = true,
  }) {
    setState(() {
      _activeSection = 'triage';
      if (disableNlSearch) {
        _nlSearchActive = false;
        _nlInterpreted = const [];
      }
      if (bucket != null) _bucket = bucket;
      if (qualityTier != null) _qualityTier = qualityTier;
      if (mediaType != null) _mediaType = mediaType;
      if (year != null) {
        _selectedYear = year;
        if (year != 'all' && bucket == null) {
          _bucket = 'all';
        }
      }
      if (clearDates) {
        _startDateFilter = null;
        _endDateFilter = null;
      } else {
        if (startDate != null) _startDateFilter = startDate;
        if (endDate != null) _endDateFilter = endDate;
        if (((startDate != null && startDate.isNotEmpty) ||
                (endDate != null && endDate.isNotEmpty)) &&
            bucket == null) {
          _bucket = 'all';
        }
      }
      if (liveOnly != null) _liveOnly = liveOnly;
      if (nonCameraOnly != null) _nonCameraOnly = nonCameraOnly;
      if (favoritesOnly != null) {
        _favoritesOnly = favoritesOnly;
        if (favoritesOnly && bucket == null) _bucket = 'all';
      }
      if (hasLocationOnly != null) {
        _hasLocationOnly = hasLocationOnly;
        if (hasLocationOnly && bucket == null) _bucket = 'all';
      }
      if (missingLocationOnly != null) {
        _missingLocationOnly = missingLocationOnly;
        if (missingLocationOnly && bucket == null) _bucket = 'all';
      }
      if (unAlbumedOnly != null) {
        _unAlbumedOnly = unAlbumedOnly;
        if (unAlbumedOnly && bucket == null) _bucket = 'all';
      }
      if (noPeopleOnly != null) {
        _noPeopleOnly = noPeopleOnly;
        if (noPeopleOnly && bucket == null) _bucket = 'all';
      }
      if (noDateOnly != null) {
        _noDateOnly = noDateOnly;
        if (noDateOnly && bucket == null) _bucket = 'all';
      }
      if (clearTrip) {
        _activeTrip = null;
      } else if (trip != null) {
        _activeTrip = trip;
        if (bucket == null) {
          _bucket = 'all';
        }
      }
      if (album != null) {
        final prevAlbum = _selectedAlbum;
        _selectedAlbum = album;
        if (album != 'all' && prevAlbum == 'all') {
          _sortBeforeAlbum = _sort;
          _sort = 'oldest';
        } else if (album != 'all' && prevAlbum != album) {
          _sort = 'oldest';
        } else if (album == 'all' && prevAlbum != 'all') {
          _sort = _sortBeforeAlbum ?? 'roi';
          _sortBeforeAlbum = null;
        }
        if (album != 'all' && bucket == null) {
          _bucket = 'all';
        }
        if (album != 'all' && mediaType == null) {
          _mediaType = 'all';
        }
      }
      if (person != null) {
        _selectedPerson = person;
        if (person != 'all') {
          _searchQuery = '';
          _searchController.text = '';
          _selectedAlbum = 'all';
          _selectedYear = 'all';
          _qualityTier = 'all';
          _sort = 'oldest';
          if (bucket == null) _bucket = 'all';
          if (mediaType == null) _mediaType = 'all';
        }
      }
      if (triageFilter != null) _triageFilter = triageFilter;
    });
    _fetchPhotos();
  }

  bool _isTextInputFocused() {
    final primary = FocusManager.instance.primaryFocus;
    final ctx = primary?.context;
    if (ctx == null) return false;
    return ctx.widget is EditableText ||
        ctx.findAncestorWidgetOfExactType<EditableText>() != null;
  }

  void _toggleSidebar() {
    final wide = MediaQuery.sizeOf(context).width >= 920;
    if (wide) {
      setState(() => _sidebarCollapsed = !_sidebarCollapsed);
    } else {
      final state = _scaffoldKey.currentState;
      if (state == null) return;
      if (state.isDrawerOpen) {
        state.closeDrawer();
      } else {
        state.openDrawer();
      }
    }
  }

  KeyEventResult _handleGlobalKey(FocusNode _, KeyEvent event) {
    if (event is! KeyDownEvent) return .ignored;
    final key = event.logicalKey;
    final pressed = HardwareKeyboard.instance;
    final isCmdOrCtrl = pressed.isMetaPressed || pressed.isControlPressed;

    if (isCmdOrCtrl && key == LogicalKeyboardKey.keyK) {
      _openCommandPalette();
      return .handled;
    }
    if (isCmdOrCtrl && key == LogicalKeyboardKey.keyB) {
      _toggleSidebar();
      return .handled;
    }
    if (isCmdOrCtrl && key == LogicalKeyboardKey.keyJ) {
      _openBackgroundJobs();
      return .handled;
    }

    if (_isTextInputFocused() || isCmdOrCtrl || pressed.isAltPressed) {
      return .ignored;
    }

    if (key == LogicalKeyboardKey.keyZ) {
      _undoLastTriage();
      return .handled;
    }
    if (key == LogicalKeyboardKey.slash && pressed.isShiftPressed) {
      _openShortcutsDialog();
      return .handled;
    }
    return .ignored;
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final isWide = width >= 920;
    final showSidebar = isWide && !_sidebarCollapsed;
    final hasActiveJob = _scanning ||
        _analyzingBatch ||
        _clustersBuilding ||
        (_indexJob?.running ?? false) ||
        _backendRunningJobs > 0;

    return Focus(
      autofocus: true,
      onKeyEvent: _handleGlobalKey,
      child: Scaffold(
        key: _scaffoldKey,
        drawer: isWide ? null : Drawer(child: SafeArea(child: _buildSidebar(context))),
        body: Stack(
          children: [
            FScaffold(
              sidebar: showSidebar ? _buildSidebar(context) : null,
              header: _buildHeader(context, showDrawerButton: !isWide),
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 180),
                switchInCurve: Curves.easeOut,
                child: KeyedSubtree(
                  key: ValueKey(_activeSection),
                  child: _buildBody(context),
                ),
              ),
            ),
            if (hasActiveJob)
              Positioned(
                right: 16,
                bottom: 16,
                child: _buildTaskTray(context),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildTaskTray(BuildContext context) {
    final label = _scanning
        ? 'Scanning Apple Photos...'
        : (_indexJob?.running ?? false)
            ? 'Visual Indexer: ${_indexJob!.processed}/${_indexJob!.total}'
            : _clustersBuilding
                ? 'Clustering similar shots...'
                : _analyzingBatch
                    ? 'Running AI / OCR...'
                    : _backendRunningJobs > 0
                        ? '$_backendRunningJobs background job(s) running'
                        : 'Indexing visuals...';
    return FTappable(
      onPress: _openBackgroundJobs,
      child: FCard(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            mainAxisSize: .min,
            spacing: 8,
            children: [
              const SizedBox(width: 14, height: 14, child: FCircularProgress()),
              Text(label, style: context.theme.typography.body.xs.copyWith(fontWeight: .w600)),
              if (_indexJob?.running ?? false)
                FButton(
                  variant: .ghost,
                  size: .xs,
                  mainAxisSize: .min,
                  onPress: _stopIndexJob,
                  child: const Text('Stop'),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSidebar(BuildContext context) {
    final colors = context.theme.colors;
    final typography = context.theme.typography;

    final sourceLabel = switch (_summary.sourceMode) {
      'photos' => 'Apple Photos',
      'demo' => 'Demo Mode',
      _ => 'Not Scanned',
    };

    int countForBucket(String key) {
      if (key == 'all') return _summary.totalItems;
      if (key == 'candidates') {
        return _summary.buckets
            .where((b) => b.bucket != 'keeper')
            .fold(0, (sum, b) => sum + b.count);
      }
      return _summary.buckets
          .where((b) => b.bucket == key)
          .fold(0, (sum, b) => sum + b.count);
    }

    return FSidebar(
      header: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
        child: Column(
          crossAxisAlignment: .start,
          spacing: 8,
          children: [
            Row(
              spacing: 8,
              children: [
                Icon(FLucideIcons.sparkles, size: 18, color: colors.primary),
                Text(
                  'dev-osx-photos',
                  style: typography.body.md.copyWith(fontWeight: .w700),
                ),
              ],
            ),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                FBadge(
                  variant: _summary.sourceMode == 'photos' ? .primary : .secondary,
                  child: Text(sourceLabel),
                ),
                FBadge(
                  variant: .outline,
                  child: Text(_aiConfig.provider),
                ),
              ],
            ),
          ],
        ),
      ),
      footer: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: .stretch,
          spacing: 8,
          children: [
            FButton(
              variant: .primary,
              size: .sm,
              prefix: const Icon(FLucideIcons.refreshCw, size: 14),
              onPress: _scanning ? null : () => _runScan('auto'),
              child: Text(_scanning ? 'Scanning...' : 'Scan Apple Photos'),
            ),
            Row(
              spacing: 6,
              children: [
                Expanded(
                  child: FButton(
                    variant: .outline,
                    size: .xs,
                    onPress: _scanning ? null : () => _runScan('demo'),
                    child: const Text('Demo'),
                  ),
                ),
                Expanded(
                  child: FButton(
                    variant: .outline,
                    size: .xs,
                    onPress: _openThresholdsDialog,
                    child: const Text('Rules'),
                  ),
                ),
                Expanded(
                  child: FButton(
                    variant: .outline,
                    size: .xs,
                    onPress: _openAiSettingsDialog,
                    child: const Text('AI'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
      children: [
        FSidebarGroup(
          label: const Text('WORKSPACE'),
          children: [
            FSidebarItem(
              icon: const Icon(FLucideIcons.sparkles),
              label: const Text('Easy Wins (Home)'),
              selected: _activeSection == 'easy',
              onPress: () => _switchSection('easy'),
            ),
            FSidebarItem(
              icon: const Icon(Icons.bolt),
              label: const Text('Quick Clean Deck'),
              selected: _activeSection == 'quick_clean',
              onPress: () => _switchSection('quick_clean'),
            ),
            FSidebarItem(
              icon: const Icon(FLucideIcons.folderPlus),
              label: const Text('Album Suggestions'),
              selected: _activeSection == 'suggestions',
              onPress: () => _switchSection('suggestions'),
            ),
            FSidebarItem(
              icon: const Icon(FLucideIcons.image),
              label: const Text('Library Triage'),
              selected: _activeSection == 'triage',
              onPress: () => _switchSection('triage'),
            ),
            FSidebarItem(
              icon: const Icon(FLucideIcons.layers),
              label: Text('Duplicates & Bursts (${_clusters.length})'),
              selected: _activeSection == 'clusters',
              onPress: () => _switchSection('clusters'),
            ),
            FSidebarItem(
              icon: const Icon(FLucideIcons.hardDrive),
              label: const Text('Timeline & Goal'),
              selected: _activeSection == 'analytics',
              onPress: () => _switchSection('analytics'),
            ),
            FSidebarItem(
              icon: const Icon(FLucideIcons.sparkles),
              label: const Text('Best Moments'),
              selected: _activeSection == 'best',
              onPress: () => _switchSection('best'),
            ),
            FSidebarItem(
              icon: const Icon(FLucideIcons.user),
              label: const Text('People & Faces'),
              selected: _activeSection == 'people',
              onPress: () => _switchSection('people'),
            ),
            FSidebarItem(
              icon: const Icon(FLucideIcons.upload),
              label: const Text('Upload to iCloud'),
              selected: _activeSection == 'upload',
              onPress: () => _switchSection('upload'),
            ),
            FSidebarItem(
              icon: const Icon(FLucideIcons.shieldCheck),
              label: const Text('Discover & Backup'),
              selected: _activeSection == 'discover',
              onPress: () => _switchSection('discover'),
            ),
            FSidebarItem(
              icon: const Icon(FLucideIcons.wandSparkles),
              label: const Text('Studio & Tools'),
              selected: _activeSection == 'studio',
              onPress: () => _switchSection('studio'),
            ),
            FSidebarItem(
              icon: const Icon(Icons.auto_awesome),
              label: const Text('Power Hub (Phase 15)'),
              selected: _activeSection == 'power_hub',
              onPress: () => _switchSection('power_hub'),
            ),
            FSidebarItem(
              icon: const Icon(Icons.bolt),
              label: const Text('Storage Rescue'),
              selected: _activeSection == 'storage_rescue',
              onPress: () => _switchSection('storage_rescue'),
            ),
            FSidebarItem(
              icon: const Icon(FLucideIcons.activity),
              label: Text(
                (_indexJob?.running ?? false) || _backendRunningJobs > 0
                    ? 'Background Jobs (${(_indexJob?.running ?? false) ? 1 : _backendRunningJobs})'
                    : 'Background Jobs',
              ),
              onPress: _openBackgroundJobs,
            ),
            FSidebarItem(
              icon: const Icon(FLucideIcons.folder),
              label: const Text('Switch Library'),
              onPress: _openLibrarySwitcher,
            ),
          ],
        ),
        FSidebarGroup(
          label: const Text('CLEANUP QUEUES'),
          children: [
            _sidebarBucketItem(
              icon: FLucideIcons.layers,
              label: 'All Candidates (${countForBucket('candidates')})',
              bucket: 'candidates',
            ),
            _sidebarBucketItem(
              icon: FLucideIcons.video,
              label: 'Large Videos (${countForBucket('large_video')})',
              bucket: 'large_video',
            ),
            _sidebarBucketItem(
              icon: FLucideIcons.circleAlert,
              label: 'Blurry & Low Score (${countForBucket('blurry')})',
              bucket: 'blurry',
            ),
            _sidebarBucketItem(
              icon: FLucideIcons.monitor,
              label: 'Screenshots (${countForBucket('screenshot')})',
              bucket: 'screenshot',
            ),
            _sidebarBucketItem(
              icon: Icons.download_outlined,
              label: 'Chat / Web Junk (${countForBucket('downloaded_junk')})',
              bucket: 'downloaded_junk',
            ),
            _sidebarBucketItem(
              icon: FLucideIcons.camera,
              label: 'Burst Extras (${countForBucket('burst_extra')})',
              bucket: 'burst_extra',
            ),
            _sidebarBucketItem(
              icon: FLucideIcons.image,
              label: 'All Media (${countForBucket('all')})',
              bucket: 'all',
            ),
          ],
        ),
        FSidebarGroup(
          label: const Text('MEDIA TYPES'),
          children: [
            FSidebarItem(
              icon: const Icon(Icons.favorite_border),
              label: Text('Favorites (${_summary.favoriteCount})'),
              selected: _activeSection == 'triage' && _favoritesOnly,
              onPress: () => _selectFilter(favoritesOnly: !_favoritesOnly, bucket: 'all'),
            ),
            FSidebarItem(
              icon: const Icon(FLucideIcons.video),
              label: Text('Videos (${_summary.videoCount})'),
              selected: _activeSection == 'triage' && _mediaType == 'video',
              onPress: () => _selectFilter(mediaType: _mediaType == 'video' ? 'all' : 'video', bucket: 'all'),
            ),
            FSidebarItem(
              icon: const Icon(FLucideIcons.camera),
              label: Text('Live Photos (${_summary.livePhotoCount})'),
              selected: _activeSection == 'triage' && _liveOnly,
              onPress: () => _selectFilter(liveOnly: !_liveOnly, bucket: 'all'),
            ),
            FSidebarItem(
              icon: const Icon(FLucideIcons.mapPin),
              label: Text('Places / GPS (${_summary.locationCount})'),
              selected: _activeSection == 'triage' && _hasLocationOnly,
              onPress: () => _selectFilter(hasLocationOnly: !_hasLocationOnly, bucket: 'all'),
            ),
            FSidebarItem(
              icon: const Icon(Icons.public),
              label: const Text('World Map'),
              selected: _activeSection == 'map',
              onPress: () => _switchSection('map'),
            ),
          ],
        ),
        FSidebarGroup(
          label: const Text('UTILITIES'),
          children: [
            FSidebarItem(
              icon: const Icon(Icons.location_off_outlined),
              label: Text('No Location (${_summary.missingLocationCount})'),
              selected: _activeSection == 'triage' && _missingLocationOnly,
              onPress: () => _selectFilter(missingLocationOnly: !_missingLocationOnly, bucket: 'all'),
            ),
            FSidebarItem(
              icon: const Icon(FLucideIcons.folder),
              label: Text('Un-albumed (${_summary.unAlbumedCount})'),
              selected: _activeSection == 'triage' && _unAlbumedOnly,
              onPress: () => _selectFilter(unAlbumedOnly: !_unAlbumedOnly, bucket: 'all'),
            ),
            FSidebarItem(
              icon: const Icon(Icons.person_off_outlined),
              label: Text('No People (${_summary.noPeopleCount})'),
              selected: _activeSection == 'triage' && _noPeopleOnly,
              onPress: () => _selectFilter(noPeopleOnly: !_noPeopleOnly, bucket: 'all'),
            ),
            if (_summary.noDateCount > 0)
              FSidebarItem(
                icon: const Icon(Icons.event_busy_outlined),
                label: Text('No Date (${_summary.noDateCount})'),
                selected: _activeSection == 'triage' && _noDateOnly,
                onPress: () => _selectFilter(noDateOnly: !_noDateOnly, bucket: 'all'),
              ),
          ],
        ),
        if (_smartAlbums.isNotEmpty)
          FSidebarGroup(
            label: Text('SMART ALBUMS (${_smartAlbums.length})'),
            children: [
              for (final sa in _smartAlbums)
                Row(
                  children: [
                    Expanded(
                      child: FSidebarItem(
                        icon: const Icon(FLucideIcons.bookmark),
                        label: Text(sa.name),
                        onPress: () => _applySmartAlbum(sa),
                      ),
                    ),
                    FButton.icon(
                      variant: .ghost,
                      size: .xs,
                      semanticsLabel: 'Delete Smart Album',
                      onPress: () async {
                        try {
                          await _api.deleteSmartAlbum(sa.id);
                          if (!mounted) return;
                          setState(() => _smartAlbums = _smartAlbums.where((e) => e.id != sa.id).toList());
                        } catch (_) {}
                      },
                      child: const Icon(FLucideIcons.x, size: 12),
                    ),
                  ],
                ),
            ],
          ),
        FSidebarGroup(
          label: const Text('TRIAGE STATUS'),
          children: [
            _sidebarTriageItem(
              icon: FLucideIcons.eye,
              label: 'All Statuses',
              status: 'all',
            ),
            _sidebarTriageItem(
              icon: FLucideIcons.trash2,
              label: 'Marked Trash (${_summary.stagedTrashCount})',
              status: 'trash',
            ),
            _sidebarTriageItem(
              icon: FLucideIcons.check,
              label: 'Kept (${_summary.keptCount})',
              status: 'keep',
            ),
            _sidebarTriageItem(
              icon: FLucideIcons.shieldCheck,
              label: 'Protected (${_summary.protectedCount})',
              status: 'protect',
            ),
          ],
        ),
        if (_albums.isNotEmpty)
          FSidebarGroup(
            label: Text('APPLE PHOTOS ALBUMS (${_albums.length})'),
            children: [
              if (_albums.length > 6)
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 2, 8, 6),
                  child: FTextField(
                    size: .sm,
                    control: .managed(
                      controller: _albumSearchController,
                      onChange: (v) => setState(() => _albumSearchQuery = v.text),
                    ),
                    hint: 'Filter albums...',
                    clearable: (v) => v.text.isNotEmpty,
                  ),
                ),
              FSidebarItem(
                icon: const Icon(FLucideIcons.layers),
                label: const Text('All Albums'),
                selected: _selectedAlbum == 'all' && _activeSection == 'triage',
                onPress: () => _selectFilter(album: 'all'),
              ),
              for (final alb in _albums.where((a) =>
                  _albumSearchQuery.trim().isEmpty ||
                  a.name.toLowerCase().contains(_albumSearchQuery.trim().toLowerCase())))
                FSidebarItem(
                  icon: const Icon(FLucideIcons.folder),
                  label: Text('${alb.name} (${alb.totalCount})'),
                  selected: _selectedAlbum == alb.name && _activeSection == 'triage',
                  onPress: () => _selectFilter(album: alb.name),
                ),
            ],
          ),
        if (_facets.persons.where((p) => p.name != '_UNKNOWN_').isNotEmpty)
          FSidebarGroup(
            label: Text(
              'PEOPLE (${_facets.persons.where((p) => p.name != '_UNKNOWN_').length})',
            ),
            children: [
              FSidebarItem(
                icon: const Icon(Icons.people_outline),
                label: const Text('All People'),
                selected: _selectedPerson == 'all' && _activeSection == 'triage',
                onPress: () => _selectFilter(person: 'all'),
              ),
              for (final person in _facets.persons.where((p) => p.name != '_UNKNOWN_').take(15))
                FSidebarItem(
                  icon: const Icon(Icons.person_outline),
                  label: Text('${person.name} (${person.totalCount})'),
                  selected: _selectedPerson == person.name && _activeSection == 'triage',
                  onPress: () => _selectFilter(person: person.name),
                ),
              if (_facets.persons.where((p) => p.name != '_UNKNOWN_').length > 15)
                FSidebarItem(
                  icon: const Icon(FLucideIcons.user),
                  label: Text('View all ${_facets.persons.where((p) => p.name != '_UNKNOWN_').length} people →'),
                  selected: _activeSection == 'people',
                  onPress: () => _switchSection('people'),
                ),
            ],
          )
        else if (_summary.totalItems > 0)
          FSidebarGroup(
            label: const Text('PEOPLE'),
            children: [
              FSidebarItem(
                icon: const Icon(Icons.person_search_outlined),
                label: const Text('Name Faces in Photos →'),
                selected: _activeSection == 'people',
                onPress: () => _switchSection('people'),
              ),
            ],
          ),
      ],
    );
  }

  Widget _sidebarBucketItem({
    required IconData icon,
    required String label,
    required String bucket,
  }) => FSidebarItem(
    icon: Icon(icon),
    label: Text(label),
    selected: _activeSection == 'triage' && _bucket == bucket,
    onPress: () => _selectFilter(bucket: bucket),
  );

  Widget _sidebarTriageItem({
    required IconData icon,
    required String label,
    required String status,
  }) => FSidebarItem(
    icon: Icon(icon),
    label: Text(label),
    selected: _activeSection == 'triage' && _triageFilter == status,
    onPress: () => _selectFilter(triageFilter: status),
  );

  Widget _buildHeader(BuildContext context, {bool showDrawerButton = false}) {
    final themeIcon = switch (widget.themeMode) {
      ThemeMode.light => FLucideIcons.sun,
      ThemeMode.dark => FLucideIcons.moon,
      ThemeMode.system => FLucideIcons.monitor,
    };

    final baseTitle = switch (_activeSection) {
      'clusters' => 'Duplicates & Bursts (${_clusters.length})',
      'analytics' => 'Timeline & Storage Rescue Goal',
      'best' => _bestPersonQuery.isEmpty
          ? 'Best Moments & Status Picks'
          : 'Best Photos of $_bestPersonQuery',
      'upload' => 'Upload to iCloud Photos',
      'discover' => 'Discover, Vault & Backup',
      'studio' => 'Studio, Stories & Smart Tools',
      'power_hub' => 'Next-Gen Photo OS (Phase 15)',
      'storage_rescue' => '1-Click Storage Rescue Suite',
      'people' => 'People & Faces Gallery',
      'map' => 'World Map',
      'easy' => 'Easy Wins & Library Health',
      'quick_clean' => 'Quick Clean Deck',
      'suggestions' => 'Smart Album Suggestions',
      _ => _selectedAlbum == 'all'
          ? '${bucketTitle(_bucket)} ($_totalFiltered)'
          : '$_selectedAlbum — ${bucketTitle(_bucket)} ($_totalFiltered)',
    };

    return FHeader(
      style: .delta(padding: .value(const EdgeInsets.fromLTRB(16, 14, 16, 10))),
      title: Row(
        mainAxisSize: .min,
        spacing: 8,
        children: [
          if (!showDrawerButton)
            FButton.icon(
              variant: .ghost,
              size: .sm,
              semanticsLabel: _sidebarCollapsed ? 'Expand sidebar (Cmd+B)' : 'Collapse sidebar (Cmd+B)',
              onPress: _toggleSidebar,
              child: Icon(
                _sidebarCollapsed ? FLucideIcons.panelLeftOpen : FLucideIcons.panelLeftClose,
                size: 16,
              ),
            ),
          Flexible(child: Text(baseTitle, maxLines: 1, overflow: .ellipsis)),
        ],
      ),
      suffixes: [
        if (showDrawerButton)
          FButton.icon(
            variant: .outline,
            size: .sm,
            semanticsLabel: 'Open navigation drawer',
            onPress: () => _scaffoldKey.currentState?.openDrawer(),
            child: const Icon(Icons.menu, size: 16),
          ),
        if (_sessionReviewedCount > 0 && !showDrawerButton)
          FBadge(
            variant: .secondary,
            child: Text(
              '$_sessionReviewedCount rev'
              '${_sessionTrashBytes > 0 ? ' • ${formatBytes(_sessionTrashBytes)}' : ''}',
            ),
          ),
        if (_activeSection == 'triage' && _items.isNotEmpty)
          FButton.icon(
            variant: .outline,
            size: .sm,
            semanticsLabel: 'Play slideshow',
            onPress: _openSlideshow,
            child: const Icon(Icons.slideshow, size: 16),
          ),
        showDrawerButton
            ? FButton.icon(
                variant: ((_indexJob?.running ?? false) || _backendRunningJobs > 0)
                    ? .primary
                    : .outline,
                size: .sm,
                semanticsLabel: 'Background Processes & Jobs (Cmd+J)',
                onPress: _openBackgroundJobs,
                child: const Icon(FLucideIcons.activity, size: 15),
              )
            : FButton(
                variant: ((_indexJob?.running ?? false) || _backendRunningJobs > 0)
                    ? .primary
                    : .outline,
                size: .sm,
                mainAxisSize: .min,
                prefix: ((_indexJob?.running ?? false) || _backendRunningJobs > 0)
                    ? const SizedBox(width: 12, height: 12, child: FCircularProgress())
                    : const Icon(FLucideIcons.activity, size: 14),
                onPress: _openBackgroundJobs,
                child: Text(
                  ((_indexJob?.running ?? false) || _backendRunningJobs > 0)
                      ? 'Jobs (${(_indexJob?.running ?? false) ? 1 : _backendRunningJobs})'
                      : 'Jobs',
                ),
              ),
        showDrawerButton
            ? FButton.icon(
                variant: .outline,
                size: .sm,
                semanticsLabel: 'Command Palette',
                onPress: _openCommandPalette,
                child: const Icon(FLucideIcons.search, size: 15),
              )
            : FButton(
                variant: .outline,
                size: .sm,
                mainAxisSize: .min,
                prefix: const Icon(FLucideIcons.search, size: 14),
                onPress: _openCommandPalette,
                child: const Text('⌘K'),
              ),
        FButton.icon(
          variant: .outline,
          size: .sm,
          semanticsLabel: 'Undo last triage',
          onPress: _undoLastTriage,
          child: const Icon(FLucideIcons.rotateCcw, size: 15),
        ),
        if (!showDrawerButton)
          FButton.icon(
            variant: .ghost,
            size: .sm,
            semanticsLabel: 'Keyboard shortcuts',
            onPress: _openShortcutsDialog,
            child: const Text('?', style: TextStyle(fontWeight: FontWeight.w700)),
          ),
        if (_activeSection == 'triage' && _items.isNotEmpty)
          FButton(
            variant: .outline,
            size: .sm,
            mainAxisSize: .min,
            prefix: const Icon(Icons.play_arrow, size: 15),
            onPress: () => _openDetailForList(_items, 0),
            child: const Text('Rapid Triage'),
          ),
        FButton(
          variant: .outline,
          size: .sm,
          mainAxisSize: .min,
          prefix: Icon(themeIcon, size: 15),
          onPress: widget.onCycleTheme,
          child: Text(
            switch (widget.themeMode) {
              ThemeMode.light => 'Light',
              ThemeMode.dark => 'Dark',
              ThemeMode.system => 'System',
            },
          ),
        ),
        FButton(
          variant: _summary.stagedTrashCount > 0 ? .secondary : .outline,
          size: .sm,
          mainAxisSize: .min,
          prefix: const Icon(FLucideIcons.folderPlus, size: 15),
          onPress: _summary.stagedTrashCount > 0 ? _openStageDialog : null,
          child: Text('Stage Album (${_summary.stagedTrashCount})'),
        ),
        if (_skipDeleteConfirm)
          FButton(
            variant: .secondary,
            size: .sm,
            mainAxisSize: .min,
            prefix: const Icon(FLucideIcons.zap, size: 14),
            onPress: () => _setSkipDeleteConfirm(false),
            child: const Text('Quick Delete: ON'),
          ),
        FButton(
          variant: _summary.stagedTrashCount > 0 ? .destructive : .outline,
          size: .sm,
          mainAxisSize: .min,
          prefix: const Icon(FLucideIcons.trash2, size: 15),
          onPress: _summary.stagedTrashCount > 0 ? _openTrashReviewDialog : null,
          child: Text('Delete Now (${_summary.stagedTrashCount})'),
        ),
      ],
    );
  }

  Widget _buildBody(BuildContext context) {
    if (_connectionError != null) {
      return _buildDisconnectedState(context);
    }
    if (_loading && _summary.sourceMode == 'unscanned') {
      return const Center(child: FCircularProgress());
    }
    if (_summary.sourceMode == 'unscanned') {
      return _buildUnscannedState(context);
    }

    if (_activeSection == 'easy') {
      return EasyWinsView(
        data: _easyWins,
        birthdays: _birthdays,
        persons: _facets.persons,
        loading: _easyLoading,
        thumbnailUrlBuilder: _api.thumbnailUrl,
        onRefresh: _fetchEasyWins,
        onStartQuickClean: () => _switchSection('quick_clean'),
        onOpenTrashReview: _openTrashReviewDialog,
        onOpenBestMoments: (name) {
          setState(() => _activeSection = 'best');
          _fetchBestPhotos(name);
        },
        onAddBirthday: (name, month, day) async {
          await _api.savePersonBirthday(name: name, month: month, day: day);
          await _fetchEasyWins();
        },
        onDeleteBirthday: (name) async {
          await _api.deletePersonBirthday(name);
          await _fetchEasyWins();
        },
        onOpenWinFilter: (key) {
          if (key == 'trash') {
            _openTrashReviewDialog();
          } else if (key == 'un_albumed') {
            _selectFilter(unAlbumedOnly: true, bucket: 'all');
          } else {
            _selectFilter(bucket: key);
          }
        },
      );
    }

    if (_activeSection == 'suggestions') {
      return AlbumSuggestionsView(
        outcome: _albumSuggestions,
        loading: _studioLoading,
        isDemo: _summary.sourceMode == 'demo',
        thumbnailUrlBuilder: _api.thumbnailUrl,
        onRefresh: _fetchAlbumSuggestions,
        onCreateAlbum: ({required suggestionId, required albumName, required uuids}) async {
          try {
            final res = await _api.createSuggestedAlbum(
              suggestionId: suggestionId,
              albumName: albumName,
              uuids: uuids,
            );
            if (!mounted) return;
            showFToast(
              context: this.context,
              icon: const Icon(FLucideIcons.check),
              title: Text(
                res.simulated
                    ? 'Simulated album "${res.albumName}" (${res.addedCount})'
                    : 'Created "${res.albumName}" in Apple Photos (${res.addedCount})',
              ),
              description: Text(res.message),
            );
            await Future.wait([_fetchAlbumSuggestions(), _fetchAlbums()]);
          } catch (e) {
            if (!mounted) return;
            showFToast(
              context: this.context,
              variant: .destructive,
              title: const Text('Could not create album'),
              description: Text(e.toString()),
            );
          }
        },
        onDismiss: (suggestionId) async {
          await _api.dismissSuggestedAlbum(suggestionId);
          await _fetchAlbumSuggestions();
        },
        onResetDismissed: () async {
          await _api.resetDismissedSuggestions();
          await _fetchAlbumSuggestions();
        },
      );
    }

    if (_activeSection == 'quick_clean') {
      return QuickCleanView(
        queue: _quickCleanQueue,
        thumbnailUrlBuilder: _api.thumbnailUrl,
        fullImageUrlBuilder: _api.fullImageUrl,
        onSetTriage: _setTriage,
        onUndo: _undoLastTriage,
        onReviewTrash: _openTrashReviewDialog,
        onRefreshQueue: _fetchQuickCleanQueue,
      );
    }

    if (_activeSection == 'map') {
      return WorldMapView(
        data: _mapData,
        loading: _mapLoading,
        thumbnailUrlBuilder: _api.thumbnailUrl,
        onRefresh: _fetchMapData,
        onSelectPin: (pin) {
          _searchController.text = pin.label;
          setState(() {
            _activeSection = 'triage';
            _bucket = 'all';
            _hasLocationOnly = true;
            _searchQuery = pin.label;
            _nlSearchActive = false;
          });
          _fetchPhotos();
        },
      );
    }

    if (_activeSection == 'clusters') {
      return ClustersView(
        clusters: _clusters,
        totalRecoverableBytes: _clustersRecoverableBytes,
        loading: _clustersLoading,
        building: _clustersBuilding,
        aiConfig: _aiConfig,
        thumbnailUrlBuilder: _api.thumbnailUrl,
        onBuildClusters: _buildClusters,
        onFindDuplicateVideos: _findDuplicateVideos,
        onTrashExtras: _trashClusterExtras,
        onAiPick: _aiPickCluster,
        onInspectItem: _openDetailForList,
      );
    }

    if (_activeSection == 'upload') {
      return UploadPhotosView(
        isDemo: _summary.sourceMode == 'demo',
        onCheckFolder: _api.checkUploadFolder,
        onCheckFiles: _api.checkUploadFiles,
        onPickPaths: _api.pickUploadPaths,
        onCommitUpload: ({required actions, targetAlbum, deleteLocalAfterImport = false}) =>
            _api.commitUpload(
          actions: actions,
          targetAlbum: targetAlbum,
          deleteLocalAfterImport: deleteLocalAfterImport,
        ),
        thumbnailUrlBuilder: _api.thumbnailUrl,
        uploadPreviewUrlBuilder: _api.uploadPreviewUrl,
        uploadMediaUrlBuilder: _api.uploadMediaUrl,
      );
    }

    if (_activeSection == 'people') {
      return PeopleFacesView(
        gallery: _peopleGallery,
        faceClusters: _faceClusters,
        discoveringFaces: _discoveringFaces,
        includeUnknown: _includeUnknownPeople,
        loading: _peopleLoading,
        faceUrlBuilder: _api.personFaceUrl,
        clusterAvatarUrlBuilder: _api.clusterAvatarUrl,
        thumbnailUrlBuilder: _api.thumbnailUrl,
        onToggleIncludeUnknown: (val) => _fetchPeopleGallery(includeUnknown: val),
        onSetVisibility: _setPersonVisibility,
        onSetIosSynced: _setPersonIosSynced,
        onRenamePerson: _renamePerson,
        onSetAliases: _setPersonAliases,
        onDiscoverFaces: _discoverFaceClusters,
        onNameCluster: _nameFaceCluster,
        onSkipCluster: _skipFaceCluster,
        onOpenLibraryToTag: () {
          setState(() {
            _activeSection = 'triage';
            _bucket = 'all';
            _selectMode = true;
          });
          _fetchPhotos();
          showFToast(
            context: context,
            icon: const Icon(FLucideIcons.userPlus),
            title: const Text('Select photos to name'),
            description: const Text('Tick items and click "Name Person" — or open any photo and click "+ Name Person".'),
          );
        },
        onOpenAllPhotos: (name) =>
            _selectFilter(person: name, bucket: 'all', mediaType: 'all'),
        onOpenBestMoments: (name) {
          setState(() => _activeSection = 'best');
          _fetchBestPhotos(name);
        },
        onOpenInPhotos: _openInPhotos,
      );
    }

    if (_activeSection == 'storage_rescue') {
      return StorageRescueView(
        api: _api,
        onLibraryChanged: _fetchPhotos,
        onBatchTriage: _setBatchTriage,
      );
    }

    if (_activeSection == 'power_hub') {
      return PowerHubView(
        api: _api,
        onOpenMoodInTriage: (moodQuery) {
          _searchController.text = moodQuery;
          setState(() {
            _activeSection = 'triage';
            _bucket = 'all';
            _nlSearchActive = true;
            _searchQuery = moodQuery;
          });
          _fetchPhotos();
        },
        onOpenAlbumSuggestions: () => _switchSection('suggestions'),
        onBatchTriage: _setBatchTriage,
      );
    }

    if (_activeSection == 'studio') {
      return StudioView(
        persons: _facets.persons,
        together: _together,
        albumSuggestions: _albumSuggestions,
        story: _memoryStory,
        cacheStats: _cacheStats,
        deleteReadiness: _deleteReadiness,
        loading: _studioLoading,
        thumbnailUrlBuilder: _api.thumbnailUrl,
        onLoadTogether: _loadTogether,
        onGenerateStory: _generateStory,
        onClearCache: _clearCacheBuckets,
        onInspectItem: _openDetailForList,
      );
    }

    if (_activeSection == 'discover') {
      return DiscoverBackupView(
        onThisDay: _onThisDay,
        places: _places,
        forecast: _forecast,
        vaultDocs: _vaultDocs,
        backupPlan: _backupPlan,
        loading: _discoverLoading,
        thumbnailUrlBuilder: _api.thumbnailUrl,
        onSelectPlace: (place) {
          setState(() {
            _activeSection = 'triage';
            _nlSearchActive = true;
            _searchQuery = place;
            _searchController.text = place;
          });
          _fetchPhotos();
        },
        onInspectItem: _openDetailForList,
        onCheckBackupPlan: _checkBackupPlan,
        onRunBackup: _runIncrementalBackup,
        onBackupVault: _backupVaultDocs,
      );
    }

    if (_activeSection == 'best') {
      return BestMomentsView(
        persons: _facets.persons.where((p) => p.name != '_UNKNOWN_').toList(),
        albums: _facets.albums,
        years: _facets.years,
        outcome: _bestPhotos,
        thenNowPair: _thenNowPair,
        selectedPerson: _bestPersonQuery,
        includeVideos: _bestIncludeVideos,
        loading: _bestLoading,
        thumbnailUrlBuilder: _api.thumbnailUrl,
        onSearchPerson: _fetchBestPhotos,
        onInspectItem: _openDetailForList,
        onOpenInPhotos: _openInPhotos,
        onDownloadItem: _downloadItem,
        onSetTriage: _setTriage,
        onExportEventPack: _exportEventPack,
        onOpenStatusCrop: _openStatusCrop,
      );
    }

    if (_activeSection == 'analytics') {
      return AnalyticsGoalView(
        summary: _summary,
        years: _yearStats,
        trips: _trips,
        auditLog: _auditLog,
        plan: _goalPlan,
        visualStats: _visualStats,
        indexJob: _indexJob,
        recipes: _recipes,
        storageBreakdown: _storageBreakdown,
        cleanupRules: _cleanupRules,
        screenshotCategories: _screenshotCategories,
        loading: _analyticsLoading,
        onSelectYear: (year) => _selectFilter(year: year, bucket: 'all'),
        onSelectTrip: (trip) => _selectFilter(trip: trip, bucket: 'all'),
        onSelectLivePhotos: () => _selectFilter(liveOnly: true, bucket: 'all'),
        onStartIndexJob: _startIndexJob,
        onStopIndexJob: _stopIndexJob,
        onRunRecipeQuery: _runRecipeQuery,
        onDeleteRecipe: _deleteRecipe,
        onExportAuditCsv: _exportAuditCsv,
        onApplyRuleTrash: (uuids) async {
          await _setBatchTriage(uuids, 'trash');
          await _fetchAnalytics();
        },
        onGeneratePlan: _generateGoalPlan,
        onMarkPlanTrash: (uuids) async {
          await _setBatchTriage(uuids, 'trash');
          if (!mounted) return;
          showFToast(
            context: this.context,
            icon: const Icon(FLucideIcons.trash2),
            title: Text('Marked ${uuids.length} plan item(s) as Trash'),
          );
        },
      );
    }

    final colors = context.theme.colors;
    final typography = context.theme.typography;
    final reclaimProgress = _summary.recoverableBytes > 0
        ? (_summary.stagedTrashBytes / _summary.recoverableBytes).clamp(0.0, 1.0)
        : 0.0;
    final selectedAlbumStats = _selectedAlbum == 'all'
        ? null
        : _albums.where((a) => a.name == _selectedAlbum).firstOrNull;

    return Column(
      crossAxisAlignment: .stretch,
      spacing: 12,
      children: [
        _buildKpiRow(context, reclaimProgress),
        if (selectedAlbumStats != null) _buildAlbumBanner(context, selectedAlbumStats),
        _buildFilterToolbar(context),
        if (_selectMode || _selectedUuids.isNotEmpty) _buildBulkBar(context),
        Expanded(
          child: _loading
              ? SkeletonPhotoGrid(compact: _viewMode == 'compact')
              : _items.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisSize: .min,
                        spacing: 8,
                        children: [
                          Icon(FLucideIcons.image, size: 36, color: colors.mutedForeground),
                          Text(
                            _bucket != 'all'
                                ? 'No matching photos in "${bucketTitle(_bucket)}".'
                                : _mediaType == 'photo'
                                    ? 'No matching photos (Photos Only is ON — videos are hidden).'
                                    : _mediaType == 'video'
                                        ? 'No matching videos (Videos Only is ON — photos are hidden).'
                                        : 'No matching items in this view.',
                            style: typography.body.md,
                            textAlign: TextAlign.center,
                          ),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            alignment: .center,
                            children: [
                              if (_mediaType != 'all')
                                FButton(
                                  variant: .primary,
                                  size: .sm,
                                  mainAxisSize: .min,
                                  onPress: () => _selectFilter(mediaType: 'all'),
                                  child: const Text('Show Photos + Videos'),
                                ),
                              if (_bucket != 'all')
                                FButton(
                                  variant: _mediaType == 'all' ? .primary : .secondary,
                                  size: .sm,
                                  mainAxisSize: .min,
                                  onPress: () => _selectFilter(bucket: 'all'),
                                  child: const Text('Search All Media'),
                                ),
                              FButton(
                                variant: .outline,
                                size: .sm,
                                mainAxisSize: .min,
                                onPress: _resetAllFilters,
                                child: const Text('Reset Filters & Show All'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    )
                  : Column(
                      crossAxisAlignment: .stretch,
                      spacing: 10,
                      children: [
                        Expanded(
                          child: _viewMode == 'list'
                              ? ListView.builder(
                                  itemCount: _items.length,
                                  itemBuilder: (context, idx) {
                                    final item = _items[idx];
                                    final selected = _selectedUuids.contains(item.uuid);
                                    final showMonthHeader = (_sort == 'newest' || _sort == 'oldest') &&
                                        (idx == 0 ||
                                            formatMonthHeader(_items[idx - 1].dateIso) !=
                                                formatMonthHeader(item.dateIso));
                                    final row = Padding(
                                      padding: const EdgeInsets.only(bottom: 6),
                                      child: PhotoListRow(
                                        item: item,
                                        thumbnailUrl: _api.thumbnailUrl(item.uuid),
                                        isSelected: selected,
                                        onToggleSelect: () => _toggleSelectionAt(idx),
                                        onInspect: () => _openDetailForList(_items, idx),
                                        onSetTriage: (status) => _setTriage(item.uuid, status),
                                        onOpenInPhotos: () => _openInPhotos(item.uuid),
                                      ),
                                    );
                                    if (!showMonthHeader) return row;
                                    return Column(
                                      crossAxisAlignment: .start,
                                      children: [
                                        Padding(
                                          padding: const EdgeInsets.fromLTRB(2, 10, 0, 6),
                                          child: Text(
                                            formatMonthHeader(item.dateIso),
                                            style: typography.body.sm.copyWith(
                                              fontWeight: .w700,
                                              color: colors.primary,
                                            ),
                                          ),
                                        ),
                                        row,
                                      ],
                                    );
                                  },
                                )
                              : LayoutBuilder(
                                  builder: (context, constraints) {
                                    final isCompact = _viewMode == 'compact';
                                    final targetWidth = isCompact ? 148 : 250;
                                    final cols = (constraints.maxWidth / targetWidth)
                                        .floor()
                                        .clamp(isCompact ? 3 : 1, isCompact ? 10 : 5);
                                    return GridView.builder(
                                      itemCount: _items.length,
                                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                                        crossAxisCount: cols,
                                        crossAxisSpacing: isCompact ? 4 : 12,
                                        mainAxisSpacing: isCompact ? 4 : 12,
                                        childAspectRatio: isCompact ? 1.0 : 0.78,
                                      ),
                                      itemBuilder: (context, idx) {
                                        final item = _items[idx];
                                        final selected = _selectedUuids.contains(item.uuid);
                                        return PhotoCard(
                                          item: item,
                                          thumbnailUrl: _api.thumbnailUrl(item.uuid),
                                          compact: isCompact,
                                          selectMode: _selectMode,
                                          isSelected: selected,
                                          onToggleSelect: () => _toggleSelectionAt(idx),
                                          onInspect: () => _openDetailForList(_items, idx),
                                          onSetTriage: (status) => _setTriage(item.uuid, status),
                                          onOpenInPhotos: () => _openInPhotos(item.uuid),
                                        );
                                      },
                                    );
                                  },
                                ),
                        ),
                        if (_totalFiltered > 0 && (!_nlSearchActive || _items.length < _totalFiltered))
                          Row(
                            mainAxisAlignment: .center,
                            spacing: 12,
                            children: [
                              Text(
                                'Showing ${_items.length} of $_totalFiltered items',
                                style: typography.body.xs.copyWith(color: colors.mutedForeground),
                              ),
                              if (!_nlSearchActive && _items.length < _totalFiltered)
                                FButton(
                                  variant: .secondary,
                                  size: .xs,
                                  mainAxisSize: .min,
                                  onPress: _loadingMore ? null : () => _fetchPhotos(append: true),
                                  child: Text(
                                    _loadingMore
                                        ? 'Loading...'
                                        : 'Load More (${(_totalFiltered - _items.length).clamp(1, _pageSize)})',
                                  ),
                                ),
                            ],
                          ),
                      ],
                    ),
        ),
      ],
    );
  }

  Widget _buildBulkBar(BuildContext context) {
    final selectedList = _selectedUuids.toList();
    return FCard(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Column(
          crossAxisAlignment: .start,
          spacing: 6,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: .center,
              children: [
                Text(
                  '${selectedList.length} selected (Shift+Click range)',
                  style: context.theme.typography.body.sm.copyWith(fontWeight: .w600),
                ),
                FButton(
                  variant: .outline,
                  size: .xs,
                  mainAxisSize: .min,
                  onPress: () {
                    setState(() => _selectedUuids.addAll(_items.map((i) => i.uuid)));
                    _refreshSpaceImpact();
                  },
                  child: Text('Select All (${_items.length})'),
                ),
                FButton(
                  variant: .outline,
                  size: .xs,
                  mainAxisSize: .min,
                  onPress: () {
                    setState(() {
                      for (final it in _items) {
                        if (_selectedUuids.contains(it.uuid)) {
                          _selectedUuids.remove(it.uuid);
                        } else {
                          _selectedUuids.add(it.uuid);
                        }
                      }
                    });
                    _refreshSpaceImpact();
                  },
                  child: const Text('Invert'),
                ),
                FButton(
                  variant: .outline,
                  size: .xs,
                  mainAxisSize: .min,
                  onPress: () => setState(() {
                    _selectedUuids.clear();
                    _selectMode = false;
                    _spaceImpact = null;
                  }),
                  child: const Text('Clear'),
                ),
                if (selectedList.length >= 2)
                  FButton(
                    variant: .secondary,
                    size: .xs,
                    mainAxisSize: .min,
                    prefix: const Icon(FLucideIcons.layers, size: 12),
                    onPress: _openMultiCompare,
                    child: const Text('Compare (2–4)'),
                  ),
                FButton(
                  variant: .outline,
                  size: .xs,
                  mainAxisSize: .min,
                  prefix: const Icon(FLucideIcons.copy, size: 12),
                  onPress: selectedList.isEmpty
                      ? null
                      : () async {
                          final names = _items
                              .where((i) => _selectedUuids.contains(i.uuid))
                              .map((i) => i.filename)
                              .join('\n');
                          await Clipboard.setData(ClipboardData(text: names));
                          if (!context.mounted) return;
                          showFToast(
                            context: context,
                            icon: const Icon(FLucideIcons.check),
                            title: Text('Copied ${selectedList.length} filename(s)'),
                          );
                        },
                  child: const Text('Copy Names'),
                ),
                FButton(
                  variant: .outline,
                  size: .xs,
                  mainAxisSize: .min,
                  prefix: const Icon(FLucideIcons.download, size: 12),
                  onPress: selectedList.isEmpty
                      ? null
                      : () async {
                          try {
                            await _api.downloadSelectedZip(selectedList);
                            if (!context.mounted) return;
                            showFToast(
                              context: context,
                              icon: const Icon(FLucideIcons.check),
                              title: Text('ZIP ready for ${selectedList.length} item(s)'),
                            );
                          } catch (e) {
                            if (!context.mounted) return;
                            showFToast(
                              context: context,
                              variant: .destructive,
                              title: const Text('ZIP export failed'),
                              description: Text(e.toString()),
                            );
                          }
                        },
                  child: const Text('ZIP'),
                ),
                FButton(
                  variant: .primary,
                  size: .xs,
                  mainAxisSize: .min,
                  onPress: selectedList.isEmpty ? null : () => _setBatchTriage(selectedList, 'keep'),
                  child: const Text('Keep Selected'),
                ),
                FButton(
                  variant: .secondary,
                  size: .xs,
                  mainAxisSize: .min,
                  onPress: selectedList.isEmpty ? null : () => _setBatchTriage(selectedList, 'trash'),
                  child: const Text('Mark Trash'),
                ),
                FButton(
                  variant: .outline,
                  size: .xs,
                  mainAxisSize: .min,
                  prefix: const Icon(FLucideIcons.userPlus, size: 12),
                  onPress: selectedList.isEmpty ? null : () => _openBatchTagPersonDialog(selectedList),
                  child: const Text('Name Person'),
                ),
                FButton(
                  variant: .outline,
                  size: .xs,
                  mainAxisSize: .min,
                  prefix: const Icon(FLucideIcons.sparkles, size: 12),
                  onPress: selectedList.isEmpty || _analyzingBatch
                      ? null
                      : () => _analyzeBatch(uuids: selectedList),
                  child: Text(_analyzingBatch ? 'Analyzing...' : 'AI / OCR'),
                ),
                FButton(
                  variant: .destructive,
                  size: .xs,
                  mainAxisSize: .min,
                  onPress: selectedList.isEmpty
                      ? null
                      : () => _openBatchDeleteDialog(explicitUuids: selectedList),
                  child: const Text('Delete Selected'),
                ),
              ],
            ),
            if (_spaceImpact != null && selectedList.isNotEmpty)
              Text(
                _spaceImpact!.summaryText,
                style: context.theme.typography.body.xs.copyWith(color: context.theme.colors.primary),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildAlbumBanner(BuildContext context, AlbumSummary album) {
    final colors = context.theme.colors;
    final typography = context.theme.typography;

    return FCard(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: .center,
          children: [
            Icon(FLucideIcons.folder, size: 16, color: colors.primary),
            Text(
              '${album.name} (${album.totalCount} items • ${formatBytes(album.totalBytes)})',
              style: typography.body.sm.copyWith(fontWeight: .w600),
            ),
            const SizedBox(width: 4),
            _albumTierChip('all', 'All (${album.totalCount})'),
            _albumTierChip('worst', 'Worst (${album.worstCount})'),
            _albumTierChip('bad', 'Bad (${album.badCount})'),
            _albumTierChip('average', 'Average (${album.averageCount})'),
            _albumTierChip('best', 'Best (${album.bestCount})'),
            if (album.unscoredCount > 0)
              _albumTierChip('unscored', 'Unscored (${album.unscoredCount})'),
            if (_mediaType != 'all' || _bucket != 'all')
              FBadge(
                variant: .secondary,
                child: Text('Filtered: ${_mediaType == 'photo' ? 'Photos Only' : _mediaType == 'video' ? 'Videos Only' : bucketTitle(_bucket)}'),
              ),
            FButton(
              variant: .ghost,
              size: .xs,
              mainAxisSize: .min,
              prefix: const Icon(FLucideIcons.x, size: 12),
              onPress: () => _selectFilter(album: 'all', bucket: 'all', qualityTier: 'all'),
              child: const Text('Clear Album'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildKpiRow(BuildContext context, double reclaimProgress) {
    final colors = context.theme.colors;
    final typography = context.theme.typography;

    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 760;
        final cards = [
          _kpiCard(
            context,
            title: 'Library Scanned',
            value: formatBytes(_summary.totalBytes),
            subtitle: '${_summary.totalItems} items • ${_summary.sourceMode}',
            icon: FLucideIcons.hardDrive,
            accent: const Color(0xFF3B82F6),
          ),
          _kpiCard(
            context,
            title: 'Recoverable Space',
            value: formatBytes(_summary.recoverableBytes),
            subtitle: '${_summary.pendingCleanupCount} pending review',
            icon: FLucideIcons.sparkles,
            accent: const Color(0xFFF59E0B),
          ),
          FCard(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Column(
                crossAxisAlignment: .start,
                spacing: 4,
                children: [
                  Row(
                    mainAxisAlignment: .spaceBetween,
                    children: [
                      Text('Staged for Trash', style: typography.body.xs.copyWith(color: colors.mutedForeground)),
                      Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: const Color(0x1AEF4444),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: const Icon(FLucideIcons.trash2, size: 13, color: Color(0xFFEF4444)),
                      ),
                    ],
                  ),
                  Text(
                    formatBytes(_summary.stagedTrashBytes),
                    style: typography.body.lg.copyWith(fontWeight: .w700),
                  ),
                  FDeterminateProgress(value: reclaimProgress),
                  Text(
                    '${_summary.stagedTrashCount} item(s) ready to review',
                    style: typography.body.xs.copyWith(color: colors.mutedForeground, fontSize: 11),
                  ),
                ],
              ),
            ),
          ),
          _kpiCard(
            context,
            title: 'Protected',
            value: '${_summary.protectedCount}',
            subtitle: 'Favorites, faces, albums & docs',
            icon: FLucideIcons.shieldCheck,
            accent: const Color(0xFF10B981),
          ),
        ];

        if (compact) {
          return Column(
            spacing: 8,
            children: cards.map((c) => SizedBox(width: double.infinity, child: c)).toList(),
          );
        }

        return Row(
          spacing: 10,
          children: cards.map((c) => Expanded(child: c)).toList(),
        );
      },
    );
  }

  Widget _kpiCard(
    BuildContext context, {
    required String title,
    required String value,
    required String subtitle,
    required IconData icon,
    Color? accent,
  }) {
    final colors = context.theme.colors;
    final typography = context.theme.typography;
    final tint = accent ?? colors.mutedForeground;
    return FCard(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Column(
          crossAxisAlignment: .start,
          spacing: 4,
          children: [
            Row(
              mainAxisAlignment: .spaceBetween,
              children: [
                Text(title, style: typography.body.xs.copyWith(color: colors.mutedForeground)),
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: tint.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Icon(icon, size: 13, color: tint),
                ),
              ],
            ),
            Text(value, style: typography.body.lg.copyWith(fontWeight: .w700)),
            Text(
              subtitle,
              maxLines: 1,
              overflow: .ellipsis,
              style: typography.body.xs.copyWith(color: colors.mutedForeground, fontSize: 11),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFilterToolbar(BuildContext context) => Column(
    crossAxisAlignment: .start,
    spacing: 8,
    children: [
      Wrap(
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment: .center,
        children: [
          SizedBox(
            width: 260,
            child: FTextField(
              size: .sm,
              control: .managed(
                controller: _searchController,
                onChange: (value) {
                  _searchDebounce?.cancel();
                  _searchDebounce = Timer(const Duration(milliseconds: 250), () {
                    if (!mounted) return;
                    setState(() => _searchQuery = value.text);
                    _fetchPhotos();
                  });
                },
              ),
              hint: _nlSearchActive
                  ? 'Ask anything: "smile", "crying", "dark", "one eye closed"...'
                  : 'Search album, person, date, OCR, situation...',
              prefixBuilder: (ctx, style, variants) => FTextField.prefixIconBuilder(
                ctx,
                style,
                variants,
                const Icon(FLucideIcons.search),
              ),
              clearable: (v) => v.text.isNotEmpty,
            ),
          ),
          FButton(
            variant: _nlSearchActive ? .primary : .outline,
            size: .xs,
            mainAxisSize: .min,
            prefix: const Icon(FLucideIcons.sparkles, size: 12),
            onPress: () {
              setState(() => _nlSearchActive = !_nlSearchActive);
              _fetchPhotos();
            },
            child: Text(_nlSearchActive ? 'Smart Search: ON' : 'Ask Library (NL)'),
          ),
          FButton(
            variant: .secondary,
            size: .xs,
            mainAxisSize: .min,
            prefix: const Icon(FLucideIcons.eye, size: 12),
            onPress: _askingVisually ? null : () => _askPhotosVisually(),
            child: Text(_askingVisually ? 'Inspecting Vision/AI...' : 'Visual Scan'),
          ),
          FButton(
            variant: (_startDateFilter != null || _endDateFilter != null) ? .primary : .outline,
            size: .xs,
            mainAxisSize: .min,
            prefix: const Icon(Icons.calendar_today_outlined, size: 12),
            onPress: _openDateFilterDialog,
            child: Text(
              (_startDateFilter != null || _endDateFilter != null)
                  ? 'Date: ${_startDateFilter ?? '..'}→${_endDateFilter ?? '..'}'
                  : 'Date Filter',
            ),
          ),
          _mediaChip('all', 'All Media'),
          _mediaChip('photo', 'Photos Only'),
          _mediaChip('video', 'Videos Only'),
          FButton(
            variant: _favoritesOnly ? .primary : .outline,
            size: .xs,
            mainAxisSize: .min,
            prefix: Icon(
              _favoritesOnly ? Icons.favorite : Icons.favorite_border,
              size: 12,
              color: _favoritesOnly ? null : const Color(0xFFEF4444),
            ),
            onPress: () => _selectFilter(favoritesOnly: !_favoritesOnly),
            child: Text('Favs (${_summary.favoriteCount})'),
          ),
          FButton(
            variant: _liveOnly ? .primary : .outline,
            size: .xs,
            mainAxisSize: .min,
            onPress: () => _selectFilter(liveOnly: !_liveOnly),
            child: Text('Live (${_summary.livePhotoCount})'),
          ),
          FButton(
            variant: _hasLocationOnly ? .primary : .outline,
            size: .xs,
            mainAxisSize: .min,
            prefix: const Icon(FLucideIcons.mapPin, size: 12),
            onPress: () => _selectFilter(hasLocationOnly: !_hasLocationOnly),
            child: Text('Places (${_summary.locationCount})'),
          ),
          FButton(
            variant: _nonCameraOnly ? .primary : .outline,
            size: .xs,
            mainAxisSize: .min,
            onPress: () => _selectFilter(nonCameraOnly: !_nonCameraOnly),
            child: Text('No EXIF (${_summary.nonCameraCount})'),
          ),
          if (_selectedPerson != 'all')
            FButton(
              variant: .secondary,
              size: .xs,
              mainAxisSize: .min,
              prefix: const Icon(FLucideIcons.x, size: 12),
              onPress: () => _selectFilter(person: 'all'),
              child: Text('Person: $_selectedPerson'),
            ),
          if (_activeTrip != null)
            FButton(
              variant: .secondary,
              size: .xs,
              mainAxisSize: .min,
              prefix: const Icon(FLucideIcons.x, size: 12),
              onPress: () => _selectFilter(clearTrip: true),
              child: Text('Trip: ${_activeTrip!.title}'),
            ),
          FButton(
            variant: _selectMode ? .primary : .outline,
            size: .xs,
            mainAxisSize: .min,
            prefix: const Icon(FLucideIcons.check, size: 12),
            onPress: () => setState(() => _selectMode = !_selectMode),
            child: Text(_selectMode ? 'Select: ON' : 'Multi-Select'),
          ),
          FButton(
            variant: _showMoreFilters ? .secondary : .outline,
            size: .xs,
            mainAxisSize: .min,
            prefix: Icon(_showMoreFilters ? FLucideIcons.chevronUp : FLucideIcons.slidersHorizontal, size: 12),
            onPress: () => setState(() => _showMoreFilters = !_showMoreFilters),
            child: Text(_showMoreFilters ? 'Less Tools' : 'More Tools'),
          ),
          if (_selectedYear != 'all')
            FButton(
              variant: .secondary,
              size: .xs,
              mainAxisSize: .min,
              prefix: const Icon(FLucideIcons.x, size: 12),
              onPress: () => _selectFilter(year: 'all'),
              child: Text('Year: $_selectedYear'),
            ),
          if (_hasActiveFilters)
            FButton(
              variant: .ghost,
              size: .xs,
              mainAxisSize: .min,
              prefix: const Icon(FLucideIcons.rotateCcw, size: 12),
              onPress: _resetAllFilters,
              child: const Text('Reset All'),
            ),
        ],
      ),
      if (_showMoreFilters || _nlSearchActive)
        Wrap(
          spacing: 6,
          runSpacing: 6,
          crossAxisAlignment: .center,
          children: [
            FButton(
              variant: .outline,
              size: .xs,
              mainAxisSize: .min,
              prefix: const Icon(FLucideIcons.sparkles, size: 12),
              onPress: _analyzingBatch ? null : () => _analyzeBatch(),
              child: Text(_analyzingBatch ? 'Running OCR/AI...' : 'Run OCR/AI (Top 12)'),
            ),
            if (_indexJob?.running == true) ...[
              FBadge(
                variant: .secondary,
                child: Text(
                  'Indexing ${_indexJob!.processed}/${_indexJob!.total} (${_indexJob!.percent.toStringAsFixed(1)}%)'
                  '${_indexJob!.etaSeconds != null ? ' • ETA ${_indexJob!.etaSeconds!.round()}s' : ''}',
                ),
              ),
              FButton(
                variant: .destructive,
                size: .xs,
                mainAxisSize: .min,
                prefix: const Icon(FLucideIcons.square, size: 12),
                onPress: _stopIndexJob,
                child: const Text('Stop'),
              ),
            ] else ...[
              FButton(
                variant: .outline,
                size: .xs,
                mainAxisSize: .min,
                prefix: const Icon(FLucideIcons.layers, size: 12),
                onPress: () => _startIndexJob(500),
                child: Text(
                  _visualStats != null
                      ? 'Index 500 (${_visualStats!.indexedPhotos}/${_visualStats!.totalPhotos})'
                      : 'Index 500',
                ),
              ),
              FButton(
                variant: .secondary,
                size: .xs,
                mainAxisSize: .min,
                prefix: const Icon(FLucideIcons.sparkles, size: 12),
                onPress: () => _startIndexJob(0),
                child: const Text('Index All Photos'),
              ),
            ],
            const SizedBox(width: 4),
            Text(
              'Ask Examples:',
              style: context.theme.typography.body.xs.copyWith(color: context.theme.colors.mutedForeground),
            ),
            for (final sample in const [
              'smile photos',
              'crying photos',
              'dark photos',
              'one eye closed',
              'eyes closed',
              'awkward face',
              'tilted horizon',
              'group shots',
              'surprised',
              'food & dinner',
              'receipts',
            ])
              FButton(
                variant: _nlSearchActive && _searchQuery == sample ? .secondary : .outline,
                size: .xs,
                mainAxisSize: .min,
                onPress: () {
                  setState(() {
                    _nlSearchActive = true;
                    _searchQuery = sample;
                    _searchController.text = sample;
                  });
                  _fetchPhotos();
                },
                child: Text(sample),
              ),
          ],
        ),
      if (_nlSearchActive)
        Wrap(
          spacing: 6,
          runSpacing: 6,
          crossAxisAlignment: .center,
          children: [
            Text(
              'Outfit Color:',
              style: context.theme.typography.body.xs.copyWith(color: context.theme.colors.mutedForeground),
            ),
            for (final (label, swatch) in const [
              ('Orange', Color(0xFFF97316)),
              ('Red', Color(0xFFEF4444)),
              ('Yellow', Color(0xFFEAB308)),
              ('Green', Color(0xFF22C55E)),
              ('Blue', Color(0xFF3B82F6)),
              ('Pink', Color(0xFFEC4899)),
              ('Purple', Color(0xFFA855F7)),
              ('Black', Color(0xFF1F2937)),
              ('White', Color(0xFFF8FAFC)),
              ('Brown', Color(0xFF92400E)),
              ('Grey', Color(0xFF6B7280)),
            ])
              FButton(
                variant: .outline,
                size: .xs,
                mainAxisSize: .min,
                prefix: Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    color: swatch,
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white24),
                  ),
                ),
                onPress: () {
                  final colorWord = label.toLowerCase();
                  final q = _selectedPerson != 'all'
                      ? '$_selectedPerson $colorWord shirt'
                      : '$colorWord shirt';
                  setState(() {
                    _nlSearchActive = true;
                    _searchQuery = q;
                    _searchController.text = q;
                  });
                  _fetchPhotos();
                },
                child: Text(label),
              ),
          ],
        ),
      if (_nlSearchActive && _nlInterpreted.isNotEmpty)
        Wrap(
          spacing: 6,
          runSpacing: 6,
          crossAxisAlignment: .center,
          children: [
            Text(
              'Interpreted:',
              style: context.theme.typography.body.xs.copyWith(color: context.theme.colors.mutedForeground),
            ),
            for (final token in _nlInterpreted)
              FBadge(variant: .secondary, child: Text(token)),
            if (_searchQuery.trim().length >= 2)
              FButton(
                variant: .outline,
                size: .xs,
                mainAxisSize: .min,
                prefix: const Icon(FLucideIcons.bookmarkPlus, size: 12),
                onPress: _saveCurrentAsRecipe,
                child: const Text('Save Recipe'),
              ),
          ],
        ),
      Wrap(
        spacing: 6,
        runSpacing: 6,
        crossAxisAlignment: .center,
        children: [
          _tierChip('all', 'All Quality'),
          _tierChip('worst', 'Worst'),
          _tierChip('bad', 'Bad'),
          _tierChip('average', 'Average'),
          _tierChip('best', 'Best'),
          _tierChip('unscored', 'Unscored'),
          const SizedBox(width: 8),
          _sortChip('roi', 'Top Space Savers'),
          _sortChip('size', 'Largest'),
          _sortChip('worst_score', 'Worst First'),
          _sortChip('best_score', 'Best First'),
          _sortChip('newest', 'Newest'),
          _sortChip('oldest', 'Oldest'),
          const SizedBox(width: 8),
          FButton.icon(
            variant: _viewMode == 'grid' ? .primary : .outline,
            size: .xs,
            semanticsLabel: 'Comfortable Grid',
            onPress: () {
              setState(() => _viewMode = 'grid');
              _api.updatePreferences(viewMode: 'grid').catchError((_) => const AppPreferences());
            },
            child: const Icon(Icons.grid_view, size: 14),
          ),
          FButton.icon(
            variant: _viewMode == 'compact' ? .primary : .outline,
            size: .xs,
            semanticsLabel: 'Compact Photos Wall',
            onPress: () {
              setState(() => _viewMode = 'compact');
              _api.updatePreferences(viewMode: 'compact').catchError((_) => const AppPreferences());
            },
            child: const Icon(Icons.apps, size: 14),
          ),
          FButton.icon(
            variant: _viewMode == 'list' ? .primary : .outline,
            size: .xs,
            semanticsLabel: 'List View',
            onPress: () {
              setState(() => _viewMode = 'list');
              _api.updatePreferences(viewMode: 'list').catchError((_) => const AppPreferences());
            },
            child: const Icon(Icons.view_list, size: 14),
          ),
          if (_qualityTier == 'worst' && _items.isNotEmpty)
            FButton(
              variant: .destructive,
              size: .xs,
              mainAxisSize: .min,
              onPress: () => _setBatchTriage(
                _items.where((i) => i.triageStatus != 'protect').map((i) => i.uuid).toList(),
                'trash',
              ),
              child: const Text('Trash All Worst in View'),
            ),
        ],
      ),
      if (_hasActiveFilters) _buildActiveFilterChips(context),
    ],
  );

  Widget _buildActiveFilterChips(BuildContext context) {
    final chips = <Widget>[];
    void addChip(String label, VoidCallback onRemove) {
      chips.add(
        FButton(
          variant: .secondary,
          size: .xs,
          mainAxisSize: .min,
          prefix: const Icon(FLucideIcons.x, size: 11),
          onPress: onRemove,
          child: Text(label),
        ),
      );
    }

    if (_bucket != 'all') {
      addChip('Queue: ${bucketTitle(_bucket)}', () => _selectFilter(bucket: 'all'));
    }
    if (_qualityTier != 'all') {
      addChip('Tier: ${qualityTierLabel(_qualityTier)}', () => _selectFilter(qualityTier: 'all'));
    }
    if (_mediaType != 'all') {
      addChip(_mediaType == 'photo' ? 'Photos Only' : 'Videos Only', () => _selectFilter(mediaType: 'all'));
    }
    if (_favoritesOnly) {
      addChip('Favorites', () => _selectFilter(favoritesOnly: false));
    }
    if (_liveOnly) {
      addChip('Live Photos', () => _selectFilter(liveOnly: false));
    }
    if (_hasLocationOnly) {
      addChip('Has Location', () => _selectFilter(hasLocationOnly: false));
    }
    if (_missingLocationOnly) {
      addChip('No Location', () => _selectFilter(missingLocationOnly: false));
    }
    if (_unAlbumedOnly) {
      addChip('Un-albumed', () => _selectFilter(unAlbumedOnly: false));
    }
    if (_noPeopleOnly) {
      addChip('No People', () => _selectFilter(noPeopleOnly: false));
    }
    if (_noDateOnly) {
      addChip('No Date', () => _selectFilter(noDateOnly: false));
    }
    if (_nonCameraOnly) {
      addChip('No EXIF', () => _selectFilter(nonCameraOnly: false));
    }
    if (_selectedAlbum != 'all') {
      addChip('Album: $_selectedAlbum', () => _selectFilter(album: 'all'));
    }
    if (_selectedPerson != 'all') {
      addChip('Person: $_selectedPerson', () => _selectFilter(person: 'all'));
    }
    if (_selectedYear != 'all') {
      addChip('Year: $_selectedYear', () => _selectFilter(year: 'all'));
    }
    if (_startDateFilter != null || _endDateFilter != null) {
      addChip('Date: ${_startDateFilter ?? '..'}→${_endDateFilter ?? '..'}', () => _selectFilter(clearDates: true));
    }
    if (_activeTrip != null) {
      addChip('Trip: ${_activeTrip!.title}', () => _selectFilter(clearTrip: true));
    }
    if (_triageFilter != 'all') {
      addChip('Status: $_triageFilter', () => _selectFilter(triageFilter: 'all'));
    }
    if (_searchQuery.trim().isNotEmpty) {
      addChip('Search: "${_searchQuery.trim()}"', () {
        _searchController.clear();
        setState(() {
          _searchQuery = '';
          _nlSearchActive = false;
          _nlInterpreted = const [];
        });
        _fetchPhotos();
      });
    }
    if (_sort != 'roi') {
      addChip('Sort: $_sort', () {
        setState(() => _sort = 'roi');
        _fetchPhotos();
      });
    }

    if (chips.isEmpty) return const SizedBox.shrink();

    return Wrap(
      spacing: 6,
      runSpacing: 6,
      crossAxisAlignment: .center,
      children: [
        Text(
          'Active:',
          style: context.theme.typography.body.xs.copyWith(
            color: context.theme.colors.mutedForeground,
            fontWeight: .w600,
          ),
        ),
        ...chips,
        FButton(
          variant: .outline,
          size: .xs,
          mainAxisSize: .min,
          prefix: const Icon(FLucideIcons.bookmarkPlus, size: 11),
          onPress: _saveCurrentAsSmartAlbum,
          child: const Text('Save as Smart Album'),
        ),
      ],
    );
  }

  Widget _mediaChip(String value, String label) => FButton(
    variant: _mediaType == value ? .primary : .outline,
    size: .xs,
    mainAxisSize: .min,
    onPress: () => _selectFilter(mediaType: value),
    child: Text(label),
  );

  Widget _albumTierChip(String value, String label) => FButton(
    variant: _qualityTier == value ? .primary : .outline,
    size: .xs,
    mainAxisSize: .min,
    onPress: () => _selectFilter(qualityTier: value, bucket: 'all', mediaType: 'all'),
    child: Text(label),
  );

  Widget _tierChip(String value, String label) => FButton(
    variant: _qualityTier == value ? .primary : .outline,
    size: .xs,
    mainAxisSize: .min,
    onPress: () => _selectFilter(qualityTier: value),
    child: Text(label),
  );

  Widget _sortChip(String value, String label) => FButton(
    variant: _sort == value ? .primary : .outline,
    size: .xs,
    mainAxisSize: .min,
    onPress: () {
      setState(() {
        _sort = value;
        _nlSearchActive = false;
        _nlInterpreted = const [];
      });
      _api.updatePreferences(defaultSort: value).catchError((_) => const AppPreferences());
      _fetchPhotos();
    },
    child: Text(label),
  );

  Widget _buildUnscannedState(BuildContext context) {
    final colors = context.theme.colors;
    final typography = context.theme.typography;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: FCard(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: .min,
              crossAxisAlignment: .start,
              spacing: 16,
              children: [
                Row(
                  spacing: 14,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFF3B82F6), Color(0xFF8B5CF6)],
                        ),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: const Icon(FLucideIcons.sparkles, size: 22, color: Colors.white),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: .start,
                        spacing: 2,
                        children: [
                          Text(
                            'Ready to Inspect Your Library',
                            style: typography.display.sm.copyWith(fontWeight: .w700),
                          ),
                          Text(
                            '100% local & read-only toward Photos.sqlite',
                            style: typography.body.xs.copyWith(color: colors.mutedForeground),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                Text(
                  'Scan Apple Photos read-only using osxphotos to rank blurry shots, large videos, '
                  'burst extras, and screenshots by recoverable iCloud space — or try Demo Mode first.',
                  style: typography.body.sm.copyWith(color: colors.mutedForeground),
                ),
                const Column(
                  crossAxisAlignment: .start,
                  spacing: 6,
                  children: [
                    Text('• Never modifies Photos.sqlite — deletes go to Recently Deleted (30 days)'),
                    Text('• Anti-Regret protects Favorites, recognized faces, albums & receipts'),
                    Text('• Instant Best Moments, Smart Search, World Map & safe iCloud Upload'),
                  ],
                ),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    FButton(
                      variant: .primary,
                      size: .sm,
                      mainAxisSize: .min,
                      prefix: const Icon(FLucideIcons.refreshCw, size: 15),
                      onPress: _scanning ? null : () => _runScan('auto'),
                      child: Text(_scanning ? 'Scanning...' : 'Scan Apple Photos'),
                    ),
                    FButton(
                      variant: .outline,
                      size: .sm,
                      mainAxisSize: .min,
                      onPress: _scanning ? null : () => _runScan('demo'),
                      child: const Text('Load Demo Library'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDisconnectedState(BuildContext context) {
    final colors = context.theme.colors;
    final typography = context.theme.typography;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: FCard(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: .min,
              crossAxisAlignment: .start,
              spacing: 14,
              children: [
                FAlert(
                  variant: .destructive,
                  title: const Text('Backend Not Reachable'),
                  subtitle: Text(_connectionError ?? 'Could not connect to ${_api.baseUrl}'),
                ),
                Text(
                  'Start the FastAPI backend in your Mac Terminal:',
                  style: typography.body.sm.copyWith(fontWeight: .w600),
                ),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: colors.muted,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: colors.border),
                  ),
                  child: SelectableText(
                    'cd /Users/sunil/IdeaProjects/dev-projects/dev-osx-photos/backend\nuv run backend',
                    style: typography.body.xs,
                  ),
                ),
                FButton(
                  variant: .primary,
                  size: .sm,
                  mainAxisSize: .min,
                  prefix: const Icon(FLucideIcons.refreshCw, size: 15),
                  onPress: _loadInitial,
                  child: const Text('Retry Connection'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DateFilterDialog extends StatefulWidget {
  final String initialStart;
  final String initialEnd;
  final VoidCallback onClear;
  final void Function(String? start, String? end) onApply;

  const _DateFilterDialog({
    required this.initialStart,
    required this.initialEnd,
    required this.onClear,
    required this.onApply,
  });

  @override
  State<_DateFilterDialog> createState() => _DateFilterDialogState();
}

class _DateFilterDialogState extends State<_DateFilterDialog> {
  static final RegExp _isoDateRe = RegExp(r'^\d{4}-\d{2}-\d{2}$');
  late final TextEditingController _startCtrl = TextEditingController(text: widget.initialStart);
  late final TextEditingController _endCtrl = TextEditingController(text: widget.initialEnd);
  String? _error;

  @override
  void dispose() {
    _startCtrl.dispose();
    _endCtrl.dispose();
    super.dispose();
  }

  String _fmt(DateTime dt) {
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  void _setPreset(DateTime start, DateTime end) {
    setState(() {
      _startCtrl.text = _fmt(start);
      _endCtrl.text = _fmt(end);
      _error = null;
    });
  }

  void _apply() {
    final s = _startCtrl.text.trim();
    final e = _endCtrl.text.trim();
    if (s.isNotEmpty && !_isoDateRe.hasMatch(s)) {
      setState(() => _error = 'From Date must use YYYY-MM-DD format.');
      return;
    }
    if (e.isNotEmpty && !_isoDateRe.hasMatch(e)) {
      setState(() => _error = 'To Date must use YYYY-MM-DD format.');
      return;
    }
    if (s.isNotEmpty && e.isNotEmpty && s.compareTo(e) > 0) {
      setState(() => _error = 'From Date must be on or before To Date.');
      return;
    }
    Navigator.of(context).pop();
    widget.onApply(s.isEmpty ? null : s, e.isEmpty ? null : e);
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final colors = context.theme.colors;
    final typography = context.theme.typography;

    return FDialog(
      constraints: const BoxConstraints(minWidth: 380, maxWidth: 480),
      builder: (context, _) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: .min,
          crossAxisAlignment: .stretch,
          spacing: 12,
          children: [
            Text(
              'Filter by Date Range',
              style: typography.display.sm.copyWith(fontWeight: .w600),
            ),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                FButton(
                  variant: .outline,
                  size: .xs,
                  mainAxisSize: .min,
                  onPress: () => _setPreset(now.subtract(const Duration(days: 6)), now),
                  child: const Text('Last 7 Days'),
                ),
                FButton(
                  variant: .outline,
                  size: .xs,
                  mainAxisSize: .min,
                  onPress: () => _setPreset(now.subtract(const Duration(days: 29)), now),
                  child: const Text('Last 30 Days'),
                ),
                FButton(
                  variant: .outline,
                  size: .xs,
                  mainAxisSize: .min,
                  onPress: () => _setPreset(DateTime(now.year, now.month, 1), now),
                  child: const Text('This Month'),
                ),
                FButton(
                  variant: .outline,
                  size: .xs,
                  mainAxisSize: .min,
                  onPress: () => _setPreset(DateTime(now.year, 1, 1), now),
                  child: const Text('This Year'),
                ),
                FButton(
                  variant: .outline,
                  size: .xs,
                  mainAxisSize: .min,
                  onPress: () => _setPreset(DateTime(2025, 1, 1), DateTime(2025, 12, 31)),
                  child: const Text('2025'),
                ),
                FButton(
                  variant: .outline,
                  size: .xs,
                  mainAxisSize: .min,
                  onPress: () => _setPreset(DateTime(2024, 1, 1), DateTime(2024, 12, 31)),
                  child: const Text('2024'),
                ),
              ],
            ),
            FTextField(
              control: .managed(controller: _startCtrl),
              label: const Text('From Date (YYYY-MM-DD)'),
              hint: '2025-01-01',
              onSubmit: (_) => _apply(),
            ),
            FTextField(
              control: .managed(controller: _endCtrl),
              label: const Text('To Date (YYYY-MM-DD)'),
              hint: '2025-01-31',
              onSubmit: (_) => _apply(),
            ),
            if (_error != null)
              Text(
                _error!,
                style: typography.body.xs.copyWith(color: colors.destructive),
              ),
            Row(
              mainAxisAlignment: .end,
              spacing: 8,
              children: [
                FButton(
                  variant: .outline,
                  size: .sm,
                  mainAxisSize: .min,
                  onPress: () {
                    Navigator.of(context).pop();
                    widget.onClear();
                  },
                  child: const Text('Clear'),
                ),
                FButton(
                  variant: .primary,
                  size: .sm,
                  mainAxisSize: .min,
                  onPress: _apply,
                  child: const Text('Apply Date Filter'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
