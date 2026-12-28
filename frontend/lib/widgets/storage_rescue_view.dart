import 'dart:async';

import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../models/photo_models.dart';
import '../services/api_client.dart';

class StorageRescueView extends StatefulWidget {
  final PhotosApiClient api;
  final VoidCallback? onLibraryChanged;
  final Future<void> Function(List<String> uuids, String status)? onBatchTriage;

  const StorageRescueView({
    required this.api,
    this.onLibraryChanged,
    this.onBatchTriage,
    super.key,
  });

  @override
  State<StorageRescueView> createState() => _StorageRescueViewState();
}

class _StorageRescueViewState extends State<StorageRescueView> {
  String _tab = 'tier'; // tier | videos | screen | live | heic | history | dates
  bool _busy = false;
  String? _statusMsg;
  double _targetGb = 50.0;
  String _batchPreset = 'balanced';
  Timer? _batchTimer;

  Map<String, dynamic>? _tierPlan;
  Map<String, dynamic>? _topVideos;
  Map<String, dynamic>? _screenRecs;
  Map<String, dynamic>? _liveCands;
  Map<String, dynamic>? _heavyRaw;
  Map<String, dynamic>? _batchStatus;
  Map<String, dynamic>? _shrinkHistory;
  Map<String, dynamic>? _waDates;
  Map<String, dynamic>? _tzDrift;
  final Set<String> _workingUuids = {};
  final Set<String> _expandedSteps = {'shrink_videos', 'downgrade_screen_recordings', 'convert_heic', 'live_to_still', 'exact_duplicates'};

  @override
  void initState() {
    super.initState();
    _loadTab('tier');
    _refreshBatchStatus();
  }

  @override
  void dispose() {
    _batchTimer?.cancel();
    super.dispose();
  }

