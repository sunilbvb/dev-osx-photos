import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../models/photo_models.dart';

class MultiCompareDialog extends StatefulWidget {
  final List<PhotoItem> items;
  final String Function(String uuid, {bool download}) fullImageUrlBuilder;
  final String Function(String uuid) thumbnailUrlBuilder;
  final Future<void> Function(String uuid, String status) onSetTriage;

  const MultiCompareDialog({
    required this.items,
    required this.fullImageUrlBuilder,
    required this.thumbnailUrlBuilder,
    required this.onSetTriage,
    super.key,
  });

  @override
  State<MultiCompareDialog> createState() => _MultiCompareDialogState();
}

class _MultiCompareDialogState extends State<MultiCompareDialog> {
  final TransformationController _sharedTransform = TransformationController();
  bool _syncZoom = true;
  late final List<PhotoItem> _items = List<PhotoItem>.from(widget.items.take(4));

  @override
  void dispose() {
    _sharedTransform.dispose();
    super.dispose();
  }

  String _winnerUuid() {
    if (_items.isEmpty) return '';
    PhotoItem best = _items.first;
    double bestScore = _rank(best);
    for (final it in _items.skip(1)) {
      final s = _rank(it);
      if (s > bestScore) {
        best = it;
        bestScore = s;
      }
    }
    return best.uuid;
  }

  double _rank(PhotoItem it) {
    final base = it.scores.overall ?? 0.0;
    final fav = it.isFavorite ? 0.3 : 0.0;
    final smile = (it.visualTags.contains('smiling') || it.visualTags.contains('laughing')) ? 0.2 : 0.0;
    final blink = (it.visualTags.contains('one_eye_closed') || it.visualTags.contains('eyes_closed')) ? -0.5 : 0.0;
    return base + fav + smile + blink;
  }

  Future<void> _mark(int idx, String status) async {
    final target = _items[idx];
    await widget.onSetTriage(target.uuid, status);
    if (!mounted) return;
    setState(() {
      _items[idx] = target.copyWith(triageStatus: status);
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.theme.colors;
    final typography = context.theme.typography;
    final winnerUuid = _winnerUuid();
    final cols = _items.length <= 2 ? _items.length : 2;

    return FDialog(
      constraints: const BoxConstraints(minWidth: 720, maxWidth: 1220),
      builder: (context, _) => Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          mainAxisSize: .min,
          crossAxisAlignment: .stretch,
          spacing: 12,
          children: [
            Wrap(
              spacing: 12,
              runSpacing: 8,
              alignment: .spaceBetween,
              crossAxisAlignment: .center,
              children: [
                Column(
                  crossAxisAlignment: .start,
                  children: [
                    Text(
                      'Split Compare (${_items.length} selected)',
                      style: typography.display.sm.copyWith(fontWeight: .w700),
                    ),
                    Text(
                      'Pinch/drag any image to inspect sharpness side by side.',
                      style: typography.body.xs.copyWith(color: colors.mutedForeground),
                    ),
                  ],
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: .center,
                  children: [
                    FButton(
                      variant: _syncZoom ? .primary : .outline,
                      size: .xs,
                      mainAxisSize: .min,
                      onPress: () => setState(() => _syncZoom = !_syncZoom),
                      child: Text(_syncZoom ? 'Sync Zoom: ON' : 'Sync Zoom: OFF'),
                    ),
                    FButton(
                      variant: .outline,
                      size: .xs,
                      mainAxisSize: .min,
                      onPress: () => _sharedTransform.value = Matrix4.identity(),
                      child: const Text('Reset Zoom'),
                    ),
                    FButton.icon(
                      variant: .ghost,
                      size: .sm,
                      onPress: () => Navigator.of(context).pop(),
                      child: const Icon(FLucideIcons.x, size: 16),
                    ),
                  ],
                ),
              ],
            ),
            SizedBox(
              height: (MediaQuery.sizeOf(context).height * 0.62).clamp(320.0, 620.0),
              child: GridView.builder(
                itemCount: _items.length,
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: cols,
                  crossAxisSpacing: 12,
                  mainAxisSpacing: 12,
                  childAspectRatio: cols == 1 ? 1.5 : 1.15,
                ),
                itemBuilder: (context, idx) {
                  final item = _items[idx];
                  final isWinner = item.uuid == winnerUuid;
                  return FCard(
                    clipBehavior: .antiAlias,
                    style: isWinner
                        ? .delta(
                            decoration: .shapeDelta(
                              shape: RoundedSuperellipseBorder(
                                side: BorderSide(color: colors.primary, width: 2),
                                borderRadius: context.theme.style.borderRadius.lg,
                              ),
                            ),
                          )
                        : const .context(),
                    child: Column(
                      crossAxisAlignment: .stretch,
                      children: [
                        Expanded(
                          child: DecoratedBox(
                            decoration: const BoxDecoration(color: Color(0xFF09090B)),
                            child: InteractiveViewer(
                              transformationController: _syncZoom ? _sharedTransform : null,
                              minScale: 1.0,
                              maxScale: 6.0,
                              child: Center(
                                child: widget.fullImageUrlBuilder(item.uuid, download: false).isEmpty
                                    ? Icon(
                                        item.mediaType == 'video' ? FLucideIcons.video : FLucideIcons.image,
                                        size: 32,
                                        color: colors.mutedForeground,
                                      )
                                    : Image.network(
                                        widget.fullImageUrlBuilder(item.uuid, download: false),
                                        fit: .contain,
                                        errorBuilder: (_, _, _) => Image.network(
                                          widget.thumbnailUrlBuilder(item.uuid),
                                          fit: .contain,
                                        ),
                                      ),
                              ),
                            ),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.all(8),
                          child: Row(
                            spacing: 6,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: .start,
                                  children: [
                                    Row(
                                      spacing: 4,
                                      children: [
                                        if (isWinner)
                                          FBadge(variant: .primary, child: const Text('Winner')),
                                        Flexible(
                                          child: Text(
                                            item.filename,
                                            maxLines: 1,
                                            overflow: .ellipsis,
                                            style: typography.body.xs.copyWith(fontWeight: .w600),
                                          ),
                                        ),
                                      ],
                                    ),
                                    Text(
                                      'Score ${item.scores.overall?.toStringAsFixed(2) ?? 'n/a'} • ${formatBytes(item.sizeBytes)}',
                                      style: typography.body.xs.copyWith(
                                        color: colors.mutedForeground,
                                        fontSize: 10,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              FButton.icon(
                                variant: item.triageStatus == 'keep' ? .primary : .outline,
                                size: .xs,
                                onPress: () => _mark(idx, 'keep'),
                                child: const Icon(FLucideIcons.check, size: 13),
                              ),
                              FButton.icon(
                                variant: item.triageStatus == 'trash' ? .destructive : .outline,
                                size: .xs,
                                onPress: () => _mark(idx, 'trash'),
                                child: const Icon(FLucideIcons.trash2, size: 13),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
