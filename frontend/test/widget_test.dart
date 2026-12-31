import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import 'package:dev_osx_photos/main.dart';
import 'package:dev_osx_photos/models/photo_models.dart';
import 'package:dev_osx_photos/pages/dashboard_page.dart';
import 'package:dev_osx_photos/services/api_client.dart';
import 'package:dev_osx_photos/widgets/album_suggestions_view.dart';
import 'package:dev_osx_photos/widgets/analytics_goal_view.dart';
import 'package:dev_osx_photos/widgets/best_moments_view.dart';
import 'package:dev_osx_photos/widgets/clusters_view.dart';
import 'package:dev_osx_photos/widgets/command_palette_dialog.dart';
import 'package:dev_osx_photos/widgets/discover_backup_view.dart';
import 'package:dev_osx_photos/widgets/easy_wins_view.dart';
import 'package:dev_osx_photos/widgets/multi_compare_dialog.dart';
import 'package:dev_osx_photos/widgets/people_faces_view.dart';
import 'package:dev_osx_photos/widgets/photo_card.dart';
import 'package:dev_osx_photos/widgets/power_hub_view.dart';
import 'package:dev_osx_photos/widgets/quick_clean_view.dart';
import 'package:dev_osx_photos/widgets/skeleton_grid.dart';
import 'package:dev_osx_photos/widgets/slideshow_dialog.dart';
import 'package:dev_osx_photos/widgets/storage_rescue_view.dart';
import 'package:dev_osx_photos/widgets/studio_view.dart';
import 'package:dev_osx_photos/widgets/trash_review_dialog.dart';
import 'package:dev_osx_photos/widgets/upload_photos_view.dart';
import 'package:dev_osx_photos/widgets/video_frame_dialog.dart';
import 'package:dev_osx_photos/widgets/video_shrink_dialog.dart';
import 'package:dev_osx_photos/widgets/world_map_view.dart';

class _FakeApiClient extends PhotosApiClient {
  @override
  Future<LibrarySummary> getSummary() async => LibrarySummary.empty();

  @override
  Future<List<AlbumSummary>> listAlbums() async => const [];
}

