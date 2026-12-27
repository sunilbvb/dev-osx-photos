import 'dart:async';

import 'package:flutter/services.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../models/photo_models.dart';

class SlideshowDialog extends StatefulWidget {
  final List<PhotoItem> items;
  final int initialIndex;
  final String title;
  final String Function(String uuid, {bool download}) fullImageUrlBuilder;
  final String Function(String uuid) thumbnailUrlBuilder;

  const SlideshowDialog({
    required this.items,
    this.initialIndex = 0,
    required this.title,
    required this.fullImageUrlBuilder,
    required this.thumbnailUrlBuilder,
    super.key,
  });

  @override
  State<SlideshowDialog> createState() => _SlideshowDialogState();
}

class _SlideshowDialogState extends State<SlideshowDialog> {
  late int _index;
  bool _playing = true;
  int _intervalSec = 4;
  Timer? _timer;
  final FocusNode _focusNode = FocusNode();

  @override
  void initState() {
    super.initState();
    _index = widget.items.isEmpty ? 0 : widget.initialIndex.clamp(0, widget.items.length - 1);
    _restartTimer();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _focusNode.dispose();
    super.dispose();
  }

  void _restartTimer() {
    _timer?.cancel();
    if (!_playing || widget.items.length <= 1) return;
    _timer = Timer.periodic(Duration(seconds: _intervalSec), (_) {
      if (!mounted) return;
      setState(() => _index = (_index + 1) % widget.items.length);
    });
  }

  void _step(int delta) {
    if (widget.items.isEmpty) return;
    setState(() {
      _index = (_index + delta + widget.items.length) % widget.items.length;
    });
    _restartTimer();
  }

  void _togglePlay() {
    setState(() => _playing = !_playing);
    _restartTimer();
  }

  KeyEventResult _handleKey(FocusNode _, KeyEvent event) {
    if (event is! KeyDownEvent) return .ignored;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.space) {
      _togglePlay();
      return .handled;
    }
    if (key == LogicalKeyboardKey.arrowRight) {
      _step(1);
      return .handled;
    }
    if (key == LogicalKeyboardKey.arrowLeft) {
      _step(-1);
      return .handled;
    }
    if (key == LogicalKeyboardKey.escape) {
      Navigator.of(context).pop();
      return .handled;
    }
    return .ignored;
  }

  @override
  Widget build(BuildContext context) {
    if (widget.items.isEmpty) return const SizedBox.shrink();
    final item = widget.items[_index];
    final imageUrl = widget.fullImageUrlBuilder(item.uuid, download: false);
    final h = (MediaQuery.sizeOf(context).height * 0.68).clamp(320.0, 680.0);

    return Focus(
      focusNode: _focusNode,
      autofocus: true,
      onKeyEvent: _handleKey,
      child: FDialog(
        constraints: const BoxConstraints(minWidth: 680, maxWidth: 1180),
        builder: (context, _) => Padding(
          padding: const EdgeInsets.all(16),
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
                          'Slideshow: ${widget.title}',
                          maxLines: 1,
                          overflow: .ellipsis,
                          style: context.theme.typography.display.sm.copyWith(fontWeight: .w700),
                        ),
                        Text(
                          '${_index + 1} of ${widget.items.length}  •  ${item.filename}  •  ${formatShortDate(item.dateIso)}'
                          '${item.placeName != null ? '  •  ${item.placeName}' : ''}',
                          style: context.theme.typography.body.xs.copyWith(
                            color: context.theme.colors.mutedForeground,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Row(
                    spacing: 6,
                    children: [
                      for (final sec in const [3, 5, 8])
                        FButton(
                          variant: _intervalSec == sec ? .primary : .outline,
                          size: .xs,
                          mainAxisSize: .min,
                          onPress: () {
                            setState(() => _intervalSec = sec);
                            _restartTimer();
                          },
                          child: Text('${sec}s'),
                        ),
                      FButton.icon(
                        variant: .outline,
                        size: .sm,
                        onPress: () => _step(-1),
                        child: const Icon(FLucideIcons.chevronLeft, size: 16),
                      ),
                      FButton.icon(
                        variant: _playing ? .secondary : .primary,
                        size: .sm,
                        onPress: _togglePlay,
                        child: Icon(_playing ? Icons.pause : Icons.play_arrow, size: 16),
                      ),
                      FButton.icon(
                        variant: .outline,
                        size: .sm,
                        onPress: () => _step(1),
                        child: const Icon(FLucideIcons.chevronRight, size: 16),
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
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: SizedBox(
                  height: h,
                  child: DecoratedBox(
                    decoration: const BoxDecoration(color: Color(0xFF09090B)),
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 550),
                      child: TweenAnimationBuilder<double>(
                        key: ValueKey(item.uuid),
                        tween: Tween(begin: 1.0, end: 1.06),
                        duration: Duration(seconds: _intervalSec),
                        curve: Curves.easeOut,
                        builder: (context, scale, child) => Transform.scale(
                          scale: _playing ? scale : 1.0,
                          child: child,
                        ),
                        child: Center(
                          child: imageUrl.isEmpty
                              ? const Icon(FLucideIcons.image, size: 42, color: Colors.white54)
                              : Image.network(
                                  imageUrl,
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
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
