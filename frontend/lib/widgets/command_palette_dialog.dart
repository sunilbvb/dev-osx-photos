import 'dart:async';

import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../models/photo_models.dart';

class CommandAction {
  final String label;
  final String subtitle;
  final IconData icon;
  final String keywords;
  final Color? swatch;
  final VoidCallback onRun;

  const CommandAction({
    required this.label,
    required this.subtitle,
    required this.icon,
    this.keywords = '',
    this.swatch,
    required this.onRun,
  });
}

class CommandPaletteDialog extends StatefulWidget {
  final List<CommandAction> actions;
  final ValueChanged<String>? onSearchQuery;
  final Future<NaturalSearchOutcome> Function(String query)? searchLoader;
  final String Function(String uuid)? thumbnailUrlBuilder;
  final void Function(List<PhotoItem> items, int index)? onOpenPhoto;

  const CommandPaletteDialog({
    required this.actions,
    this.onSearchQuery,
    this.searchLoader,
    this.thumbnailUrlBuilder,
    this.onOpenPhoto,
    super.key,
  });

  @override
  State<CommandPaletteDialog> createState() => _CommandPaletteDialogState();
}

class _CommandPaletteDialogState extends State<CommandPaletteDialog> {
  final TextEditingController _queryController = TextEditingController();
  Timer? _debounce;
  String _query = '';
  bool _searching = false;
  int _searchReqId = 0;
  NaturalSearchOutcome? _liveResults;

  @override
  void dispose() {
    _debounce?.cancel();
    _queryController.dispose();
    super.dispose();
  }

  void _onQueryChanged(String value) {
    setState(() => _query = value);
    _debounce?.cancel();
    final trimmed = value.trim();
    if (widget.searchLoader == null || trimmed.length < 2) {
      setState(() {
        _searching = false;
        _liveResults = null;
      });
      return;
    }
    final reqId = ++_searchReqId;
    setState(() => _searching = true);
    _debounce = Timer(const Duration(milliseconds: 220), () async {
      try {
        final res = await widget.searchLoader!(trimmed);
        if (!mounted || reqId != _searchReqId) return;
        setState(() {
          _liveResults = res;
          _searching = false;
        });
      } catch (_) {
        if (!mounted || reqId != _searchReqId) return;
        setState(() => _searching = false);
      }
    });
  }

