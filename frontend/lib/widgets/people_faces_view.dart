import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../models/photo_models.dart';

class PeopleFacesView extends StatefulWidget {
  final PeopleGalleryOutcome? gallery;
  final bool includeUnknown;
  final bool loading;
  final String Function(String uuid) faceUrlBuilder;
  final ValueChanged<bool> onToggleIncludeUnknown;
  final Future<void> Function(String name, String visibility) onSetVisibility;
  final ValueChanged<String> onOpenBestMoments;
  final ValueChanged<String> onOpenInPhotos;

  const PeopleFacesView({
    required this.gallery,
    required this.includeUnknown,
    required this.loading,
    required this.faceUrlBuilder,
    required this.onToggleIncludeUnknown,
    required this.onSetVisibility,
    required this.onOpenBestMoments,
    required this.onOpenInPhotos,
    super.key,
  });

  @override
  State<PeopleFacesView> createState() => _PeopleFacesViewState();
}

class _PeopleFacesViewState extends State<PeopleFacesView> {
  String _tab = 'visible'; // 'visible' | 'hidden'
  final TextEditingController _searchCtrl = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.theme.colors;
    final typography = context.theme.typography;
    final gallery = widget.gallery;
    final allPeople = gallery?.people ?? const [];
    final q = _query.trim().toLowerCase();

    final filtered = allPeople.where((p) {
      final matchesTab = _tab == 'hidden' ? p.isHidden : !p.isHidden;
      final matchesQuery = q.isEmpty ||
          p.displayName.toLowerCase().contains(q) ||
          p.name.toLowerCase().contains(q);
      return matchesTab && matchesQuery;
    }).toList();

    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: FCard(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: .start,
                  spacing: 12,
                  children: [
                    Text(
                      'People & Faces Gallery',
                      style: typography.display.sm.copyWith(fontWeight: .w700),
                    ),
                    Text(
                      'View cropped faces, jump to Best Moments, or hide people temporarily / permanently inside dev-osx-photos. '
                      'Note: Apple Photos does not expose a public API to sync iOS "Feature Less" automatically — click Open on any face to mirror it in Photos.app.',
                      style: typography.body.xs.copyWith(color: colors.mutedForeground),
                    ),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      crossAxisAlignment: .center,
                      children: [
                        SizedBox(
                          width: 240,
                          child: FTextField(
                            size: .sm,
                            control: .managed(
                              controller: _searchCtrl,
                              onChange: (v) => setState(() => _query = v.text),
                            ),
                            hint: 'Filter person name...',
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
                          variant: _tab == 'visible' ? .primary : .outline,
                          size: .sm,
                          mainAxisSize: .min,
                          onPress: () => setState(() => _tab = 'visible'),
                          child: Text('Visible People (${gallery?.visibleCount ?? 0})'),
                        ),
                        FButton(
                          variant: _tab == 'hidden' ? .secondary : .outline,
                          size: .sm,
                          mainAxisSize: .min,
                          prefix: const Icon(FLucideIcons.eyeOff, size: 14),
                          onPress: () => setState(() => _tab = 'hidden'),
                          child: Text('Hidden Persons (${gallery?.hiddenCount ?? 0})'),
                        ),
                        FButton(
                          variant: widget.includeUnknown ? .secondary : .outline,
                          size: .xs,
                          mainAxisSize: .min,
                          onPress: () => widget.onToggleIncludeUnknown(!widget.includeUnknown),
                          child: Text(widget.includeUnknown ? 'Showing Unnamed' : 'Show Unnamed'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (widget.loading)
          const SliverFillRemaining(
            hasScrollBody: false,
            child: Center(child: FCircularProgress()),
          )
        else if (filtered.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Text(
                  _tab == 'hidden'
                      ? 'No hidden persons yet. Use "Hide" or "Hide Perm." on any face card.'
                      : 'No matching people found.',
                  style: typography.body.sm.copyWith(color: colors.mutedForeground),
                ),
              ),
            ),
          )
        else
          SliverLayoutBuilder(
            builder: (context, constraints) {
              final cols = (constraints.crossAxisExtent / 220).floor().clamp(1, 5);
              return SliverGrid.builder(
                itemCount: filtered.length,
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: cols,
                  crossAxisSpacing: 12,
                  mainAxisSpacing: 12,
                  childAspectRatio: 0.80,
                ),
                itemBuilder: (context, idx) => _buildPersonCard(context, filtered[idx]),
              );
            },
          ),
        const SliverToBoxAdapter(child: SizedBox(height: 20)),
      ],
    );
  }