  Future<void> _loadTab(String tab) async {
    setState(() {
      _tab = tab;
      _busy = true;
      _statusMsg = null;
    });
    try {
      if (tab == 'tier') {
        _tierPlan = await widget.api.getTierRescuePlan(targetGb: _targetGb);
      } else if (tab == 'videos') {
        _topVideos = await widget.api.getTopVideosToShrink(minMb: 50, limit: 15);
      } else if (tab == 'screen') {
        _screenRecs = await widget.api.getOldScreenRecordings(minAgeDays: 90, limit: 30);
      } else if (tab == 'live') {
        _liveCands = await widget.api.getLiveShrinkCandidates(limit: 30);
      } else if (tab == 'heic') {
        _heavyRaw = await widget.api.getHeavyUncompressed(minMb: 2.0, limit: 30);
      } else if (tab == 'history') {
        _shrinkHistory = await widget.api.getShrinkHistory(limit: 50);
      } else if (tab == 'dates') {
        final results = await Future.wait([
          widget.api.getWhatsappDateCandidates(limit: 50),
          widget.api.getTimezoneDrift(limit: 50),
        ]);
        _waDates = results[0];
        _tzDrift = results[1];
      }
    } catch (e) {
      _statusMsg = 'Error: $e';
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _refreshBatchStatus() async {
    try {
      final st = await widget.api.getBatchShrinkStatus();
      if (!mounted) return;
      setState(() => _batchStatus = st);
      if (st['running'] == true) {
        _batchTimer?.cancel();
        _batchTimer = Timer.periodic(const Duration(milliseconds: 900), (_) => _pollBatch());
      }
    } catch (_) {}
  }

  Future<void> _pollBatch() async {
    try {
      final st = await widget.api.getBatchShrinkStatus();
      if (!mounted) return;
      setState(() => _batchStatus = st);
      if (st['running'] != true) {
        _batchTimer?.cancel();
        widget.onLibraryChanged?.call();
      }
    } catch (_) {}
  }

  Future<void> _startBatch(List<String> uuids, {String? preset}) async {
    if (uuids.isEmpty) return;
    setState(() => _statusMsg = null);
    try {
      final st = await widget.api.startBatchShrink(
        uuids: uuids,
        preset: preset ?? _batchPreset,
        replaceOriginal: true,
      );
      if (!mounted) return;
      setState(() => _batchStatus = st);
      _batchTimer?.cancel();
      _batchTimer = Timer.periodic(const Duration(milliseconds: 900), (_) => _pollBatch());
    } catch (e) {
      if (mounted) setState(() => _statusMsg = 'Batch failed to start: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.theme.colors;
    final typography = context.theme.typography;
    final runningBatch = _batchStatus?['running'] == true;

    return Align(
      alignment: Alignment.topCenter,
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: .stretch,
          spacing: 14,
          children: [
            FCard(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: .start,
                  spacing: 10,
                  children: [
                    Text(
                      '1-Click Storage Rescue Suite',
                      style: typography.display.sm.copyWith(fontWeight: .w700),
                    ),
                    Text(
                      'Reclaim gigabytes of iCloud space without deleting real memories: batch shrink giant videos, downgrade old screen recordings, convert heavy PNG/RAW → HEIC, and trim Live Photos to sharp stills.',
                      style: typography.body.xs.copyWith(color: colors.mutedForeground),
                    ),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final (key, label) in const [
                          ('tier', 'iCloud Tier Rescue'),
                          ('videos', 'Batch Shrink Videos'),
                          ('screen', 'Old Screen Recordings'),
                          ('live', 'Live → Still'),
                          ('heic', 'PNG / RAW → HEIC'),
                          ('history', 'Shrink History'),
                          ('dates', 'Date & Timezone Rescue'),
                        ])
                          FButton(
                            variant: _tab == key ? .primary : .outline,
                            size: .xs,
                            mainAxisSize: .min,
                            onPress: () => _loadTab(key),
                            child: Text(label),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            if (_batchStatus != null && ((_batchStatus!['total'] as num?)?.toInt() ?? 0) > 0)
              _buildBatchBanner(context, runningBatch),
            if (_statusMsg != null)
              FCard(
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: Text(_statusMsg!, style: typography.body.xs.copyWith(color: colors.primary)),
                ),
              ),
            if (_busy)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: FCircularProgress()),
              )
            else if (_tab == 'tier')
              _buildTierTab(context)
            else if (_tab == 'videos')
              _buildVideosTab(context, runningBatch)
            else if (_tab == 'screen')
              _buildScreenTab(context, runningBatch)
            else if (_tab == 'live')
              _buildLiveTab(context)
            else if (_tab == 'heic')
              _buildHeicTab(context)
            else if (_tab == 'history')
              _buildHistoryTab(context)
            else if (_tab == 'dates')
              _buildDatesTab(context),
          ],
        ),
      ),
    );
  }

  Widget _buildBatchBanner(BuildContext context, bool running) {
    final typography = context.theme.typography;
    final colors = context.theme.colors;
    final total = (_batchStatus!['total'] as num?)?.toInt() ?? 0;
    final done = (_batchStatus!['completed'] as num?)?.toInt() ?? 0;
    final saved = (_batchStatus!['total_saved_bytes'] as num?)?.toInt() ?? 0;
    final overall = total > 0 ? (done / total).clamp(0.0, 1.0) : 0.0;

    return FCard(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: .stretch,
          spacing: 8,
          children: [
            Row(
              children: [
                if (running) const SizedBox(width: 14, height: 14, child: FCircularProgress()),
                if (running) const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    running
                        ? 'Batch Shrinking $done/$total • ${_batchStatus!['current_filename']} — ${_batchStatus!['current_stage']}'
                        : (_batchStatus!['message']?.toString() ?? 'Batch complete'),
                    style: typography.body.xs.copyWith(fontWeight: .w700),
                  ),
                ),
                Text(
                  'Saved ${formatBytes(saved)}',
                  style: typography.body.xs.copyWith(color: const Color(0xFF10B981), fontWeight: .w700),
                ),
                if (running) ...[
                  const SizedBox(width: 8),
                  FButton(
                    variant: .outline,
                    size: .xs,
                    mainAxisSize: .min,
                    onPress: () async => widget.api.stopBatchShrink(),
                    child: const Text('Stop'),
                  ),
                ],
              ],
            ),
            FDeterminateProgress(value: overall),
            if (!running && (_batchStatus!['failed'] as num? ?? 0) > 0)
              Text(
                '${_batchStatus!['failed']} item(s) skipped/failed safely — originals untouched.',
                style: typography.body.xs.copyWith(color: colors.mutedForeground),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildTierTab(BuildContext context) {
    final typography = context.theme.typography;
    final colors = context.theme.colors;
    final steps = (_tierPlan?['steps'] as List? ?? const []).cast<Map<String, dynamic>>();

    return Column(
      crossAxisAlignment: .stretch,
      spacing: 12,
      children: [
        FCard(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: .start,
              spacing: 10,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  crossAxisAlignment: .center,
                  children: [
                    Text('Target iCloud Tier:', style: typography.body.xs.copyWith(fontWeight: .w700)),
                    for (final gb in const [50.0, 200.0, 2000.0])
                      FButton(
                        variant: _targetGb == gb ? .primary : .outline,
                        size: .xs,
                        mainAxisSize: .min,
                        onPress: () {
                          _targetGb = gb;
                          _loadTab('tier');
                        },
                        child: Text(gb >= 1000 ? '${(gb / 1000).toStringAsFixed(0)} TB' : '${gb.toStringAsFixed(0)} GB'),
                      ),
                  ],
                ),
                if (_tierPlan != null)
                  Text(
                    _tierPlan!['summary_text']?.toString() ?? '',
                    style: typography.body.sm.copyWith(
                      fontWeight: .w600,
                      color: _tierPlan!['reaches_target'] == true ? const Color(0xFF10B981) : colors.primary,
                    ),
                  ),
              ],
            ),
          ),
        ),
        if (steps.isEmpty)
          FCard(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Text('No safe rescue steps found yet. Scan your Apple Photos library first.', style: typography.body.xs),
            ),
          )
        else
          for (final step in steps)
            _buildTierStepCard(context, step),
      ],
    );
  }

  Widget _buildTierStepCard(BuildContext context, Map<String, dynamic> step) {
    final typography = context.theme.typography;
    final colors = context.theme.colors;
    final id = step['step_id']?.toString() ?? '';
    final isExpanded = _expandedSteps.contains(id);
    final previews = (step['preview_items'] as List? ?? const []).cast<Map<String, dynamic>>();
    final uuids = (step['uuids'] as List? ?? const []).map((e) => e.toString()).toList();
    final totalCount = (step['item_count'] as num?)?.toInt() ?? uuids.length;
    final actionVerb = id == 'exact_duplicates'
        ? 'Mark Trash'
        : id == 'shrink_videos'
            ? 'Shrink All'
            : id == 'downgrade_screen_recordings'
                ? 'Downgrade All'
                : 'Review Items';

    return FCard(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: .stretch,
          spacing: 10,
          children: [
            Row(
              spacing: 12,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: .start,
                    spacing: 3,
                    children: [
                      Text(step['title']?.toString() ?? '', style: typography.body.sm.copyWith(fontWeight: .w700)),
                      Text(step['description']?.toString() ?? '', style: typography.body.xs.copyWith(color: colors.mutedForeground)),
                    ],
                  ),
                ),
                Text(
                  '~${formatBytes((step['estimated_saved_bytes'] as num?)?.toInt() ?? 0)}',
                  style: typography.body.xs.copyWith(fontWeight: .w700, color: const Color(0xFF10B981)),
                ),
                if (previews.isNotEmpty)
                  FButton(
                    variant: .ghost,
                    size: .xs,
                    mainAxisSize: .min,
                    onPress: () => setState(() {
                      if (isExpanded) {
                        _expandedSteps.remove(id);
                      } else {
                        _expandedSteps.add(id);
                      }
                    }),
                    child: Text(isExpanded ? 'Hide Items' : 'Show Items ($totalCount)'),
                  ),
                FButton(
                  variant: id == 'exact_duplicates' ? .destructive : .secondary,
                  size: .xs,
                  mainAxisSize: .min,
                  onPress: () async {
                    if (id == 'shrink_videos') {
                      _startBatch(uuids, preset: 'balanced');
                    } else if (id == 'downgrade_screen_recordings') {
                      _startBatch(uuids, preset: 'max_savings');
                    } else if (id == 'convert_heic') {
                      _loadTab('heic');
                    } else if (id == 'live_to_still') {
                      _loadTab('live');
                    } else if (id == 'exact_duplicates' && widget.onBatchTriage != null) {
                      await widget.onBatchTriage!(uuids, 'trash');
                      if (mounted) {
                        setState(() => _statusMsg = 'Marked ${uuids.length} exact duplicate extra(s) as Trash. Review in "Delete Now" before removing.');
                      }
                    }
                  },
                  child: Text(actionVerb),
                ),
              ],
            ),
            if (isExpanded && previews.isNotEmpty)
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: colors.muted.withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Column(
                  crossAxisAlignment: .stretch,
                  spacing: 6,
                  children: [
                    Text(
                      'Affected items (showing ${previews.length} of $totalCount):',
                      style: typography.body.xs.copyWith(fontWeight: .w600, color: colors.mutedForeground),
                    ),
                    for (final item in previews)
                      Row(
                        spacing: 8,
                        children: [
                          Expanded(
                            child: Text(
                              '${item['filename']} • ${formatShortDate(item['date_iso']?.toString() ?? '')}'
                              '${(item['reason']?.toString() ?? '').isNotEmpty ? ' • ${item['reason']}' : ''}',
                              maxLines: 1,
                              overflow: .ellipsis,
                              style: typography.body.xs,
                            ),
                          ),
                          Text(
                            formatBytes((item['original_bytes'] as num?)?.toInt() ?? 0),
                            style: typography.body.xs.copyWith(color: colors.mutedForeground),
                          ),
                          Text(
                            '→ -${formatBytes((item['estimated_saved_bytes'] as num?)?.toInt() ?? 0)}',
                            style: typography.body.xs.copyWith(fontWeight: .w600, color: const Color(0xFF10B981)),
                          ),
                        ],
                      ),
                    if (totalCount > previews.length)
                      Text(
                        '…and ${totalCount - previews.length} more item(s).',
                        style: typography.body.xs.copyWith(color: colors.mutedForeground),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildVideosTab(BuildContext context, bool runningBatch) {
    final typography = context.theme.typography;
    final colors = context.theme.colors;
    final items = (_topVideos?['items'] as List? ?? const []).cast<Map<String, dynamic>>();
    final estSave = (_topVideos?['estimated_total_saved_bytes'] as num?)?.toInt() ?? 0;

    return FCard(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: .stretch,
          spacing: 10,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: .center,
              children: [
                Text('Top ${items.length} Biggest Videos • Est. savings ~${formatBytes(estSave)}', style: typography.body.sm.copyWith(fontWeight: .w700)),
                for (final (k, lbl) in const [('balanced', 'Balanced'), ('high', 'High Quality'), ('max_savings', 'Max Savings')])
                  FButton(
                    variant: _batchPreset == k ? .primary : .outline,
                    size: .xs,
                    mainAxisSize: .min,
                    onPress: () => setState(() => _batchPreset = k),
                    child: Text(lbl),
                  ),
                FButton(
                  variant: .primary,
                  size: .xs,
                  mainAxisSize: .min,
                  prefix: const Icon(Icons.bolt, size: 14),
                  onPress: runningBatch || items.isEmpty
                      ? null
                      : () => _startBatch(items.map((e) => e['uuid'].toString()).toList()),
                  child: Text('Shrink All ${items.length}'),
                ),
              ],
            ),
            if (items.isEmpty)
              Text('No large videos found.', style: typography.body.xs.copyWith(color: colors.mutedForeground))
            else
              for (final it in items)
                Row(
                  spacing: 8,
                  children: [
                    Expanded(
                      child: Text(
                        '${it['filename']} • ${formatBytes((it['original_bytes'] as num?)?.toInt() ?? 0)}',
                        style: typography.body.xs,
                      ),
                    ),
                    Text(
                      'Save ~${formatBytes((it['estimated_saved_bytes'] as num?)?.toInt() ?? 0)}',
                      style: typography.body.xs.copyWith(color: const Color(0xFF10B981)),
                    ),
                    FButton(
                      variant: .outline,
                      size: .xs,
                      mainAxisSize: .min,
                      onPress: runningBatch ? null : () => _startBatch([it['uuid'].toString()]),
                      child: const Text('Shrink'),
                    ),
                  ],
                ),
          ],
        ),
      ),
    );
  }

  Widget _buildScreenTab(BuildContext context, bool runningBatch) {
    final typography = context.theme.typography;
    final colors = context.theme.colors;
    final items = (_screenRecs?['items'] as List? ?? const []).cast<Map<String, dynamic>>();
    final estSave = (_screenRecs?['estimated_total_saved_bytes'] as num?)?.toInt() ?? 0;

    return FCard(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: .stretch,
          spacing: 10,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: .center,
              children: [
                Text('Old Screen Recordings (${items.length}) • Est. savings ~${formatBytes(estSave)}', style: typography.body.sm.copyWith(fontWeight: .w700)),
                FButton(
                  variant: .primary,
                  size: .xs,
                  mainAxisSize: .min,
                  onPress: runningBatch || items.isEmpty
                      ? null
                      : () => _startBatch(items.map((e) => e['uuid'].toString()).toList(), preset: 'max_savings'),
                  child: const Text('Downgrade All to 720p HEVC'),
                ),
              ],
            ),
            if (items.isEmpty)
              Text('No 90+ day old screen recordings detected.', style: typography.body.xs.copyWith(color: colors.mutedForeground))
            else
              for (final it in items)
                Row(
                  spacing: 8,
                  children: [
                    Expanded(child: Text('${it['filename']} • ${it['reason']}', style: typography.body.xs)),
                    Text(formatBytes((it['original_bytes'] as num?)?.toInt() ?? 0), style: typography.body.xs.copyWith(color: colors.mutedForeground)),
                  ],
                ),
          ],
        ),
      ),
    );
  }

  Widget _buildLiveTab(BuildContext context) {
    final typography = context.theme.typography;
    final colors = context.theme.colors;
    final items = (_liveCands?['items'] as List? ?? const []).cast<Map<String, dynamic>>();
    final reclaim = (_liveCands?['total_reclaimable_bytes'] as num?)?.toInt() ?? 0;

    return FCard(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: .stretch,
          spacing: 10,
          children: [
            Text(
              'Heavy Live Photos → Sharp Still (${items.length}) • ~${formatBytes(reclaim)} in paired .MOV clips',
              style: typography.body.sm.copyWith(fontWeight: .w700),
            ),
            if (items.isEmpty)
              Text('No heavy Live Photos found.', style: typography.body.xs.copyWith(color: colors.mutedForeground))
            else
              for (final it in items)
                Row(
                  spacing: 8,
                  children: [
                    Expanded(child: Text('${it['filename']} • ${it['reason']}', style: typography.body.xs)),
                    FButton(
                      variant: .outline,
                      size: .xs,
                      mainAxisSize: .min,
                      onPress: _workingUuids.contains(it['uuid'].toString())
                          ? null
                          : () async {
                              final u = it['uuid'].toString();
                              setState(() => _workingUuids.add(u));
                              try {
                                final res = await widget.api.replaceLiveWithStill(u);
                                if (mounted) setState(() => _statusMsg = res['message']?.toString());
                              } catch (e) {
                                if (mounted) setState(() => _statusMsg = 'Failed: $e');
                              } finally {
                                if (mounted) setState(() => _workingUuids.remove(u));
                              }
                            },
                      child: Text(_workingUuids.contains(it['uuid'].toString()) ? 'Working...' : 'Keep Still Only'),
                    ),
                  ],
                ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeicTab(BuildContext context) {
    final typography = context.theme.typography;
    final colors = context.theme.colors;
    final items = (_heavyRaw?['items'] as List? ?? const []).cast<Map<String, dynamic>>();
    final estSave = (_heavyRaw?['estimated_total_saved_bytes'] as num?)?.toInt() ?? 0;

    return FCard(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: .stretch,
          spacing: 10,
          children: [
            Text(
              'Heavy PNG / RAW → HEIC (${items.length}) • Est. savings ~${formatBytes(estSave)}',
              style: typography.body.sm.copyWith(fontWeight: .w700),
            ),
            if (items.isEmpty)
              Text('No heavy PNG / TIFF / RAW photos found.', style: typography.body.xs.copyWith(color: colors.mutedForeground))
            else
              for (final it in items)
                Row(
                  spacing: 8,
                  children: [
                    Expanded(
                      child: Text(
                        '${it['filename']} • ${formatBytes((it['original_bytes'] as num?)?.toInt() ?? 0)}',
                        style: typography.body.xs,
                      ),
                    ),
                    Text(
                      'Save ~${formatBytes((it['estimated_saved_bytes'] as num?)?.toInt() ?? 0)}',
                      style: typography.body.xs.copyWith(color: const Color(0xFF10B981)),
                    ),
                    FButton(
                      variant: .outline,
                      size: .xs,
                      mainAxisSize: .min,
                      onPress: _workingUuids.contains(it['uuid'].toString())
                          ? null
                          : () async {
                              final u = it['uuid'].toString();
                              setState(() => _workingUuids.add(u));
                              try {
                                final res = await widget.api.convertUncompressedToHeic(u);
                                if (mounted) setState(() => _statusMsg = res['message']?.toString());
                              } catch (e) {
                                if (mounted) setState(() => _statusMsg = 'Failed: $e');
                              } finally {
                                if (mounted) setState(() => _workingUuids.remove(u));
                              }
                            },
                      child: Text(_workingUuids.contains(it['uuid'].toString()) ? 'Converting...' : 'Convert to HEIC'),
                    ),
                  ],
                ),
          ],
        ),
      ),
    );
  }

  Widget _buildHistoryTab(BuildContext context) {
    final typography = context.theme.typography;
    final colors = context.theme.colors;
    final entries = (_shrinkHistory?['entries'] as List? ?? const []).cast<Map<String, dynamic>>();
    final totalSaved = (_shrinkHistory?['total_saved_bytes'] as num?)?.toInt() ?? 0;

    return FCard(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: .stretch,
          spacing: 10,
          children: [
            Text(
              'Shrink & Replace History (${entries.length}) • All-time saved: ${formatBytes(totalSaved)}',
              style: typography.body.sm.copyWith(fontWeight: .w700),
            ),
            if (entries.isEmpty)
              Text(
                'No videos or photos replaced yet. Every verified shrink records date, GPS, album & savings proof here.',
                style: typography.body.xs.copyWith(color: colors.mutedForeground),
              )
            else
              for (final e in entries)
                Row(
                  spacing: 8,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: .start,
                        children: [
                          Text('${e['filename']} • ${e['operation']}', style: typography.body.xs.copyWith(fontWeight: .w600)),
                          Text(
                            '${formatBytes((e['original_bytes'] as num?)?.toInt() ?? 0)} → ${formatBytes((e['new_bytes'] as num?)?.toInt() ?? 0)} (-${e['savings_percent']}%)'
                            '${e['date_preserved'] == true ? ' • Date ✓' : ''}'
                            '${e['gps_preserved'] == true ? ' • GPS ✓' : ''}'
                            '${((e['albums_restored'] as List?) ?? const []).isNotEmpty ? ' • Albums ✓' : ''}',
                            style: typography.body.xs.copyWith(color: colors.mutedForeground),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      '-${formatBytes((e['saved_bytes'] as num?)?.toInt() ?? 0)}',
                      style: typography.body.xs.copyWith(color: const Color(0xFF10B981), fontWeight: .w700),
                    ),
                  ],
                ),
          ],
        ),
      ),
    );
  }

  Widget _buildDatesTab(BuildContext context) {
    final typography = context.theme.typography;
    final colors = context.theme.colors;
    final waItems = (_waDates?['items'] as List? ?? const []).cast<Map<String, dynamic>>();
    final tzItems = (_tzDrift?['items'] as List? ?? const []).cast<Map<String, dynamic>>();

    return Column(
      crossAxisAlignment: .stretch,
      spacing: 12,
      children: [
        FCard(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: .stretch,
              spacing: 10,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: .center,
                  children: [
                    Text('WhatsApp & Filename Date Rescue (${waItems.length})', style: typography.body.sm.copyWith(fontWeight: .w700)),
                    if (waItems.isNotEmpty)
                      FButton(
                        variant: .primary,
                        size: .xs,
                        mainAxisSize: .min,
                        onPress: () async {
                          final payload = waItems
                              .map((e) => {
                                    'uuid': e['uuid'].toString(),
                                    'suggested_date_iso': e['suggested_date_iso'].toString(),
                                  })
                              .toList();
                          final res = await widget.api.fixDatesBatch(payload);
                          if (mounted) {
                            setState(() => _statusMsg = res['message']?.toString());
                            await _loadTab('dates');
                          }
                        },
                        child: Text('Fix All ${waItems.length} Dates'),
                      ),
                  ],
                ),
                if (waItems.isEmpty)
                  Text('No mismatched WhatsApp/filename dates detected.', style: typography.body.xs.copyWith(color: colors.mutedForeground))
                else
                  for (final it in waItems.take(25))
                    Row(
                      spacing: 8,
                      children: [
                        Expanded(child: Text('${it['filename']} — ${it['reason']}', style: typography.body.xs)),
                        FButton(
                          variant: .outline,
                          size: .xs,
                          mainAxisSize: .min,
                          onPress: () async {
                            final res = await widget.api.setAssetDate(
                              uuid: it['uuid'].toString(),
                              dateIso: it['suggested_date_iso'].toString(),
                              copyGps: false,
                              copyAlbums: false,
                            );
                            if (mounted) {
                              setState(() => _statusMsg = res['message']?.toString());
                              await _loadTab('dates');
                            }
                          },
                          child: const Text('Fix'),
                        ),
                      ],
                    ),
              ],
            ),
          ),
        ),
        FCard(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: .stretch,
              spacing: 10,
              children: [
                Text('Timezone Drift Detector (${tzItems.length})', style: typography.body.sm.copyWith(fontWeight: .w700)),
                if (tzItems.isEmpty)
                  Text('No timezone-shifted timestamps detected.', style: typography.body.xs.copyWith(color: colors.mutedForeground))
                else
                  for (final it in tzItems.take(25))
                    Row(
                      spacing: 8,
                      children: [
                        Expanded(child: Text('${it['filename']} — ${it['reason']}', style: typography.body.xs)),
                        FButton(
                          variant: .outline,
                          size: .xs,
                          mainAxisSize: .min,
                          onPress: () async {
                            final res = await widget.api.shiftTimezoneBatch(
                              uuids: [it['uuid'].toString()],
                              offsetHours: (it['suggested_offset_hours'] as num?)?.toDouble() ?? 0.0,
                            );
                            if (mounted) {
                              setState(() => _statusMsg = res['message']?.toString());
                              await _loadTab('dates');
                            }
                          },
                          child: Text('Shift ${it['suggested_offset_hours']}h'),
                        ),
                      ],
                    ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
