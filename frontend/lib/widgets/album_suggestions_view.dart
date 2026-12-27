import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../models/photo_models.dart';

class AlbumSuggestionsView extends StatefulWidget {
  final AlbumSuggestionsOutcome? outcome;
  final bool loading;
  final bool isDemo;
  final String Function(String uuid) thumbnailUrlBuilder;
  final Future<void> Function({
    required String suggestionId,
    required String albumName,
    required List<String> uuids,
  }) onCreateAlbum;
  final Future<void> Function(String suggestionId) onDismiss;
  final VoidCallback onResetDismissed;
  final VoidCallback onRefresh;

  const AlbumSuggestionsView({
    required this.outcome,
    required this.loading,
    required this.isDemo,
    required this.thumbnailUrlBuilder,
    required this.onCreateAlbum,
    required this.onDismiss,
    required this.onResetDismissed,
    required this.onRefresh,
    super.key,
  });

  @override
  State<AlbumSuggestionsView> createState() => _AlbumSuggestionsViewState();
}

class _AlbumSuggestionsViewState extends State<AlbumSuggestionsView> {
  String _category = 'all';

  String _categoryLabel(String cat) => switch (cat) {
    'trip' => 'Trip / Place',
    'event' => 'Event Day',
    'people' => 'People',
    'situation' => 'Situation',
    'favorites' => 'Favorites',
    'docs' => 'Docs & Shots',
    _ => 'Suggested',
  };