void main() {
  testWidgets('renders unscanned state cleanly', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => FTheme(
          data: FTheme.neutral.light.desktop,
          child: FToaster(child: child!),
        ),
        home: DashboardPage(
          themeMode: ThemeMode.system,
          onCycleTheme: () {},
          apiClient: _FakeApiClient(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Ready to Inspect Your Library'), findsOneWidget);
    expect(find.text('Scan Apple Photos'), findsWidgets);
  });

  testWidgets('PhotoCard renders inside FScaffold with selection checkbox', (tester) async {
    const sample = PhotoItem(
      uuid: 'TEST-1',
      filename: 'IMG_2267.MOV',
      mediaType: 'video',
      dateIso: '2026-01-22T10:00:00Z',
      sizeBytes: 3924000000,
      isFavorite: false,
      isScreenshot: false,
      isBurst: false,
      albums: ['Goa Trip'],
      persons: [],
      labels: [],
      scores: ScoreBreakdown(overall: 0.21),
      qualityBucket: 'large_video',
      qualityTier: 'bad',
      cleanupReasons: ['Large video (3742.2 MB)'],
      protectedReasons: [],
      roiScore: 5987.5,
      triageStatus: 'pending',
      hasLocalPreview: false,
      docCategory: 'receipt_bill',
      aiCaption: 'Smiling portrait with receipt visible.',
      visualTags: ['one_eye_closed'],
    );

    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => FTheme(
          data: FTheme.neutral.dark.desktop,
          child: child!,
        ),
        home: FScaffold(
          child: SizedBox(
            width: 280,
            height: 360,
            child: PhotoCard(
              item: sample,
              thumbnailUrl: '',
              selectMode: true,
              isSelected: true,
              onToggleSelect: () {},
              onInspect: () {},
              onSetTriage: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.text('IMG_2267.MOV'), findsOneWidget);
    expect(find.text('receipt_bill'), findsOneWidget);
    expect(find.text('1 EYE CLOSED'), findsOneWidget);
  });

  testWidgets('ClustersView and AnalyticsGoalView render cleanly', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => FTheme(
          data: FTheme.neutral.dark.desktop,
          child: child!,
        ),
        home: FScaffold(
          child: ClustersView(
            clusters: const [],
            totalRecoverableBytes: 0,
            loading: false,
            building: false,
            aiConfig: const AiConfig(),
            thumbnailUrlBuilder: (_) => '',
            onBuildClusters: () {},
            onTrashExtras: (_) {},
            onAiPick: (_) {},
            onInspectItem: (_, _) {},
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Find Duplicate Clusters'), findsWidgets);

    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => FTheme(
          data: FTheme.neutral.dark.desktop,
          child: child!,
        ),
        home: FScaffold(
          child: AnalyticsGoalView(
            summary: const LibrarySummary(
              sourceMode: 'demo',
              totalItems: 26,
              totalBytes: 5000000000,
              recoverableBytes: 1200000000,
              stagedTrashCount: 0,
              stagedTrashBytes: 0,
              keptCount: 0,
              protectedCount: 2,
              pendingCleanupCount: 10,
              livePhotoCount: 4,
              liveVideoBytes: 24000000,
              nonCameraCount: 3,
              buckets: [],
            ),
            years: const [
              YearStats(
                year: '2025',
                totalCount: 100,
                totalBytes: 5000000000,
                recoverableBytes: 1200000000,
                worstCount: 10,
                badCount: 20,
                averageCount: 40,
                bestCount: 30,
              ),
            ],
            trips: const [
              TripSummary(
                tripId: 'trip-1',
                title: 'Goa · Jan 2025',
                placeName: 'Goa, India',
                startDate: '2025-01-12',
                endDate: '2025-01-14',
                totalCount: 5,
                totalBytes: 120000000,
                recoverableBytes: 40000000,
                worstCount: 1,
                badCount: 1,
                bestCount: 2,
              ),
            ],
            auditLog: const AuditLogOutcome(
              totalDeletedCount: 2,
              totalReclaimedBytes: 5000000,
              entries: [],
            ),
            visualStats: const VisualStats(
              totalPhotos: 100,
              indexedPhotos: 42,
              indexedPercent: 42.0,
              tagCounts: {'smiling': 12, 'crying_or_distressed': 2, 'one_eye_closed': 1},
            ),
            recipes: const [
              SmartRecipe(
                id: 1,
                name: 'Blinking & One Eye Closed',
                query: 'one eye closed',
                description: 'Find blink/awkward frames.',
              ),
            ],
            plan: null,
            loading: false,
            onSelectYear: (_) {},
            onSelectTrip: (_) {},
            onSelectLivePhotos: () {},
            onStartIndexJob: (_) async {},
            onStopIndexJob: () async {},
            onRunRecipeQuery: (_) {},
            onDeleteRecipe: (_) async {},
            onExportAuditCsv: () {},
            onGeneratePlan: (_, _, _, _, _, _) async {},
            onMarkPlanTrash: (_) async {},
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Visual Expression & Lighting Indexer'), findsOneWidget);
    expect(find.text('Smile (12)'), findsOneWidget);
    expect(find.text('Smart Cleanup Recipes'), findsOneWidget);
    expect(find.text('Blinking & One Eye Closed'), findsOneWidget);
    expect(find.text('Storage Rescue Goal Mode'), findsOneWidget);
    expect(find.text('2025'), findsOneWidget);
    expect(find.text('Live Photo Storage Analyzer'), findsOneWidget);
    expect(find.text('Goa · Jan 2025'), findsOneWidget);
    expect(find.text('Deletion Audit Log'), findsOneWidget);
    expect(find.text('Export CSV'), findsOneWidget);
  });

  testWidgets('app root builds cleanly', (tester) async {
    await tester.pumpWidget(DevOsxPhotosApp(apiClient: _FakeApiClient()));
    await tester.pumpAndSettle();
    expect(find.byType(DashboardPage), findsOneWidget);
  });

  testWidgets('BestMomentsView renders ranked person picks cleanly', (tester) async {
    const sample = PhotoItem(
      uuid: 'BEST-1',
      filename: 'IMG_ANJALI.HEIC',
      mediaType: 'photo',
      dateIso: '2026-10-12T10:00:00Z',
      sizeBytes: 2400000,
      isFavorite: true,
      isScreenshot: false,
      isBurst: false,
      albums: ['Family'],
      persons: ['Anjali Akka'],
      labels: ['Smiling'],
      scores: ScoreBreakdown(overall: 0.85, curation: 0.9),
      qualityBucket: 'keeper',
      qualityTier: 'best',
      cleanupReasons: [],
      protectedReasons: ['Favorite'],
      roiScore: 0,
      triageStatus: 'keep',
      hasLocalPreview: true,
      visualTags: ['smiling'],
    );
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => FTheme(
          data: FTheme.neutral.dark.desktop,
          child: child!,
        ),
        home: FScaffold(
          child: BestMomentsView(
            persons: const [
              PersonSummary(name: 'Anjali Akka', totalCount: 42, totalBytes: 90000000),
            ],
            outcome: const BestPhotosOutcome(
              person: 'Anjali Akka',
              totalCandidates: 42,
              picks: [
                BestPhotoPick(
                  item: sample,
                  beautyScore: 96,
                  highlights: ['Favorite', 'Smiling', 'Sharp Quality'],
                ),
              ],
            ),
            selectedPerson: 'Anjali Akka',
            includeVideos: false,
            loading: false,
            thumbnailUrlBuilder: (_) => '',
            onSearchPerson: (_, {includeVideos}) {},
            onInspectItem: (_, _) {},
            onOpenInPhotos: (_) {},
            onSetTriage: (_, _) async {},
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Best Moments & Status Picks'), findsOneWidget);
    expect(find.text('#1 Top Pick'), findsOneWidget);
    expect(find.text('96/100 • Status Ready'), findsOneWidget);
    expect(find.text('Anjali Akka (42)'), findsOneWidget);
    expect(find.text('IMG_ANJALI.HEIC'), findsOneWidget);
  });

  testWidgets('UploadPhotosView renders duplicate check flow cleanly', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => FTheme(
          data: FTheme.neutral.dark.desktop,
          child: FToaster(child: child!),
        ),
        home: FScaffold(
          child: UploadPhotosView(
            isDemo: true,
            onPickPaths: (mode) async => (
              cancelled: false,
              folderPath: mode == 'folder' ? '/tmp/test' : null,
              filePaths: mode == 'files' ? const ['/tmp/test/new.jpg'] : const <String>[],
            ),
            onCheckFiles: (_) async => const UploadCheckOutcome(
              sourceDir: null,
              newCount: 1,
              duplicateCount: 0,
              candidates: [
                UploadCandidate(
                  filePath: '/tmp/test/new.jpg',
                  filename: 'new.jpg',
                  sizeBytes: 102400,
                  mediaType: 'photo',
                  status: 'new',
                ),
              ],
            ),
            onCheckFolder: (_) async => const UploadCheckOutcome(
              sourceDir: '/tmp/test',
              newCount: 1,
              duplicateCount: 1,
              candidates: [
                UploadCandidate(
                  filePath: '/tmp/test/new.jpg',
                  filename: 'new.jpg',
                  sizeBytes: 102400,
                  mediaType: 'photo',
                  status: 'new',
                ),
                UploadCandidate(
                  filePath: '/tmp/test/dup.jpg',
                  filename: 'dup.jpg',
                  sizeBytes: 204800,
                  mediaType: 'photo',
                  status: 'duplicate',
                  duplicate: UploadDuplicateMatch(
                    uuid: 'EXIST-1',
                    filename: 'dup.jpg',
                    dateIso: '2026-01-01T00:00:00Z',
                    sizeBytes: 204800,
                    matchReason: 'Exact match (same name & file size)',
                  ),
                ),
              ],
            ),
            onCommitUpload: ({required actions, targetAlbum, deleteLocalAfterImport = false}) async =>
                const UploadCommitOutcome(importedCount: 1, skippedCount: 1, simulated: true, message: 'OK'),
            thumbnailUrlBuilder: (_) => '',
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Upload to iCloud Photos'), findsOneWidget);
    expect(find.text('Choose Files...'), findsOneWidget);
    expect(find.text('Choose Folder...'), findsOneWidget);
    expect(find.text('Scan & Check Duplicates'), findsOneWidget);

    await tester.tap(find.text('Scan & Check Duplicates'));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -350));
    await tester.pumpAndSettle();
    expect(find.text('1 item(s) already exist in your library'), findsOneWidget);
    expect(find.text('Skip All'), findsOneWidget);
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -400));
    await tester.pumpAndSettle();
    expect(find.text('Already Exists'), findsOneWidget);
    expect(find.text('Replace (Safe)'), findsOneWidget);

    final uploadBtn = find.text('Upload 1 Item(s) (1 skipped)');
    await tester.ensureVisible(uploadBtn);
    await tester.pumpAndSettle();
    await tester.tap(uploadBtn);
    await tester.pumpAndSettle();
    expect(find.text('Demo Upload Complete'), findsOneWidget);
    expect(find.text('Upload 1 Item(s) (1 skipped)'), findsNothing);
  });

  testWidgets('DiscoverBackupView renders forecast, places, backup and vault cards', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => FTheme(
          data: FTheme.neutral.dark.desktop,
          child: child!,
        ),
        home: FScaffold(
          child: DiscoverBackupView(
            forecast: const StorageForecast(
              currentBytes: 100000000000,
              avgMonthlyBytes: 5000000000,
              nextTierLabel: '200 GB',
              nextTierBytes: 214748364800,
              monthsUntilFull: 20.0,
              monthlyTrend: [MonthlyGrowthPoint(month: '2026-11', count: 50, addedBytes: 5000000000)],
            ),
            places: const [PlaceSummary(placeName: 'Goa, India', count: 25, totalBytes: 800000000)],
            vaultDocs: const VaultDocsOutcome(totalCount: 3, totalBytes: 12000000),
            loading: false,
            thumbnailUrlBuilder: (_) => '',
            onSelectPlace: (_) {},
            onInspectItem: (_, _) {},
            onCheckBackupPlan: (_) async {},
            onRunBackup: (_) async {},
            onBackupVault: (_) async {},
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Storage Forecast & Monthly Trend'), findsOneWidget);
    expect(find.text('On This Day Throwbacks'), findsOneWidget);
    expect(find.text('Places & Locations (1)'), findsOneWidget);
    expect(find.text('Incremental SSD / Folder Backup (YYYY/MM)'), findsOneWidget);
    expect(find.text('Protected Vault — Sensitive Docs & Receipts'), findsOneWidget);
  });

  testWidgets('StudioView renders together, storyteller, auto-organize, and cache cards', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => FTheme(
          data: FTheme.neutral.dark.desktop,
          child: child!,
        ),
        home: FScaffold(
          child: StudioView(
            persons: const [PersonSummary(name: 'Maya', totalCount: 10, totalBytes: 50000000)],
            albumSuggestions: const AlbumSuggestionsOutcome(
              totalUnAlbumed: 5,
              suggestions: [
                SuggestedAlbum(
                  suggestionId: 's1',
                  title: 'Receipts & Important Docs',
                  reason: 'OCR',
                  count: 2,
                  totalBytes: 4000000,
                ),
              ],
            ),
            cacheStats: const CacheStats(
              totalBytes: 2048000,
              buckets: [
                CacheBucketStats(
                  bucket: 'videos',
                  label: 'Video Proxies',
                  fileCount: 1,
                  totalBytes: 2048000,
                ),
              ],
            ),
            deleteReadiness: const DeleteReadiness(totalCount: 3, safeScore: 95, flaggedCount: 0),
            loading: false,
            thumbnailUrlBuilder: (_) => '',
            onLoadTogether: (_) async {},
            onGenerateStory: (_, _) async {},
            onClearCache: (_) async {},
            onInspectItem: (_, _) {},
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Together With (Shared Memories & Timeline)'), findsOneWidget);
    expect(find.text('Memory Storyteller (Auto Recap)'), findsOneWidget);
    expect(find.text('Auto-Organize Inbox (Suggested Albums)'), findsOneWidget);
    expect(find.text('Safe Delete Readiness & Local Cache Manager'), findsOneWidget);
  });

  testWidgets('PeopleFacesView renders visible and hidden people tabs cleanly', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => FTheme(
          data: FTheme.neutral.dark.desktop,
          child: child!,
        ),
        home: FScaffold(
          child: PeopleFacesView(
            gallery: const PeopleGalleryOutcome(
              visibleCount: 1,
              hiddenCount: 1,
              people: [
                PersonProfile(
                  name: 'Anjali Akka',
                  displayName: 'Anjali Akka',
                  visibility: 'visible',
                  totalCount: 40,
                  totalBytes: 80000000,
                  bestCount: 12,
                ),
                PersonProfile(
                  name: 'Old Contact',
                  displayName: 'Old Contact',
                  visibility: 'hidden_permanent',
                  totalCount: 5,
                  totalBytes: 10000000,
                ),
              ],
            ),
            includeUnknown: false,
            loading: false,
            faceUrlBuilder: (_) => '',
            onToggleIncludeUnknown: (_) {},
            onSetVisibility: (_, _) async {},
            onOpenBestMoments: (_) {},
            onOpenInPhotos: (_) {},
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('People & Faces Gallery'), findsOneWidget);
    expect(find.text('Visible People (1)'), findsOneWidget);
    expect(find.text('Hidden Persons (1)'), findsOneWidget);
    expect(find.text('Anjali Akka'), findsOneWidget);

    await tester.tap(find.text('Hidden Persons (1)'));
    await tester.pumpAndSettle();
    expect(find.text('Old Contact'), findsOneWidget);
    expect(find.text('Unhide / Restore'), findsOneWidget);
  });

  testWidgets('CommandPaletteDialog runs top match on Enter submit', (tester) async {
    String? ran;
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => FTheme(
          data: FTheme.neutral.dark.desktop,
          child: child!,
        ),
        home: FScaffold(
          child: CommandPaletteDialog(
            actions: [
              CommandAction(
                label: 'Open Best Moments',
                subtitle: 'Rank top picks per person',
                icon: FLucideIcons.sparkles,
                onRun: () => ran = 'best',
              ),
              CommandAction(
                label: 'Open Upload to iCloud',
                subtitle: 'Import local media safely',
                icon: FLucideIcons.upload,
                onRun: () => ran = 'upload',
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(EditableText).first, 'upload');
    await tester.pump();
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(ran, 'upload');
  });

  testWidgets('CommandPaletteDialog runs universal Smart Search for free-text queries', (tester) async {
    String? searched;
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => FTheme(
          data: FTheme.neutral.dark.desktop,
          child: child!,
        ),
        home: FScaffold(
          child: CommandPaletteDialog(
            actions: const [],
            onSearchQuery: (q) => searched = q,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(EditableText).first, 'orange t shirt');
    await tester.pump();
    expect(find.textContaining('Search Library: "orange t shirt"'), findsOneWidget);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(searched, 'orange t shirt');
  });

  testWidgets('PhotoCard compact mode and PhotoListRow render cleanly', (tester) async {
    const sample = PhotoItem(
      uuid: 'UI-1',
      filename: 'sunset_goa.heic',
      mediaType: 'photo',
      dateIso: '2025-01-12T18:10:00+00:00',
      sizeBytes: 3400000,
      isFavorite: true,
      isScreenshot: false,
      isBurst: false,
      isLivePhoto: true,
      placeName: 'Goa',
      latitude: 15.49,
      longitude: 73.82,
      albums: ['Goa Trip'],
      persons: ['Anjali Akka'],
      labels: ['Sunset'],
      scores: ScoreBreakdown(overall: 0.91),
      qualityBucket: 'keeper',
      qualityTier: 'best',
      cleanupReasons: [],
      protectedReasons: ['Favorite'],
      roiScore: 0.0,
      triageStatus: 'keep',
      hasLocalPreview: true,
    );

    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => FTheme(
          data: FTheme.neutral.dark.desktop,
          child: child!,
        ),
        home: FScaffold(
          child: Column(
            children: [
              SizedBox(
                width: 150,
                height: 150,
                child: PhotoCard(
                  item: sample,
                  thumbnailUrl: '',
                  compact: true,
                  onInspect: () {},
                  onSetTriage: (_) {},
                ),
              ),
              PhotoListRow(
                item: sample,
                thumbnailUrl: '',
                onInspect: () {},
                onSetTriage: (_) {},
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('sunset_goa.heic'), findsOneWidget);
    expect(find.text('LIVE'), findsNWidgets(2));
    expect(find.byIcon(Icons.favorite), findsNWidgets(2));
  });

  testWidgets('WorldMapView, SlideshowDialog, MultiCompareDialog, and VideoFrameDialog render cleanly', (tester) async {
    const sampleA = PhotoItem(
      uuid: 'MAP-1',
      filename: 'goa_beach.heic',
      mediaType: 'photo',
      dateIso: '2025-01-12T18:10:00+00:00',
      sizeBytes: 3200000,
      isFavorite: true,
      isScreenshot: false,
      isBurst: false,
      placeName: 'Goa',
      latitude: 15.49,
      longitude: 73.82,
      albums: ['Goa'],
      persons: ['Maya'],
      labels: ['Beach'],
      scores: ScoreBreakdown(overall: 0.88),
      qualityBucket: 'keeper',
      qualityTier: 'best',
      cleanupReasons: [],
      protectedReasons: ['Favorite'],
      roiScore: 0.0,
      triageStatus: 'keep',
      hasLocalPreview: true,
    );
    const sampleB = PhotoItem(
      uuid: 'MAP-2',
      filename: 'clip.mov',
      mediaType: 'video',
      dateIso: '2025-01-13T10:00:00+00:00',
      sizeBytes: 42000000,
      isFavorite: false,
      isScreenshot: false,
      isBurst: false,
      albums: [],
      persons: [],
      labels: [],
      scores: ScoreBreakdown(overall: 0.45),
      qualityBucket: 'large_video',
      qualityTier: 'bad',
      cleanupReasons: ['Large video'],
      protectedReasons: [],
      roiScore: 0.7,
      triageStatus: 'pending',
      hasLocalPreview: true,
    );

    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => FTheme(
          data: FTheme.neutral.dark.desktop,
          child: child!,
        ),
        home: FScaffold(
          child: WorldMapView(
            data: const MapClustersOutcome(
              totalGeotagged: 12,
              pins: [
                MapClusterPin(
                  label: 'Goa',
                  latitude: 15.49,
                  longitude: 73.82,
                  count: 12,
                  totalBytes: 32000000,
                  sampleUuid: 'MAP-1',
                ),
              ],
            ),
            loading: false,
            thumbnailUrlBuilder: (_) => '',
            onSelectPin: (_) {},
            onRefresh: () {},
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Interactive World Map (12 geotagged items)'), findsOneWidget);
    expect(find.text('Goa'), findsWidgets);

    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => FTheme(
          data: FTheme.neutral.dark.desktop,
          child: child!,
        ),
        home: FScaffold(
          child: MultiCompareDialog(
            items: const [sampleA, sampleB],
            fullImageUrlBuilder: (_, {bool download = false}) => '',
            thumbnailUrlBuilder: (_) => '',
            onSetTriage: (_, _) async {},
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Split Compare (2 selected)'), findsOneWidget);
    expect(find.text('Winner'), findsOneWidget);

    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => FTheme(
          data: FTheme.neutral.dark.desktop,
          child: child!,
        ),
        home: FScaffold(
          child: VideoFrameDialog(
            item: sampleB,
            framePreviewUrlBuilder: (_, _) => '',
            onGrabFrame: (sec) async => VideoFrameOutcome(
              outputPath: '/tmp/f.jpg',
              timestampSec: sec,
              simulated: true,
              message: 'Saved',
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Grab Still Frame'), findsOneWidget);
    expect(find.text('Save Frame JPEG'), findsOneWidget);

    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => FTheme(
          data: FTheme.neutral.dark.desktop,
          child: child!,
        ),
        home: FScaffold(
          child: SlideshowDialog(
            items: const [sampleA],
            title: 'Goa',
            fullImageUrlBuilder: (_, {bool download = false}) => '',
            thumbnailUrlBuilder: (_) => '',
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Slideshow: Goa'), findsOneWidget);
  });

  testWidgets('EasyWinsView, QuickCleanView, and TrashReviewDialog render cleanly', (tester) async {
    const sample = PhotoItem(
      uuid: 'EZ-1',
      filename: 'blurry_walk.jpg',
      mediaType: 'photo',
      dateIso: '2025-02-01T10:00:00+00:00',
      sizeBytes: 3400000,
      isFavorite: false,
      isScreenshot: false,
      isBurst: false,
      albums: [],
      persons: [],
      labels: [],
      scores: ScoreBreakdown(overall: 0.12),
      qualityBucket: 'blurry',
      qualityTier: 'worst',
      cleanupReasons: ['Looks blurry'],
      protectedReasons: [],
      roiScore: 0.88,
      triageStatus: 'pending',
      hasLocalPreview: true,
    );

    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => FTheme(
          data: FTheme.neutral.dark.desktop,
          child: child!,
        ),
        home: FScaffold(
          child: EasyWinsView(
            data: const EasyWinsOutcome(
              healthScore: 76,
              healthLabel: 'Healthy',
              totalItems: 100,
              totalBytes: 500000000,
              potentialSavingsBytes: 50000000,
              wins: [
                EasyWinCard(
                  id: 'blurry',
                  title: 'Clean up 4 blurry photo(s)',
                  description: 'Quick win.',
                  itemCount: 4,
                  estimatedBytes: 12000000,
                  actionLabel: 'Open Blurry Queue',
                  filterKey: 'blurry',
                  tone: 'warning',
                ),
              ],
            ),
            birthdays: const [
              PersonBirthday(name: 'Maya', month: 12, day: 28, daysUntil: 1, totalCount: 14),
            ],
            persons: const [],
            loading: false,
            thumbnailUrlBuilder: (_) => '',
            onOpenWinFilter: (_) {},
            onStartQuickClean: () {},
            onOpenTrashReview: () {},
            onOpenBestMoments: (_) {},
            onAddBirthday: (_, _, _) async {},
            onDeleteBirthday: (_) async {},
            onRefresh: () {},
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Library Health: Healthy'), findsOneWidget);
    expect(find.text('Clean up 4 blurry photo(s)'), findsOneWidget);
    expect(find.text('Maya'), findsOneWidget);

    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => FTheme(
          data: FTheme.neutral.dark.desktop,
          child: child!,
        ),
        home: FScaffold(
          child: QuickCleanView(
            queue: const [sample],
            thumbnailUrlBuilder: (_) => '',
            fullImageUrlBuilder: (_, {bool download = false}) => '',
            onSetTriage: (_, _) async {},
            onUndo: () {},
            onReviewTrash: () {},
            onRefreshQueue: () {},
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Quick Clean Deck  •  1 of 1'), findsOneWidget);
    expect(find.text('blurry_walk.jpg'), findsOneWidget);

    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => FTheme(
          data: FTheme.neutral.dark.desktop,
          child: child!,
        ),
        home: FScaffold(
          child: TrashReviewDialog(
            review: const TrashReviewOutcome(
              items: [sample],
              totalBytes: 3400000,
              favoriteWarningCount: 0,
              personWarningCount: 0,
              albumWarningCount: 0,
              impact: SpaceImpactOutcome(
                itemCount: 1,
                bytesFreed: 3400000,
                currentLibraryBytes: 50000000,
                projectedLibraryBytes: 46600000,
                currentIcloudTierGb: 50,
                projectedIcloudTierGb: 50,
                estimatedMonthsGained: 0.1,
                summaryText: 'Deleting 1 item frees 3.4 MB.',
              ),
            ),
            thumbnailUrlBuilder: (_) => '',
            onRestoreItem: (_) async {},
            onConfirmDeleteAll: () {},
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Review Trash (1 item(s))'), findsOneWidget);
    expect(find.text('Restore'), findsOneWidget);
  });

  testWidgets('SkeletonPhotoGrid renders animated placeholders cleanly', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => FTheme(
          data: FTheme.neutral.dark.desktop,
          child: child!,
        ),
        home: const FScaffold(
          child: SkeletonPhotoGrid(count: 6),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.byType(SkeletonPhotoGrid), findsOneWidget);
  });

  testWidgets('AlbumSuggestionsView renders proposals and opens Review & Create dialog', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => FTheme(
          data: FTheme.neutral.dark.desktop,
          child: child!,
        ),
        home: FScaffold(
          child: AlbumSuggestionsView(
            outcome: const AlbumSuggestionsOutcome(
              totalUnAlbumed: 12,
              dismissedCount: 1,
              suggestions: [
                SuggestedAlbum(
                  suggestionId: 'trip_goa',
                  title: 'Goa (2025-01)',
                  reason: 'Taken in Goa during 2025-01',
                  category: 'trip',
                  count: 6,
                  totalBytes: 24000000,
                  dateRange: '2025-01-10 → 2025-01-14',
                  sampleUuids: [],
                  uuids: ['U1', 'U2'],
                ),
              ],
            ),
            loading: false,
            isDemo: true,
            thumbnailUrlBuilder: (_) => '',
            onCreateAlbum: ({required suggestionId, required albumName, required uuids}) async {},
            onDismiss: (_) async {},
            onResetDismissed: () {},
            onRefresh: () {},
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Smart Album Suggestions (1)'), findsOneWidget);
    expect(find.text('Goa (2025-01)'), findsOneWidget);
    expect(find.text('Restore Dismissed (1)'), findsOneWidget);

    await tester.tap(find.text('Review & Create'));
    await tester.pumpAndSettle();
    expect(find.text('Create Album in Apple Photos?'), findsOneWidget);
    expect(find.text('Yes, Create Album (2)'), findsOneWidget);
  });

  testWidgets('PowerHubView renders Phase 15 tabs cleanly', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => FTheme(
          data: FTheme.neutral.dark.desktop,
          child: child!,
        ),
        home: FScaffold(
          child: PowerHubView(
            api: const PhotosApiClient(),
            onOpenMoodInTriage: (_) {},
            onOpenAlbumSuggestions: () {},
            onBatchTriage: (_, _) async {},
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Next-Gen Photo OS (Phase 15)'), findsOneWidget);
    expect(find.text('Year Wrapped'), findsOneWidget);
    expect(find.text('Cloud Backup & Drift'), findsOneWidget);
    expect(find.text('Auto-Organize & Rules'), findsOneWidget);
    expect(find.text('Receipts & Family Pack'), findsOneWidget);
    expect(find.text('Quarantine & Duplicates'), findsOneWidget);
    expect(find.text('Mood & MP4 Reel'), findsOneWidget);
  });

  testWidgets('VideoShrinkDialog renders presets and 1-click button cleanly', (tester) async {
    const bigVideo = PhotoItem(
      uuid: 'VID-BIG-1',
      filename: 'IMG_2309.MOV',
      mediaType: 'video',
      dateIso: '2026-01-29T18:18:47+05:30',
      sizeBytes: 6151385313,
      isFavorite: false,
      isScreenshot: false,
      isBurst: false,
      albums: ['Gadag Office'],
      persons: [],
      labels: [],
      scores: ScoreBreakdown(overall: 0.42),
      qualityBucket: 'keeper',
      qualityTier: 'average',
      cleanupReasons: [],
      protectedReasons: ['In curated album (Gadag Office)'],
      roiScore: 0.0,
      triageStatus: 'protect',
      hasLocalPreview: true,
    );

    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => FTheme(
          data: FTheme.neutral.dark.desktop,
          child: child!,
        ),
        home: const FScaffold(
          child: VideoShrinkDialog(
            item: bigVideo,
            api: PhotosApiClient(),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('1-Click Shrink & Replace'), findsOneWidget);
    expect(find.text('Balanced (Recommended)'), findsOneWidget);
    expect(find.text('High Quality'), findsOneWidget);
    expect(find.text('Max Savings'), findsOneWidget);
    expect(find.text('Shrink & Replace Now'), findsOneWidget);
    expect(find.text('Detect Dead Footage'), findsOneWidget);
  });

  testWidgets('StorageRescueView renders all Phase 17 tabs cleanly', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => FTheme(
          data: FTheme.neutral.dark.desktop,
          child: child!,
        ),
        home: const FScaffold(
          child: StorageRescueView(api: PhotosApiClient()),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('1-Click Storage Rescue Suite'), findsOneWidget);
    expect(find.text('iCloud Tier Rescue'), findsOneWidget);
    expect(find.text('Batch Shrink Videos'), findsOneWidget);
    expect(find.text('Old Screen Recordings'), findsOneWidget);
    expect(find.text('Live → Still'), findsOneWidget);
    expect(find.text('PNG / RAW → HEIC'), findsOneWidget);
    expect(find.text('Shrink History'), findsOneWidget);
    expect(find.text('Date & Timezone Rescue'), findsOneWidget);
  });
}