  List<CommandAction> _filterActions(String trimmed) {
    if (trimmed.isEmpty) return widget.actions;
    final tokens = trimmed
        .toLowerCase()
        .split(RegExp(r'\s+'))
        .where((t) => t.isNotEmpty)
        .toList();
    return widget.actions.where((a) {
      final hay = '${a.label} ${a.subtitle} ${a.keywords}'.toLowerCase();
      return tokens.every(hay.contains);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.theme.colors;
    final typography = context.theme.typography;
    final trimmed = _query.trim();
    final filtered = _filterActions(trimmed);

    final searchAction = (trimmed.isNotEmpty && widget.onSearchQuery != null)
        ? CommandAction(
            label: 'Search Library: "$trimmed"',
            subtitle: _liveResults != null && _liveResults!.query == trimmed
                ? '${_liveResults!.total} matching item(s) • ${_liveResults!.interpretedFilters.take(3).join(", ")}'
                : 'Smart Search: people, outfit colors, blinks, dates, places, OCR & notes',
            icon: FLucideIcons.sparkles,
            onRun: () => widget.onSearchQuery!(trimmed),
          )
        : null;

    final displayActions = <CommandAction>[
      ...filtered,
      ?searchAction,
    ];

    final liveItems = _liveResults?.items ?? const <PhotoItem>[];
    final showLivePreview = trimmed.length >= 2 &&
        widget.searchLoader != null &&
        (_searching || liveItems.isNotEmpty);

    return FDialog(
      constraints: const BoxConstraints(minWidth: 440, maxWidth: 620),
      builder: (context, _) => Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: .min,
          crossAxisAlignment: .stretch,
          spacing: 10,
          children: [
            FTextField(
              size: .sm,
              autofocus: true,
              control: .managed(
                controller: _queryController,
                onChange: (v) => _onQueryChanged(v.text),
              ),
              hint: 'Search anything: orange t shirt, Anjali, one eye closed, Goa, albums, actions...',
              onSubmit: (_) {
                if (filtered.isNotEmpty) {
                  Navigator.of(context).pop();
                  filtered.first.onRun();
                } else if (searchAction != null) {
                  Navigator.of(context).pop();
                  searchAction.onRun();
                }
              },
              prefixBuilder: (ctx, style, variants) => FTextField.prefixIconBuilder(
                ctx,
                style,
                variants,
                const Icon(FLucideIcons.search),
              ),
              clearable: (v) => v.text.isNotEmpty,
            ),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 420),
              child: ListView(
                shrinkWrap: true,
                children: [
                  if (showLivePreview) ...[
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6, left: 2),
                      child: Row(
                        mainAxisAlignment: .spaceBetween,
                        children: [
                          Text(
                            _searching
                                ? 'Searching photos & videos...'
                                : 'Matching Photos & Videos (${_liveResults?.total ?? 0})',
                            style: typography.body.xs.copyWith(
                              fontWeight: .w700,
                              color: colors.mutedForeground,
                            ),
                          ),
                          if (!_searching &&
                              (_liveResults?.total ?? 0) > 0 &&
                              widget.onSearchQuery != null)
                            FTappable(
                              onPress: () {
                                Navigator.of(context).pop();
                                widget.onSearchQuery!(trimmed);
                              },
                              child: Text(
                                'Show all →',
                                style: typography.body.xs.copyWith(
                                  color: colors.primary,
                                  fontWeight: .w600,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (_searching)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 8),
                        child: Center(child: FCircularProgress()),
                      )
                    else
                      for (var i = 0; i < liveItems.length && i < 5; i++)
                        _buildPhotoMatchRow(context, liveItems, i),
                    if (displayActions.isNotEmpty) const Padding(
                      padding: EdgeInsets.symmetric(vertical: 6),
                      child: FDivider(),
                    ),
                  ],
                  if (displayActions.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 20),
                      child: Center(
                        child: Text(
                          'No matching commands.',
                          style: typography.body.sm.copyWith(color: colors.mutedForeground),
                        ),
                      ),
                    )
                  else
                    for (final action in displayActions)
                      FTappable(
                        onPress: () {
                          Navigator.of(context).pop();
                          action.onRun();
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                          margin: const EdgeInsets.only(bottom: 4),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(8),
                            color: colors.background,
                          ),
                          child: Row(
                            spacing: 10,
                            children: [
                              if (action.swatch != null)
                                Container(
                                  width: 14,
                                  height: 14,
                                  decoration: BoxDecoration(
                                    color: action.swatch,
                                    shape: BoxShape.circle,
                                    border: Border.all(color: Colors.white30),
                                  ),
                                )
                              else
                                Icon(action.icon, size: 16, color: colors.mutedForeground),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: .start,
                                  children: [
                                    Text(
                                      action.label,
                                      style: typography.body.sm.copyWith(fontWeight: .w600),
                                    ),
                                    Text(
                                      action.subtitle,
                                      maxLines: 1,
                                      overflow: .ellipsis,
                                      style: typography.body.xs.copyWith(
                                        color: colors.mutedForeground,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                ],
              ),
            ),
            Text(
              'Tip: Cmd+K or Cmd+Shift+K • Type any color (orange shirt), person, blink, date, place, or album',
              style: typography.body.xs.copyWith(color: colors.mutedForeground),
              maxLines: 1,
              overflow: .ellipsis,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPhotoMatchRow(
    BuildContext context,
    List<PhotoItem> items,
    int index,
  ) {
    final colors = context.theme.colors;
    final typography = context.theme.typography;
    final item = items[index];
    final thumbUrl = widget.thumbnailUrlBuilder?.call(item.uuid);
    final meta = <String>[
      if (item.dateIso.length >= 10) item.dateIso.substring(0, 10),
      if (item.persons.where((p) => p != '_UNKNOWN_').isNotEmpty)
        item.persons.where((p) => p != '_UNKNOWN_').take(2).join(', '),
      if (item.placeName != null && item.placeName!.isNotEmpty) item.placeName!,
      if (item.visualTags.isNotEmpty)
        item.visualTags.take(2).map((t) => t.replaceAll('_', ' ')).join(', '),
    ].join(' • ');

    return FTappable(
      onPress: () {
        Navigator.of(context).pop();
        if (widget.onOpenPhoto != null) {
          widget.onOpenPhoto!(items, index);
        } else {
          widget.onSearchQuery?.call(item.filename);
        }
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        margin: const EdgeInsets.only(bottom: 4),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(8),
          color: colors.muted.withValues(alpha: 0.45),
        ),
        child: Row(
          spacing: 10,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(5),
              child: SizedBox(
                width: 40,
                height: 40,
                child: thumbUrl != null
                    ? Image.network(
                        thumbUrl,
                        fit: .cover,
                        errorBuilder: (_, _, _) => ColoredBox(
                          color: colors.muted,
                          child: const Icon(FLucideIcons.image, size: 16),
                        ),
                      )
                    : ColoredBox(
                        color: colors.muted,
                        child: const Icon(FLucideIcons.image, size: 16),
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
                    style: typography.body.xs.copyWith(fontWeight: .w600),
                  ),
                  Text(
                    meta.isNotEmpty ? meta : formatBytes(item.sizeBytes),
                    maxLines: 1,
                    overflow: .ellipsis,
                    style: typography.body.xs.copyWith(color: colors.mutedForeground),
                  ),
                ],
              ),
            ),
            FBadge(
              variant: .outline,
              child: Text(item.mediaType == 'video' ? 'Video' : 'Open'),
            ),
          ],
        ),
      ),
    );
  }
}
