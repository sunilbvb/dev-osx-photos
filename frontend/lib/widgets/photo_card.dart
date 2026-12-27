import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../models/photo_models.dart';

class PhotoCard extends StatelessWidget {
  final PhotoItem item;
  final String thumbnailUrl;
  final VoidCallback onInspect;
  final ValueChanged<String> onSetTriage;
  final VoidCallback? onOpenInPhotos;
  final bool selectMode;
  final bool isSelected;
  final VoidCallback? onToggleSelect;

  const PhotoCard({
    required this.item,
    required this.thumbnailUrl,
    required this.onInspect,
    required this.onSetTriage,
    this.onOpenInPhotos,
    this.selectMode = false,
    this.isSelected = false,
    this.onToggleSelect,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.theme.colors;
    final typography = context.theme.typography;

    final isTrash = item.triageStatus == 'trash';
    final isKeep = item.triageStatus == 'keep';
    final isProtect = item.triageStatus == 'protect';

    final statusBadge = switch (item.triageStatus) {
      'trash' => FBadge(variant: .destructive, child: const Text('Trash')),
      'keep' => FBadge(variant: .primary, child: const Text('Keep')),
      'protect' => FBadge(variant: .secondary, child: const Text('Protected')),
      _ => FBadge(variant: .outline, child: const Text('Review')),
    };

    final reasonText = item.protectedReasons.isNotEmpty
        ? item.protectedReasons.first
        : (item.cleanupReasons.isNotEmpty ? item.cleanupReasons.first : 'Looks healthy');

    final scoreText = item.scores.overall != null
        ? item.scores.overall!.toStringAsFixed(2)
        : 'n/a';
    final tierText = qualityTierLabel(item.qualityTier);

    return FCard(
      clipBehavior: .antiAlias,
      style: (isTrash || isSelected)
          ? .delta(
              decoration: .shapeDelta(
                shape: RoundedSuperellipseBorder(
                  side: BorderSide(
                    color: isSelected ? colors.primary : colors.destructive,
                    width: 2,
                  ),
                  borderRadius: context.theme.style.borderRadius.lg,
                ),
              ),
            )
          : const .context(),
      child: Column(
        crossAxisAlignment: .stretch,
        children: [
          Expanded(
            child: FTappable(
              onPress: selectMode && onToggleSelect != null ? onToggleSelect! : onInspect,
              child: Stack(
                fit: .expand,
                children: [
                  DecoratedBox(
                    decoration: BoxDecoration(color: colors.muted),
                    child: thumbnailUrl.isEmpty
                        ? Center(
                            child: Icon(
                              item.mediaType == 'video' ? FLucideIcons.video : FLucideIcons.image,
                              size: 32,
                              color: colors.mutedForeground,
                            ),
                          )
                        : Image.network(
                            thumbnailUrl,
                            fit: .cover,
                            cacheWidth: 480,
                            errorBuilder: (_, _, _) => Center(
                              child: Icon(
                                item.mediaType == 'video' ? FLucideIcons.video : FLucideIcons.image,
                                size: 32,
                                color: colors.mutedForeground,
                              ),
                            ),
                          ),
                  ),
                  Positioned(
                    top: 8,
                    left: 8,
                    child: Row(
                      mainAxisSize: .min,
                      spacing: 6,
                      children: [
                        if (onToggleSelect != null)
                          FTappable(
                            onPress: onToggleSelect!,
                            child: Container(
                              width: 22,
                              height: 22,
                              decoration: BoxDecoration(
                                color: isSelected
                                    ? colors.primary
                                    : colors.background.withValues(alpha: 0.85),
                                borderRadius: BorderRadius.circular(5),
                                border: Border.all(
                                  color: isSelected ? colors.primary : colors.border,
                                ),
                              ),
                              child: isSelected
                                  ? Icon(FLucideIcons.check, size: 14, color: colors.primaryForeground)
                                  : null,
                            ),
                          ),
                        statusBadge,
                        if (item.visualTags.contains('one_eye_closed'))
                          FBadge(variant: .destructive, child: const Text('1 EYE CLOSED'))
                        else if (item.visualTags.contains('eyes_closed'))
                          FBadge(variant: .destructive, child: const Text('BLINK'))
                        else if (item.visualTags.contains('crying_or_distressed') ||
                            item.visualTags.contains('sad'))
                          FBadge(variant: .destructive, child: const Text('CRYING'))
                        else if (item.visualTags.contains('smiling') ||
                            item.visualTags.contains('laughing'))
                          FBadge(variant: .primary, child: const Text('SMILE'))
                        else if (item.visualTags.contains('awkward_face') ||
                            item.visualTags.contains('unflattering_face'))
                          FBadge(variant: .destructive, child: const Text('AWKWARD'))
                        else if (item.visualTags.contains('very_dark') ||
                            item.visualTags.contains('underexposed'))
                          FBadge(variant: .secondary, child: const Text('DARK'))
                        else if (item.visualTags.contains('overexposed'))
                          FBadge(variant: .secondary, child: const Text('OVEREXPOSED'))
                        else if (item.visualTags.contains('tilted_horizon'))
                          FBadge(variant: .secondary, child: const Text('TILTED')),
                        if (item.isLivePhoto)
                          FBadge(variant: .outline, child: const Text('LIVE')),
                        if (item.isNonCamera)
                          FBadge(variant: .outline, child: const Text('NO EXIF')),
                        if (item.docCategory != null && item.docCategory != 'none')
                          FBadge(variant: .secondary, child: Text(item.docCategory!)),
                      ],
                    ),
                  ),
                  Positioned(
                    top: 8,
                    right: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: colors.background.withValues(alpha: 0.85),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: colors.border),
                      ),
                      child: Text(
                        formatBytes(item.sizeBytes),
                        style: typography.body.xs.copyWith(
                          color: colors.foreground,
                          fontWeight: .w600,
                        ),
                      ),
                    ),
                  ),
                  if (item.mediaType == 'video')
                    Positioned(
                      bottom: 8,
                      left: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                        decoration: BoxDecoration(
                          color: colors.background.withValues(alpha: 0.85),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Row(
                          mainAxisSize: .min,
                          spacing: 4,
                          children: [
                            Icon(FLucideIcons.video, size: 12, color: colors.foreground),
                            Text('VIDEO', style: typography.body.xs.copyWith(fontWeight: .w600)),
                          ],
                        ),
                      ),
                    ),
                  Positioned(
                    bottom: 8,
                    right: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                      decoration: BoxDecoration(
                        color: colors.background.withValues(alpha: 0.85),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        '$tierText • $scoreText',
                        style: typography.body.xs.copyWith(
                          color: switch (item.qualityTier) {
                            'worst' => colors.destructive,
                            'best' => colors.primary,
                            _ => colors.foreground,
                          },
                          fontWeight: .w600,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            child: Column(
              crossAxisAlignment: .start,
              spacing: 6,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        item.filename,
                        maxLines: 1,
                        overflow: .ellipsis,
                        style: typography.body.sm.copyWith(fontWeight: .w600),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      formatShortDate(item.dateIso),
                      style: typography.body.xs.copyWith(color: colors.mutedForeground),
                    ),
                  ],
                ),
                Text(
                  reasonText,
                  maxLines: 1,
                  overflow: .ellipsis,
                  style: typography.body.xs.copyWith(
                    color: item.protectedReasons.isNotEmpty
                        ? colors.primary
                        : colors.mutedForeground,
                  ),
                ),
                const SizedBox(height: 2),
                Row(
                  spacing: 6,
                  children: [
                    Expanded(
                      child: FButton(
                        variant: isKeep ? .primary : .outline,
                        size: .xs,
                        prefix: const Icon(FLucideIcons.check, size: 13),
                        onPress: () => onSetTriage(isKeep ? 'pending' : 'keep'),
                        child: const Text('Keep'),
                      ),
                    ),
                    Expanded(
                      child: FButton(
                        variant: isTrash ? .destructive : .outline,
                        size: .xs,
                        prefix: const Icon(FLucideIcons.trash2, size: 13),
                        onPress: () => onSetTriage(isTrash ? 'pending' : 'trash'),
                        child: const Text('Trash'),
                      ),
                    ),
                    FButton.icon(
                      variant: isProtect ? .secondary : .ghost,
                      size: .xs,
                      semanticsLabel: 'Protect',
                      onPress: () => onSetTriage(isProtect ? 'pending' : 'protect'),
                      child: const Icon(FLucideIcons.shieldCheck, size: 14),
                    ),
                    if (onOpenInPhotos != null)
                      FButton.icon(
                        variant: .ghost,
                        size: .xs,
                        semanticsLabel: 'Open in Photos',
                        onPress: onOpenInPhotos,
                        child: const Icon(Icons.open_in_new, size: 14),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
