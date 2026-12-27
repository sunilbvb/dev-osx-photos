import 'package:flutter/services.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../models/photo_models.dart';

class QuickCleanView extends StatefulWidget {
  final List<PhotoItem> queue;
  final String Function(String uuid) thumbnailUrlBuilder;
  final String Function(String uuid, {bool download}) fullImageUrlBuilder;
  final Future<void> Function(String uuid, String status) onSetTriage;
  final VoidCallback onUndo;
  final VoidCallback onReviewTrash;
  final VoidCallback onRefreshQueue;

  const QuickCleanView({
    required this.queue,
    required this.thumbnailUrlBuilder,
    required this.fullImageUrlBuilder,
    required this.onSetTriage,
    required this.onUndo,
    required this.onReviewTrash,
    required this.onRefreshQueue,
    super.key,
  });

  @override
  State<QuickCleanView> createState() => _QuickCleanViewState();
}

class _QuickCleanViewState extends State<QuickCleanView> {
  int _index = 0;
  int _freedBytes = 0;
  int _reviewed = 0;
  int _trashed = 0;
  final FocusNode _focusNode = FocusNode();

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant QuickCleanView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.queue != widget.queue && _index >= widget.queue.length) {
      _index = 0;
    }
  }

  Future<void> _decide(String action) async {
    if (_index >= widget.queue.length) return;
    final item = widget.queue[_index];
    if (action != 'skip') {
      await widget.onSetTriage(item.uuid, action);
    }
    if (!mounted) return;
    setState(() {
      _reviewed++;
      if (action == 'trash') {
        _trashed++;
        _freedBytes += item.sizeBytes;
      }
      _index++;
    });
  }

  KeyEventResult _handleKey(FocusNode _, KeyEvent event) {
    if (event is! KeyDownEvent) return .ignored;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.arrowRight || key == LogicalKeyboardKey.keyK) {
      _decide('keep');
      return .handled;
    }
    if (key == LogicalKeyboardKey.arrowLeft || key == LogicalKeyboardKey.keyD) {
      _decide('trash');
      return .handled;
    }
    if (key == LogicalKeyboardKey.keyP) {
      _decide('protect');
      return .handled;
    }
    if (key == LogicalKeyboardKey.space) {
      _decide('skip');
      return .handled;
    }
    if (key == LogicalKeyboardKey.keyZ) {
      widget.onUndo();
      if (_index > 0) setState(() => _index--);
      return .handled;
    }
    return .ignored;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.theme.colors;
    final typography = context.theme.typography;
    final total = widget.queue.length;
    final progress = total > 0 ? (_index / total).clamp(0.0, 1.0) : 1.0;

    if (total == 0 || _index >= total) {
      return Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: FCard(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: .min,
                spacing: 12,
                children: [
                  Icon(FLucideIcons.sparkles, size: 42, color: colors.primary),
                  Text(
                    total == 0 ? 'All caught up!' : 'Quick Clean Complete!',
                    style: typography.display.sm.copyWith(fontWeight: .w700),
                  ),
                  Text(
                    total == 0
                        ? 'No pending cleanup candidates left right now. Scan or switch to All Media for more.'
                        : 'Reviewed $_reviewed item(s) • Marked $_trashed for Trash • Ready to free ${formatBytes(_freedBytes)}.',
                    textAlign: TextAlign.center,
                    style: typography.body.sm.copyWith(color: colors.mutedForeground),
                  ),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    alignment: .center,
                    children: [
                      if (_trashed > 0)
                        FButton(
                          variant: .destructive,
                          size: .sm,
                          mainAxisSize: .min,
                          onPress: widget.onReviewTrash,
                          child: Text('Review Trash (${formatBytes(_freedBytes)})'),
                        ),
                      FButton(
                        variant: .outline,
                        size: .sm,
                        mainAxisSize: .min,
                        onPress: () {
                          setState(() => _index = 0);
                          widget.onRefreshQueue();
                        },
                        child: const Text('Reload Deck'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final item = widget.queue[_index];
    final imageUrl = item.mediaType == 'video'
        ? widget.thumbnailUrlBuilder(item.uuid)
        : widget.fullImageUrlBuilder(item.uuid, download: false);
    final verdict = item.cleanupReasons.isNotEmpty
        ? item.cleanupReasons.first
        : item.protectedReasons.isNotEmpty
            ? 'Protected: ${item.protectedReasons.first}'
            : item.mediaType == 'video'
                ? 'Large video worth checking'
                : 'Quick check';

    return Focus(
      focusNode: _focusNode,
      autofocus: true,
      onKeyEvent: _handleKey,
      child: Column(
        crossAxisAlignment: .stretch,
        spacing: 12,
        children: [
          FCard(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Column(
                crossAxisAlignment: .stretch,
                spacing: 8,
                children: [
                  Wrap(
                    spacing: 12,
                    runSpacing: 6,
                    alignment: .spaceBetween,
                    crossAxisAlignment: .center,
                    children: [
                      Text(
                        'Quick Clean Deck  •  ${_index + 1} of $total',
                        style: typography.body.sm.copyWith(fontWeight: .w700),
                      ),
                      Wrap(
                        spacing: 8,
                        children: [
                          FBadge(
                            variant: .secondary,
                            child: Text('Staged: $_trashed (${formatBytes(_freedBytes)})'),
                          ),
                          FButton(
                            variant: .outline,
                            size: .xs,
                            mainAxisSize: .min,
                            prefix: const Icon(FLucideIcons.rotateCcw, size: 12),
                            onPress: () {
                              widget.onUndo();
                              if (_index > 0) setState(() => _index--);
                            },
                            child: const Text('Undo (Z)'),
                          ),
                          if (_trashed > 0)
                            FButton(
                              variant: .destructive,
                              size: .xs,
                              mainAxisSize: .min,
                              onPress: widget.onReviewTrash,
                              child: const Text('Review Trash'),
                            ),
                        ],
                      ),
                    ],
                  ),
                  FDeterminateProgress(value: progress),
                ],
              ),
            ),
          ),
          Expanded(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 760),
                child: FCard(
                  clipBehavior: .antiAlias,
                  child: Column(
                    crossAxisAlignment: .stretch,
                    children: [
                      Expanded(
                        child: DecoratedBox(
                          decoration: const BoxDecoration(color: Color(0xFF09090B)),
                          child: imageUrl.isEmpty
                              ? Center(
                                  child: Icon(
                                    item.mediaType == 'video'
                                        ? FLucideIcons.video
                                        : FLucideIcons.image,
                                    size: 48,
                                    color: colors.mutedForeground,
                                  ),
                                )
                              : Image.network(
                                  imageUrl,
                                  key: ValueKey(item.uuid),
                                  fit: .contain,
                                  errorBuilder: (_, _, _) => Center(
                                    child: Icon(
                                      item.mediaType == 'video'
                                          ? FLucideIcons.video
                                          : FLucideIcons.image,
                                      size: 48,
                                      color: colors.mutedForeground,
                                    ),
                                  ),
                                ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: .stretch,
                          spacing: 10,
                          children: [
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              alignment: .spaceBetween,
                              crossAxisAlignment: .center,
                              children: [
                                Column(
                                  crossAxisAlignment: .start,
                                  children: [
                                    Text(
                                      item.filename,
                                      maxLines: 1,
                                      overflow: .ellipsis,
                                      style: typography.body.md.copyWith(fontWeight: .w700),
                                    ),
                                    Text(
                                      '${formatRelativeDate(item.dateIso)} (${formatShortDate(item.dateIso)}) • ${formatBytes(item.sizeBytes)}'
                                      '${item.persons.isNotEmpty ? ' • ${item.persons.join(", ")}' : ''}',
                                      style: typography.body.xs.copyWith(
                                        color: colors.mutedForeground,
                                      ),
                                    ),
                                  ],
                                ),
                                FBadge(
                                  variant: item.cleanupReasons.isNotEmpty ? .destructive : .secondary,
                                  child: Text(verdict),
                                ),
                              ],
                            ),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              alignment: .center,
                              children: [
                                FButton(
                                  variant: .destructive,
                                  size: .sm,
                                  mainAxisSize: .min,
                                  prefix: const Icon(FLucideIcons.trash2, size: 14),
                                  onPress: () => _decide('trash'),
                                  child: const Text('Trash (D)'),
                                ),
                                FButton(
                                  variant: .outline,
                                  size: .sm,
                                  mainAxisSize: .min,
                                  onPress: () => _decide('skip'),
                                  child: const Text('Skip (Space)'),
                                ),
                                FButton(
                                  variant: .secondary,
                                  size: .sm,
                                  mainAxisSize: .min,
                                  prefix: const Icon(FLucideIcons.shieldCheck, size: 14),
                                  onPress: () => _decide('protect'),
                                  child: const Text('Protect (P)'),
                                ),
                                FButton(
                                  variant: .primary,
                                  size: .sm,
                                  mainAxisSize: .min,
                                  prefix: const Icon(FLucideIcons.check, size: 14),
                                  onPress: () => _decide('keep'),
                                  child: const Text('Keep (K)'),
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
            ),
          ),
        ],
      ),
    );
  }
}
