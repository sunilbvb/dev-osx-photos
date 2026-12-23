import 'package:flutter/services.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../models/photo_models.dart';

class StatusCropDialog extends StatefulWidget {
  final PhotoItem item;
  final String Function(String uuid, {String ratio}) statusCropUrlBuilder;

  const StatusCropDialog({
    required this.item,
    required this.statusCropUrlBuilder,
    super.key,
  });

  @override
  State<StatusCropDialog> createState() => _StatusCropDialogState();
}

class _StatusCropDialogState extends State<StatusCropDialog> {
  String _ratio = '9:16';

  @override
  Widget build(BuildContext context) {
    final colors = context.theme.colors;
    final typography = context.theme.typography;
    final url = widget.statusCropUrlBuilder(widget.item.uuid, ratio: _ratio);

    return FDialog(
      constraints: const BoxConstraints(minWidth: 420, maxWidth: 640),
      builder: (context, _) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: .min,
          crossAxisAlignment: .stretch,
          spacing: 12,
          children: [
            Row(
              mainAxisAlignment: .spaceBetween,
              children: [
                Text(
                  'Smart Face-Centered Crop',
                  style: typography.display.sm.copyWith(fontWeight: .w700),
                ),
                FButton.icon(
                  variant: .ghost,
                  size: .sm,
                  onPress: () => Navigator.of(context).pop(),
                  child: const Icon(FLucideIcons.x, size: 16),
                ),
              ],
            ),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final (r, label) in const [
                  ('9:16', '9:16 WhatsApp Status'),
                  ('1:1', '1:1 Profile DP'),
                  ('4:5', '4:5 Portrait Post'),
                ])
                  FButton(
                    variant: _ratio == r ? .primary : .outline,
                    size: .xs,
                    mainAxisSize: .min,
                    onPress: () => setState(() => _ratio = r),
                    child: Text(label),
                  ),
              ],
            ),
            Container(
              height: 360,
              decoration: BoxDecoration(
                color: const Color(0xFF09090B),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: colors.border),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Image.network(
                  url,
                  key: ValueKey(url),
                  fit: .contain,
                  loadingBuilder: (ctx, child, progress) => progress == null
                      ? child
                      : const Center(
                          child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5),
                        ),
                ),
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
                  prefix: const Icon(FLucideIcons.download, size: 14),
                  onPress: () async {
                    await Clipboard.setData(ClipboardData(text: url));
                    if (!context.mounted) return;
                    showFToast(
                      context: context,
                      icon: const Icon(FLucideIcons.check),
                      title: const Text('Crop image URL copied — open in Chrome to save'),
                    );
                  },
                  child: const Text('Copy Image URL'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
