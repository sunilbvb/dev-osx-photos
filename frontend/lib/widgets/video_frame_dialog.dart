import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../models/photo_models.dart';

class VideoFrameDialog extends StatefulWidget {
  final PhotoItem item;
  final String Function(String uuid, double timestampSec) framePreviewUrlBuilder;
  final Future<VideoFrameOutcome> Function(double timestampSec) onGrabFrame;

  const VideoFrameDialog({
    required this.item,
    required this.framePreviewUrlBuilder,
    required this.onGrabFrame,
    super.key,
  });

  @override
  State<VideoFrameDialog> createState() => _VideoFrameDialogState();
}

class _VideoFrameDialogState extends State<VideoFrameDialog> {
  double _timestamp = 1.0;
  double _previewTimestamp = 1.0;
  bool _saving = false;
  String? _statusMessage;

  Future<void> _saveFrame() async {
    setState(() {
      _saving = true;
      _statusMessage = null;
    });
    try {
      final out = await widget.onGrabFrame(_timestamp);
      if (!mounted) return;
      setState(() {
        _saving = false;
        _statusMessage = out.message;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _statusMessage = 'Error: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.theme.colors;
    final typography = context.theme.typography;
    final previewUrl = widget.framePreviewUrlBuilder(widget.item.uuid, _previewTimestamp);

    return FDialog(
      constraints: const BoxConstraints(minWidth: 500, maxWidth: 760),
      builder: (context, _) => SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: .min,
            crossAxisAlignment: .stretch,
            spacing: 12,
            children: [
              Row(
                mainAxisAlignment: .spaceBetween,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: .start,
                      children: [
                        Text(
                          'Grab Still Frame',
                          style: typography.display.sm.copyWith(fontWeight: .w700),
                        ),
                        Text(
                          '${widget.item.filename} • Save a sharp JPEG frame before shrinking or deleting the video.',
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
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: SizedBox(
                  height: (MediaQuery.sizeOf(context).height * 0.36).clamp(160.0, 280.0),
                  child: DecoratedBox(
                    decoration: const BoxDecoration(color: Color(0xFF09090B)),
                    child: previewUrl.isEmpty
                        ? Center(
                            child: Icon(FLucideIcons.video, size: 32, color: colors.mutedForeground),
                          )
                        : Center(
                            child: Image.network(
                              previewUrl,
                              key: ValueKey(previewUrl),
                              fit: .contain,
                              errorBuilder: (_, _, _) => Center(
                                child: Text(
                                  'Preview unavailable for this video.',
                                  style: typography.body.xs.copyWith(color: colors.mutedForeground),
                                ),
                              ),
                            ),
                          ),
                  ),
                ),
              ),
              Row(
                spacing: 10,
                children: [
                  Text(
                    '${_timestamp.toStringAsFixed(1)}s',
                    style: typography.body.sm.copyWith(fontWeight: .w600),
                  ),
                  Expanded(
                    child: Material(
                      type: MaterialType.transparency,
                      child: Slider(
                        value: _timestamp.clamp(0.0, 120.0),
                        min: 0.0,
                        max: 120.0,
                        divisions: 240,
                        onChanged: (v) => setState(() => _timestamp = v),
                        onChangeEnd: (v) => setState(() => _previewTimestamp = v),
                      ),
                    ),
                  ),
                ],
              ),
              if (_statusMessage != null)
                Text(
                  _statusMessage!,
                  style: typography.body.xs.copyWith(
                    color: _statusMessage!.startsWith('Error:') ? colors.destructive : colors.primary,
                  ),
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
                    child: const Text('Close'),
                  ),
                  FButton(
                    variant: .primary,
                    size: .sm,
                    mainAxisSize: .min,
                    prefix: const Icon(FLucideIcons.camera, size: 14),
                    onPress: _saving ? null : _saveFrame,
                    child: Text(_saving ? 'Saving...' : 'Save Frame JPEG'),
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
