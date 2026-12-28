import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../models/photo_models.dart';

class BestMomentsView extends StatefulWidget {
  final List<PersonSummary> persons;
  final List<String> albums;
  final List<String> years;
  final BestPhotosOutcome? outcome;
  final ThenNowPair? thenNowPair;
  final String selectedPerson;
  final bool includeVideos;
  final bool loading;
  final String Function(String uuid) thumbnailUrlBuilder;
  final void Function(String person, {bool? includeVideos}) onSearchPerson;
  final void Function(List<PhotoItem> items, int index) onInspectItem;
  final ValueChanged<String> onOpenInPhotos;
  final ValueChanged<PhotoItem>? onDownloadItem;
  final Future<void> Function(String uuid, String status) onSetTriage;
  final VoidCallback? onExportEventPack;
  final ValueChanged<PhotoItem>? onOpenStatusCrop;

  const BestMomentsView({
    required this.persons,
    this.albums = const [],
    this.years = const [],
    required this.outcome,
    this.thenNowPair,
    required this.selectedPerson,
    this.includeVideos = false,
    required this.loading,
    required this.thumbnailUrlBuilder,
    required this.onSearchPerson,
    required this.onInspectItem,
    required this.onOpenInPhotos,
    this.onDownloadItem,
    required this.onSetTriage,
    this.onExportEventPack,
    this.onOpenStatusCrop,
    super.key,
  });

  @override
  State<BestMomentsView> createState() => _BestMomentsViewState();
}

class _BestMomentsViewState extends State<BestMomentsView> {
  late final TextEditingController _personController =
      TextEditingController(text: widget.selectedPerson);
  String _pillFilter = '';
  int _spotlightIndex = 0;

  @override
  void initState() {
    super.initState();
    _pillFilter = widget.selectedPerson.trim().toLowerCase();
  }

