import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../models/photo_models.dart';

class PhotoCard extends StatefulWidget {
  final PhotoItem item;
  final String thumbnailUrl;
  final VoidCallback onInspect;
  final ValueChanged<String> onSetTriage;
  final VoidCallback? onOpenInPhotos;
  final bool selectMode;
  final bool isSelected;
  final bool compact;
  final VoidCallback? onToggleSelect;

  const PhotoCard({
    required this.item,
    required this.thumbnailUrl,
    required this.onInspect,
    required this.onSetTriage,
    this.onOpenInPhotos,
    this.selectMode = false,
    this.isSelected = false,
    this.compact = false,
    this.onToggleSelect,
    super.key,
  });

  @override
  State<PhotoCard> createState() => _PhotoCardState();
}

class _PhotoCardState extends State<PhotoCard> {
  bool _hovered = false;

  PhotoItem get item => widget.item;
  String get thumbnailUrl => widget.thumbnailUrl;
  VoidCallback get onInspect => widget.onInspect;
  ValueChanged<String> get onSetTriage => widget.onSetTriage;
  VoidCallback? get onOpenInPhotos => widget.onOpenInPhotos;
  bool get selectMode => widget.selectMode;
  bool get isSelected => widget.isSelected;
  bool get compact => widget.compact;
  VoidCallback? get onToggleSelect => widget.onToggleSelect;

