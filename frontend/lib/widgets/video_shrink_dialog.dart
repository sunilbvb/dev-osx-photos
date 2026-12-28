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
  bool _verifyBeforeReplace = false;
  bool _loadingEstimate = true;
  bool _detectingDead = false;
  bool _trimmingDead = false;
  Map<String, dynamic>? _estimate;
  Map<String, dynamic>? _job;
  Map<String, dynamic>? _deadReport;
  String? _error;
  Timer? _pollTimer;
  double _compareTimestamp = 1.0;
  int _frameBust = 0;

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

  Future<void> _detectDeadSegments() async {
    setState(() {
      _detectingDead = true;
      _error = null;
    });
    try {
      final rep = await widget.api.detectDeadSegments(widget.item.uuid);
      if (!mounted) return;
      setState(() {
        _deadReport = rep;
        _detectingDead = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _detectingDead = false;
      });
    }
  }

  Future<void> _trimDeadSegments() async {
    final rep = _deadReport;
    if (rep == null) return;
    setState(() {
      _trimmingDead = true;
      _error = null;
    });
    try {
      final res = await widget.api.trimAndReplaceVideo(
        widget.item.uuid,
        startSec: (rep['suggested_start_sec'] as num?)?.toDouble() ?? 0.0,
        endSec: (rep['suggested_end_sec'] as num?)?.toDouble() ?? 10.0,
        replaceOriginal: _replaceOriginal,
      );
      if (!mounted) return;
      setState(() {
        _trimmingDead = false;
        _job = {
          'state': 'done',
          'stage_label': res['simulated'] == true ? 'Trimmed (Demo Mode)' : 'Trimmed & Replaced!',
          'progress': 1.0,
          'message': res['message']?.toString() ?? 'Trim complete.',
        };
      });
      widget.onCompleted?.call();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _trimmingDead = false;
        _error = e.toString();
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
        verifyBeforeReplace: _verifyBeforeReplace,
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

  Future<void> _confirmReplace() async {
    setState(() => _error = null);
    try {
      final res = await widget.api.confirmVideoShrinkReplace(
        widget.item.uuid,
        replaceOriginal: _replaceOriginal,
      );
      if (!mounted) return;
      setState(() => _job = res);
      final st = res['state']?.toString() ?? '';
      if (st == 'done') {
        widget.onCompleted?.call();
      } else {
        _pollTimer?.cancel();
        _pollTimer = Timer.periodic(const Duration(milliseconds: 700), (_) => _pollStatus());
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    }
  }

  Future<void> _discardPreview() async {
    _pollTimer?.cancel();
    try {
      await widget.api.discardVideoShrink(widget.item.uuid);
    } catch (_) {}
    if (!mounted) return;
    setState(() => _job = null);
  }

  Future<void> _pollStatus() async {
    try {
      final status = await widget.api.getVideoShrinkStatus(widget.item.uuid);
      if (!mounted) return;
      setState(() => _job = status);
      final state = status['state']?.toString() ?? '';
      if (state == 'done' || state == 'error' || state == 'awaiting_verify') {
        _pollTimer?.cancel();
        if (state == 'done') {
          widget.onCompleted?.call();
        } else if (state == 'awaiting_verify') {
          setState(() => _frameBust++);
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
    final isAwaitingVerify = state == 'awaiting_verify';
    final isDone = state == 'done';
    final isError = state == 'error';
    final progress = (_job?['progress'] as num?)?.toDouble() ?? 0.0;
    final compare = _job?['compare'] as Map<String, dynamic>?;
    final maxDur = ((compare?['duration_sec'] as num?)?.toDouble() ?? 20.0).clamp(2.0, 600.0);

    return FDialog(
      constraints: BoxConstraints(minWidth: 480, maxWidth: isAwaitingVerify ? 780 : 650),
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
              if (!isRunning && !isDone && !isAwaitingVerify) ...[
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
                  onPress: () => setState(() => _verifyBeforeReplace = !_verifyBeforeReplace),
                  child: Row(
                    spacing: 10,
                    children: [
                      FCheckbox(
                        value: _verifyBeforeReplace,
                        onChange: (v) => setState(() => _verifyBeforeReplace = v),
                      ),
                      Expanded(
                        child: Text(
                          'Verify Before vs After frames & specs before replacing original',
                          style: typography.body.xs,
                        ),
                      ),
                    ],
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
                // Auto-Trim Dead Intro / Outro section
                FCard(
                  child: Padding(
                    padding: const EdgeInsets.all(10),
                    child: Column(
                      crossAxisAlignment: .start,
                      spacing: 8,
                      children: [
                        Row(
                          mainAxisAlignment: .spaceBetween,
                          children: [
                            Text(
                              'Auto-Trim Dead Intro / Outro',
                              style: typography.body.xs.copyWith(fontWeight: .w700),
                            ),
                            FButton(
                              variant: .outline,
                              size: .xs,
                              mainAxisSize: .min,
                              onPress: _detectingDead ? null : _detectDeadSegments,
                              child: Text(_detectingDead ? 'Scanning...' : 'Detect Dead Footage'),
                            ),
                          ],
                        ),
                        if (_deadReport != null) ...[
                          Text(
                            _deadReport!['reason']?.toString() ?? '',
                            style: typography.body.xs.copyWith(color: colors.mutedForeground),
                          ),
                          if (_deadReport!['has_dead_segments'] == true)
                            FButton(
                              variant: .secondary,
                              size: .xs,
                              mainAxisSize: .min,
                              onPress: _trimmingDead ? null : _trimDeadSegments,
                              child: Text(
                                _trimmingDead
                                    ? 'Trimming...'
                                    : 'Trim & Save ~${formatBytes((_deadReport!['estimated_saved_bytes'] as num?)?.toInt() ?? 0)}',
                              ),
                            ),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
              if (isAwaitingVerify && compare != null) ...[
                FCard(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: .stretch,
                      spacing: 10,
                      children: [
                        Text(
                          'Before vs After Quality Verification',
                          style: typography.body.sm.copyWith(fontWeight: .w700),
                        ),
                        Row(
                          spacing: 10,
                          children: [
                            Expanded(
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: Image.network(
                                  widget.api.videoShrinkCompareFrameUrl(
                                    widget.item.uuid,
                                    side: 'before',
                                    timestampSec: _compareTimestamp,
                                    cacheBust: _frameBust,
                                  ),
                                  height: 190,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, _, _) => Container(
                                    height: 190,
                                    color: colors.muted,
                                    alignment: Alignment.center,
                                    child: Text('Before frame unavailable', style: typography.body.xs),
                                  ),
                                ),
                              ),
                            ),
                            Expanded(
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: Image.network(
                                  widget.api.videoShrinkCompareFrameUrl(
                                    widget.item.uuid,
                                    side: 'after',
                                    timestampSec: _compareTimestamp,
                                    cacheBust: _frameBust,
                                  ),
                                  height: 190,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, _, _) => Container(
                                    height: 190,
                                    color: colors.muted,
                                    alignment: Alignment.center,
                                    child: Text('After frame unavailable', style: typography.body.xs),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        Material(
                          color: Colors.transparent,
                          child: Row(
                            spacing: 8,
                            children: [
                              Text('${_compareTimestamp.toStringAsFixed(1)}s', style: typography.body.xs),
                              Expanded(
                                child: Slider(
                                  value: _compareTimestamp.clamp(0.0, maxDur),
                                  min: 0.0,
                                  max: maxDur,
                                  onChanged: (v) => setState(() => _compareTimestamp = v),
                                  onChangeEnd: (_) => setState(() => _frameBust++),
                                ),
                              ),
                              Text('${maxDur.toStringAsFixed(1)}s', style: typography.body.xs),
                            ],
                          ),
                        ),
                        Wrap(
                          spacing: 14,
                          runSpacing: 6,
                          children: [
                            Text(
                              'Size: ${formatBytes((compare['original_bytes'] as num?)?.toInt() ?? 0)} → ${formatBytes((compare['compressed_bytes'] as num?)?.toInt() ?? 0)} (-${compare['savings_percent']}%)',
                              style: typography.body.xs.copyWith(fontWeight: .w700, color: const Color(0xFF10B981)),
                            ),
                            Text(
                              'Res: ${compare['before_resolution']} → ${compare['after_resolution']}',
                              style: typography.body.xs.copyWith(color: colors.mutedForeground),
                            ),
                            Text(
                              'Codec: ${compare['before_codec']} → ${compare['after_codec']}',
                              style: typography.body.xs.copyWith(color: colors.mutedForeground),
                            ),
                            Text(
                              compare['audio_note']?.toString() ?? '',
                              style: typography.body.xs.copyWith(color: colors.mutedForeground),
                            ),
                          ],
                        ),
                      ],
                    ),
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
                  if (isAwaitingVerify) ...[
                    FButton(
                      variant: .outline,
                      size: .sm,
                      mainAxisSize: .min,
                      onPress: _discardPreview,
                      child: const Text('Discard & Keep Original'),
                    ),
                    FButton(
                      variant: .primary,
                      size: .sm,
                      mainAxisSize: .min,
                      prefix: const Icon(FLucideIcons.check, size: 15),
                      onPress: _confirmReplace,
                      child: Text(
                        _replaceOriginal ? 'Confirm & Replace Original' : 'Save Shrunk Copy',
                      ),
                    ),
                  ] else ...[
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
                        child: Text(_verifyBeforeReplace ? 'Compress & Verify' : 'Shrink & Replace Now'),
                      ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
