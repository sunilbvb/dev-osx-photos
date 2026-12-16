import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../models/photo_models.dart';

class VideoRescueDialog extends StatefulWidget {
  final PhotoItem item;
  final bool isDemo;
  final Future<VideoRescueOutcome> Function(String destDir, bool compress1080p) onRescue;

  const VideoRescueDialog({
    required this.item,
    required this.isDemo,
    required this.onRescue,
    super.key,
  });

  @override
  State<VideoRescueDialog> createState() => _VideoRescueDialogState();
}

class _VideoRescueDialogState extends State<VideoRescueDialog> {
  final TextEditingController _destController = TextEditingController(
    text: '~/Movies/dev-osx-photos-archive',
  );
  bool _compress = true;
  bool _running = false;
  VideoRescueOutcome? _outcome;
  String? _error;

  @override
  void dispose() {
    _destController.dispose();
    super.dispose();
  }

  Future<void> _run() async {
    final dest = _destController.text.trim();
    if (dest.isEmpty || _running) return;
    setState(() {
      _running = true;
      _error = null;
    });
    try {
      final res = await widget.onRescue(dest, _compress);
      if (!mounted) return;
      setState(() {
        _outcome = res;
        _running = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _running = false;
      });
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
            Text('Archive / Shrink Video', style: typography.display.sm.copyWith(fontWeight: .w600)),
            Text(
              'Export "${widget.item.filename}" (${formatBytes(widget.item.sizeBytes)}) to an archive folder or external SSD before deleting it from iCloud.',
              style: typography.body.sm.copyWith(color: colors.mutedForeground),
            ),
            FTextField(
              control: .managed(controller: _destController),
              label: const Text('Destination Folder (Mac or External Drive)'),
              hint: '/Volumes/MySSD/PhotosArchive',
            ),
            FSwitch(
              label: const Text('Compress to 1080p HEVC (avconvert — saves ~70–85% space)'),
              value: _compress,
              onChange: (v) => setState(() => _compress = v),
            ),
            if (_error != null)
              FAlert(
                variant: .destructive,
                title: const Text('Video Rescue Failed'),
                subtitle: Text(_error!),
              ),
            if (_outcome != null)
              FAlert(
                title: Text(
                  _outcome!.compressed
                      ? 'Saved ${formatBytes(_outcome!.savedBytes)} (${formatBytes(_outcome!.outputBytes)} output)'
                      : 'Archived (${formatBytes(_outcome!.outputBytes)})',
                ),
                subtitle: Text(_outcome!.message),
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
                  child: const Text('Close'),
                ),
                FButton(
                  variant: .primary,
                  size: .sm,
                  mainAxisSize: .min,
                  onPress: _running ? null : _run,
                  child: Text(_running ? 'Processing...' : (_compress ? 'Compress & Export' : 'Archive Original')),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
