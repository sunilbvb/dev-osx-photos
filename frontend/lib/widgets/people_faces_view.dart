import 'package:flutter/services.dart';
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
  final Future<void> Function(String name, bool iosSynced)? onSetIosSynced;
  final Future<void> Function(String oldName, String newName)? onRenamePerson;
  final VoidCallback? onOpenLibraryToTag;
  final ValueChanged<String> onOpenBestMoments;
  final ValueChanged<String> onOpenInPhotos;

  const PeopleFacesView({
    required this.gallery,
    required this.includeUnknown,
    required this.loading,
    required this.faceUrlBuilder,
    required this.onToggleIncludeUnknown,
    required this.onSetVisibility,
    this.onSetIosSynced,
    this.onRenamePerson,
    this.onOpenLibraryToTag,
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
        if (_tab == 'hidden' && (gallery?.hiddenCount ?? 0) > 0)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: _buildIosChecklistCard(
                context,
                allPeople.where((p) => p.isHidden).toList(),
                gallery?.iosSyncedCount ?? 0,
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
                padding: const EdgeInsets.all(24),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 520),
                  child: FCard(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        mainAxisSize: .min,
                        crossAxisAlignment: .start,
                        spacing: 10,
                        children: [
                          Text(
                            _tab == 'hidden'
                                ? 'No Hidden Persons Yet'
                                : q.isNotEmpty
                                    ? 'No matching people for "$_query"'
                                    : 'No Named People Found in Apple Photos',
                            style: typography.body.sm.copyWith(fontWeight: .w700),
                          ),
                          Text(
                            _tab == 'hidden'
                                ? 'Use "Hide" or "Hide Perm." on any face card in Visible People to keep it hidden inside dev-osx-photos and track it on your iOS Sync Checklist.'
                                : q.isNotEmpty
                                    ? 'Try clearing the search box or clicking "Show Unnamed" to browse unnamed face detections.'
                                    : 'Apple Photos detected faces in your library, but none have been named yet (Photos stores unnamed faces as "_UNKNOWN_").',
                            style: typography.body.xs.copyWith(color: colors.mutedForeground),
                          ),
                          if (_tab == 'visible' && q.isEmpty) ...[
                            Text(
                              'How to name people right here (read-only Photos.sqlite):\n'
                              '1. Open any photo in Library Triage and click "+ Name Person"\n'
                              '2. Or click "Multi-Select", Shift+Click a group, and click "Name Person"\n'
                              '3. Named people immediately appear here, in Sidebar PEOPLE, Best Moments & "<Person> + <Color>" search',
                              style: typography.body.xs,
                            ),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                if (widget.onOpenLibraryToTag != null)
                                  FButton(
                                    variant: .primary,
                                    size: .sm,
                                    mainAxisSize: .min,
                                    prefix: const Icon(FLucideIcons.userPlus, size: 14),
                                    onPress: widget.onOpenLibraryToTag,
                                    child: const Text('Name Photos Now'),
                                  ),
                                if (!widget.includeUnknown)
                                  FButton(
                                    variant: .outline,
                                    size: .sm,
                                    mainAxisSize: .min,
                                    onPress: () => widget.onToggleIncludeUnknown(true),
                                    child: const Text('Show Unnamed Faces'),
                                  ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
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

  Widget _buildIosChecklistCard(
    BuildContext context,
    List<PersonProfile> hiddenPeople,
    int syncedCount,
  ) {
    final colors = context.theme.colors;
    final typography = context.theme.typography;
    final total = hiddenPeople.length;
    final ratio = total > 0 ? (syncedCount / total).clamp(0.0, 1.0) : 0.0;

    Future<void> copyChecklist() async {
      final buf = StringBuffer('iOS Photos — Hide Persons Checklist\n');
      for (var i = 0; i < hiddenPeople.length; i++) {
        final p = hiddenPeople[i];
        final mark = p.iosSynced ? 'x' : ' ';
        final mode = p.isPermanent ? 'Never Feature' : 'Feature Less';
        buf.writeln('${i + 1}. [$mark] ${p.displayName} ($mode) — ${p.totalCount} photo(s)');
      }
      buf.writeln();
      buf.writeln(
        'On iPhone: Photos -> Collections -> People & Pets -> tap face -> ••• -> Feature This Person Less -> Feature Less / Never Feature',
      );
      await Clipboard.setData(ClipboardData(text: buf.toString()));
      if (!context.mounted) return;
      showFToast(
        context: context,
        icon: const Icon(FLucideIcons.check),
        title: const Text('iOS Hide Checklist copied!'),
        description: const Text('Paste into Apple Notes or Reminders to check off on your iPhone.'),
      );
    }

    return FCard(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: .start,
          spacing: 8,
          children: [
            Wrap(
              spacing: 10,
              runSpacing: 8,
              alignment: .spaceBetween,
              crossAxisAlignment: .center,
              children: [
                Column(
                  crossAxisAlignment: .start,
                  spacing: 2,
                  children: [
                    Text(
                      'iOS Sync Checklist ($syncedCount / $total done on iPhone)',
                      style: typography.body.sm.copyWith(fontWeight: .w700),
                    ),
                    Text(
                      'On iPhone: Photos → Collections → People & Pets → tap face → ••• → Feature This Person Less.',
                      style: typography.body.xs.copyWith(color: colors.mutedForeground),
                    ),
                  ],
                ),
                FButton(
                  variant: .primary,
                  size: .xs,
                  mainAxisSize: .min,
                  prefix: const Icon(FLucideIcons.copy, size: 12),
                  onPress: copyChecklist,
                  child: const Text('Copy Checklist for iPhone'),
                ),
              ],
            ),
            FDeterminateProgress(value: ratio),
          ],
        ),
      ),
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
                  person.displayName == '_UNKNOWN_' ? 'Unnamed Faces' : person.displayName,
                  maxLines: 1,
                  overflow: .ellipsis,
                  style: typography.body.sm.copyWith(fontWeight: .w700),
                ),
                Text(
                  '${person.totalCount} ${person.totalCount == 1 ? 'item' : 'items'} • ${formatBytes(person.totalBytes)}',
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
              Column(
                crossAxisAlignment: .stretch,
                spacing: 6,
                children: [
                  if (widget.onSetIosSynced != null)
                    FButton(
                      variant: person.iosSynced ? .secondary : .outline,
                      size: .xs,
                      onPress: () => widget.onSetIosSynced!(person.name, !person.iosSynced),
                      child: Text(person.iosSynced ? 'Done on iPhone ✓' : 'Mark Done on iPhone'),
                    ),
                  FButton(
                    variant: .primary,
                    size: .xs,
                    onPress: () => widget.onSetVisibility(person.name, 'visible'),
                    child: const Text('Unhide / Restore'),
                  ),
                ],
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
                  if (person.name == '_UNKNOWN_' && widget.onOpenLibraryToTag != null)
                    FButton(
                      variant: .secondary,
                      size: .xs,
                      mainAxisSize: .min,
                      prefix: const Icon(FLucideIcons.userPlus, size: 11),
                      onPress: widget.onOpenLibraryToTag,
                      child: const Text('Name'),
                    )
                  else if (person.name != '_UNKNOWN_' && widget.onRenamePerson != null)
                    FButton(
                      variant: .secondary,
                      size: .xs,
                      mainAxisSize: .min,
                      prefix: const Icon(FLucideIcons.pencil, size: 11),
                      onPress: () => _openRenameDialog(context, person),
                      child: const Text('Rename'),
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

  void _openRenameDialog(BuildContext context, PersonProfile person) {
    final ctrl = TextEditingController(text: person.displayName);
    showFDialog<void>(
      context: context,
      builder: (ctx, _, _) => FDialog(
        constraints: const BoxConstraints(minWidth: 340, maxWidth: 460),
        builder: (dCtx, _) => Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: .min,
            crossAxisAlignment: .stretch,
            spacing: 12,
            children: [
              Text(
                'Rename "${person.displayName}"',
                style: dCtx.theme.typography.display.sm.copyWith(fontWeight: .w700),
              ),
              Text(
                'Updates all ${person.totalCount} ${person.totalCount == 1 ? 'item' : 'items'} inside dev-osx-photos and persists across Apple Photos re-scans (Photos.sqlite remains read-only).',
                style: dCtx.theme.typography.body.xs.copyWith(color: dCtx.theme.colors.mutedForeground),
              ),
              FTextField(
                control: .managed(controller: ctrl),
                hint: 'e.g. Anjali, Mom, Kartik',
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
                      final next = ctrl.text.trim();
                      if (next.isEmpty || next == '_UNKNOWN_') return;
                      Navigator.of(ctx).pop();
                      await widget.onRenamePerson!(person.name, next);
                    },
                    child: const Text('Save Name'),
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
