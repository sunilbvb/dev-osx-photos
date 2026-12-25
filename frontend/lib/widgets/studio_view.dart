import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../models/photo_models.dart';

class StudioView extends StatefulWidget {
  final List<PersonSummary> persons;
  final TogetherWithOutcome? together;
  final AlbumSuggestionsOutcome? albumSuggestions;
  final MemoryStoryOutcome? story;
  final CacheStats? cacheStats;
  final DeleteReadiness? deleteReadiness;
  final bool loading;
  final String Function(String uuid) thumbnailUrlBuilder;
  final Future<void> Function(List<String> persons) onLoadTogether;
  final Future<void> Function(String person, String title) onGenerateStory;
  final Future<void> Function(List<String> buckets) onClearCache;
  final void Function(List<PhotoItem> items, int index) onInspectItem;

  const StudioView({
    this.persons = const [],
    this.together,
    this.albumSuggestions,
    this.story,
    this.cacheStats,
    this.deleteReadiness,
    required this.loading,
    required this.thumbnailUrlBuilder,
    required this.onLoadTogether,
    required this.onGenerateStory,
    required this.onClearCache,
    required this.onInspectItem,
    super.key,
  });

  @override
  State<StudioView> createState() => _StudioViewState();
}

class _StudioViewState extends State<StudioView> {
  final Set<String> _selectedPeople = {};
  final TextEditingController _storyTitleCtrl =
      TextEditingController(text: '2026 Highlights');
  final TextEditingController _storyPersonCtrl = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _storyTitleCtrl.dispose();
    _storyPersonCtrl.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() task) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await task();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.loading) {
      return const Center(child: FCircularProgress());
    }

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: .stretch,
        spacing: 14,
        children: [
          _buildTogetherCard(context),
          _buildStoryCard(context),
          _buildAutoOrganizeCard(context),
          _buildReadinessAndCacheCard(context),
          const SizedBox(height: 16),
        ],
      ),
    );
  }

  Widget _buildTogetherCard(BuildContext context) {
    final colors = context.theme.colors;
    final typography = context.theme.typography;
    final tog = widget.together;

    return FCard(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: .start,
          spacing: 10,
          children: [
            Text(
              'Together With (Shared Memories & Timeline)',
              style: typography.display.sm.copyWith(fontWeight: .w700),
            ),
            Text(
              'Select one or more people to find the best photos you share together, plus a year-by-year timeline.',
              style: typography.body.xs.copyWith(color: colors.mutedForeground),
            ),
            if (widget.persons.isNotEmpty)
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final p in widget.persons.take(14))
                    FButton(
                      variant: _selectedPeople.contains(p.name) ? .primary : .outline,
                      size: .xs,
                      mainAxisSize: .min,
                      onPress: () => setState(() {
                        if (_selectedPeople.contains(p.name)) {
                          _selectedPeople.remove(p.name);
                        } else {
                          _selectedPeople.add(p.name);
                        }
                      }),
                      child: Text(p.name),
                    ),
                ],
              ),
            FButton(
              variant: .primary,
              size: .sm,
              mainAxisSize: .min,
              prefix: const Icon(FLucideIcons.sparkles, size: 14),
              onPress: (_busy || _selectedPeople.isEmpty)
                  ? null
                  : () => _run(() => widget.onLoadTogether(_selectedPeople.toList())),
              child: Text(
                _selectedPeople.isEmpty
                    ? 'Select People Above'
                    : 'Find Shared Photos (${_selectedPeople.length})',
              ),
            ),
            if (tog != null) ...[
              Text(
                'Found ${tog.totalShared} shared photo(s) for ${tog.persons.join(' + ')}',
                style: typography.body.xs.copyWith(fontWeight: .w600),
              ),
              if (tog.yearCounts.isNotEmpty)
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final e in tog.yearCounts.entries)
                      FBadge(variant: .secondary, child: Text('${e.key}: ${e.value}')),
                  ],
                ),
              if (tog.picks.isNotEmpty)
                SizedBox(
                  height: 96,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: tog.picks.take(12).length,
                    separatorBuilder: (_, _) => const SizedBox(width: 8),
                    itemBuilder: (ctx, idx) {
                      final items = tog.picks.map((p) => p.item).toList();
                      return FTappable(
                        onPress: () => widget.onInspectItem(items, idx),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: AspectRatio(
                            aspectRatio: 1,
                            child: Image.network(
                              widget.thumbnailUrlBuilder(items[idx].uuid),
                              fit: .cover,
                              errorBuilder: (_, _, _) => ColoredBox(color: colors.muted),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildStoryCard(BuildContext context) {
    final colors = context.theme.colors;
    final typography = context.theme.typography;
    final story = widget.story;

    return FCard(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: .start,
          spacing: 10,
          children: [
            Text(
              'Memory Storyteller (Auto Recap)',
              style: typography.display.sm.copyWith(fontWeight: .w700),
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: .end,
              children: [
                SizedBox(
                  width: 240,
                  child: FTextField(
                    size: .sm,
                    label: const Text('Story Title'),
                    control: .managed(controller: _storyTitleCtrl),
                  ),
                ),
                SizedBox(
                  width: 200,
                  child: FTextField(
                    size: .sm,
                    label: const Text('Person (optional)'),
                    control: .managed(controller: _storyPersonCtrl),
                    hint: 'e.g. Anjali',
                  ),
                ),
                FButton(
                  variant: .primary,
                  size: .sm,
                  mainAxisSize: .min,
                  onPress: _busy
                      ? null
                      : () => _run(
                            () => widget.onGenerateStory(
                              _storyPersonCtrl.text.trim(),
                              _storyTitleCtrl.text.trim().isEmpty
                                  ? 'Memory Highlights'
                                  : _storyTitleCtrl.text.trim(),
                            ),
                          ),
                  child: const Text('Generate Story'),
                ),
              ],
            ),
            if (story != null) ...[
              Text(
                '${story.title} — ${story.summary}',
                style: typography.body.xs.copyWith(color: colors.mutedForeground),
              ),
              for (final ch in story.chapters.take(5))
                Row(
                  spacing: 10,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: SizedBox(
                        width: 44,
                        height: 44,
                        child: Image.network(
                          widget.thumbnailUrlBuilder(ch.item.uuid),
                          fit: .cover,
                          errorBuilder: (_, _, _) => ColoredBox(color: colors.muted),
                        ),
                      ),
                    ),
                    Expanded(
                      child: Text(ch.caption, style: typography.body.xs),
                    ),
                    FBadge(variant: .secondary, child: Text('${ch.beautyScore}/100')),
                  ],
                ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildAutoOrganizeCard(BuildContext context) {
    final colors = context.theme.colors;
    final typography = context.theme.typography;
    final sugg = widget.albumSuggestions;

    return FCard(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: .start,
          spacing: 10,
          children: [
            Text(
              'Auto-Organize Inbox (Suggested Albums)',
              style: typography.display.sm.copyWith(fontWeight: .w700),
            ),
            Text(
              sugg != null
                  ? '${sugg.totalUnAlbumed} un-albumed item(s) scanned for smart album grouping.'
                  : 'Scan your library to discover suggested albums.',
              style: typography.body.xs.copyWith(color: colors.mutedForeground),
            ),
            if (sugg != null)
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final s in sugg.suggestions.take(10))
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: colors.border),
                        color: colors.background,
                      ),
                      child: Column(
                        crossAxisAlignment: .start,
                        spacing: 2,
                        children: [
                          Text(s.title, style: typography.body.xs.copyWith(fontWeight: .w600)),
                          Text(
                            '${s.count} item(s) • ${formatBytes(s.totalBytes)}',
                            style: typography.body.xs.copyWith(color: colors.mutedForeground),
                          ),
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

  Widget _buildReadinessAndCacheCard(BuildContext context) {
    final colors = context.theme.colors;
    final typography = context.theme.typography;
    final ready = widget.deleteReadiness;
    final cache = widget.cacheStats;

    return FCard(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: .start,
          spacing: 10,
          children: [
            Text(
              'Safe Delete Readiness & Local Cache Manager',
              style: typography.display.sm.copyWith(fontWeight: .w700),
            ),
            if (ready != null)
              Text(
                'Delete batch safety score: ${ready.safeScore}/100 '
                '(${ready.flaggedCount} flagged out of ${ready.totalCount} trash-marked item(s)).',
                style: typography.body.xs.copyWith(color: colors.mutedForeground),
              ),
            if (cache != null) ...[
              Text(
                'Local cache total: ${formatBytes(cache.totalBytes)} (safe to clear — never deletes Apple Photos).',
                style: typography.body.xs.copyWith(color: colors.mutedForeground),
              ),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  for (final b in cache.buckets)
                    FBadge(
                      variant: .outline,
                      child: Text('${b.label}: ${formatBytes(b.totalBytes)} (${b.fileCount})'),
                    ),
                ],
              ),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  FButton(
                    variant: .outline,
                    size: .xs,
                    mainAxisSize: .min,
                    onPress: _busy ? null : () => _run(() => widget.onClearCache(['videos'])),
                    child: const Text('Clear Video Proxies'),
                  ),
                  FButton(
                    variant: .outline,
                    size: .xs,
                    mainAxisSize: .min,
                    onPress: _busy
                        ? null
                        : () => _run(() => widget.onClearCache(['storyboards'])),
                    child: const Text('Clear Storyboards'),
                  ),
                  FButton(
                    variant: .destructive,
                    size: .xs,
                    mainAxisSize: .min,
                    onPress: _busy
                        ? null
                        : () => _run(() => widget.onClearCache(['thumbs', 'videos', 'storyboards'])),
                    child: const Text('Clear All Cache'),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
