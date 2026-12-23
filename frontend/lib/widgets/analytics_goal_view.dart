import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../models/photo_models.dart';

class AnalyticsGoalView extends StatefulWidget {
  final LibrarySummary summary;
  final List<YearStats> years;
  final List<TripSummary> trips;
  final AuditLogOutcome? auditLog;
  final GoalPlanOutcome? plan;
  final VisualStats? visualStats;
  final VisualIndexJobStatus? indexJob;
  final List<SmartRecipe> recipes;
  final StorageBreakdown? storageBreakdown;
  final List<CleanupRuleSuggestion> cleanupRules;
  final List<ScreenshotCategoryStats> screenshotCategories;
  final bool loading;
  final ValueChanged<String> onSelectYear;
  final ValueChanged<TripSummary> onSelectTrip;
  final VoidCallback onSelectLivePhotos;
  final Future<void> Function(int limit)? onStartIndexJob;
  final Future<void> Function()? onStopIndexJob;
  final ValueChanged<String>? onRunRecipeQuery;
  final Future<void> Function(int recipeId)? onDeleteRecipe;
  final VoidCallback? onExportAuditCsv;
  final Future<void> Function(List<String> uuids)? onApplyRuleTrash;
  final Future<void> Function(
    double targetGb,
    bool videos,
    bool blurry,
    bool screenshots,
    bool downloadedJunk,
    bool bursts,
  ) onGeneratePlan;
  final Future<void> Function(List<String> uuids) onMarkPlanTrash;

  const AnalyticsGoalView({
    required this.summary,
    required this.years,
    required this.trips,
    this.auditLog,
    required this.plan,
    this.visualStats,
    this.indexJob,
    this.recipes = const [],
    this.storageBreakdown,
    this.cleanupRules = const [],
    this.screenshotCategories = const [],
    required this.loading,
    required this.onSelectYear,
    required this.onSelectTrip,
    required this.onSelectLivePhotos,
    this.onStartIndexJob,
    this.onStopIndexJob,
    this.onRunRecipeQuery,
    this.onDeleteRecipe,
    this.onExportAuditCsv,
    this.onApplyRuleTrash,
    required this.onGeneratePlan,
    required this.onMarkPlanTrash,
    super.key,
  });

  @override
  State<AnalyticsGoalView> createState() => _AnalyticsGoalViewState();
}

class _AnalyticsGoalViewState extends State<AnalyticsGoalView> {
  double _targetGb = 10.0;
  bool _videos = true;
  bool _blurry = true;
  bool _screenshots = true;
  bool _downloadedJunk = true;
  bool _bursts = true;
  bool _generating = false;