  @override
  void didUpdateWidget(covariant BestMomentsView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.outcome != widget.outcome) {
      _spotlightIndex = 0;
    }
    if (oldWidget.selectedPerson != widget.selectedPerson &&
        _personController.text != widget.selectedPerson) {
      _personController.text = widget.selectedPerson;
      _pillFilter = widget.selectedPerson.trim().toLowerCase();
    }
  }

  String _formatPersonsLabel(List<String> persons) {
    if (persons.isEmpty) return '';
    final named = persons.where((p) => p != '_UNKNOWN_').toList();
    final unnamedCount = persons.length - named.length;
    if (named.isNotEmpty && unnamedCount > 0) {
      return '${named.join(', ')} + $unnamedCount unnamed';
    }
    if (named.isNotEmpty) return named.join(', ');
    return unnamedCount == 1 ? '1 unnamed face' : '$unnamedCount unnamed faces';
  }

  @override
  void dispose() {
    _personController.dispose();
    super.dispose();
  }

  Color _scoreTint(int score) {
    if (score >= 82) return const Color(0xFF10B981); // emerald
    if (score >= 65) return const Color(0xFF3B82F6); // blue
    return const Color(0xFF94A3B8); // slate
  }

  String _scoreLabel(int score) {
    if (score >= 85) return 'Status Ready';
    if (score >= 70) return 'Great Shot';
    if (score >= 55) return 'Good Pick';
    return 'Fair';
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.theme.colors;
    final typography = context.theme.typography;
    final picks = widget.outcome?.picks ?? const [];
    final pickItems = picks.map((p) => p.item).toList();
    final namedPersons = widget.persons.where((p) => p.name != '_UNKNOWN_').toList();
    final filteredPersons = _pillFilter.isEmpty
        ? namedPersons
        : namedPersons.where((p) => p.name.toLowerCase().contains(_pillFilter)).toList();
    final safeSpotIdx = picks.isEmpty ? 0 : _spotlightIndex.clamp(0, picks.length - 1);

    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: _buildSearchHero(context, filteredPersons),
          ),
        ),
        if (widget.loading)
          const SliverFillRemaining(
            hasScrollBody: false,
            child: Center(child: FCircularProgress()),
          )
        else if (picks.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: _buildEmptyState(context),
          )
        else ...[
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Column(
                crossAxisAlignment: .stretch,
                spacing: 12,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    alignment: .spaceBetween,
                    crossAxisAlignment: .center,
                    children: [
                      Text(
                        'Top ${picks.length} pick(s) for "${widget.outcome?.person ?? 'All People'}"',
                        style: typography.body.sm.copyWith(fontWeight: .w600),
                      ),
                      Text(
                        'Ranked from ${widget.outcome?.totalCandidates ?? picks.length} candidate(s) • blinks, dark & blurry shots demoted',
                        style: typography.body.xs.copyWith(color: colors.mutedForeground),
                      ),
                    ],
                  ),
                  _buildTopPickSpotlight(context, picks[safeSpotIdx], pickItems, safeSpotIdx),
                  if (widget.thenNowPair != null) _buildThenNowCard(context, widget.thenNowPair!),
                ],
              ),
            ),
          ),
          if (picks.length > 1)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Text(
                  'More Great Picks',
                  style: typography.body.sm.copyWith(
                    fontWeight: .w600,
                    color: colors.mutedForeground,
                  ),
                ),
              ),
            ),
          if (picks.length > 1)
            SliverLayoutBuilder(
              builder: (context, constraints) {
                final cols = (constraints.crossAxisExtent / 250).floor().clamp(1, 5);
                return SliverGrid.builder(
                  itemCount: picks.length - 1,
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: cols,
                    crossAxisSpacing: 12,
                    mainAxisSpacing: 12,
                    childAspectRatio: 0.76,
                  ),
                  itemBuilder: (context, offsetIdx) {
                    final idx = offsetIdx + 1;
                    return _buildPickCard(context, picks[idx], idx + 1, pickItems, idx);
                  },
                );
              },
            ),
          const SliverToBoxAdapter(child: SizedBox(height: 20)),
        ],
      ],
    );
  }

  Widget _buildSearchHero(BuildContext context, List<PersonSummary> filteredPersons) {
    final colors = context.theme.colors;
    final typography = context.theme.typography;

    return FCard(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: .start,
          spacing: 12,
          children: [
            Wrap(
              spacing: 10,
              runSpacing: 8,
              crossAxisAlignment: .center,
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: colors.primary.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(FLucideIcons.sparkles, size: 18, color: colors.primary),
                ),
                Column(
                  crossAxisAlignment: .start,
                  spacing: 2,
                  children: [
                    Text(
                      'Best Moments & Status Picks',
                      style: typography.display.sm.copyWith(fontWeight: .w700),
                    ),
                    Text(
                      'Find the most flattering, sharp, smiling photos for birthdays, WhatsApp status, or profile pictures.',
                      style: typography.body.xs.copyWith(color: colors.mutedForeground),
                    ),
                  ],
                ),
              ],
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: .center,
              children: [
                SizedBox(
                  width: 300,
                  child: FTextField(
                    size: .sm,
                    control: .managed(
                      controller: _personController,
                      onChange: (value) =>
                          setState(() => _pillFilter = value.text.trim().toLowerCase()),
                    ),
                    hint: 'Search person, album, place, or year...',
                    onSubmit: (v) => widget.onSearchPerson(v.trim()),
                    prefixBuilder: (ctx, style, variants) => FTextField.prefixIconBuilder(
                      ctx,
                      style,
                      variants,
                      const Icon(FLucideIcons.search),
                    ),
                    clearable: (v) => v.text.isNotEmpty,
                  ),
                ),
                FButton(
                  variant: .primary,
                  size: .sm,
                  mainAxisSize: .min,
                  prefix: const Icon(FLucideIcons.sparkles, size: 14),
                  onPress: () => widget.onSearchPerson(_personController.text.trim()),
                  child: const Text('Find Best Photos'),
                ),
                FButton(
                  variant: widget.includeVideos ? .secondary : .outline,
                  size: .sm,
                  mainAxisSize: .min,
                  prefix: Icon(
                    widget.includeVideos ? FLucideIcons.video : FLucideIcons.image,
                    size: 14,
                  ),
                  onPress: () => widget.onSearchPerson(
                    _personController.text.trim(),
                    includeVideos: !widget.includeVideos,
                  ),
                  child: Text(widget.includeVideos ? 'Photos + Videos' : 'Photos Only'),
                ),
                if (widget.onExportEventPack != null && (widget.outcome?.picks.isNotEmpty ?? false))
                  FButton(
                    variant: .outline,
                    size: .sm,
                    mainAxisSize: .min,
                    prefix: const Icon(FLucideIcons.download, size: 14),
                    onPress: widget.onExportEventPack,
                    child: const Text('Export Event Pack'),
                  ),
                if (widget.selectedPerson.isNotEmpty)
                  FButton(
                    variant: .ghost,
                    size: .sm,
                    mainAxisSize: .min,
                    prefix: const Icon(FLucideIcons.x, size: 14),
                    onPress: () {
                      _personController.clear();
                      setState(() => _pillFilter = '');
                      widget.onSearchPerson('');
                    },
                    child: const Text('All People'),
                  ),
              ],
            ),
            if (widget.persons.where((p) => p.name != '_UNKNOWN_').isNotEmpty)
              Wrap(
                spacing: 6,
                runSpacing: 6,
                crossAxisAlignment: .center,
                children: [
                  Text(
                    filteredPersons.isEmpty ? 'No matching people:' : 'People:',
                    style: typography.body.xs.copyWith(color: colors.mutedForeground),
                  ),
                  for (final p in filteredPersons.take(16))
                    FButton(
                      variant: widget.selectedPerson.toLowerCase() == p.name.toLowerCase()
                          ? .secondary
                          : .outline,
                      size: .xs,
                      mainAxisSize: .min,
                      onPress: () {
                        _personController.text = p.name;
                        setState(() => _pillFilter = p.name.toLowerCase());
                        widget.onSearchPerson(p.name);
                      },
                      child: Text('${p.name} (${p.totalCount})'),
                    ),
                ],
              )
            else
              Text(
                'No named people in Apple Photos yet — search by album, place, filename, or year below (or name faces in Photos.app → People & Pets).',
                style: typography.body.xs.copyWith(color: colors.mutedForeground),
              ),
            if (widget.albums.isNotEmpty || widget.years.isNotEmpty)
              Wrap(
                spacing: 6,
                runSpacing: 6,
                crossAxisAlignment: .center,
                children: [
                  Text('Quick filter:', style: typography.body.xs.copyWith(color: colors.mutedForeground)),
                  for (final y in widget.years.take(4))
                    FButton(
                      variant: widget.selectedPerson == y ? .secondary : .outline,
                      size: .xs,
                      mainAxisSize: .min,
                      onPress: () {
                        _personController.text = y;
                        setState(() => _pillFilter = y.toLowerCase());
                        widget.onSearchPerson(y);
                      },
                      child: Text(y),
                    ),
                  for (final alb in widget.albums.take(6))
                    FButton(
                      variant: widget.selectedPerson.toLowerCase() == alb.toLowerCase()
                          ? .secondary
                          : .outline,
                      size: .xs,
                      mainAxisSize: .min,
                      onPress: () {
                        _personController.text = alb;
                        setState(() => _pillFilter = alb.toLowerCase());
                        widget.onSearchPerson(alb);
                      },
                      child: Text(alb),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildTopPickSpotlight(
    BuildContext context,
    BestPhotoPick pick,
    List<PhotoItem> pickItems,
    int spotIdx,
  ) {
    final item = pick.item;
    final colors = context.theme.colors;
    final typography = context.theme.typography;
    final tint = _scoreTint(pick.beautyScore);

    return FCard(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isWide = constraints.maxWidth >= 620;
          final imageWidget = FTappable(
            onPress: () => widget.onInspectItem(pickItems, 0),
            child: ClipRRect(
              borderRadius: isWide
                  ? const BorderRadius.horizontal(left: Radius.circular(8))
                  : const BorderRadius.vertical(top: Radius.circular(8)),
              child: AspectRatio(
                aspectRatio: isWide ? 16 / 10 : 16 / 10,
                child: Stack(
                  fit: .expand,
                  children: [
                    Image.network(
                      widget.thumbnailUrlBuilder(item.uuid),
                      fit: .cover,
                      errorBuilder: (_, _, _) => ColoredBox(
                        color: colors.muted,
                        child: const Icon(FLucideIcons.image, size: 36),
                      ),
                    ),
                    Positioned.fill(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Colors.black.withValues(alpha: 0.35),
                              Colors.transparent,
                              Colors.black.withValues(alpha: 0.35),
                            ],
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      top: 10,
                      left: 10,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF59E0B),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Row(
                          mainAxisSize: .min,
                          spacing: 4,
                          children: [
                            const Icon(Icons.workspace_premium, size: 14, color: Colors.black),
                            Text(
                              spotIdx == 0 ? '#1 Top Pick' : '#${spotIdx + 1} Pick',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: Colors.black,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (item.isFavorite)
                      const Positioned(
                        top: 10,
                        right: 10,
                        child: Icon(Icons.favorite, size: 22, color: Colors.redAccent),
                      ),
                  ],
                ),
              ),
            ),
          );

          final infoWidget = Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: .start,
              mainAxisAlignment: .center,
              spacing: 10,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: .center,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: tint.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: tint.withValues(alpha: 0.5)),
                      ),
                      child: Text(
                        '${pick.beautyScore}/100 • ${_scoreLabel(pick.beautyScore)}',
                        style: typography.body.xs.copyWith(
                          color: tint,
                          fontWeight: .w700,
                        ),
                      ),
                    ),
                    if (item.mediaType == 'video')
                      FBadge(variant: .outline, child: const Text('Video')),
                  ],
                ),
                Text(
                  item.filename,
                  maxLines: 1,
                  overflow: .ellipsis,
                  style: typography.display.sm.copyWith(fontWeight: .w700),
                ),
                Text(
                  '${formatShortDate(item.dateIso)}'
                  '${item.persons.isNotEmpty ? ' • ${_formatPersonsLabel(item.persons)}' : ''}'
                  '${item.placeName != null ? ' • ${item.placeName}' : ''}',
                  maxLines: 2,
                  overflow: .ellipsis,
                  style: typography.body.xs.copyWith(color: colors.mutedForeground),
                ),
                FDeterminateProgress(value: (pick.beautyScore / 100.0).clamp(0.0, 1.0)),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final h in pick.highlights)
                      FBadge(variant: .secondary, child: Text(h)),
                  ],
                ),
                const SizedBox(height: 2),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FButton(
                      variant: .primary,
                      size: .sm,
                      mainAxisSize: .min,
                      prefix: const Icon(Icons.open_in_new, size: 14),
                      onPress: () => widget.onOpenInPhotos(item.uuid),
                      child: const Text('Open in Photos'),
                    ),
                    if (widget.onDownloadItem != null)
                      FButton(
                        variant: .secondary,
                        size: .sm,
                        mainAxisSize: .min,
                        prefix: const Icon(FLucideIcons.download, size: 14),
                        onPress: () => widget.onDownloadItem!(item),
                        child: const Text('Download'),
                      ),
                    FButton(
                      variant: .outline,
                      size: .sm,
                      mainAxisSize: .min,
                      prefix: const Icon(FLucideIcons.eye, size: 14),
                      onPress: () => widget.onInspectItem(pickItems, spotIdx),
                      child: const Text('Preview & Zoom'),
                    ),
                    if (pickItems.length > 1)
                      FButton(
                        variant: .outline,
                        size: .sm,
                        mainAxisSize: .min,
                        prefix: const Icon(FLucideIcons.chevronRight, size: 14),
                        onPress: () => setState(
                          () => _spotlightIndex = (spotIdx + 1) % pickItems.length,
                        ),
                        child: Text('Next Pick (${spotIdx + 1}/${pickItems.length})'),
                      ),
                    if (widget.onOpenStatusCrop != null)
                      FButton(
                        variant: .outline,
                        size: .sm,
                        mainAxisSize: .min,
                        prefix: const Icon(FLucideIcons.camera, size: 14),
                        onPress: () => widget.onOpenStatusCrop!(item),
                        child: const Text('9:16 / 1:1 Crop'),
                      ),
                    FButton(
                      variant: item.triageStatus == 'keep' ? .secondary : .outline,
                      size: .sm,
                      mainAxisSize: .min,
                      prefix: const Icon(FLucideIcons.check, size: 14),
                      onPress: () => widget.onSetTriage(item.uuid, 'keep'),
                      child: Text(item.triageStatus == 'keep' ? 'Kept' : 'Keep'),
                    ),
                  ],
                ),
              ],
            ),
          );

          if (!isWide) {
            return Column(
              crossAxisAlignment: .stretch,
              children: [imageWidget, infoWidget],
            );
          }

          return Row(
            crossAxisAlignment: .center,
            children: [
              Expanded(flex: 5, child: imageWidget),
              Expanded(flex: 6, child: infoWidget),
            ],
          );
        },
      ),
    );
  }

  Widget _buildThenNowCard(BuildContext context, ThenNowPair pair) {
    final colors = context.theme.colors;
    final typography = context.theme.typography;

    return FCard(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: .start,
          spacing: 10,
          children: [
            Text(
              'Then vs Now • ${pair.yearsApart} year(s) apart',
              style: typography.body.sm.copyWith(fontWeight: .w700),
            ),
            Row(
              spacing: 12,
              children: [
                for (final (label, pick) in [
                  ('Then (${formatShortDate(pair.earlier.item.dateIso)})', pair.earlier),
                  ('Now (${formatShortDate(pair.recent.item.dateIso)})', pair.recent),
                ])
                  Expanded(
                    child: Column(
                      crossAxisAlignment: .start,
                      spacing: 6,
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: AspectRatio(
                            aspectRatio: 16 / 9,
                            child: Image.network(
                              widget.thumbnailUrlBuilder(pick.item.uuid),
                              fit: .cover,
                              errorBuilder: (_, _, _) => ColoredBox(color: colors.muted),
                            ),
                          ),
                        ),
                        Text(label, style: typography.body.xs.copyWith(color: colors.mutedForeground)),
                      ],
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPickCard(
    BuildContext context,
    BestPhotoPick pick,
    int rank,
    List<PhotoItem> pickItems,
    int itemIndex,
  ) {
    final item = pick.item;
    final colors = context.theme.colors;
    final typography = context.theme.typography;
    final tint = _scoreTint(pick.beautyScore);

    return FCard(
      child: Column(
        crossAxisAlignment: .stretch,
        children: [
          Expanded(
            child: FTappable(
              onPress: () => widget.onInspectItem(pickItems, itemIndex),
              child: Stack(
                fit: .expand,
                children: [
                  ClipRRect(
                    borderRadius: const BorderRadius.vertical(top: Radius.circular(8)),
                    child: Image.network(
                      widget.thumbnailUrlBuilder(item.uuid),
                      fit: .cover,
                      errorBuilder: (_, _, _) => ColoredBox(
                        color: colors.muted,
                        child: const Icon(FLucideIcons.image, size: 28),
                      ),
                    ),
                  ),
                  Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: const BorderRadius.vertical(top: Radius.circular(8)),
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Colors.black.withValues(alpha: 0.35),
                            Colors.transparent,
                            Colors.black.withValues(alpha: 0.45),
                          ],
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    top: 8,
                    left: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.65),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: tint.withValues(alpha: 0.7)),
                      ),
                      child: Text(
                        '#$rank • ${pick.beautyScore}/100',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: tint,
                        ),
                      ),
                    ),
                  ),
                  if (item.isFavorite)
                    const Positioned(
                      top: 8,
                      right: 8,
                      child: Icon(Icons.favorite, size: 18, color: Colors.redAccent),
                    ),
                  if (item.mediaType == 'video')
                    Positioned(
                      bottom: 8,
                      left: 8,
                      child: FBadge(variant: .secondary, child: const Text('Video')),
                    ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(10),
            child: Column(
              crossAxisAlignment: .start,
              spacing: 6,
              children: [
                Text(
                  item.filename,
                  maxLines: 1,
                  overflow: .ellipsis,
                  style: typography.body.sm.copyWith(fontWeight: .w600),
                ),
                Text(
                  '${formatShortDate(item.dateIso)}'
                  '${item.persons.isNotEmpty ? ' • ${item.persons.take(2).join(', ')}' : ''}',
                  maxLines: 1,
                  overflow: .ellipsis,
                  style: typography.body.xs.copyWith(color: colors.mutedForeground),
                ),
                Wrap(
                  spacing: 4,
                  runSpacing: 4,
                  children: [
                    for (final h in pick.highlights.take(3))
                      FBadge(variant: .secondary, child: Text(h)),
                  ],
                ),
                Row(
                  spacing: 6,
                  children: [
                    Expanded(
                      child: FButton(
                        variant: .outline,
                        size: .xs,
                        onPress: () => widget.onOpenInPhotos(item.uuid),
                        child: const Text('Open'),
                      ),
                    ),
                    Expanded(
                      child: FButton(
                        variant: item.triageStatus == 'keep' ? .primary : .outline,
                        size: .xs,
                        onPress: () => widget.onSetTriage(item.uuid, 'keep'),
                        child: Text(item.triageStatus == 'keep' ? 'Kept' : 'Keep'),
                      ),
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

  Widget _buildEmptyState(BuildContext context) {
    final colors = context.theme.colors;
    final typography = context.theme.typography;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: .min,
          spacing: 10,
          children: [
            Icon(FLucideIcons.sparkles, size: 40, color: colors.mutedForeground),
            Text(
              'No matching Best Moments found yet',
              style: typography.body.md.copyWith(fontWeight: .w600),
            ),
            Text(
              'Try a shorter name, toggle "Photos + Videos", or click "All People" to see top picks across your library.',
              textAlign: TextAlign.center,
              style: typography.body.xs.copyWith(color: colors.mutedForeground),
            ),
            FButton(
              variant: .outline,
              size: .sm,
              mainAxisSize: .min,
              onPress: () {
                _personController.clear();
                setState(() => _pillFilter = '');
                widget.onSearchPerson('');
              },
              child: const Text('Show All People'),
            ),
          ],
        ),
      ),
    );
  }
}