  Widget _buildPersonCard(BuildContext context, PersonProfile person) {
    final colors = context.theme.colors;
    final typography = context.theme.typography;

    return FCard(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          mainAxisAlignment: .spaceBetween,
          crossAxisAlignment: .center,
          spacing: 8,
          children: [
            ClipOval(
              child: SizedBox(
                width: 88,
                height: 88,
                child: person.sampleUuid != null
                    ? Image.network(
                        widget.faceUrlBuilder(person.sampleUuid!),
                        fit: .cover,
                        errorBuilder: (_, _, _) => ColoredBox(
                          color: colors.muted,
                          child: const Icon(FLucideIcons.user, size: 32),
                        ),
                      )
                    : ColoredBox(
                        color: colors.muted,
                        child: const Icon(FLucideIcons.user, size: 32),
                      ),
              ),
            ),
            Column(
              spacing: 2,
              children: [
                Text(
                  person.displayName,
                  maxLines: 1,
                  overflow: .ellipsis,
                  style: typography.body.sm.copyWith(fontWeight: .w700),
                ),
                Text(
                  '${person.totalCount} items • ${formatBytes(person.totalBytes)}',
                  maxLines: 1,
                  overflow: .ellipsis,
                  style: typography.body.xs.copyWith(color: colors.mutedForeground),
                ),
              ],
            ),
            Wrap(
              spacing: 4,
              runSpacing: 4,
              alignment: .center,
              children: [
                if (person.bestCount > 0)
                  FBadge(variant: .secondary, child: Text('Best ${person.bestCount}')),
                if (person.worstCount > 0)
                  FBadge(variant: .outline, child: Text('Worst ${person.worstCount}')),
                if (person.isHidden)
                  FBadge(
                    variant: person.isPermanent ? .destructive : .secondary,
                    child: Text(person.isPermanent ? 'Permanent' : 'Hidden'),
                  ),
              ],
            ),
            if (person.isHidden)
              SizedBox(
                width: double.infinity,
                child: FButton(
                  variant: .primary,
                  size: .xs,
                  onPress: () => widget.onSetVisibility(person.name, 'visible'),
                  child: const Text('Unhide / Restore'),
                ),
              )
            else
              Wrap(
                spacing: 4,
                runSpacing: 4,
                alignment: .center,
                children: [
                  FButton(
                    variant: .primary,
                    size: .xs,
                    mainAxisSize: .min,
                    onPress: () => widget.onOpenBestMoments(person.name),
                    child: const Text('Best'),
                  ),
                  FButton(
                    variant: .outline,
                    size: .xs,
                    mainAxisSize: .min,
                    onPress: () => widget.onSetVisibility(person.name, 'hidden'),
                    child: const Text('Hide'),
                  ),
                  FButton(
                    variant: .destructive,
                    size: .xs,
                    mainAxisSize: .min,
                    onPress: () => widget.onSetVisibility(person.name, 'hidden_permanent'),
                    child: const Text('Perm.'),
                  ),
                  if (person.sampleUuid != null)
                    FButton.icon(
                      variant: .ghost,
                      size: .xs,
                      semanticsLabel: 'Open in Photos',
                      onPress: () => widget.onOpenInPhotos(person.sampleUuid!),
                      child: const Icon(Icons.open_in_new, size: 13),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
