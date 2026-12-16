import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../models/photo_models.dart';

class DeletePhotosDialog extends StatefulWidget {
  final int count;
  final int totalBytes;
  final bool isDemo;
  final String? singleFilename;
  final Future<void> Function() onConfirm;

  const DeletePhotosDialog({
    required this.count,
    required this.totalBytes,
    required this.isDemo,
    required this.onConfirm,
    this.singleFilename,
    super.key,
  });

  @override
  State<DeletePhotosDialog> createState() => _DeletePhotosDialogState();
}

class _DeletePhotosDialogState extends State<DeletePhotosDialog> {
  bool _submitting = false;

  Future<void> _submit() async {
    if (_submitting) return;
    setState(() => _submitting = true);
    try {
      await widget.onConfirm();
      if (mounted) Navigator.of(context).pop(true);
    } catch (_) {
      if (mounted) Navigator.of(context).pop(false);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.theme.colors;
    final typography = context.theme.typography;

    final targetText = widget.singleFilename != null
        ? '"${widget.singleFilename}" (${formatBytes(widget.totalBytes)})'
        : '${widget.count} marked item(s) (${formatBytes(widget.totalBytes)})';

    return FDialog(
      builder: (context, _) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: .min,
          crossAxisAlignment: .stretch,
          spacing: 14,
          children: [
            Text(
              'Move to Apple Photos Recently Deleted?',
              style: typography.display.sm.copyWith(fontWeight: .w600),
            ),
            Text(
              'This will delete $targetText from your Apple Photos library via PhotoKit. '
              'Items move to "Recently Deleted" in Photos.app (recoverable for 30 days). '
              'macOS may ask you to confirm.',
              style: typography.body.sm.copyWith(color: colors.mutedForeground),
            ),
            if (widget.isDemo)
              FAlert(
                title: const Text('Demo Mode Active'),
                subtitle: const Text('Deletion will only remove the item(s) from the demo list.'),
              ),
            Row(
              mainAxisAlignment: .end,
              spacing: 8,
              children: [
                FButton(
                  variant: .outline,
                  size: .sm,
                  mainAxisSize: .min,
                  onPress: _submitting ? null : () => Navigator.of(context).pop(false),
                  child: const Text('Cancel'),
                ),
                FButton(
                  variant: .destructive,
                  size: .sm,
                  mainAxisSize: .min,
                  prefix: const Icon(FLucideIcons.trash2, size: 15),
                  onPress: _submitting ? null : _submit,
                  child: Text(_submitting ? 'Deleting...' : 'Delete Now'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
