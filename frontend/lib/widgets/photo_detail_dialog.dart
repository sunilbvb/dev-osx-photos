import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../models/photo_models.dart';
import '../services/pinch_zoom_bridge.dart';
import 'slideshow_dialog.dart';
import 'status_crop_dialog.dart';
import 'twin_compare_dialog.dart';
import 'video_frame_dialog.dart';
import 'video_player_view.dart';
import 'video_rescue_dialog.dart';

class PhotoDetailDialog extends StatefulWidget {
  final List<PhotoItem> items;
  final int initialIndex;
  final bool isDemo;
  final AiConfig aiConfig;
  final String Function(String uuid) thumbnailUrlBuilder;
  final String Function(String uuid, {bool download}) fullImageUrlBuilder;
  final String Function(String uuid) videoUrlBuilder;
  final String Function(String uuid)? videoProxyUrlBuilder;
  final String Function(String uuid) storyboardUrlBuilder;
  final String Function(String uuid, {String ratio})? statusCropUrlBuilder;
  final Future<void> Function(String uuid, String status) onSetTriage;
  final Future<bool> Function(PhotoItem item) onDeleteItem;
  final Future<void> Function(String uuid) onOpenInPhotos;
  final void Function(PhotoItem item)? onDownloadItem;
  final Future<PhotoItem> Function(PhotoItem item) onAnalyzeItem;
  final Future<VideoRescueOutcome> Function(PhotoItem item, String destDir, bool compress1080p)
      onRescueVideo;
  final Future<TwinCompareOutcome> Function(String uuid)? onLoadTwins;
  final Future<String> Function(String uuid)? onExportLiveStill;
  final Future<PhotoAdjustOutcome> Function(String uuid, String action)? onAdjustPhoto;
  final String Function(String uuid, double timestampSec)? framePreviewUrlBuilder;
  final Future<VideoFrameOutcome> Function(String uuid, double timestampSec)? onGrabVideoFrame;
  final ValueChanged<String>? onFilterAlbum;
  final ValueChanged<String>? onFilterPerson;
  final List<String> knownPeople;
  final Future<List<String>> Function(String uuid, String name, bool replaceUnknown)? onTagPerson;
  final Future<List<String>> Function(String uuid, String name)? onUntagPerson;
  final Future<String> Function(String uuid, String note)? onSaveNote;
  final void Function(PhotoItem item)? onShareClean;
  final Future<String> Function(String uuid, String question)? onAskPhoto;
  final Future<String> Function(String uuid)? onRedactPhoto;
  final Future<void> Function(String uuid)? onQuarantinePhoto;
  final void Function(PhotoItem item)? onShrinkVideo;
  final bool initialShowInfo;
  final ValueChanged<bool>? onToggleShowInfo;

  const PhotoDetailDialog({
    required this.items,
    required this.initialIndex,
    required this.isDemo,
    required this.aiConfig,
    required this.thumbnailUrlBuilder,
    required this.fullImageUrlBuilder,
    required this.videoUrlBuilder,
    this.videoProxyUrlBuilder,
    required this.storyboardUrlBuilder,
    this.statusCropUrlBuilder,
    required this.onSetTriage,
    required this.onDeleteItem,
    required this.onOpenInPhotos,
    this.onDownloadItem,
    required this.onAnalyzeItem,
    required this.onRescueVideo,
    this.onLoadTwins,
    this.onExportLiveStill,
    this.onAdjustPhoto,
    this.framePreviewUrlBuilder,
    this.onGrabVideoFrame,
    this.onFilterAlbum,
    this.onFilterPerson,
    this.knownPeople = const [],
    this.onTagPerson,
    this.onUntagPerson,
    this.onSaveNote,
    this.onShareClean,
    this.onAskPhoto,
    this.onRedactPhoto,
    this.onQuarantinePhoto,
    this.onShrinkVideo,
    this.initialShowInfo = true,
    this.onToggleShowInfo,
    super.key,
  });

  @override
  State<PhotoDetailDialog> createState() => _PhotoDetailDialogState();
}

class _PhotoDetailDialogState extends State<PhotoDetailDialog> {
  late int _index;
  final FocusNode _focusNode = FocusNode();
  final GlobalKey _stageKey = GlobalKey();
  final TransformationController _transformController = TransformationController();
  Size? _stageSize;
  Offset? _lastDoubleTapLocal;
  double _zoomScale = 1.0;
  bool _playingVideo = false;
  bool _fetchOriginal = false;
  late bool _showInfo = widget.initialShowInfo;
  bool _analyzing = false;
  bool _loadingTwins = false;
  int _lastPreloadedIndex = -1;
  PinchZoomCancel? _cancelPinchZoom;

  @override
  void initState() {
    super.initState();
    _index = widget.initialIndex.clamp(0, widget.items.length - 1);
    _transformController.addListener(_syncZoomScale);
    _cancelPinchZoom = listenPinchZoom(_handleTrackpadPinch);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _preloadNext();
  }