  Future<void> _generate() async {
    if (_generating) return;
    setState(() => _generating = true);
    try {
      await widget.onGeneratePlan(
        _targetGb,
        _videos,
        _blurry,
        _screenshots,
        _downloadedJunk,
        _bursts,
      );
    } finally {
      if (mounted) setState(() => _generating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.theme.colors;
    final typography = context.theme.typography;

    if (widget.loading) {
      return const Center(child: FCircularProgress());
    }

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: .stretch,
        spacing: 16,
        children: [
          _buildIndexerCard(context),
          if (widget.storageBreakdown != null) _buildStorageBreakdownCard(context, widget.storageBreakdown!),
          if (widget.cleanupRules.isNotEmpty) _buildCleanupRulesCard(context),
          if (widget.screenshotCategories.isNotEmpty) _buildScreenshotCategoriesCard(context),
          if (widget.recipes.isNotEmpty) _buildRecipesCard(context),
          FCard(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: .start,
                spacing: 12,
                children: [
                  Text('Storage Rescue Goal Mode', style: typography.display.sm.copyWith(fontWeight: .w700)),
                  Text(
                    'Choose how many gigabytes you want to free up. We prioritize safe high-ROI candidates (unprotected videos, blurry shots, screenshots, burst extras).',
                    style: typography.body.sm.copyWith(color: colors.mutedForeground),
                  ),
                  Text(
                    'Target space to reclaim: ${_targetGb.toStringAsFixed(1)} GB',
                    style: typography.body.sm.copyWith(fontWeight: .w600),
                  ),
                  Material(
                    type: .transparency,
                    child: Slider(
                      value: _targetGb,
                      min: 1.0,
                      max: 100.0,
                      divisions: 99,
                      onChanged: (v) => setState(() => _targetGb = v),
                    ),
                  ),
                  Wrap(
                    spacing: 16,
                    runSpacing: 8,
                    children: [
                      _toggleChip('Large Videos', _videos, (v) => setState(() => _videos = v)),
                      _toggleChip('Blurry / Bad', _blurry, (v) => setState(() => _blurry = v)),
                      _toggleChip('Screenshots', _screenshots, (v) => setState(() => _screenshots = v)),
                      _toggleChip('Chat / Web Junk', _downloadedJunk, (v) => setState(() => _downloadedJunk = v)),
                      _toggleChip('Burst Extras', _bursts, (v) => setState(() => _bursts = v)),
                    ],
                  ),
                  Row(
                    spacing: 10,
                    children: [
                      FButton(
                        variant: .primary,
                        size: .sm,
                        mainAxisSize: .min,
                        prefix: const Icon(FLucideIcons.sparkles, size: 15),
                        onPress: _generating ? null : _generate,
                        child: Text(_generating ? 'Planning...' : 'Build Cleanup Plan'),
                      ),
                      if (widget.plan != null && widget.plan!.items.isNotEmpty)
                        FButton(
                          variant: .destructive,
                          size: .sm,
                          mainAxisSize: .min,
                          prefix: const Icon(FLucideIcons.trash2, size: 15),
                          onPress: () => widget.onMarkPlanTrash(
                            widget.plan!.items.map((e) => e.uuid).toList(),
                          ),
                          child: Text(
                            'Mark ${widget.plan!.itemCount} Items as Trash (${formatBytes(widget.plan!.plannedBytes)})',
                          ),
                        ),
                    ],
                  ),
                  if (widget.plan != null) ...[
                    const FDivider(),
                    Text(
                      'Plan covers ${formatBytes(widget.plan!.plannedBytes)} across ${widget.plan!.itemCount} item(s):',
                      style: typography.body.sm.copyWith(fontWeight: .w600),
                    ),
                    for (final item in widget.plan!.items.take(8))
                      Row(
                        mainAxisAlignment: .spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              '${item.filename} (${item.qualityBucket})',
                              maxLines: 1,
                              overflow: .ellipsis,
                              style: typography.body.xs,
                            ),
                          ),
                          Text(
                            formatBytes(item.sizeBytes),
                            style: typography.body.xs.copyWith(fontWeight: .w600),
                          ),
                        ],
                      ),
                    if (widget.plan!.items.length > 8)
                      Text(
                        '...and ${widget.plan!.items.length - 8} more item(s).',
                        style: typography.body.xs.copyWith(color: colors.mutedForeground),
                      ),
                  ],
                ],
              ),
            ),
          ),
          FCard(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: .start,
                spacing: 12,
                children: [
                  Text('Library Timeline by Year', style: typography.display.sm.copyWith(fontWeight: .w700)),
                  Text(
                    'Click any year to inspect its photos and recoverable clutter.',
                    style: typography.body.xs.copyWith(color: colors.mutedForeground),
                  ),
                  for (final y in widget.years)
                    FTappable(
                      onPress: () => widget.onSelectYear(y.year),
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: colors.border),
                          color: colors.background,
                        ),
                        child: Row(
                          children: [
                            SizedBox(
                              width: 72,
                              child: Text(
                                y.year,
                                style: typography.body.md.copyWith(fontWeight: .w700),
                              ),
                            ),
                            Expanded(
                              child: Text(
                                '${y.totalCount} items • ${formatBytes(y.totalBytes)} total • '
                                'Worst ${y.worstCount} • Bad ${y.badCount} • Best ${y.bestCount}',
                                style: typography.body.xs.copyWith(color: colors.mutedForeground),
                              ),
                            ),
                            FBadge(
                              variant: y.recoverableBytes > 0 ? .secondary : .outline,
                              child: Text('Save ${formatBytes(y.recoverableBytes)}'),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          FCard(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                spacing: 12,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: .start,
                      spacing: 4,
                      children: [
                        Text('Live Photo Storage Analyzer', style: typography.body.md.copyWith(fontWeight: .w700)),
                        Text(
                          '${widget.summary.livePhotoCount} Live Photos carry ${formatBytes(widget.summary.liveVideoBytes)} of paired MOV video clips.',
                          style: typography.body.xs.copyWith(color: colors.mutedForeground),
                        ),
                        if (widget.summary.nonCameraCount > 0)
                          Text(
                            '${widget.summary.nonCameraCount} non-camera / downloaded images detected without camera EXIF.',
                            style: typography.body.xs.copyWith(color: colors.mutedForeground),
                          ),
                      ],
                    ),
                  ),
                  FButton(
                    variant: .outline,
                    size: .sm,
                    mainAxisSize: .min,
                    onPress: widget.summary.livePhotoCount > 0 ? widget.onSelectLivePhotos : null,
                    child: Text('Inspect Live Photos (${widget.summary.livePhotoCount})'),
                  ),
                ],
              ),
            ),
          ),
          if (widget.trips.isNotEmpty)
            FCard(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: .start,
                  spacing: 10,
                  children: [
                    Text('Trips & Event Clusters', style: typography.display.sm.copyWith(fontWeight: .w700)),
                    Text(
                      'Click a trip or multi-day event to inspect and clean up clutter in chronological context.',
                      style: typography.body.xs.copyWith(color: colors.mutedForeground),
                    ),
                    for (final trip in widget.trips.take(10))
                      FTappable(
                        onPress: () => widget.onSelectTrip(trip),
                        child: Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: colors.border),
                            color: colors.background,
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: .start,
                                  spacing: 2,
                                  children: [
                                    Text(trip.title, style: typography.body.sm.copyWith(fontWeight: .w600)),
                                    Text(
                                      '${trip.startDate} → ${trip.endDate} • ${trip.totalCount} items (${formatBytes(trip.totalBytes)}) • Worst ${trip.worstCount}, Best ${trip.bestCount}',
                                      style: typography.body.xs.copyWith(color: colors.mutedForeground),
                                    ),
                                  ],
                                ),
                              ),
                              FBadge(
                                variant: trip.recoverableBytes > 0 ? .secondary : .outline,
                                child: Text('Save ${formatBytes(trip.recoverableBytes)}'),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          if (widget.auditLog != null)
            FCard(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: .start,
                  spacing: 8,
                  children: [
                    Wrap(
                      spacing: 12,
                      runSpacing: 8,
                      alignment: .spaceBetween,
                      crossAxisAlignment: .center,
                      children: [
                        Text('Deletion Audit Log', style: typography.display.sm.copyWith(fontWeight: .w700)),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          crossAxisAlignment: .center,
                          children: [
                            FBadge(
                              variant: .secondary,
                              child: Text(
                                '${widget.auditLog!.totalDeletedCount} real deleted • ${formatBytes(widget.auditLog!.totalReclaimedBytes)} reclaimed',
                              ),
                            ),
                            if (widget.onExportAuditCsv != null)
                              FButton(
                                variant: .outline,
                                size: .xs,
                                mainAxisSize: .min,
                                prefix: const Icon(FLucideIcons.download, size: 12),
                                onPress: widget.onExportAuditCsv,
                                child: const Text('Export CSV'),
                              ),
                          ],
                        ),
                      ],
                    ),
                    if (widget.auditLog!.entries.isEmpty)
                      Text(
                        'No deletion batches recorded yet.',
                        style: typography.body.xs.copyWith(color: colors.mutedForeground),
                      )
                    else
                      for (final entry in widget.auditLog!.entries.take(8))
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: colors.border),
                          ),
                          child: Row(
                            spacing: 10,
                            children: [
                              FBadge(
                                variant: entry.simulated ? .outline : .destructive,
                                child: Text(entry.simulated ? 'Simulated' : 'Photos Trash'),
                              ),
                              Expanded(
                                child: Text(
                                  '${formatShortDate(entry.deletedAt)} • ${entry.deletedCount} item(s) (${formatBytes(entry.totalBytes)}) • ${entry.filenames.take(3).join(', ')}',
                                  maxLines: 1,
                                  overflow: .ellipsis,
                                  style: typography.body.xs,
                                ),
                              ),
                            ],
                          ),
                        ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildIndexerCard(BuildContext context) {
    final colors = context.theme.colors;
    final typography = context.theme.typography;
    final stats = widget.indexJob?.visualStats ?? widget.visualStats;
    final job = widget.indexJob;
    final isRunning = job?.running ?? false;
    final coverageRatio = (stats != null && stats.totalPhotos > 0)
        ? (stats.indexedPhotos / stats.totalPhotos).clamp(0.0, 1.0)
        : 0.0;
    final jobRatio = (job != null && job.total > 0)
        ? (job.processed / job.total).clamp(0.0, 1.0)
        : coverageRatio;

    const featuredTags = [
      ('smiling', 'Smile', 'smile photos'),
      ('crying_or_distressed', 'Crying', 'crying photos'),
      ('one_eye_closed', '1 Eye Closed', 'one eye closed'),
      ('eyes_closed', 'Eyes Closed', 'eyes closed'),
      ('very_dark', 'Dark', 'dark photos'),
      ('group_shot', 'Group', 'group shots'),
    ];

    return FCard(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: .start,
          spacing: 12,
          children: [
            Wrap(
              spacing: 12,
              runSpacing: 8,
              alignment: .spaceBetween,
              crossAxisAlignment: .center,
              children: [
                Column(
                  crossAxisAlignment: .start,
                  spacing: 2,
                  children: [
                    Text(
                      'Visual Expression & Lighting Indexer',
                      style: typography.display.sm.copyWith(fontWeight: .w700),
                    ),
                    Text(
                      stats != null
                          ? '${stats.indexedPhotos} / ${stats.totalPhotos} photos indexed (${stats.indexedPercent.toStringAsFixed(1)}%)'
                          : 'Index local thumbnails with Apple Vision to unlock smile, crying, eye-blink, and lighting search.',
                      style: typography.body.xs.copyWith(color: colors.mutedForeground),
                    ),
                  ],
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    if (isRunning && widget.onStopIndexJob != null)
                      FButton(
                        variant: .destructive,
                        size: .xs,
                        mainAxisSize: .min,
                        prefix: const Icon(FLucideIcons.square, size: 12),
                        onPress: widget.onStopIndexJob,
                        child: const Text('Stop'),
                      )
                    else if (widget.onStartIndexJob != null) ...[
                      FButton(
                        variant: .primary,
                        size: .xs,
                        mainAxisSize: .min,
                        prefix: const Icon(FLucideIcons.sparkles, size: 12),
                        onPress: () => widget.onStartIndexJob!(100),
                        child: const Text('Index 100'),
                      ),
                      FButton(
                        variant: .outline,
                        size: .xs,
                        mainAxisSize: .min,
                        onPress: () => widget.onStartIndexJob!(500),
                        child: const Text('Index 500'),
                      ),
                      FButton(
                        variant: .outline,
                        size: .xs,
                        mainAxisSize: .min,
                        onPress: () => widget.onStartIndexJob!(0),
                        child: const Text('Index All Cached'),
                      ),
                    ],
                  ],
                ),
              ],
            ),
            FDeterminateProgress(value: isRunning ? jobRatio : coverageRatio),
            if (isRunning && job != null)
              Text(
                'Running: ${job.processed}/${job.total} (${job.percent.toStringAsFixed(1)}%) • '
                'Indexed ${job.indexed} • Errors ${job.errors}'
                '${job.etaSeconds != null ? ' • ETA ${job.etaSeconds!.round()}s' : ''}'
                '${job.currentFilename != null ? ' • ${job.currentFilename}' : ''}',
                style: typography.body.xs.copyWith(color: colors.mutedForeground),
              ),
            if (stats != null)
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  for (final (tagKey, label, query) in featuredTags)
                    FButton(
                      variant: (stats.tagCounts[tagKey] ?? 0) > 0 ? .secondary : .outline,
                      size: .xs,
                      mainAxisSize: .min,
                      onPress: widget.onRunRecipeQuery == null
                          ? null
                          : () => widget.onRunRecipeQuery!(query),
                      child: Text('$label (${stats.tagCounts[tagKey] ?? 0})'),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildStorageBreakdownCard(BuildContext context, StorageBreakdown bd) {
    final colors = context.theme.colors;
    final typography = context.theme.typography;
    final total = bd.totalBytes > 0 ? bd.totalBytes : 1;

    return FCard(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: .start,
          spacing: 10,
          children: [
            Text(
              'Disk Usage Breakdown (${formatBytes(bd.totalBytes)})',
              style: typography.display.sm.copyWith(fontWeight: .w700),
            ),
            for (final entry in bd.byBucket.take(6))
              Column(
                crossAxisAlignment: .start,
                spacing: 4,
                children: [
                  Row(
                    mainAxisAlignment: .spaceBetween,
                    children: [
                      Text('${entry.label} (${entry.count})', style: typography.body.xs),
                      Text(
                        '${formatBytes(entry.totalBytes)} (${(entry.totalBytes * 100 / total).toStringAsFixed(1)}%)',
                        style: typography.body.xs.copyWith(color: colors.mutedForeground),
                      ),
                    ],
                  ),
                  FDeterminateProgress(value: (entry.totalBytes / total).clamp(0.0, 1.0)),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildCleanupRulesCard(BuildContext context) {
    final colors = context.theme.colors;
    final typography = context.theme.typography;

    return FCard(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: .start,
          spacing: 10,
          children: [
            Text('Automated Cleanup Rules (Dry-Run)', style: typography.display.sm.copyWith(fontWeight: .w700)),
            for (final rule in widget.cleanupRules)
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: colors.border),
                  color: colors.background,
                ),
                child: Wrap(
                  spacing: 10,
                  runSpacing: 6,
                  alignment: .spaceBetween,
                  crossAxisAlignment: .center,
                  children: [
                    Column(
                      crossAxisAlignment: .start,
                      spacing: 2,
                      children: [
                        Text(rule.title, style: typography.body.sm.copyWith(fontWeight: .w600)),
                        Text(
                          '${rule.count} item(s) • ${formatBytes(rule.totalBytes)} — ${rule.description}',
                          style: typography.body.xs.copyWith(color: colors.mutedForeground),
                        ),
                      ],
                    ),
                    if (rule.uuids.isNotEmpty && widget.onApplyRuleTrash != null)
                      FButton(
                        variant: .outline,
                        size: .xs,
                        mainAxisSize: .min,
                        onPress: () => widget.onApplyRuleTrash!(rule.uuids),
                        child: Text('Mark ${rule.uuids.length} Trash'),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildScreenshotCategoriesCard(BuildContext context) {
    final typography = context.theme.typography;
    return FCard(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: .start,
          spacing: 10,
          children: [
            Text('Screenshot Auto-Categories', style: typography.display.sm.copyWith(fontWeight: .w700)),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final cat in widget.screenshotCategories)
                  FBadge(
                    variant: cat.safeToClean ? .outline : .secondary,
                    child: Text(
                      '${cat.label}: ${cat.count} (${formatBytes(cat.totalBytes)})'
                      '${cat.safeToClean ? '' : ' • Protected'}',
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRecipesCard(BuildContext context) {
    final colors = context.theme.colors;
    final typography = context.theme.typography;

    return FCard(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: .start,
          spacing: 10,
          children: [
            Text('Smart Cleanup Recipes', style: typography.display.sm.copyWith(fontWeight: .w700)),
            Text(
              'One-click saved searches for common cleanup targets. Save custom queries from the Smart Search bar.',
              style: typography.body.xs.copyWith(color: colors.mutedForeground),
            ),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final recipe in widget.recipes)
                  Container(
                    width: 280,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: colors.border),
                      color: colors.background,
                    ),
                    child: Column(
                      crossAxisAlignment: .start,
                      spacing: 6,
                      children: [
                        Row(
                          mainAxisAlignment: .spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                recipe.name,
                                maxLines: 1,
                                overflow: .ellipsis,
                                style: typography.body.sm.copyWith(fontWeight: .w600),
                              ),
                            ),
                            if (widget.onDeleteRecipe != null)
                              FButton.icon(
                                variant: .ghost,
                                size: .xs,
                                semanticsLabel: 'Delete recipe',
                                onPress: () => widget.onDeleteRecipe!(recipe.id),
                                child: const Icon(FLucideIcons.trash2, size: 13),
                              ),
                          ],
                        ),
                        if (recipe.description.isNotEmpty)
                          Text(
                            recipe.description,
                            maxLines: 2,
                            overflow: .ellipsis,
                            style: typography.body.xs.copyWith(color: colors.mutedForeground),
                          ),
                        Row(
                          mainAxisAlignment: .spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                '"${recipe.query}"',
                                maxLines: 1,
                                overflow: .ellipsis,
                                style: typography.body.xs.copyWith(color: colors.mutedForeground),
                              ),
                            ),
                            FButton(
                              variant: .secondary,
                              size: .xs,
                              mainAxisSize: .min,
                              onPress: widget.onRunRecipeQuery == null
                                  ? null
                                  : () => widget.onRunRecipeQuery!(recipe.query),
                              child: const Text('Run'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _toggleChip(String label, bool active, ValueChanged<bool> onChanged) => FButton(
    variant: active ? .secondary : .outline,
    size: .xs,
    mainAxisSize: .min,
    prefix: Icon(active ? FLucideIcons.check : FLucideIcons.x, size: 12),
    onPress: () => onChanged(!active),
    child: Text(label),
  );
}
