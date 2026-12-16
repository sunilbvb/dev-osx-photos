import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../models/photo_models.dart';

class ThresholdsDialog extends StatefulWidget {
  final ScanThresholds initial;
  final Future<void> Function(ScanThresholds updated) onApplyAndRescan;

  const ThresholdsDialog({
    required this.initial,
    required this.onApplyAndRescan,
    super.key,
  });

  @override
  State<ThresholdsDialog> createState() => _ThresholdsDialogState();
}

class _ThresholdsDialogState extends State<ThresholdsDialog> {
  late double _overall;
  late double _failure;
  late int _minVideoMb;
  late bool _protectPeople;
  late bool _protectAlbums;
  bool _running = false;

  @override
  void initState() {
    super.initState();
    _overall = widget.initial.overallThreshold;
    _failure = widget.initial.failureThreshold;
    _minVideoMb = widget.initial.minVideoMb;
    _protectPeople = widget.initial.protectPeople;
    _protectAlbums = widget.initial.protectAlbums;
  }

  Future<void> _apply() async {
    if (_running) return;
    setState(() => _running = true);
    try {
      await widget.onApplyAndRescan(
        ScanThresholds(
          overallThreshold: _overall,
          failureThreshold: _failure,
          minVideoMb: _minVideoMb,
          protectPeople: _protectPeople,
          protectAlbums: _protectAlbums,
        ),
      );
      if (mounted) Navigator.of(context).pop();
    } finally {
      if (mounted) setState(() => _running = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.theme.colors;
    final typography = context.theme.typography;

    return FDialog(
      builder: (context, _) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: .min,
          crossAxisAlignment: .stretch,
          spacing: 14,
          children: [
            Text('Quality & Guardrail Thresholds', style: typography.display.sm.copyWith(fontWeight: .w600)),
            _sliderRow(
              context,
              label: 'Flag photos with overall score below: ${_overall.toStringAsFixed(2)}',
              value: _overall,
              min: 0.05,
              max: 0.60,
              divisions: 11,
              onChanged: (v) => setState(() => _overall = v),
            ),
            _sliderRow(
              context,
              label: 'Flag technical failure below: ${_failure.toStringAsFixed(2)}',
              value: _failure,
              min: -0.90,
              max: 0.0,
              divisions: 9,
              onChanged: (v) => setState(() => _failure = v),
            ),
            _sliderRow(
              context,
              label: 'Flag large videos over: $_minVideoMb MB',
              value: _minVideoMb.toDouble(),
              min: 50,
              max: 1000,
              divisions: 19,
              onChanged: (v) => setState(() => _minVideoMb = v.round()),
            ),
            FSwitch(
              label: const Text('Protect photos with detected people'),
              value: _protectPeople,
              onChange: (v) => setState(() => _protectPeople = v),
            ),
            FSwitch(
              label: const Text('Protect photos already inside curated albums'),
              value: _protectAlbums,
              onChange: (v) => setState(() => _protectAlbums = v),
            ),
            Text(
              'Existing Keep / Trash triage choices are preserved when rescanning.',
              style: typography.body.xs.copyWith(color: colors.mutedForeground),
            ),
            Row(
              mainAxisAlignment: .end,
              spacing: 8,
              children: [
                FButton(
                  variant: .outline,
                  size: .sm,
                  mainAxisSize: .min,
                  onPress: _running ? null : () => Navigator.of(context).pop(),
                  child: const Text('Cancel'),
                ),
                FButton(
                  variant: .primary,
                  size: .sm,
                  mainAxisSize: .min,
                  onPress: _running ? null : _apply,
                  child: Text(_running ? 'Rescanning...' : 'Apply & Rescan'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _sliderRow(
    BuildContext context, {
    required String label,
    required double value,
    required double min,
    required double max,
    required int divisions,
    required ValueChanged<double> onChanged,
  }) => Column(
    crossAxisAlignment: .start,
    children: [
      Text(label, style: context.theme.typography.body.sm),
      Material(
        type: .transparency,
        child: Slider(
          value: value.clamp(min, max),
          min: min,
          max: max,
          divisions: divisions,
          onChanged: onChanged,
        ),
      ),
    ],
  );
}
