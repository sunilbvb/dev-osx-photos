import 'dart:async';

import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../models/photo_models.dart';
import '../services/api_client.dart';

class BackgroundJobsDialog extends StatefulWidget {
  final PhotosApiClient api;
  final bool scanning;
  final bool clustering;
  final bool analyzingBatch;
  final VoidCallback onStartIndexAll;
  final VoidCallback onOpenStorageRescue;
  final Future<void> Function() onStopIndexer;
  final ValueChanged<int>? onRunningCountChanged;

  const BackgroundJobsDialog({
    required this.api,
    required this.scanning,
    required this.clustering,
    required this.analyzingBatch,
    required this.onStartIndexAll,
    required this.onOpenStorageRescue,
    required this.onStopIndexer,
    this.onRunningCountChanged,
    super.key,
  });

  @override
  State<BackgroundJobsDialog> createState() => _BackgroundJobsDialogState();
}

class _BackgroundJobsDialogState extends State<BackgroundJobsDialog> {
  Timer? _timer;
  Map<String, dynamic>? _snapshot;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _refresh();
    _timer = Timer.periodic(const Duration(seconds: 2), (_) => _refresh());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    try {
      final data = await widget.api.getBackgroundJobs();
      if (!mounted) return;
      final count = (data['running_count'] as num?)?.toInt() ?? 0;
      widget.onRunningCountChanged?.call(count);
      setState(() {
        _snapshot = data;
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.theme.colors;
    final typography = context.theme.typography;

    final indexer = (_snapshot?['visual_indexer'] as Map?)?.cast<String, dynamic>() ?? const {};
    final batch = (_snapshot?['batch_shrink'] as Map?)?.cast<String, dynamic>() ?? const {};
    final shrinks = ((_snapshot?['video_shrinks'] as List?) ?? const [])
        .whereType<Map>()
        .map((m) => m.cast<String, dynamic>())
        .toList();

    final idxRunning = indexer['running'] == true;
    final idxProcessed = (indexer['processed'] as num?)?.toInt() ?? 0;
    final idxTotal = (indexer['total'] as num?)?.toInt() ?? 0;
    final idxPercent = ((indexer['percent'] as num?)?.toDouble() ?? 0.0) / 100.0;
    final idxCurrent = indexer['current_filename']?.toString() ?? '';
    final idxIndexed = (indexer['indexed'] as num?)?.toInt() ?? 0;

    final batchRunning = batch['running'] == true;
    final batchCompleted = (batch['completed'] as num?)?.toInt() ?? 0;
    final batchTotal = (batch['total'] as num?)?.toInt() ?? 0;
    final batchCurrent = batch['current_filename']?.toString() ?? '';
    final batchStage = batch['current_stage']?.toString() ?? '';
    final batchSaved = (batch['total_saved_bytes'] as num?)?.toInt() ?? 0;
    final batchProgress = batchTotal > 0 ? (batchCompleted / batchTotal).clamp(0.0, 1.0) : 0.0;

    final hasClientTask = widget.scanning || widget.clustering || widget.analyzingBatch;
    final hasAnyHistoryOrActive =
        hasClientTask || idxRunning || idxTotal > 0 || batchRunning || batchTotal > 0 || shrinks.isNotEmpty;

    final runningCount = ((_snapshot?['running_count'] as num?)?.toInt() ?? 0) +
        (widget.scanning ? 1 : 0) +
        (widget.clustering ? 1 : 0) +
        (widget.analyzingBatch ? 1 : 0);

    return FDialog(
      constraints: const BoxConstraints(minWidth: 460, maxWidth: 640),
      builder: (context, _) => Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          mainAxisSize: .min,
          crossAxisAlignment: .stretch,
          spacing: 12,
          children: [
            Row(
              mainAxisAlignment: .spaceBetween,
              children: [
                Row(
                  spacing: 8,
                  children: [
                    Icon(FLucideIcons.activity, size: 18, color: colors.primary),
                    Text(
                      'Background Processes & Jobs',
                      style: typography.display.sm.copyWith(fontWeight: .w700),
                    ),
                    FBadge(
                      variant: runningCount > 0 ? .primary : .outline,
                      child: Text(runningCount > 0 ? '$runningCount running' : 'Idle'),
                    ),
                  ],
                ),
                Row(
                  spacing: 4,
                  children: [
                    FButton.icon(
                      variant: .ghost,
                      size: .xs,
                      semanticsLabel: 'Refresh jobs',
                      onPress: _refresh,
                      child: const Icon(FLucideIcons.refreshCw, size: 14),
                    ),
                    FButton.icon(
                      variant: .ghost,
                      size: .xs,
                      semanticsLabel: 'Close',
                      onPress: () => Navigator.of(context).pop(),
                      child: const Icon(FLucideIcons.x, size: 16),
                    ),
                  ],
                ),
              ],
            ),
            Text(
              'Live monitor for all running & recent background work (auto-refreshes every 2s). '
              'Open anytime via header Jobs button, or search "background jobs" in Cmd + K / Cmd + Shift + K.',
              style: typography.body.xs.copyWith(color: colors.mutedForeground),
            ),
            if (_error != null)
              FBadge(variant: .destructive, child: Text('Error loading jobs: $_error')),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 380),
              child: _loading && _snapshot == null
                  ? const Padding(
                      padding: EdgeInsets.all(24),
                      child: Center(child: FCircularProgress()),
                    )
                  : ListView(
                      shrinkWrap: true,
                      children: [
                        if (widget.scanning)
                          _jobCard(
                            context,
                            title: 'Scanning Apple Photos Library',
                            subtitle: 'Reading Photos.sqlite strictly read-only...',
                            running: true,
                            progress: null,
                          ),
                        if (widget.clustering)
                          _jobCard(
                            context,
                            title: 'Clustering Duplicates & Bursts',
                            subtitle: 'Grouping similar photos & videos...',
                            running: true,
                            progress: null,
                          ),
                        if (widget.analyzingBatch)
                          _jobCard(
                            context,
                            title: 'Running Batch AI / OCR Analysis',
                            subtitle: 'Extracting text, captions & verdicts...',
                            running: true,
                            progress: null,
                          ),
                        if (idxRunning || idxTotal > 0)
                          _jobCard(
                            context,
                            title: idxRunning
                                ? 'Visual & Outfit Color Indexer (Running)'
                                : 'Visual & Outfit Color Indexer (Last Run)',
                            subtitle: idxRunning
                                ? '$idxProcessed / $idxTotal processed ($idxIndexed tagged)${idxCurrent.isNotEmpty ? ' • $idxCurrent' : ''}'
                                : '$idxProcessed / $idxTotal processed ($idxIndexed tagged)',
                            running: idxRunning,
                            progress: idxTotal > 0 ? idxPercent.clamp(0.0, 1.0) : null,
                            trailing: idxRunning
                                ? FButton(
                                    variant: .destructive,
                                    size: .xs,
                                    mainAxisSize: .min,
                                    onPress: () async {
                                      await widget.onStopIndexer();
                                      await _refresh();
                                    },
                                    child: const Text('Stop'),
                                  )
                                : FBadge(variant: .outline, child: const Text('Done')),
                          ),
                        if (batchRunning || batchTotal > 0)
                          _jobCard(
                            context,
                            title: batchRunning
                                ? 'Batch Video Shrink (Running)'
                                : 'Batch Video Shrink (Last Run)',
                            subtitle:
                                '$batchCompleted / $batchTotal done • Saved ${formatBytes(batchSaved)}'
                                '${batchCurrent.isNotEmpty ? ' • $batchCurrent' : ''}'
                                '${batchStage.isNotEmpty ? ' ($batchStage)' : ''}',
                            running: batchRunning,
                            progress: batchProgress,
                            trailing: batchRunning
                                ? FButton(
                                    variant: .destructive,
                                    size: .xs,
                                    mainAxisSize: .min,
                                    onPress: () async {
                                      await widget.api.stopBatchShrink();
                                      await _refresh();
                                    },
                                    child: const Text('Stop'),
                                  )
                                : FBadge(variant: .outline, child: const Text('Finished')),
                          ),
                        for (final job in shrinks) _buildSingleShrinkRow(context, job),
                        if (!hasAnyHistoryOrActive)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 22),
                            child: Column(
                              spacing: 8,
                              children: [
                                Icon(FLucideIcons.circleCheck, size: 28, color: colors.mutedForeground),
                                Text(
                                  'All quiet — no background processes running right now.',
                                  style: typography.body.sm.copyWith(fontWeight: .w600),
                                ),
                                Text(
                                  'Start visual indexing or batch video shrink to watch live progress here.',
                                  style: typography.body.xs.copyWith(color: colors.mutedForeground),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: .end,
              children: [
                if (!idxRunning)
                  FButton(
                    variant: .outline,
                    size: .sm,
                    mainAxisSize: .min,
                    prefix: const Icon(Icons.visibility_outlined, size: 14),
                    onPress: () {
                      Navigator.of(context).pop();
                      widget.onStartIndexAll();
                    },
                    child: const Text('Index All Photos'),
                  ),
                FButton(
                  variant: .outline,
                  size: .sm,
                  mainAxisSize: .min,
                  prefix: const Icon(Icons.bolt, size: 14),
                  onPress: () {
                    Navigator.of(context).pop();
                    widget.onOpenStorageRescue();
                  },
                  child: const Text('Storage Rescue'),
                ),
                FButton(
                  variant: .primary,
                  size: .sm,
                  mainAxisSize: .min,
                  onPress: () => Navigator.of(context).pop(),
                  child: const Text('Close'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSingleShrinkRow(BuildContext context, Map<String, dynamic> job) {
    final state = job['state']?.toString() ?? 'idle';
    final filename = job['filename']?.toString() ?? job['uuid']?.toString() ?? 'Video';
    final stage = job['stage_label']?.toString() ?? state;
    final msg = job['message']?.toString() ?? '';
    final err = job['error']?.toString();
    final progress = (job['progress'] as num?)?.toDouble() ?? 0.0;
    final savedBytes = (job['saved_bytes'] as num?)?.toInt() ?? 0;
    final active = {'queued', 'downloading', 'compressing', 'replacing'}.contains(state);
    final awaiting = state == 'awaiting_verify';

    return _jobCard(
      context,
      title: 'Shrink: $filename',
      subtitle: err != null && err.isNotEmpty
          ? 'Error: $err'
          : awaiting
              ? 'Ready for Before vs After verification • Saved ${formatBytes(savedBytes)}'
              : msg.isNotEmpty
                  ? msg
                  : stage,
      running: active,
      progress: active ? progress.clamp(0.0, 1.0) : (state == 'done' ? 1.0 : null),
      trailing: FBadge(
        variant: state == 'error'
            ? .destructive
            : (active || awaiting ? .primary : .outline),
        child: Text(
          awaiting
              ? 'Verify'
              : state == 'done'
                  ? 'Done'
                  : state == 'error'
                      ? 'Error'
                      : stage,
        ),
      ),
    );
  }

  Widget _jobCard(
    BuildContext context, {
    required String title,
    required String subtitle,
    required bool running,
    required double? progress,
    Widget? trailing,
  }) {
    final colors = context.theme.colors;
    final typography = context.theme.typography;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: FCard(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: .start,
            spacing: 6,
            children: [
              Row(
                spacing: 8,
                children: [
                  if (running)
                    const SizedBox(width: 14, height: 14, child: FCircularProgress())
                  else
                    Icon(FLucideIcons.circleCheck, size: 15, color: colors.mutedForeground),
                  Expanded(
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: .ellipsis,
                      style: typography.body.sm.copyWith(fontWeight: .w600),
                    ),
                  ),
                  ?trailing,
                ],
              ),
              Text(
                subtitle,
                maxLines: 2,
                overflow: .ellipsis,
                style: typography.body.xs.copyWith(color: colors.mutedForeground),
              ),
              if (progress != null) FDeterminateProgress(value: progress),
            ],
          ),
        ),
      ),
    );
  }
}
