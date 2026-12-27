import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../models/photo_models.dart';

class TrashReviewDialog extends StatelessWidget {
  final TrashReviewOutcome review;
  final String Function(String uuid) thumbnailUrlBuilder;
  final Future<void> Function(String uuid) onRestoreItem;
  final VoidCallback onConfirmDeleteAll;

  const TrashReviewDialog({
    required this.review,
    required this.thumbnailUrlBuilder,
    required this.onRestoreItem,
    required this.onConfirmDeleteAll,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.theme.colors;
    final typography = context.theme.typography;
    final hasWarnings = review.favoriteWarningCount > 0 ||
        review.personWarningCount > 0 ||
        review.albumWarningCount > 0;

    return FDialog(
      constraints: const BoxConstraints(minWidth: 480, maxWidth: 820),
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
                Expanded(
                  child: Column(
                    crossAxisAlignment: .start,
                    children: [
                      Text(
                        'Review Trash (${review.items.length} item(s))',
                        style: typography.display.sm.copyWith(fontWeight: .w700),
                      ),
                      Text(
                        review.impact.summaryText.isNotEmpty
                            ? review.impact.summaryText
                            : 'Total: ${formatBytes(review.totalBytes)} • Moves to Photos Recently Deleted (recoverable for 30 days).',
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
            if (hasWarnings)
              FCard(
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: Text(
                    'Safety check: '
                    '${review.favoriteWarningCount > 0 ? '${review.favoriteWarningCount} Favorite(s) • ' : ''}'
                    '${review.personWarningCount > 0 ? '${review.personWarningCount} with People • ' : ''}'
                    '${review.albumWarningCount > 0 ? '${review.albumWarningCount} in Albums' : ''}',
                    style: typography.body.xs.copyWith(
                      color: colors.destructive,
                      fontWeight: .w600,
                    ),
                  ),
                ),
              ),
            if (review.items.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 28),
                child: Center(
                  child: Text(
                    'Trash is empty. Mark items as Trash while browsing to stage them safely here.',
                    style: typography.body.sm.copyWith(color: colors.mutedForeground),
                  ),
                ),
              )
            else
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 340),
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: review.items.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 6),
                  itemBuilder: (context, idx) {
                    final item = review.items[idx];
                    final thumb = thumbnailUrlBuilder(item.uuid);
                    return FCard(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        child: Row(
                          spacing: 10,
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(6),
                              child: SizedBox(
                                width: 42,
                                height: 42,
                                child: thumb.isEmpty
                                    ? ColoredBox(
                                        color: colors.muted,
                                        child: Icon(
                                          item.mediaType == 'video'
                                              ? FLucideIcons.video
                                              : FLucideIcons.image,
                                          size: 16,
                                          color: colors.mutedForeground,
                                        ),
                                      )
                                    : Image.network(
                                        thumb,
                                        fit: .cover,
                                        cacheWidth: 120,
                                        errorBuilder: (_, _, _) => ColoredBox(color: colors.muted),
                                      ),
                              ),
                            ),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: .start,
                                children: [
                                  Text(
                                    item.filename,
                                    maxLines: 1,
                                    overflow: .ellipsis,
                                    style: typography.body.sm.copyWith(fontWeight: .w600),
                                  ),
                                  Text(
                                    '${formatBytes(item.sizeBytes)} • ${formatShortDate(item.dateIso)}'
                                    '${item.isFavorite ? ' • ♥ Favorite' : ''}'
                                    '${item.persons.isNotEmpty ? ' • ${item.persons.first}' : ''}',
                                    style: typography.body.xs.copyWith(color: colors.mutedForeground),
                                  ),
                                ],
                              ),
                            ),
                            FButton(
                              variant: .outline,
                              size: .xs,
                              mainAxisSize: .min,
                              onPress: () => onRestoreItem(item.uuid),
                              child: const Text('Restore'),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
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
                if (review.items.isNotEmpty)
                  FButton(
                    variant: .destructive,
                    size: .sm,
                    mainAxisSize: .min,
                    prefix: const Icon(FLucideIcons.trash2, size: 14),
                    onPress: () {
                      Navigator.of(context).pop();
                      onConfirmDeleteAll();
                    },
                    child: Text('Delete ${review.items.length} to Recently Deleted'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
