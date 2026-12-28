import 'dart:async';

import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../models/photo_models.dart';
import '../services/api_client.dart';

class VideoShrinkDialog extends StatefulWidget {
  final PhotoItem item;
  final PhotosApiClient api;
  final VoidCallback? onCompleted;

  const VideoShrinkDialog({
    required this.item,
    required this.api,
    this.onCompleted,
    super.key,
  });

  @override
  State<VideoShrinkDialog> createState() => _VideoShrinkDialogState();
}

class _VideoShrinkDialogState extends State<VideoShrinkDialog> {
  String _preset = 'balanced';
  bool _replaceOriginal = true;
  bool _loadingEstimate = true;
  Map<String, dynamic>? _estimate;
  Map<String, dynamic>? _job;
  String? _error;
  Timer? _pollTimer;

  @override
  void initState() {
    super.initState();
    _fetchEstimate('balanced');
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    super.dispose();
  }

  Future<void> _fetchEstimate(String preset) async {
    setState(() {
      _preset = preset;
      _loadingEstimate = true;
      _error = null;
    });
    try {
      final est = await widget.api.getVideoShrinkEstimate(widget.item.uuid, preset: preset);
      if (!mounted) return;
      setState(() {
        _estimate = est;
        _loadingEstimate = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loadingEstimate = false;
      });
    }
  }

  Future<void> _startShrink() async {
    setState(() {
      _error = null;
      _job = {'state': 'queued', 'progress': 0.05, 'stage_label': 'Starting shrink job...'};
    });
    try {
      final started = await widget.api.startVideoShrink(
        uuid: widget.item.uuid,
        preset: _preset,
        replaceOriginal: _replaceOriginal,
      );
      if (!mounted) return;
      setState(() => _job = started);
      _pollTimer?.cancel();
      _pollTimer = Timer.periodic(const Duration(milliseconds: 800), (_) => _pollStatus());
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _job = null;
        _error = e.toString();
      });
    }
  }

  Future<void> _pollStatus() async {
    try {
      final status = await widget.api.getVideoShrinkStatus(widget.item.uuid);
      if (!mounted) return;
      setState(() => _job = status);
      final state = status['state']?.toString() ?? '';
      if (state == 'done' || state == 'error') {
        _pollTimer?.cancel();
        if (state == 'done') {
          widget.onCompleted?.call();
        }
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.theme.colors;
    final typography = context.theme.typography;
    final state = _job?['state']?.toString() ?? 'idle';
    final isRunning = state == 'queued' || state == 'downloading' || state == 'compressing' || state == 'replacing';
    final isDone = state == 'done';
    final isError = state == 'error';
    final progress = (_job?['progress'] as num?)?.toDouble() ?? 0.0;

    return FDialog(
      constraints: const BoxConstraints(minWidth: 460, maxWidth: 620),
      builder: (context, _) => SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: .min,
            crossAxisAlignment: .stretch,
            spacing: 14,
            children: [
              Row(
                mainAxisAlignment: .spaceBetween,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: .start,
                      spacing: 2,
                      children: [
                        Text(
                          '1-Click Shrink & Replace',
                          style: typography.display.sm.copyWith(fontWeight: .w700),
                        ),
                        Text(
                          '${widget.item.filename} • ${formatBytes(widget.item.sizeBytes)}',
                          style: typography.body.xs.copyWith(color: colors.mutedForeground),
                        ),
                      ],
                    ),
                  ),
                  FButton.icon(
                    variant: .ghost,
                    size: .sm,
                    onPress: () => Navigator.of(context).pop(),
                    child: const Icon(FLucideIcons.x, size: 16),
                  ),
                ],
              ),
              if (!isRunning && !isDone) ...[
                Text(
                  'Automatically downloads from iCloud (if needed), compresses with HEVC while preserving original audio, keeps your exact date, location & albums, and safely moves the giant original to Recently Deleted (30-day recovery).',
                  style: typography.body.xs.copyWith(color: colors.mutedForeground),
                ),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final (key, label) in const [
                      ('balanced', 'Balanced (Recommended)'),
                      ('high', 'High Quality'),
                      ('max_savings', 'Max Savings'),
                    ])
                      FButton(
                        variant: _preset == key ? .primary : .outline,
                        size: .xs,
                        mainAxisSize: .min,
                        onPress: () => _fetchEstimate(key),
                        child: Text(label),
                      ),
                  ],
                ),
                FCard(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: _loadingEstimate
                        ? const Center(child: SizedBox(width: 18, height: 18, child: FCircularProgress()))
                        : Column(
                            crossAxisAlignment: .start,
                            spacing: 4,
                            children: [
                              Text(
                                _estimate?['summary_text']?.toString() ?? 'Ready to estimate.',
                                style: typography.body.xs.copyWith(fontWeight: .w600),
                              ),
                              if (((_estimate?['albums'] as List?) ?? const []).isNotEmpty)
                                Text(
                                  'Will restore to album(s): ${(_estimate!['albums'] as List).join(', ')}',
                                  style: typography.body.xs.copyWith(color: colors.mutedForeground),
                                ),
                              Text(
                                'Engine: ${_estimate?['engine'] ?? 'avconvert'}'
                                '${_estimate?['needs_icloud_download'] == true ? ' • Needs iCloud download first' : ' • Local file ready'}',
                                style: typography.body.xs.copyWith(color: colors.mutedForeground),
                              ),
                            ],
                          ),
                  ),
                ),
                FTappable(
                  onPress: () => setState(() => _replaceOriginal = !_replaceOriginal),
                  child: Row(
                    spacing: 10,
                    children: [
                      FCheckbox(
                        value: _replaceOriginal,
                        onChange: (v) => setState(() => _replaceOriginal = v),
                      ),
                      Expanded(
                        child: Text(
                          'Replace original safely (move giant file to Recently Deleted for 30 days)',
                          style: typography.body.xs,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              if (isRunning || isDone || isError)
                FCard(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: .stretch,
                      spacing: 8,
                      children: [
                        Row(
                          spacing: 8,
                          children: [
                            if (isRunning)
                              const SizedBox(width: 16, height: 16, child: FCircularProgress())
                            else if (isDone)
                              const Icon(FLucideIcons.check, size: 18, color: Color(0xFF10B981))
                            else
                              Icon(FLucideIcons.circleAlert, size: 18, color: colors.destructive),
                            Expanded(
                              child: Text(
                                _job?['stage_label']?.toString() ?? '',
                                style: typography.body.sm.copyWith(fontWeight: .w700),
                              ),
                            ),
                          ],
                        ),
                        if (isRunning) FDeterminateProgress(value: progress.clamp(0.0, 1.0)),
                        if ((_job?['message']?.toString() ?? '').isNotEmpty)
                          Text(
                            _job!['message'].toString(),
                            style: typography.body.xs.copyWith(
                              color: isError ? colors.destructive : colors.primary,
                            ),
                          ),
                      ],
                    ),
                  ),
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
                    onPress: () => Navigator.of(context).pop(),
                    child: Text(isDone ? 'Done' : isRunning ? 'Hide (Runs in Background)' : 'Cancel'),
                  ),
                  if (!isRunning && !isDone)
                    FButton(
                      variant: .primary,
                      size: .sm,
                      mainAxisSize: .min,
                      prefix: const Icon(Icons.bolt, size: 15),
                      onPress: _startShrink,
                      child: const Text('Shrink & Replace Now'),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