  void _openConfirmDialog(SuggestedAlbum sug) {
    showFDialog<void>(
      context: context,
      builder: (ctx, _, _) => _ConfirmCreateAlbumDialog(
        suggestion: sug,
        isDemo: widget.isDemo,
        thumbnailUrlBuilder: widget.thumbnailUrlBuilder,
        onConfirm: (name, uuids) async {
          await widget.onCreateAlbum(
            suggestionId: sug.suggestionId,
            albumName: name,
            uuids: uuids,
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.theme.colors;
    final typography = context.theme.typography;
    final all = widget.outcome?.suggestions ?? const [];
    final dismissedCount = widget.outcome?.dismissedCount ?? 0;

    final filtered = _category == 'all'
        ? all
        : _category == 'trips_events'
            ? all.where((s) => s.category == 'trip' || s.category == 'event').toList()
            : _category == 'fav_docs'
                ? all.where((s) => s.category == 'favorites' || s.category == 'docs').toList()
                : all.where((s) => s.category == _category).toList();

    return Column(
      crossAxisAlignment: .stretch,
      spacing: 12,
      children: [
        FCard(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: .start,
              spacing: 10,
              children: [
                Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  alignment: .spaceBetween,
                  crossAxisAlignment: .center,
                  children: [
                    Column(
                      crossAxisAlignment: .start,
                      spacing: 2,
                      children: [
                        Text(
                          'Smart Album Suggestions (${all.length})',
                          style: typography.body.md.copyWith(fontWeight: .w700),
                        ),
                        Text(
                          'Nothing is created automatically — review ${widget.outcome?.totalUnAlbumed ?? 0} un-albumed item(s) '
                          'grouped by trip, event day, people, or situation, rename if you like, and say "Yes, Create".',
                          style: typography.body.xs.copyWith(color: colors.mutedForeground),
                        ),
                      ],
                    ),
                    Wrap(
                      spacing: 8,
                      children: [
                        if (dismissedCount > 0)
                          FButton(
                            variant: .outline,
                            size: .xs,
                            mainAxisSize: .min,
                            onPress: widget.onResetDismissed,
                            child: Text('Restore Dismissed ($dismissedCount)'),
                          ),
                        FButton(
                          variant: .outline,
                          size: .xs,
                          mainAxisSize: .min,
                          prefix: const Icon(FLucideIcons.refreshCw, size: 12),
                          onPress: widget.loading ? null : widget.onRefresh,
                          child: const Text('Refresh'),
                        ),
                      ],
                    ),
                  ],
                ),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final (key, label) in const [
                      ('all', 'All Suggestions'),
                      ('trips_events', 'Trips & Events'),
                      ('people', 'People'),
                      ('situation', 'Situations'),
                      ('fav_docs', 'Favorites & Docs'),
                    ])
                      FButton(
                        variant: _category == key ? .primary : .outline,
                        size: .xs,
                        mainAxisSize: .min,
                        onPress: () => setState(() => _category = key),
                        child: Text(label),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
        Expanded(
          child: widget.loading && all.isEmpty
              ? const Center(child: FCircularProgress())
              : filtered.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisSize: .min,
                        spacing: 8,
                        children: [
                          Icon(FLucideIcons.folderPlus, size: 36, color: colors.mutedForeground),
                          Text(
                            all.isEmpty
                                ? 'No album suggestions left right now.'
                                : 'No suggestions in this category.',
                            style: typography.body.sm.copyWith(color: colors.mutedForeground),
                          ),
                        ],
                      ),
                    )
                  : LayoutBuilder(
                      builder: (context, constraints) {
                        final cols = (constraints.maxWidth / 310).floor().clamp(1, 4);
                        return GridView.builder(
                          itemCount: filtered.length,
                          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: cols,
                            crossAxisSpacing: 12,
                            mainAxisSpacing: 12,
                            childAspectRatio: 1.05,
                          ),
                          itemBuilder: (context, idx) {
                            final sug = filtered[idx];
                            final previews = sug.sampleUuids.isNotEmpty
                                ? sug.sampleUuids.take(4).toList()
                                : sug.uuids.take(4).toList();
                            return FCard(
                              clipBehavior: .antiAlias,
                              child: Column(
                                crossAxisAlignment: .stretch,
                                children: [
                                  Expanded(
                                    child: FTappable(
                                      onPress: () => _openConfirmDialog(sug),
                                      child: _buildMosaic(colors, previews),
                                    ),
                                  ),
                                  Padding(
                                    padding: const EdgeInsets.all(12),
                                    child: Column(
                                      crossAxisAlignment: .start,
                                      spacing: 5,
                                      children: [
                                        Row(
                                          children: [
                                            FBadge(
                                              variant: sug.category == 'trip' || sug.category == 'event'
                                                  ? .primary
                                                  : .secondary,
                                              child: Text(_categoryLabel(sug.category)),
                                            ),
                                            const SizedBox(width: 6),
                                            Expanded(
                                              child: Text(
                                                '${sug.count} item(s) • ${formatBytes(sug.totalBytes)}',
                                                maxLines: 1,
                                                overflow: .ellipsis,
                                                style: typography.body.xs.copyWith(
                                                  color: colors.mutedForeground,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                        Text(
                                          sug.title,
                                          maxLines: 1,
                                          overflow: .ellipsis,
                                          style: typography.body.sm.copyWith(fontWeight: .w700),
                                        ),
                                        Text(
                                          sug.dateRange.isNotEmpty
                                              ? '${sug.reason} • ${sug.dateRange}'
                                              : sug.reason,
                                          maxLines: 2,
                                          overflow: .ellipsis,
                                          style: typography.body.xs.copyWith(
                                            color: colors.mutedForeground,
                                            fontSize: 11,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Row(
                                          spacing: 6,
                                          children: [
                                            Expanded(
                                              child: FButton(
                                                variant: .primary,
                                                size: .xs,
                                                prefix: const Icon(FLucideIcons.folderPlus, size: 13),
                                                onPress: () => _openConfirmDialog(sug),
                                                child: const Text('Review & Create'),
                                              ),
                                            ),
                                            FButton(
                                              variant: .outline,
                                              size: .xs,
                                              mainAxisSize: .min,
                                              onPress: () => widget.onDismiss(sug.suggestionId),
                                              child: const Text('Not Now'),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        );
                      },
                    ),
        ),
      ],
    );
  }

  Widget _buildMosaic(dynamic colors, List<String> uuids) {
    if (uuids.isEmpty) {
      return ColoredBox(
        color: colors.muted,
        child: Center(
          child: Icon(FLucideIcons.image, size: 30, color: colors.mutedForeground),
        ),
      );
    }
    if (uuids.length == 1) {
      return _tile(colors, uuids.first);
    }
    final grid = uuids.take(4).toList();
    return Column(
      children: [
        Expanded(
          child: Row(
            children: [
              Expanded(child: _tile(colors, grid[0])),
              const SizedBox(width: 2),
              Expanded(child: _tile(colors, grid[1])),
            ],
          ),
        ),
        if (grid.length > 2) ...[
          const SizedBox(height: 2),
          Expanded(
            child: Row(
              children: [
                Expanded(child: _tile(colors, grid[2])),
                if (grid.length > 3) ...[
                  const SizedBox(width: 2),
                  Expanded(child: _tile(colors, grid[3])),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _tile(dynamic colors, String uuid) {
    final url = widget.thumbnailUrlBuilder(uuid);
    if (url.isEmpty) {
      return ColoredBox(
        color: colors.muted,
        child: Icon(FLucideIcons.image, size: 18, color: colors.mutedForeground),
      );
    }
    return Image.network(
      url,
      fit: .cover,
      cacheWidth: 260,
      errorBuilder: (_, _, _) => ColoredBox(
        color: colors.muted,
        child: Icon(FLucideIcons.image, size: 18, color: colors.mutedForeground),
      ),
    );
  }
}

class _ConfirmCreateAlbumDialog extends StatefulWidget {
  final SuggestedAlbum suggestion;
  final bool isDemo;
  final String Function(String uuid) thumbnailUrlBuilder;
  final Future<void> Function(String albumName, List<String> uuids) onConfirm;

  const _ConfirmCreateAlbumDialog({
    required this.suggestion,
    required this.isDemo,
    required this.thumbnailUrlBuilder,
    required this.onConfirm,
  });

  @override
  State<_ConfirmCreateAlbumDialog> createState() => _ConfirmCreateAlbumDialogState();
}

class _ConfirmCreateAlbumDialogState extends State<_ConfirmCreateAlbumDialog> {
  late final TextEditingController _nameCtrl =
      TextEditingController(text: widget.suggestion.title);
  late final Set<String> _included = Set<String>.from(widget.suggestion.uuids);
  bool _creating = false;

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty || _included.isEmpty || _creating) return;
    setState(() => _creating = true);
    try {
      await widget.onConfirm(name, _included.toList());
      if (mounted) Navigator.of(context).pop();
    } finally {
      if (mounted) setState(() => _creating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.theme.colors;
    final typography = context.theme.typography;
    final allUuids = widget.suggestion.uuids;

    return FDialog(
      constraints: const BoxConstraints(minWidth: 500, maxWidth: 820),
      builder: (context, _) => SingleChildScrollView(
        child: Padding(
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
                          'Create Album in Apple Photos?',
                          style: typography.display.sm.copyWith(fontWeight: .w700),
                        ),
                        Text(
                          widget.isDemo
                              ? 'Demo Mode: simulates creating the album without modifying your real library.'
                              : 'You are in control: rename it or uncheck any photo before clicking "Yes, Create".',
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
              FTextField(
                control: .managed(controller: _nameCtrl),
                label: const Text('Album Name'),
                hint: 'Give this album a memorable name...',
              ),
              Row(
                mainAxisAlignment: .spaceBetween,
                children: [
                  Text(
                    'Selected: ${_included.length} of ${allUuids.length} photo(s)',
                    style: typography.body.xs.copyWith(fontWeight: .w600),
                  ),
                  Row(
                    spacing: 6,
                    children: [
                      FButton(
                        variant: .outline,
                        size: .xs,
                        mainAxisSize: .min,
                        onPress: () => setState(() => _included.addAll(allUuids)),
                        child: const Text('Select All'),
                      ),
                      FButton(
                        variant: .outline,
                        size: .xs,
                        mainAxisSize: .min,
                        onPress: () => setState(_included.clear),
                        child: const Text('None'),
                      ),
                    ],
                  ),
                ],
              ),
              SizedBox(
                height: 240,
                child: GridView.builder(
                  itemCount: allUuids.length,
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 6,
                    crossAxisSpacing: 6,
                    mainAxisSpacing: 6,
                  ),
                  itemBuilder: (context, idx) {
                    final uuid = allUuids[idx];
                    final checked = _included.contains(uuid);
                    final url = widget.thumbnailUrlBuilder(uuid);
                    return FTappable(
                      onPress: () => setState(() {
                        if (checked) {
                          _included.remove(uuid);
                        } else {
                          _included.add(uuid);
                        }
                      }),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                              color: checked ? colors.primary : colors.border,
                              width: checked ? 2.5 : 1,
                            ),
                            color: colors.muted,
                          ),
                          child: Stack(
                            fit: .expand,
                            children: [
                              Opacity(
                                opacity: checked ? 1.0 : 0.35,
                                child: url.isEmpty
                                    ? Icon(FLucideIcons.image, size: 18, color: colors.mutedForeground)
                                    : Image.network(
                                        url,
                                        fit: .cover,
                                        cacheWidth: 180,
                                        errorBuilder: (_, _, _) => Icon(
                                          FLucideIcons.image,
                                          size: 18,
                                          color: colors.mutedForeground,
                                        ),
                                      ),
                              ),
                              Positioned(
                                top: 4,
                                right: 4,
                                child: Container(
                                  width: 18,
                                  height: 18,
                                  decoration: BoxDecoration(
                                    color: checked ? colors.primary : Colors.black54,
                                    shape: BoxShape.circle,
                                  ),
                                  child: Icon(
                                    checked ? FLucideIcons.check : FLucideIcons.x,
                                    size: 11,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                            ],
                          ),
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
                    child: const Text('Cancel'),
                  ),
                  FButton(
                    variant: .primary,
                    size: .sm,
                    mainAxisSize: .min,
                    prefix: const Icon(FLucideIcons.check, size: 14),
                    onPress: _creating || _included.isEmpty ? null : _submit,
                    child: Text(_creating ? 'Creating...' : 'Yes, Create Album (${_included.length})'),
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
