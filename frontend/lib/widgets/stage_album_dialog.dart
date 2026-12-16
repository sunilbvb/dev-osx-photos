import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../models/photo_models.dart';

class StageAlbumDialog extends StatefulWidget {
  final int trashCount;
  final int trashBytes;
  final bool isDemo;
  final Future<void> Function(String albumName) onConfirm;

  const StageAlbumDialog({
    required this.trashCount,
    required this.trashBytes,
    required this.isDemo,
    required this.onConfirm,
    super.key,
  });

  @override
  State<StageAlbumDialog> createState() => _StageAlbumDialogState();
}

class _StageAlbumDialogState extends State<StageAlbumDialog> {
  final TextEditingController _controller = TextEditingController(text: 'Review - AI Cleanup');
  bool _submitting = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final name = _controller.text.trim();
    if (name.isEmpty || _submitting) return;
    setState(() => _submitting = true);
    try {
      await widget.onConfirm(name);
      if (mounted) Navigator.of(context).pop();
    } finally {
      if (mounted) setState(() => _submitting = false);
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
            Text('Stage to Apple Photos Album', style: typography.display.sm.copyWith(fontWeight: .w600)),
            Text(
              'Nothing is deleted automatically. ${widget.trashCount} marked item(s) '
              '(${formatBytes(widget.trashBytes)}) will be added to an album in Photos.app so '
              'you can review and delete them safely.',
              style: typography.body.sm.copyWith(color: colors.mutedForeground),
            ),
            if (widget.isDemo)
              FAlert(
                title: const Text('Demo Mode Active'),
                subtitle: const Text(
                  'Staging will be simulated. Run a live scan of Apple Photos to create a real album.',
                ),
              ),
            FTextField(
              control: .managed(controller: _controller),
              label: const Text('Target Album Name'),
              hint: 'Review - AI Cleanup',
            ),
            Row(
              mainAxisAlignment: .end,
              spacing: 8,
              children: [
                FButton(
                  variant: .outline,
                  size: .sm,
                  mainAxisSize: .min,
                  onPress: _submitting ? null : () => Navigator.of(context).pop(),
                  child: const Text('Cancel'),
                ),
                FButton(
                  variant: .primary,
                  size: .sm,
                  mainAxisSize: .min,
                  onPress: _submitting ? null : _submit,
                  child: Text(_submitting ? 'Staging...' : 'Create / Update Album'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
