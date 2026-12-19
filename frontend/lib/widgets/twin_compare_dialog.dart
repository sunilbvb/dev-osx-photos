import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../models/photo_models.dart';

class TwinCompareDialog extends StatefulWidget {
  final TwinCompareOutcome comparison;
  final String Function(String uuid) thumbnailUrlBuilder;
  final String Function(String uuid, {bool download}) fullImageUrlBuilder;
  final Future<void> Function(String uuid, String status) onSetTriage;
  final Future<bool> Function(PhotoItem item) onDeleteItem;

  const TwinCompareDialog({
    required this.comparison,
    required this.thumbnailUrlBuilder,
    required this.fullImageUrlBuilder,
    required this.onSetTriage,
    required this.onDeleteItem,
    super.key,
  });

  @override
  State<TwinCompareDialog> createState() => _TwinCompareDialogState();
}

class _TwinCompareDialogState extends State<TwinCompareDialog> {
  late PhotoItem _target;
  late List<PhotoItem> _twins;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _target = widget.comparison.target;
    _twins = List<PhotoItem>.from(widget.comparison.twins);
  }

  Future<void> _setStatus(PhotoItem item, String status) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await widget.onSetTriage(item.uuid, status);
      if (!mounted) return;
      setState(() {
        if (item.uuid == _target.uuid) {
          _target = _target.copyWith(triageStatus: status);
        } else {
          _twins = _twins
              .map((t) => t.uuid == item.uuid ? t.copyWith(triageStatus: status) : t)
              .toList();
        }
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _deleteItem(PhotoItem item) async {
    if (_busy) return;
    final deleted = await widget.onDeleteItem(item);
    if (!deleted || !mounted) return;
    if (item.uuid == _target.uuid) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _twins.removeWhere((t) => t.uuid == item.uuid);
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.theme.colors;
    final typography = context.theme.typography;
    final allItems = [_target, ..._twins];
    final recommendedUuid = widget.comparison.recommendedKeepUuid;

    return FDialog(
      constraints: const BoxConstraints(minWidth: 720, maxWidth: 1120),
      builder: (context, _) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: .min,
          crossAxisAlignment: .stretch,
          spacing: 14,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: .start,
                    spacing: 2,
                    children: [
                      Text('Side-by-Side Twin Compare', style: typography.display.sm.copyWith(fontWeight: .w700)),
                      Text(
                        _twins.isEmpty
                            ? 'No other photos found within 5 minutes of ${_target.filename}.'
                            : 'Comparing ${_target.filename} with ${_twins.length} same-window twin(s).',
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
            if (_twins.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 28),
                child: Center(
                  child: Text(
                    'No nearby twin shots were captured in the same 5-minute window.',
                    style: typography.body.sm.copyWith(color: colors.mutedForeground),
                  ),
                ),
              )
            else
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 520),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    crossAxisAlignment: .start,
                    spacing: 14,
                    children: [
                      for (final item in allItems.take(4))
                        _buildColumn(
                          context,
                          item: item,
                          isTarget: item.uuid == _target.uuid,
                          isRecommended: item.uuid == recommendedUuid,
                        ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildColumn(
    BuildContext context, {
    required PhotoItem item,
    required bool isTarget,
    required bool isRecommended,
  }) {
    final colors = context.theme.colors;
    final typography = context.theme.typography;
    final score = item.scores.overall;

    return SizedBox(
      width: 300,
      child: FCard(
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Column(
            mainAxisSize: .min,
            crossAxisAlignment: .stretch,
            spacing: 8,
            children: [
              Row(
                mainAxisAlignment: .spaceBetween,
                children: [
                  FBadge(
                    variant: isTarget ? .secondary : .outline,
                    child: Text(isTarget ? 'Current' : 'Twin'),
                  ),
                  if (isRecommended)
                    FBadge(
                      variant: .primary,
                      child: const Text('Recommended Keep'),
                    ),
                ],
              ),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: AspectRatio(
                  aspectRatio: 4 / 3,
                  child: ColoredBox(
                    color: colors.muted,
                    child: Image.network(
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
              Text(
                item.filename,
                maxLines: 1,
                overflow: .ellipsis,
                style: typography.body.sm.copyWith(fontWeight: .w600),
              ),
              Text(
                'Score: ${score != null ? score.toStringAsFixed(2) : 'n/a'} • '
                '${formatBytes(item.sizeBytes)} • ${qualityTierLabel(item.qualityTier)}',
                style: typography.body.xs.copyWith(color: colors.mutedForeground),
              ),
              if (item.visualTags.isNotEmpty)
                Wrap(
                  spacing: 4,
                  runSpacing: 4,
                  children: [
                    for (final tag in item.visualTags.take(4))
                      FBadge(variant: .outline, child: Text(tag.replaceAll('_', ' '))),
                  ],
                ),
              Row(
                spacing: 6,
                children: [
                  Expanded(
                    child: FButton(
                      variant: item.triageStatus == 'keep' ? .primary : .outline,
                      size: .xs,
                      onPress: _busy ? null : () => _setStatus(item, 'keep'),
                      child: const Text('Keep'),
                    ),
                  ),
                  Expanded(
                    child: FButton(
                      variant: item.triageStatus == 'trash' ? .secondary : .outline,
                      size: .xs,
                      onPress: _busy ? null : () => _setStatus(item, 'trash'),
                      child: const Text('Trash'),
                    ),
                  ),
                  FButton.icon(
                    variant: .destructive,
                    size: .xs,
                    semanticsLabel: 'Delete now',
                    onPress: _busy ? null : () => _deleteItem(item),
                    child: const Icon(FLucideIcons.trash2, size: 13),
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