  @override
  void dispose() {
    _cancelPinchZoom?.call();
    _transformController.removeListener(_syncZoomScale);
    _transformController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _handleTrackpadPinch(double deltaY, double clientX, double clientY) {
    if (!mounted || _playingVideo) return;
    final factor = math.exp(-deltaY * 0.012);
    final nextScale = (_zoomScale * factor).clamp(1.0, 8.0);
    if ((nextScale - _zoomScale).abs() > 0.004) {
      Offset? focalLocal;
      final box = _stageKey.currentContext?.findRenderObject() as RenderBox?;
      if (box != null && box.hasSize) {
        final local = box.globalToLocal(Offset(clientX, clientY));
        if (local.dx >= 0 &&
            local.dy >= 0 &&
            local.dx <= box.size.width &&
            local.dy <= box.size.height) {
          focalLocal = local;
        }
      }
      _setZoom(nextScale, focalLocal: focalLocal);
    }
  }

  void _preloadNext() {
    if (_index + 1 >= widget.items.length) return;
    if (_lastPreloadedIndex == _index + 1) return;
    _lastPreloadedIndex = _index + 1;
    final nextItem = widget.items[_index + 1];
    final nextUrl = nextItem.mediaType == 'video'
        ? widget.storyboardUrlBuilder(nextItem.uuid)
        : widget.fullImageUrlBuilder(nextItem.uuid, download: false);
    if (nextUrl.isNotEmpty) {
      precacheImage(NetworkImage(nextUrl), context);
    }
  }

  void _syncZoomScale() {
    final scale = _transformController.value.getMaxScaleOnAxis();
    if ((scale - _zoomScale).abs() > 0.02 && mounted) {
      setState(() => _zoomScale = scale);
    }
  }

  void _setZoom(double targetScale, {Offset? focalLocal}) {
    final clamped = targetScale.clamp(1.0, 8.0);
    if (clamped <= 1.01) {
      _resetZoom();
      return;
    }

    final size = _stageSize;
    if (size == null || size.isEmpty) {
      _transformController.value = Matrix4.diagonal3Values(clamped, clamped, 1.0);
      setState(() => _zoomScale = clamped);
      return;
    }

    final focal = focalLocal ?? Offset(size.width / 2, size.height / 2);
    final current = _transformController.value;
    final oldScale = current.getMaxScaleOnAxis().clamp(1.0, 8.0);
    final oldTx = current.getTranslation().x;
    final oldTy = current.getTranslation().y;

    // Keep the exact scene point under `focal` pinned while zooming,
    // and clamp translation so the image never drifts into empty space.
    final sceneX = (focal.dx - oldTx) / oldScale;
    final sceneY = (focal.dy - oldTy) / oldScale;
    final minTx = size.width * (1.0 - clamped);
    final minTy = size.height * (1.0 - clamped);
    final newTx = (focal.dx - sceneX * clamped).clamp(minTx, 0.0);
    final newTy = (focal.dy - sceneY * clamped).clamp(minTy, 0.0);

    final matrix = Matrix4.identity()
      ..setEntry(0, 0, clamped)
      ..setEntry(1, 1, clamped)
      ..setEntry(0, 3, newTx)
      ..setEntry(1, 3, newTy);
    _transformController.value = matrix;
    setState(() => _zoomScale = clamped);
  }

  void _resetZoom() {
    _transformController.value = Matrix4.identity();
    setState(() => _zoomScale = 1.0);
  }

  PhotoItem get _current => widget.items[_index];

  void _step(int delta) {
    final next = _index + delta;
    if (next >= 0 && next < widget.items.length) {
      _resetZoom();
      setState(() {
        _index = next;
        _playingVideo = false;
        _fetchOriginal = false;
      });
      _preloadNext();
    }
  }

  Future<void> _mark(String status) async {
    final target = _current;
    await widget.onSetTriage(target.uuid, status);
    if (!mounted) return;
    setState(() {
      widget.items[_index] = target.copyWith(triageStatus: status);
    });
    if (_index < widget.items.length - 1) {
      _step(1);
    }
  }

  Future<void> _analyzeCurrent() async {
    if (_analyzing) return;
    setState(() => _analyzing = true);
    try {
      final updated = await widget.onAnalyzeItem(_current);
      if (!mounted) return;
      setState(() {
        widget.items[_index] = updated;
      });
    } catch (e) {
      if (!mounted) return;
      showFToast(
        context: context,
        variant: .destructive,
        icon: const Icon(FLucideIcons.circleAlert),
        title: const Text('AI / OCR analysis failed'),
        description: Text(e.toString()),
      );
    } finally {
      if (mounted) setState(() => _analyzing = false);
    }
  }

  void _openVideoRescue() {
    final item = _current;
    showFDialog<void>(
      context: context,
      builder: (context, _, _) => VideoRescueDialog(
        item: item,
        isDemo: widget.isDemo,
        onRescue: (destDir, compress) => widget.onRescueVideo(item, destDir, compress),
      ),
    );
  }

  Future<void> _openTwinCompare() async {
    final loader = widget.onLoadTwins;
    if (loader == null || _loadingTwins) return;
    setState(() => _loadingTwins = true);
    try {
      final result = await loader(_current.uuid);
      if (!mounted) return;
      showFDialog<void>(
        context: context,
        builder: (context, _, _) => TwinCompareDialog(
          comparison: result,
          thumbnailUrlBuilder: widget.thumbnailUrlBuilder,
          fullImageUrlBuilder: widget.fullImageUrlBuilder,
          onSetTriage: widget.onSetTriage,
          onDeleteItem: widget.onDeleteItem,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      showFToast(
        context: context,
        variant: .destructive,
        icon: const Icon(FLucideIcons.circleAlert),
        title: const Text('Could not compare twins'),
        description: Text(e.toString()),
      );
    } finally {
      if (mounted) setState(() => _loadingTwins = false);
    }
  }

  Future<void> _deleteCurrent() async {
    final target = _current;
    final deleted = await widget.onDeleteItem(target);
    if (!deleted || !mounted) return;

    setState(() {
      widget.items.removeAt(_index);
      _playingVideo = false;
      _fetchOriginal = false;
      _resetZoom();
      if (widget.items.isNotEmpty && _index >= widget.items.length) {
        _index = widget.items.length - 1;
      }
    });

    if (widget.items.isEmpty && mounted) {
      Navigator.of(context).pop();
    }
  }

  KeyEventResult _handleKey(FocusNode _, KeyEvent event) {
    if (event is! KeyDownEvent) return .ignored;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.arrowRight) {
      _step(1);
      return .handled;
    }
    if (key == LogicalKeyboardKey.arrowLeft) {
      _step(-1);
      return .handled;
    }
    if (key == LogicalKeyboardKey.keyK) {
      _mark('keep');
      return .handled;
    }
    if (key == LogicalKeyboardKey.keyD) {
      _mark('trash');
      return .handled;
    }
    if (key == LogicalKeyboardKey.keyP) {
      _mark('protect');
      return .handled;
    }
    if (key == LogicalKeyboardKey.keyO) {
      widget.onOpenInPhotos(_current.uuid);
      return .handled;
    }
    if (key == LogicalKeyboardKey.keyS && widget.onDownloadItem != null) {
      widget.onDownloadItem!(_current);
      return .handled;
    }
    if (key == LogicalKeyboardKey.keyF && _current.mediaType == 'photo') {
      setState(() => _fetchOriginal = !_fetchOriginal);
      return .handled;
    }
    if (key == LogicalKeyboardKey.keyI) {
      setState(() => _showInfo = !_showInfo);
      widget.onToggleShowInfo?.call(_showInfo);
      return .handled;
    }
    if ((key == LogicalKeyboardKey.space || key == LogicalKeyboardKey.keyV) &&
        _current.mediaType == 'video') {
      setState(() => _playingVideo = !_playingVideo);
      return .handled;
    }
    if (key == LogicalKeyboardKey.equal || key == LogicalKeyboardKey.add) {
      _setZoom(_zoomScale + 0.5);
      return .handled;
    }
    if (key == LogicalKeyboardKey.minus) {
      _setZoom(_zoomScale - 0.5);
      return .handled;
    }
    if (key == LogicalKeyboardKey.digit0) {
      _resetZoom();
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
    final item = _current;
    final colors = context.theme.colors;
    final typography = context.theme.typography;
    final viewportHeight = MediaQuery.sizeOf(context).height;
    final hasFilmstrip = widget.items.length > 1;
    final mediaHeight = (viewportHeight * (hasFilmstrip ? 0.50 : 0.58)).clamp(280.0, 560.0);

    return Focus(
      focusNode: _focusNode,
      autofocus: true,
      onKeyEvent: _handleKey,
      child: FDialog(
        constraints: const BoxConstraints(minWidth: 680, maxWidth: 1200),
        builder: (context, _) => Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            mainAxisSize: .min,
            crossAxisAlignment: .stretch,
            spacing: 10,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: .start,
                      spacing: 2,
                      children: [
                        Row(
                          spacing: 6,
                          children: [
                            Flexible(
                              child: Text(
                                item.filename,
                                maxLines: 1,
                                overflow: .ellipsis,
                                style: typography.display.sm.copyWith(fontWeight: .w600),
                              ),
                            ),
                            if (item.isFavorite)
                              const Icon(Icons.favorite, size: 16, color: Color(0xFFEF4444)),
                          ],
                        ),
                        Text(
                          '${item.mediaType.toUpperCase()}  •  ${qualityTierLabel(item.qualityTier)}  •  '
                          '${formatShortDate(item.dateIso)}  •  ${formatBytes(item.sizeBytes)}  •  '
                          '${_index + 1} of ${widget.items.length}',
                          style: typography.body.xs.copyWith(color: colors.mutedForeground),
                        ),
                      ],
                    ),
                  ),
                  FButton(
                    variant: .primary,
                    size: .sm,
                    mainAxisSize: .min,
                    prefix: const Icon(Icons.open_in_new, size: 15),
                    onPress: () => widget.onOpenInPhotos(item.uuid),
                    child: const Text('Open in Photos (O)'),
                  ),
                  if (widget.onDownloadItem != null) ...[
                    const SizedBox(width: 6),
                    FButton(
                      variant: .secondary,
                      size: .sm,
                      mainAxisSize: .min,
                      prefix: const Icon(FLucideIcons.download, size: 14),
                      onPress: () => widget.onDownloadItem!(item),
                      child: const Text('Download'),
                    ),
                  ],
                  const SizedBox(width: 6),
                  FButton.icon(
                    variant: _showInfo ? .secondary : .outline,
                    size: .sm,
                    semanticsLabel: 'Toggle info panel (I)',
                    onPress: () {
                      setState(() => _showInfo = !_showInfo);
                      widget.onToggleShowInfo?.call(_showInfo);
                    },
                    child: const Icon(FLucideIcons.info, size: 15),
                  ),
                  const SizedBox(width: 6),
                  FButton.icon(
                    variant: .outline,
                    size: .sm,
                    onPress: _index > 0 ? () => _step(-1) : null,
                    child: const Icon(FLucideIcons.chevronLeft, size: 16),
                  ),
                  const SizedBox(width: 4),
                  FButton.icon(
                    variant: .outline,
                    size: .sm,
                    onPress: _index < widget.items.length - 1 ? () => _step(1) : null,
                    child: const Icon(FLucideIcons.chevronRight, size: 16),
                  ),
                  const SizedBox(width: 6),
                  FButton.icon(
                    variant: .ghost,
                    size: .sm,
                    onPress: () => Navigator.of(context).pop(),
                    child: const Icon(FLucideIcons.x, size: 16),
                  ),
                ],
              ),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                crossAxisAlignment: .center,
                children: [
                  if (widget.onLoadTwins != null)
                    FButton(
                      variant: .outline,
                      size: .xs,
                      mainAxisSize: .min,
                      prefix: const Icon(FLucideIcons.layers, size: 13),
                      onPress: _loadingTwins ? null : _openTwinCompare,
                      child: Text(_loadingTwins ? 'Finding Twins...' : 'Compare Twins'),
                    ),
                  if (item.mediaType == 'photo') ...[
                    if (widget.statusCropUrlBuilder != null)
                      FButton(
                        variant: .outline,
                        size: .xs,
                        mainAxisSize: .min,
                        prefix: const Icon(FLucideIcons.camera, size: 13),
                        onPress: () => showFDialog<void>(
                          context: context,
                          builder: (ctx, _, _) => StatusCropDialog(
                            item: item,
                            statusCropUrlBuilder: widget.statusCropUrlBuilder!,
                          ),
                        ),
                        child: const Text('Crop'),
                      ),
                    if (item.isLivePhoto && widget.onExportLiveStill != null)
                      FButton(
                        variant: .outline,
                        size: .xs,
                        mainAxisSize: .min,
                        onPress: () async {
                          try {
                            final msg = await widget.onExportLiveStill!(item.uuid);
                            if (!context.mounted) return;
                            showFToast(
                              context: context,
                              icon: const Icon(FLucideIcons.check),
                              title: Text(msg),
                            );
                          } catch (e) {
                            if (!context.mounted) return;
                            showFToast(
                              context: context,
                              variant: .destructive,
                              icon: const Icon(FLucideIcons.circleAlert),
                              title: const Text('Could not export still'),
                              description: Text(e.toString()),
                            );
                          }
                        },
                        child: const Text('Save Still'),
                      ),
                    FButton(
                      variant: .outline,
                      size: .xs,
                      mainAxisSize: .min,
                      prefix: const Icon(FLucideIcons.sparkles, size: 13),
                      onPress: _analyzing ? null : _analyzeCurrent,
                      child: Text(_analyzing ? 'Analyzing...' : 'AI / OCR'),
                    ),
                    if (!_fetchOriginal)
                      FButton(
                        variant: .outline,
                        size: .xs,
                        mainAxisSize: .min,
                        onPress: () => setState(() => _fetchOriginal = true),
                        child: const Text('HD Original (F)'),
                      ),
                    FButton.icon(
                      variant: .outline,
                      size: .xs,
                      semanticsLabel: 'Zoom out',
                      onPress: _zoomScale > 1.05 ? () => _setZoom(_zoomScale - 0.5) : null,
                      child: const Icon(Icons.zoom_out, size: 15),
                    ),
                    FButton(
                      variant: .outline,
                      size: .xs,
                      mainAxisSize: .min,
                      onPress: _resetZoom,
                      child: Text('${(_zoomScale * 100).round()}%'),
                    ),
                    FButton.icon(
                      variant: .outline,
                      size: .xs,
                      semanticsLabel: 'Zoom in',
                      onPress: _zoomScale < 7.5 ? () => _setZoom(_zoomScale + 0.5) : null,
                      child: const Icon(Icons.zoom_in, size: 15),
                    ),
                    if (widget.onAdjustPhoto != null) ...[
                      FButton.icon(
                        variant: .outline,
                        size: .xs,
                        semanticsLabel: 'Rotate left 90°',
                        onPress: () => _runAdjust(context, item.uuid, 'rotate_left'),
                        child: const Icon(Icons.rotate_left, size: 14),
                      ),
                      FButton.icon(
                        variant: .outline,
                        size: .xs,
                        semanticsLabel: 'Rotate right 90°',
                        onPress: () => _runAdjust(context, item.uuid, 'rotate_right'),
                        child: const Icon(Icons.rotate_right, size: 14),
                      ),
                      FButton(
                        variant: .outline,
                        size: .xs,
                        mainAxisSize: .min,
                        prefix: const Icon(FLucideIcons.wandSparkles, size: 12),
                        onPress: () => _runAdjust(context, item.uuid, 'auto_enhance'),
                        child: const Text('Enhance Copy'),
                      ),
                    ],
                    if (widget.onShareClean != null)
                      FButton(
                        variant: .outline,
                        size: .xs,
                        mainAxisSize: .min,
                        prefix: const Icon(FLucideIcons.shieldCheck, size: 12),
                        onPress: () => widget.onShareClean!(item),
                        child: const Text('Share Clean (No GPS)'),
                      ),
                    if (widget.onRedactPhoto != null)
                      FButton(
                        variant: .outline,
                        size: .xs,
                        mainAxisSize: .min,
                        prefix: const Icon(FLucideIcons.eyeOff, size: 12),
                        onPress: () async {
                          try {
                            final msg = await widget.onRedactPhoto!(item.uuid);
                            if (!context.mounted) return;
                            showFToast(
                              context: context,
                              icon: const Icon(FLucideIcons.check),
                              title: const Text('Saved redacted copy'),
                              description: Text(msg),
                            );
                          } catch (e) {
                            if (!context.mounted) return;
                            showFToast(
                              context: context,
                              variant: .destructive,
                              title: const Text('Redaction failed'),
                              description: Text(e.toString()),
                            );
                          }
                        },
                        child: const Text('Redact Copy'),
                      ),
                    if (widget.onAskPhoto != null)
                      FButton(
                        variant: .secondary,
                        size: .xs,
                        mainAxisSize: .min,
                        prefix: const Icon(FLucideIcons.sparkles, size: 12),
                        onPress: () => _openAskOneDialog(context, item),
                        child: const Text('Ask AI'),
                      ),
                    if (widget.onQuarantinePhoto != null)
                      FButton(
                        variant: .outline,
                        size: .xs,
                        mainAxisSize: .min,
                        onPress: () async {
                          await widget.onQuarantinePhoto!(item.uuid);
                          if (!context.mounted) return;
                          showFToast(
                            context: context,
                            icon: const Icon(FLucideIcons.shieldCheck),
                            title: Text('Moved ${item.filename} to 14-day Quarantine'),
                          );
                        },
                        child: const Text('Quarantine 14d'),
                      ),
                  ] else ...[
                    if (widget.onShrinkVideo != null)
                      FButton(
                        variant: .primary,
                        size: .xs,
                        mainAxisSize: .min,
                        prefix: const Icon(Icons.bolt, size: 13),
                        onPress: () => widget.onShrinkVideo!(item),
                        child: const Text('Shrink & Replace'),
                      ),
                    FButton(
                      variant: .outline,
                      size: .xs,
                      mainAxisSize: .min,
                      prefix: const Icon(FLucideIcons.hardDrive, size: 13),
                      onPress: _openVideoRescue,
                      child: const Text('Archive / Shrink'),
                    ),
                    if (widget.framePreviewUrlBuilder != null && widget.onGrabVideoFrame != null)
                      FButton(
                        variant: .outline,
                        size: .xs,
                        mainAxisSize: .min,
                        prefix: const Icon(FLucideIcons.camera, size: 13),
                        onPress: () => showFDialog<void>(
                          context: context,
                          builder: (ctx, _, _) => VideoFrameDialog(
                            item: item,
                            framePreviewUrlBuilder: widget.framePreviewUrlBuilder!,
                            onGrabFrame: (sec) => widget.onGrabVideoFrame!(item.uuid, sec),
                          ),
                        ),
                        child: const Text('Grab Frame'),
                      ),
                    FButton(
                      variant: _playingVideo ? .secondary : .outline,
                      size: .xs,
                      mainAxisSize: .min,
                      prefix: Icon(_playingVideo ? FLucideIcons.image : Icons.play_arrow, size: 14),
                      onPress: () => setState(() => _playingVideo = !_playingVideo),
                      child: Text(_playingVideo ? 'Show Storyboard' : 'Play Video (Space)'),
                    ),
                  ],
                  FButton(
                    variant: .ghost,
                    size: .xs,
                    mainAxisSize: .min,
                    prefix: const Icon(Icons.slideshow, size: 14),
                    onPress: () => showFDialog<void>(
                      context: context,
                      builder: (ctx, _, _) => SlideshowDialog(
                        items: widget.items,
                        initialIndex: _index,
                        title: 'Current View',
                        fullImageUrlBuilder: widget.fullImageUrlBuilder,
                        thumbnailUrlBuilder: widget.thumbnailUrlBuilder,
                      ),
                    ),
                    child: const Text('Slideshow'),
                  ),
                  FButton(
                    variant: .ghost,
                    size: .xs,
                    mainAxisSize: .min,
                    prefix: const Icon(FLucideIcons.copy, size: 12),
                    onPress: () async {
                      await Clipboard.setData(ClipboardData(text: item.filename));
                      if (!context.mounted) return;
                      showFToast(
                        context: context,
                        icon: const Icon(FLucideIcons.check),
                        title: Text('Copied ${item.filename}'),
                      );
                    },
                    child: const Text('Copy Name'),
                  ),
                ],
              ),
              SizedBox(
                height: mediaHeight,
                child: Row(
                  spacing: _showInfo ? 16 : 0,
                  crossAxisAlignment: .stretch,
                  children: [
                    Expanded(
                      flex: 3,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: const Color(0xFF09090B),
                            border: Border.all(color: colors.border),
                          ),
                          child: _buildMediaStage(context, item),
                        ),
                      ),
                    ),
                    if (_showInfo)
                    Expanded(
                      flex: 1,
                      child: SingleChildScrollView(
                        child: Column(
                          crossAxisAlignment: .start,
                          spacing: 10,
                          children: [
                            Text('Apple ML Scores', style: typography.body.sm.copyWith(fontWeight: .w600)),
                            _scoreRow(context, 'Overall', item.scores.overall),
                            _scoreRow(context, 'Failure', item.scores.failure),
                            _scoreRow(context, 'Noise', item.scores.noise),
                            _scoreRow(context, 'Low Light', item.scores.lowLight),
                            _scoreRow(context, 'Curation', item.scores.curation),
                            _scoreRow(context, 'Behavioral', item.scores.behavioral),
                            if (item.placeName != null ||
                                item.cameraModel != null ||
                                item.isLivePhoto ||
                                item.isNonCamera) ...[
                              const FDivider(),
                              Text('Capture & Location', style: typography.body.sm.copyWith(fontWeight: .w600)),
                              if (item.placeName != null)
                                Text('Place: ${item.placeName}', style: typography.body.xs),
                              if (item.latitude != null && item.longitude != null)
                                FTappable(
                                  onPress: () async {
                                    final url =
                                        'https://maps.apple.com/?ll=${item.latitude!.toStringAsFixed(6)},${item.longitude!.toStringAsFixed(6)}';
                                    await Clipboard.setData(ClipboardData(text: url));
                                    if (!context.mounted) return;
                                    showFToast(
                                      context: context,
                                      icon: const Icon(FLucideIcons.mapPin),
                                      title: const Text('Copied Apple Maps link'),
                                      description: Text(
                                        '${item.latitude!.toStringAsFixed(4)}, ${item.longitude!.toStringAsFixed(4)}',
                                      ),
                                    );
                                  },
                                  child: Text(
                                    'GPS: ${item.latitude!.toStringAsFixed(4)}, ${item.longitude!.toStringAsFixed(4)} (copy Maps link)',
                                    style: typography.body.xs.copyWith(color: colors.primary),
                                  ),
                                ),
                              if (item.cameraModel != null || item.cameraMake != null)
                                Text(
                                  'Camera: ${[item.cameraMake, item.cameraModel].whereType<String>().join(' ')}',
                                  style: typography.body.xs,
                                ),
                              if (item.isNonCamera)
                                Text(
                                  'No camera EXIF (downloaded/forwarded image)',
                                  style: typography.body.xs.copyWith(color: colors.destructive),
                                ),
                              if (item.isLivePhoto)
                                Text(
                                  'Live Photo (${formatBytes(item.liveVideoBytes)} paired MOV clip)',
                                  style: typography.body.xs,
                                ),
                            ],
                            if (item.aiReason != null ||
                                item.aiCaption != null ||
                                (item.ocrText != null && item.ocrText!.isNotEmpty)) ...[
                              const FDivider(),
                              Text('AI, Caption & OCR', style: typography.body.sm.copyWith(fontWeight: .w600)),
                              if (item.aiVerdict != null)
                                FBadge(variant: .secondary, child: Text('${item.aiVerdict} (${item.aiModel ?? ''})')),
                              if (item.aiCaption != null && item.aiCaption!.isNotEmpty)
                                Text(
                                  item.aiCaption!,
                                  style: typography.body.xs.copyWith(fontWeight: .w600),
                                ),
                              if (item.aiReason != null)
                                Text(item.aiReason!, style: typography.body.xs),
                              if (item.ocrText != null && item.ocrText!.isNotEmpty)
                                Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.all(8),
                                  decoration: BoxDecoration(
                                    color: colors.muted,
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    item.ocrText!,
                                    maxLines: 6,
                                    overflow: .ellipsis,
                                    style: typography.body.xs,
                                  ),
                                ),
                            ],
                            const FDivider(),
                            if (item.protectedReasons.isNotEmpty) ...[
                              Text('Guardrails', style: typography.body.sm.copyWith(fontWeight: .w600)),
                              for (final reason in item.protectedReasons)
                                Text('• $reason', style: typography.body.xs.copyWith(color: colors.primary)),
                            ],
                            if (item.cleanupReasons.isNotEmpty) ...[
                              Text('Cleanup Signals', style: typography.body.sm.copyWith(fontWeight: .w600)),
                              for (final reason in item.cleanupReasons)
                                Text('• $reason', style: typography.body.xs.copyWith(color: colors.destructive)),
                            ],
                            if (item.albums.isNotEmpty) ...[
                              Text('Albums', style: typography.body.sm.copyWith(fontWeight: .w600)),
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: [
                                  for (final alb in item.albums)
                                    widget.onFilterAlbum != null
                                        ? FButton(
                                            variant: .outline,
                                            size: .xs,
                                            mainAxisSize: .min,
                                            onPress: () {
                                              Navigator.of(context).pop();
                                              widget.onFilterAlbum!(alb);
                                            },
                                            child: Text(alb),
                                          )
                                        : FBadge(variant: .outline, child: Text(alb)),
                                ],
                              ),
                            ],
                            if (item.persons.isNotEmpty || widget.onTagPerson != null) ...[
                              Row(
                                mainAxisAlignment: .spaceBetween,
                                children: [
                                  Text('People', style: typography.body.sm.copyWith(fontWeight: .w600)),
                                  if (widget.onTagPerson != null)
                                    FButton(
                                      variant: .outline,
                                      size: .xs,
                                      mainAxisSize: .min,
                                      prefix: const Icon(FLucideIcons.userPlus, size: 12),
                                      onPress: () => _openTagPersonDialog(context, item),
                                      child: const Text('+ Name Person'),
                                    ),
                                ],
                              ),
                              if (item.persons.isNotEmpty)
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 6,
                                  children: [
                                    for (final person in item.persons)
                                      Row(
                                        mainAxisSize: .min,
                                        children: [
                                          widget.onFilterPerson != null && person != '_UNKNOWN_'
                                              ? FButton(
                                                  variant: .secondary,
                                                  size: .xs,
                                                  mainAxisSize: .min,
                                                  onPress: () {
                                                    Navigator.of(context).pop();
                                                    widget.onFilterPerson!(person);
                                                  },
                                                  child: Text(person),
                                                )
                                              : FBadge(
                                                  variant: person == '_UNKNOWN_' ? .outline : .secondary,
                                                  child: Text(person == '_UNKNOWN_' ? 'Unnamed Face' : person),
                                                ),
                                          if (widget.onUntagPerson != null && person != '_UNKNOWN_')
                                            FTappable(
                                              onPress: () async {
                                                try {
                                                  final updated = await widget.onUntagPerson!(item.uuid, person);
                                                  if (!mounted) return;
                                                  setState(() {
                                                    widget.items[_index] = widget.items[_index].copyWith(persons: updated);
                                                  });
                                                } catch (e) {
                                                  if (!mounted) return;
                                                  showFToast(
                                                    context: this.context,
                                                    variant: .destructive,
                                                    title: const Text('Could not remove tag'),
                                                    description: Text(e.toString()),
                                                  );
                                                }
                                              },
                                              child: Padding(
                                                padding: const EdgeInsets.only(left: 2, right: 2),
                                                child: Icon(FLucideIcons.x, size: 12, color: colors.mutedForeground),
                                              ),
                                            ),
                                        ],
                                      ),
                                  ],
                                ),
                            ],
                            const FDivider(),
                            Row(
                              mainAxisAlignment: .spaceBetween,
                              children: [
                                Expanded(
                                  child: Text(
                                    'UUID: ${item.uuid}',
                                    maxLines: 1,
                                    overflow: .ellipsis,
                                    style: typography.body.xs.copyWith(color: colors.mutedForeground),
                                  ),
                                ),
                                FButton.icon(
                                  variant: .ghost,
                                  size: .xs,
                                  semanticsLabel: 'Copy UUID',
                                  onPress: () async {
                                    await Clipboard.setData(ClipboardData(text: item.uuid));
                                    if (!context.mounted) return;
                                    showFToast(
                                      context: context,
                                      icon: const Icon(FLucideIcons.check),
                                      title: const Text('Copied photo UUID'),
                                    );
                                  },
                                  child: const Icon(FLucideIcons.copy, size: 12),
                                ),
                              ],
                            ),
                            if (widget.onSaveNote != null) ...[
                              const FDivider(),
                              Row(
                                mainAxisAlignment: .spaceBetween,
                                children: [
                                  Text('Memory Note', style: typography.body.sm.copyWith(fontWeight: .w600)),
                                  FButton(
                                    variant: .outline,
                                    size: .xs,
                                    mainAxisSize: .min,
                                    onPress: () => _openNoteDialog(context, item),
                                    child: Text(item.userNote.isEmpty ? 'Add Note' : 'Edit Note'),
                                  ),
                                ],
                              ),
                              if (item.userNote.isNotEmpty)
                                Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.all(8),
                                  decoration: BoxDecoration(
                                    color: colors.muted,
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(item.userNote, style: typography.body.xs),
                                ),
                            ],
                            if (item.visualTags.isNotEmpty || item.faceMetrics.isNotEmpty) ...[
                              Text('Visual & Expression Signals', style: typography.body.sm.copyWith(fontWeight: .w600)),
                              if (item.visualTags.isNotEmpty)
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 6,
                                  children: [
                                    for (final tag in item.visualTags)
                                      FBadge(variant: .destructive, child: Text(tag.replaceAll('_', ' '))),
                                  ],
                                ),
                              if (item.faceMetrics.isNotEmpty)
                                Text(
                                  item.faceMetrics.entries
                                      .map((e) => '${e.key}: ${e.value.toStringAsFixed(2)}')
                                      .join(' • '),
                                  style: typography.body.xs.copyWith(color: colors.mutedForeground),
                                ),
                            ],
                            if (item.labels.isNotEmpty) ...[
                              Text('Labels', style: typography.body.sm.copyWith(fontWeight: .w600)),
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: [
                                  for (final lbl in item.labels.take(8))
                                    FBadge(variant: .outline, child: Text(lbl)),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (hasFilmstrip) _buildFilmstrip(context, colors),
              Row(
                mainAxisAlignment: .spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      item.mediaType == 'photo'
                          ? 'Double-click/pinch=Zoom • I=Info • F=HD • S=Download • O=Photos • K=Keep • D=Trash • P=Protect • ←/→=Next'
                          : 'Space/V=Play • I=Info • S=Download • O=Photos • K=Keep • D=Trash • ←/→=Next',
                      style: typography.body.xs.copyWith(color: colors.mutedForeground),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Row(
                    mainAxisSize: .min,
                    spacing: 8,
                    children: [
                      FButton(
                        variant: item.triageStatus == 'protect' ? .secondary : .outline,
                        size: .sm,
                        mainAxisSize: .min,
                        prefix: const Icon(FLucideIcons.shieldCheck, size: 15),
                        onPress: () => _mark('protect'),
                        child: const Text('Protect (P)'),
                      ),
                      FButton(
                        variant: item.triageStatus == 'keep' ? .primary : .outline,
                        size: .sm,
                        mainAxisSize: .min,
                        prefix: const Icon(FLucideIcons.check, size: 15),
                        onPress: () => _mark('keep'),
                        child: const Text('Keep (K)'),
                      ),
                      FButton(
                        variant: item.triageStatus == 'trash' ? .secondary : .outline,
                        size: .sm,
                        mainAxisSize: .min,
                        prefix: const Icon(FLucideIcons.folderPlus, size: 15),
                        onPress: () => _mark('trash'),
                        child: const Text('Mark Trash (D)'),
                      ),
                      FButton(
                        variant: .destructive,
                        size: .sm,
                        mainAxisSize: .min,
                        prefix: const Icon(FLucideIcons.trash2, size: 15),
                        onPress: _deleteCurrent,
                        child: const Text('Delete Now'),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMediaStage(BuildContext context, PhotoItem item) {
    final posterUrl = item.mediaType == 'video'
        ? widget.storyboardUrlBuilder(item.uuid)
        : widget.fullImageUrlBuilder(item.uuid, download: _fetchOriginal);

    if (item.mediaType == 'video' && _playingVideo) {
      return VideoPlayerView(
        videoUrl: widget.videoProxyUrlBuilder != null
            ? widget.videoProxyUrlBuilder!(item.uuid)
            : widget.videoUrlBuilder(item.uuid),
        posterUrl: widget.thumbnailUrlBuilder(item.uuid),
      );
    }

    return LayoutBuilder(
      key: _stageKey,
      builder: (context, constraints) {
        _stageSize = constraints.biggest;
        return GestureDetector(
          onDoubleTapDown: (details) => _lastDoubleTapLocal = details.localPosition,
          onDoubleTap: () => _zoomScale > 1.2
              ? _resetZoom()
              : _setZoom(2.5, focalLocal: _lastDoubleTapLocal),
          child: InteractiveViewer(
            transformationController: _transformController,
            minScale: 1.0,
            maxScale: 8.0,
            panEnabled: true,
            scaleEnabled: true,
            child: SizedBox(
              width: constraints.maxWidth,
              height: constraints.maxHeight,
              child: Image.network(
                posterUrl,
                key: ValueKey(posterUrl),
                fit: .contain,
                loadingBuilder: (context, child, progress) {
                  if (progress == null) return child;
                  return Stack(
                    fit: .expand,
                    children: [
                      Image.network(widget.thumbnailUrlBuilder(item.uuid), fit: .contain),
                      const Center(
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2.5,
                        ),
                      ),
                    ],
                  );
                },
                errorBuilder: (_, _, _) => Image.network(
                  widget.thumbnailUrlBuilder(item.uuid),
                  fit: .contain,
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildFilmstrip(BuildContext context, dynamic colors) {
    const windowRadius = 10;
    final start = (_index - windowRadius).clamp(0, widget.items.length);
    final end = (_index + windowRadius + 1).clamp(0, widget.items.length);

    return SizedBox(
      height: 54,
      child: Center(
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            mainAxisSize: .min,
            spacing: 5,
            children: [
              for (int i = start; i < end; i++)
                FTappable(
                  onPress: () {
                    if (i == _index) return;
                    _resetZoom();
                    setState(() {
                      _index = i;
                      _playingVideo = false;
                      _fetchOriginal = false;
                    });
                    _preloadNext();
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 120),
                    width: i == _index ? 52 : 42,
                    height: i == _index ? 52 : 42,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: i == _index ? colors.primary : colors.border,
                        width: i == _index ? 2.5 : 1,
                      ),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Stack(
                      fit: .expand,
                      children: [
                        Image.network(
                          widget.thumbnailUrlBuilder(widget.items[i].uuid),
                          fit: .cover,
                          cacheWidth: 120,
                          errorBuilder: (_, _, _) => ColoredBox(
                            color: colors.muted,
                            child: Icon(
                              widget.items[i].mediaType == 'video'
                                  ? FLucideIcons.video
                                  : FLucideIcons.image,
                              size: 16,
                              color: colors.mutedForeground,
                            ),
                          ),
                        ),
                        if (widget.items[i].mediaType == 'video')
                          Positioned(
                            right: 2,
                            bottom: 2,
                            child: Container(
                              padding: const EdgeInsets.all(2),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.65),
                                borderRadius: BorderRadius.circular(3),
                              ),
                              child: const Icon(Icons.play_arrow, size: 10, color: Colors.white),
                            ),
                          ),
                        if (widget.items[i].triageStatus == 'trash')
                          const ColoredBox(color: Color(0x55EF4444)),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  void _openAskOneDialog(BuildContext context, PhotoItem item) {
    final qCtrl = TextEditingController();
    String? answer;
    bool asking = false;
    showFDialog<void>(
      context: context,
      builder: (ctx, _, _) => StatefulBuilder(
        builder: (ctx, setLocal) => FDialog(
          constraints: const BoxConstraints(minWidth: 360, maxWidth: 480),
          builder: (context, _) => Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: .min,
              crossAxisAlignment: .stretch,
              spacing: 12,
              children: [
                Text('Ask About ${item.filename}', style: context.theme.typography.display.sm.copyWith(fontWeight: .w700)),
                FTextField(
                  control: .managed(controller: qCtrl),
                  hint: 'e.g. Who is here? Any text? Quality? Where?',
                ),
                if (answer != null)
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: context.theme.colors.muted,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(answer!, style: context.theme.typography.body.xs),
                  ),
                Row(
                  mainAxisAlignment: .end,
                  spacing: 8,
                  children: [
                    FButton(variant: .outline, size: .sm, mainAxisSize: .min, onPress: () => Navigator.of(ctx).pop(), child: const Text('Close')),
                    FButton(
                      variant: .primary,
                      size: .sm,
                      mainAxisSize: .min,
                      onPress: asking
                          ? null
                          : () async {
                              final q = qCtrl.text.trim();
                              if (q.length < 2) return;
                              setLocal(() => asking = true);
                              try {
                                final ans = await widget.onAskPhoto!(item.uuid, q);
                                setLocal(() {
                                  answer = ans;
                                  asking = false;
                                });
                              } catch (e) {
                                setLocal(() {
                                  answer = 'Error: $e';
                                  asking = false;
                                });
                              }
                            },
                      child: Text(asking ? 'Thinking...' : 'Ask'),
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

  Future<void> _openNoteDialog(BuildContext context, PhotoItem item) async {
    final ctrl = TextEditingController(text: item.userNote);
    showFDialog<void>(
      context: context,
      builder: (ctx, _, _) => FDialog(
        constraints: const BoxConstraints(minWidth: 340, maxWidth: 460),
        builder: (context, _) => Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: .min,
            crossAxisAlignment: .stretch,
            spacing: 12,
            children: [
              Text('Personal Memory Note', style: context.theme.typography.display.sm.copyWith(fontWeight: .w700)),
              Text(
                'Stored locally and searchable from the main search bar. Never modifies Apple Photos.',
                style: context.theme.typography.body.xs.copyWith(color: context.theme.colors.mutedForeground),
              ),
              FTextField(
                control: .managed(controller: ctrl),
                hint: 'e.g. Anjali birthday dinner, Goa villa wifi...',
                maxLines: 3,
              ),
              Row(
                mainAxisAlignment: .end,
                spacing: 8,
                children: [
                  FButton(
                    variant: .outline,
                    size: .sm,
                    mainAxisSize: .min,
                    onPress: () => Navigator.of(ctx).pop(),
                    child: const Text('Cancel'),
                  ),
                  FButton(
                    variant: .primary,
                    size: .sm,
                    mainAxisSize: .min,
                    onPress: () async {
                      final note = ctrl.text.trim();
                      Navigator.of(ctx).pop();
                      try {
                        final saved = await widget.onSaveNote!(item.uuid, note);
                        if (!mounted) return;
                        setState(() {
                          widget.items[_index] = widget.items[_index].copyWith(userNote: saved);
                        });
                        showFToast(
                          context: this.context,
                          icon: const Icon(FLucideIcons.check),
                          title: Text(saved.isEmpty ? 'Note cleared' : 'Memory note saved'),
                        );
                      } catch (e) {
                        if (!mounted) return;
                        showFToast(
                          context: this.context,
                          variant: .destructive,
                          title: const Text('Could not save note'),
                          description: Text(e.toString()),
                        );
                      }
                    },
                    child: const Text('Save Note'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _openTagPersonDialog(BuildContext context, PhotoItem item) {
    final ctrl = TextEditingController();
    var replaceUnknown = true;
    showFDialog<void>(
      context: context,
      builder: (ctx, _, _) => StatefulBuilder(
        builder: (ctx, setModalState) => FDialog(
          constraints: const BoxConstraints(minWidth: 360, maxWidth: 480),
          builder: (dCtx, _) => Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: .min,
              crossAxisAlignment: .stretch,
              spacing: 12,
              children: [
                Text(
                  'Name / Tag Person',
                  style: dCtx.theme.typography.display.sm.copyWith(fontWeight: .w700),
                ),
                Text(
                  'Saved locally & persists across re-scans (Photos.sqlite stays strictly read-only).',
                  style: dCtx.theme.typography.body.xs.copyWith(color: dCtx.theme.colors.mutedForeground),
                ),
                FTextField(
                  control: .managed(controller: ctrl),
                  hint: 'e.g. Anjali, Mom, Kartik',
                ),
                if (widget.knownPeople.isNotEmpty)
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final p in widget.knownPeople.take(10))
                        FButton(
                          variant: .outline,
                          size: .xs,
                          mainAxisSize: .min,
                          onPress: () => setModalState(() => ctrl.text = p),
                          child: Text(p),
                        ),
                    ],
                  ),
                if (item.persons.contains('_UNKNOWN_'))
                  FCheckbox(
                    label: const Text('Replace "Unnamed Face" (_UNKNOWN_) tag'),
                    value: replaceUnknown,
                    onChange: (val) => setModalState(() => replaceUnknown = val),
                  ),
                Row(
                  mainAxisAlignment: .end,
                  spacing: 8,
                  children: [
                    FButton(
                      variant: .outline,
                      size: .sm,
                      mainAxisSize: .min,
                      onPress: () => Navigator.of(ctx).pop(),
                      child: const Text('Cancel'),
                    ),
                    FButton(
                      variant: .primary,
                      size: .sm,
                      mainAxisSize: .min,
                      onPress: () async {
                        final name = ctrl.text.trim();
                        if (name.isEmpty || name == '_UNKNOWN_') return;
                        Navigator.of(ctx).pop();
                        try {
                          final updated = await widget.onTagPerson!(item.uuid, name, replaceUnknown);
                          if (!mounted) return;
                          setState(() {
                            widget.items[_index] = widget.items[_index].copyWith(persons: updated);
                          });
                          showFToast(
                            context: this.context,
                            icon: const Icon(FLucideIcons.check),
                            title: Text('Named "$name" on ${item.filename}'),
                          );
                        } catch (e) {
                          if (!mounted) return;
                          showFToast(
                            context: this.context,
                            variant: .destructive,
                            title: const Text('Could not name person'),
                            description: Text(e.toString()),
                          );
                        }
                      },
                      child: const Text('Save Name'),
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

  Future<void> _runAdjust(BuildContext context, String uuid, String action) async {
    try {
      final res = await widget.onAdjustPhoto!(uuid, action);
      if (!context.mounted) return;
      showFToast(
        context: context,
        icon: const Icon(FLucideIcons.check),
        title: const Text('Saved adjusted copy'),
        description: Text(res.message),
      );
    } catch (e) {
      if (!context.mounted) return;
      showFToast(
        context: context,
        variant: .destructive,
        icon: const Icon(FLucideIcons.circleAlert),
        title: const Text('Adjustment failed'),
        description: Text(e.toString()),
      );
    }
  }

  Widget _scoreRow(BuildContext context, String label, double? value) {
    final colors = context.theme.colors;
    final typography = context.theme.typography;
    return Row(
      mainAxisAlignment: .spaceBetween,
      children: [
        Text(label, style: typography.body.xs.copyWith(color: colors.mutedForeground)),
        Text(
          value != null ? value.toStringAsFixed(3) : 'n/a',
          style: typography.body.xs.copyWith(fontWeight: .w600),
        ),
      ],
    );
  }
}