  String? _primaryVisualTag() {
    final tags = item.visualTags;
    if (tags.contains('one_eye_closed')) return '1 EYE CLOSED';
    if (tags.contains('eyes_closed')) return 'BLINK';
    if (tags.contains('crying_or_distressed') || tags.contains('sad')) return 'CRYING';
    if (tags.contains('smiling') || tags.contains('laughing')) return 'SMILE';
    if (tags.contains('awkward_face') || tags.contains('unflattering_face')) return 'AWKWARD';
    if (tags.contains('very_dark') || tags.contains('underexposed')) return 'DARK';
    if (tags.contains('overexposed')) return 'BRIGHT';
    if (tags.contains('tilted_horizon')) return 'TILTED';
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.theme.colors;
    final typography = context.theme.typography;

    final isTrash = item.triageStatus == 'trash';
    final isKeep = item.triageStatus == 'keep';
    final isProtect = item.triageStatus == 'protect';
    final visualTag = _primaryVisualTag();

    if (compact) {
      return _buildCompact(context, colors, typography, isTrash: isTrash, isKeep: isKeep, isProtect: isProtect);
    }

    final statusBadge = switch (item.triageStatus) {
      'trash' => FBadge(variant: .destructive, child: const Text('Trash')),
      'keep' => FBadge(variant: .primary, child: const Text('Keep')),
      'protect' => FBadge(variant: .secondary, child: const Text('Protected')),
      _ => null,
    };

    final reasonText = item.protectedReasons.isNotEmpty
        ? item.protectedReasons.first
        : (item.cleanupReasons.isNotEmpty ? item.cleanupReasons.first : 'Looks healthy');

    final scoreText = item.scores.overall != null
        ? item.scores.overall!.toStringAsFixed(2)
        : 'n/a';
    final tierText = qualityTierLabel(item.qualityTier);

    final highlightSide = isSelected
        ? BorderSide(color: colors.primary, width: 2)
        : isTrash
            ? BorderSide(color: colors.destructive, width: 2)
            : _hovered
                ? BorderSide(color: colors.primary.withValues(alpha: 0.6), width: 1.5)
                : null;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        curve: Curves.easeOut,
        decoration: BoxDecoration(
          borderRadius: context.theme.style.borderRadius.lg,
          boxShadow: _hovered
              ? [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.18),
                    blurRadius: 14,
                    offset: const Offset(0, 6),
                  ),
                ]
              : const [],
        ),
        child: FCard(
      clipBehavior: .antiAlias,
      style: highlightSide != null
          ? .delta(
              decoration: .shapeDelta(
                shape: RoundedSuperellipseBorder(
                  side: highlightSide,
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
                    child: AnimatedScale(
                      duration: const Duration(milliseconds: 220),
                      curve: Curves.easeOut,
                      scale: _hovered ? 1.04 : 1.0,
                      child: _buildThumbnail(colors),
                    ),
                  ),
                  const Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    height: 44,
                    child: IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [Color(0x55000000), Color(0x00000000)],
                          ),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    top: 8,
                    left: 8,
                    right: 76,
                    child: Wrap(
                      spacing: 4,
                      runSpacing: 4,
                      crossAxisAlignment: .center,
                      children: [
                        if (onToggleSelect != null) _buildCheckbox(colors),
                        ?statusBadge,
                        if (visualTag != null)
                          FBadge(
                            variant: visualTag == 'SMILE'
                                ? .primary
                                : (visualTag == 'DARK' ||
                                        visualTag == 'BRIGHT' ||
                                        visualTag == 'TILTED')
                                    ? .secondary
                                    : .destructive,
                            child: Text(visualTag),
                          ),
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
                    child: Column(
                      crossAxisAlignment: .end,
                      spacing: 4,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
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
                        if (item.isFavorite)
                          Container(
                            padding: const EdgeInsets.all(4),
                            decoration: BoxDecoration(
                              color: colors.background.withValues(alpha: 0.85),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.favorite,
                              size: 13,
                              color: Color(0xFFEF4444),
                            ),
                          ),
                      ],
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
              spacing: 5,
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
                if (item.persons.isNotEmpty || item.albums.isNotEmpty)
                  Text(
                    [
                      if (item.persons.isNotEmpty) item.persons.take(2).join(', '),
                      if (item.albums.isNotEmpty) item.albums.first,
                    ].join(' • '),
                    maxLines: 1,
                    overflow: .ellipsis,
                    style: typography.body.xs.copyWith(
                      color: colors.mutedForeground,
                      fontSize: 11,
                    ),
                  ),
                const SizedBox(height: 1),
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
    ),
      ),
    );
  }

  Widget _buildCompact(
    BuildContext context,
    dynamic colors,
    dynamic typography, {
    required bool isTrash,
    required bool isKeep,
    required bool isProtect,
  }) {
    final tierDotColor = switch (item.qualityTier) {
      'worst' => const Color(0xFFEF4444),
      'bad' => const Color(0xFFF59E0B),
      'best' => const Color(0xFF10B981),
      'average' => const Color(0xFF3B82F6),
      _ => null,
    };

    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colors.muted,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isSelected
                ? colors.primary
                : isTrash
                    ? colors.destructive
                    : Colors.transparent,
            width: isSelected || isTrash ? 2 : 0,
          ),
        ),
        child: FTappable(
          onPress: selectMode && onToggleSelect != null ? onToggleSelect! : onInspect,
          child: Stack(
            fit: .expand,
            children: [
              _buildThumbnail(colors),
              if (isTrash)
                ColoredBox(color: const Color(0x55EF4444)),
              if (onToggleSelect != null && (selectMode || isSelected))
                Positioned(
                  top: 6,
                  left: 6,
                  child: _buildCheckbox(colors),
                ),
              Positioned(
                top: 6,
                right: 6,
                child: Row(
                  mainAxisSize: .min,
                  spacing: 4,
                  children: [
                    if (item.isFavorite)
                      const Icon(Icons.favorite, size: 14, color: Color(0xFFEF4444)),
                    if (isKeep)
                      const Icon(Icons.check_circle, size: 14, color: Color(0xFF10B981)),
                    if (isProtect)
                      const Icon(Icons.shield, size: 14, color: Color(0xFF60A5FA)),
                    if (isTrash)
                      const Icon(Icons.delete, size: 14, color: Color(0xFFEF4444)),
                  ],
                ),
              ),
              Positioned(
                left: 6,
                right: 6,
                bottom: 6,
                child: Row(
                  mainAxisAlignment: .spaceBetween,
                  children: [
                    if (item.mediaType == 'video')
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.65),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: const Row(
                          mainAxisSize: .min,
                          spacing: 3,
                          children: [
                            Icon(Icons.play_arrow, size: 11, color: Colors.white),
                            Text('VID', style: TextStyle(fontSize: 9, color: Colors.white, fontWeight: FontWeight.w600)),
                          ],
                        ),
                      )
                    else if (item.isLivePhoto)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.55),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: const Text('LIVE', style: TextStyle(fontSize: 9, color: Colors.white, fontWeight: FontWeight.w600)),
                      )
                    else
                      const SizedBox.shrink(),
                    Row(
                      mainAxisSize: .min,
                      spacing: 4,
                      children: [
                        if (tierDotColor != null)
                          Container(
                            width: 7,
                            height: 7,
                            decoration: BoxDecoration(
                              color: tierDotColor,
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.black45, width: 0.5),
                            ),
                          ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.62),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            formatBytes(item.sizeBytes),
                            style: const TextStyle(
                              fontSize: 9,
                              color: Colors.white,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCheckbox(dynamic colors) => FTappable(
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
  );

  Widget _buildThumbnail(dynamic colors) => thumbnailUrl.isEmpty
      ? Center(
          child: Icon(
            item.mediaType == 'video' ? FLucideIcons.video : FLucideIcons.image,
            size: compact ? 22 : 32,
            color: colors.mutedForeground,
          ),
        )
      : Image.network(
          thumbnailUrl,
          fit: .cover,
          cacheWidth: compact ? 300 : 480,
          errorBuilder: (_, _, _) => Center(
            child: Icon(
              item.mediaType == 'video' ? FLucideIcons.video : FLucideIcons.image,
              size: compact ? 22 : 32,
              color: colors.mutedForeground,
            ),
          ),
        );
}

class PhotoListRow extends StatelessWidget {
  final PhotoItem item;
  final String thumbnailUrl;
  final VoidCallback onInspect;
  final ValueChanged<String> onSetTriage;
  final VoidCallback? onOpenInPhotos;
  final bool isSelected;
  final VoidCallback? onToggleSelect;

  const PhotoListRow({
    required this.item,
    required this.thumbnailUrl,
    required this.onInspect,
    required this.onSetTriage,
    this.onOpenInPhotos,
    this.isSelected = false,
    this.onToggleSelect,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.theme.colors;
    final typography = context.theme.typography;
    final isKeep = item.triageStatus == 'keep';
    final isTrash = item.triageStatus == 'trash';
    final isProtect = item.triageStatus == 'protect';
    final scoreText = item.scores.overall != null ? item.scores.overall!.toStringAsFixed(2) : 'n/a';

    return FCard(
      style: (isTrash || isSelected)
          ? .delta(
              decoration: .shapeDelta(
                shape: RoundedSuperellipseBorder(
                  side: BorderSide(
                    color: isSelected ? colors.primary : colors.destructive,
                    width: 1.5,
                  ),
                  borderRadius: context.theme.style.borderRadius.md,
                ),
              ),
            )
          : const .context(),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        child: Row(
          spacing: 12,
          children: [
            if (onToggleSelect != null)
              FTappable(
                onPress: onToggleSelect!,
                child: Container(
                  width: 20,
                  height: 20,
                  decoration: BoxDecoration(
                    color: isSelected ? colors.primary : colors.background,
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(color: isSelected ? colors.primary : colors.border),
                  ),
                  child: isSelected
                      ? Icon(FLucideIcons.check, size: 13, color: colors.primaryForeground)
                      : null,
                ),
              ),
            FTappable(
              onPress: onInspect,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: SizedBox(
                  width: 52,
                  height: 52,
                  child: DecoratedBox(
                    decoration: BoxDecoration(color: colors.muted),
                    child: thumbnailUrl.isEmpty
                        ? Icon(
                            item.mediaType == 'video' ? FLucideIcons.video : FLucideIcons.image,
                            size: 20,
                            color: colors.mutedForeground,
                          )
                        : Image.network(
                            thumbnailUrl,
                            fit: .cover,
                            cacheWidth: 160,
                            errorBuilder: (_, _, _) => Icon(
                              item.mediaType == 'video' ? FLucideIcons.video : FLucideIcons.image,
                              size: 20,
                              color: colors.mutedForeground,
                            ),
                          ),
                  ),
                ),
              ),
            ),
            Expanded(
              child: FTappable(
                onPress: onInspect,
                child: Column(
                  crossAxisAlignment: .start,
                  spacing: 3,
                  children: [
                    Row(
                      spacing: 6,
                      children: [
                        Flexible(
                          child: Text(
                            item.filename,
                            maxLines: 1,
                            overflow: .ellipsis,
                            style: typography.body.sm.copyWith(fontWeight: .w600),
                          ),
                        ),
                        if (item.isFavorite)
                          const Icon(Icons.favorite, size: 13, color: Color(0xFFEF4444)),
                        if (item.mediaType == 'video')
                          FBadge(variant: .outline, child: const Text('VIDEO')),
                        if (item.isLivePhoto)
                          FBadge(variant: .outline, child: const Text('LIVE')),
                        if (item.isNonCamera)
                          FBadge(variant: .outline, child: const Text('NO EXIF')),
                      ],
                    ),
                    Text(
                      [
                        formatShortDate(item.dateIso),
                        '${qualityTierLabel(item.qualityTier)} ($scoreText)',
                        if (item.persons.isNotEmpty) item.persons.take(2).join(', '),
                        if (item.albums.isNotEmpty) item.albums.first,
                        if (item.placeName != null && item.placeName!.isNotEmpty) item.placeName!,
                      ].join(' • '),
                      maxLines: 1,
                      overflow: .ellipsis,
                      style: typography.body.xs.copyWith(color: colors.mutedForeground),
                    ),
                  ],
                ),
              ),
            ),
            Text(
              formatBytes(item.sizeBytes),
              style: typography.body.sm.copyWith(fontWeight: .w600),
            ),
            FButton.icon(
              variant: isKeep ? .primary : .outline,
              size: .xs,
              semanticsLabel: 'Keep',
              onPress: () => onSetTriage(isKeep ? 'pending' : 'keep'),
              child: const Icon(FLucideIcons.check, size: 14),
            ),
            FButton.icon(
              variant: isTrash ? .destructive : .outline,
              size: .xs,
              semanticsLabel: 'Trash',
              onPress: () => onSetTriage(isTrash ? 'pending' : 'trash'),
              child: const Icon(FLucideIcons.trash2, size: 14),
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
      ),
    );
  }
}
