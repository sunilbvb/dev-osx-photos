import 'package:flutter/services.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../models/photo_models.dart';

class PeopleFacesView extends StatefulWidget {
  final PeopleGalleryOutcome? gallery;
  final Map<String, dynamic>? faceClusters;
  final bool discoveringFaces;
  final bool includeUnknown;
  final bool loading;
  final String Function(String uuid) faceUrlBuilder;
  final String Function(String clusterId)? clusterAvatarUrlBuilder;
  final String Function(String uuid)? thumbnailUrlBuilder;
  final ValueChanged<bool> onToggleIncludeUnknown;
  final Future<void> Function(String name, String visibility) onSetVisibility;
  final Future<void> Function(String name, bool iosSynced)? onSetIosSynced;
  final Future<void> Function(String oldName, String newName)? onRenamePerson;
  final Future<void> Function(String name, String aliases)? onSetAliases;
  final Future<void> Function()? onDiscoverFaces;
  final Future<void> Function(String clusterId, String name)? onNameCluster;
  final Future<void> Function(String clusterId)? onSkipCluster;
  final VoidCallback? onOpenLibraryToTag;
  final ValueChanged<String>? onOpenAllPhotos;
  final ValueChanged<String> onOpenBestMoments;
  final ValueChanged<String> onOpenInPhotos;

  const PeopleFacesView({
    required this.gallery,
    this.faceClusters,
    this.discoveringFaces = false,
    required this.includeUnknown,
    required this.loading,
    required this.faceUrlBuilder,
    this.clusterAvatarUrlBuilder,
    this.thumbnailUrlBuilder,
    required this.onToggleIncludeUnknown,
    required this.onSetVisibility,
    this.onSetIosSynced,
    this.onRenamePerson,
    this.onSetAliases,
    this.onDiscoverFaces,
    this.onNameCluster,
    this.onSkipCluster,
    this.onOpenLibraryToTag,
    this.onOpenAllPhotos,
    required this.onOpenBestMoments,
    required this.onOpenInPhotos,
    super.key,
  });

  @override
  State<PeopleFacesView> createState() => _PeopleFacesViewState();
}

class _PeopleFacesViewState extends State<PeopleFacesView> {
  String _tab = 'visible'; // 'faces' | 'visible' | 'hidden'
  final TextEditingController _searchCtrl = TextEditingController();
  String _query = '';
  bool _autoSwitchedTab = false;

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

    final unnamedClusters = ((widget.faceClusters?['clusters'] as List?) ?? const [])
        .whereType<Map>()
        .map((m) => m.cast<String, dynamic>())
        .toList();
    final unnamedCount = (widget.faceClusters?['unnamed_count'] as num?)?.toInt() ?? unnamedClusters.length;

    // Auto-open the iOS-style cropped face bubbles tab whenever unnamed clusters exist
    // and the user hasn't yet named most people (just like iOS Photos.app People & Pets).
    if (!_autoSwitchedTab && widget.faceClusters != null) {
      _autoSwitchedTab = true;
      if (unnamedCount > 0 && (gallery?.visibleCount ?? 0) <= 2) {
        _tab = 'faces';
      }
    }

    final filtered = allPeople.where((p) {
      final matchesTab = _tab == 'hidden' ? p.isHidden : !p.isHidden;
      final matchesQuery = q.isEmpty ||
          p.displayName.toLowerCase().contains(q) ||
          p.name.toLowerCase().contains(q) ||
          p.aliases.any((a) => a.toLowerCase().contains(q));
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
                          variant: _tab == 'faces' ? .primary : .outline,
                          size: .sm,
                          mainAxisSize: .min,
                          prefix: const Icon(FLucideIcons.userPlus, size: 14),
                          onPress: () => setState(() => _tab = 'faces'),
                          child: Text('Faces to Name ($unnamedCount)'),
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
                        if (widget.onDiscoverFaces != null)
                          FButton(
                            variant: .outline,
                            size: .xs,
                            mainAxisSize: .min,
                            prefix: widget.discoveringFaces
                                ? const SizedBox(width: 12, height: 12, child: FCircularProgress())
                                : const Icon(FLucideIcons.refreshCw, size: 12),
                            onPress: widget.discoveringFaces ? null : () => widget.onDiscoverFaces!(),
                            child: Text(widget.discoveringFaces ? 'Discovering...' : 'Discover Faces'),
                          ),
                        if (_tab != 'faces')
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
        if (_tab == 'faces') ...[
          if (widget.discoveringFaces)
            const SliverFillRemaining(
              hasScrollBody: false,
              child: Center(child: FCircularProgress()),
            )
          else if (unnamedClusters.isEmpty)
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
                              'Individual Face Bubbles (Like iOS Photos.app)',
                              style: typography.body.sm.copyWith(fontWeight: .w700),
                            ),
                            Text(
                              'Click "Discover Faces" to read every distinct person cluster that Apple Photos already detected (strictly read-only). '
                              'Each person gets their own tightly cropped face portrait — type a name once to tag all of their photos in one click!',
                              style: typography.body.xs.copyWith(color: colors.mutedForeground),
                            ),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                if (widget.onDiscoverFaces != null)
                                  FButton(
                                    variant: .primary,
                                    size: .sm,
                                    mainAxisSize: .min,
                                    prefix: const Icon(FLucideIcons.scanFace, size: 14),
                                    onPress: () => widget.onDiscoverFaces!(),
                                    child: const Text('Discover Faces from Apple Photos'),
                                  ),
                                if ((gallery?.visibleCount ?? 0) > 0)
                                  FButton(
                                    variant: .outline,
                                    size: .sm,
                                    mainAxisSize: .min,
                                    onPress: () => setState(() => _tab = 'visible'),
                                    child: Text('View Named People (${gallery?.visibleCount ?? 0})'),
                                  ),
                              ],
                            ),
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
                final cols = (constraints.crossAxisExtent / 210).floor().clamp(1, 5);
                return SliverGrid.builder(
                  itemCount: unnamedClusters.length,
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: cols,
                    crossAxisSpacing: 12,
                    mainAxisSpacing: 12,
                    childAspectRatio: 0.78,
                  ),
                  itemBuilder: (context, idx) =>
                      _buildUnnamedClusterCard(context, unnamedClusters[idx], idx + 1),
                );
              },
            ),
        ] else ...[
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
        ],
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
    final avatarUrl = (person.clusterId != null &&
            person.clusterId!.isNotEmpty &&
            widget.clusterAvatarUrlBuilder != null)
        ? widget.clusterAvatarUrlBuilder!(person.clusterId!)
        : (person.sampleUuid != null ? widget.faceUrlBuilder(person.sampleUuid!) : null);
    final openPerson = (person.name != '_UNKNOWN_' && widget.onOpenAllPhotos != null)
        ? () => widget.onOpenAllPhotos!(person.name)
        : () => widget.onOpenBestMoments(person.name);

    return FCard(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          mainAxisAlignment: .spaceBetween,
          crossAxisAlignment: .center,
          spacing: 8,
          children: [
            FTappable(
              onPress: openPerson,
              child: Column(
                spacing: 8,
                children: [
                  ClipOval(
                    child: SizedBox(
                      width: 96,
                      height: 96,
                      child: avatarUrl != null
                          ? Image.network(
                              avatarUrl,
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
                      if (person.aliases.isNotEmpty)
                        Text(
                          'Also: ${person.aliases.join(', ')}',
                          maxLines: 1,
                          overflow: .ellipsis,
                          style: typography.body.xs.copyWith(color: colors.primary),
                        ),
                      Text(
                        '${person.totalCount} ${person.totalCount == 1 ? 'item' : 'items'} • ${formatBytes(person.totalBytes)}',
                        maxLines: 1,
                        overflow: .ellipsis,
                        style: typography.body.xs.copyWith(color: colors.mutedForeground),
                      ),
                    ],
                  ),
                ],
              ),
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
                  if (person.name != '_UNKNOWN_' && widget.onOpenAllPhotos != null)
                    FButton(
                      variant: .primary,
                      size: .xs,
                      mainAxisSize: .min,
                      onPress: () => widget.onOpenAllPhotos!(person.name),
                      child: const Text('Photos'),
                    ),
                  FButton(
                    variant: (person.name != '_UNKNOWN_' && widget.onOpenAllPhotos != null)
                        ? .outline
                        : .primary,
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

  Widget _buildUnnamedClusterCard(
    BuildContext context,
    Map<String, dynamic> cluster,
    int rank,
  ) {
    final colors = context.theme.colors;
    final typography = context.theme.typography;
    final clusterId = cluster['cluster_id']?.toString() ?? '';
    final photoCount = (cluster['photo_count'] as num?)?.toInt() ?? 0;
    final sampleUuid = cluster['sample_uuid']?.toString() ?? '';
    final sampleUuids = ((cluster['sample_uuids'] as List?) ?? const [])
        .map((e) => e.toString())
        .where((s) => s.isNotEmpty)
        .toList();
    final avatarUrl = widget.clusterAvatarUrlBuilder?.call(clusterId) ??
        (sampleUuid.isNotEmpty ? widget.faceUrlBuilder(sampleUuid) : null);

    return FCard(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          mainAxisAlignment: .spaceBetween,
          crossAxisAlignment: .center,
          spacing: 8,
          children: [
            FTappable(
              onPress: sampleUuids.isNotEmpty
                  ? () => _openClusterPreviewDialog(context, clusterId, photoCount, sampleUuids)
                  : null,
              child: ClipOval(
                child: SizedBox(
                  width: 112,
                  height: 112,
                  child: avatarUrl != null
                      ? Image.network(
                          avatarUrl,
                          fit: .cover,
                          errorBuilder: (_, _, _) => ColoredBox(
                            color: colors.muted,
                            child: const Icon(FLucideIcons.user, size: 36),
                          ),
                        )
                      : ColoredBox(
                          color: colors.muted,
                          child: const Icon(FLucideIcons.user, size: 36),
                        ),
                ),
              ),
            ),
            Column(
              spacing: 2,
              children: [
                Text(
                  'Person #$rank',
                  maxLines: 1,
                  overflow: .ellipsis,
                  style: typography.body.sm.copyWith(fontWeight: .w700),
                ),
                Text(
                  '$photoCount ${photoCount == 1 ? 'photo' : 'photos'}',
                  style: typography.body.xs.copyWith(color: colors.mutedForeground),
                ),
              ],
            ),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              alignment: .center,
              children: [
                if (widget.onNameCluster != null)
                  FButton(
                    variant: .primary,
                    size: .xs,
                    mainAxisSize: .min,
                    prefix: const Icon(FLucideIcons.userPlus, size: 12),
                    onPress: () => _openNameClusterDialog(context, clusterId, photoCount, avatarUrl),
                    child: const Text('Name'),
                  ),
                if (sampleUuids.isNotEmpty)
                  FButton(
                    variant: .outline,
                    size: .xs,
                    mainAxisSize: .min,
                    onPress: () =>
                        _openClusterPreviewDialog(context, clusterId, photoCount, sampleUuids),
                    child: const Text('Samples'),
                  ),
                if (widget.onSkipCluster != null)
                  FButton(
                    variant: .ghost,
                    size: .xs,
                    mainAxisSize: .min,
                    onPress: () => widget.onSkipCluster!(clusterId),
                    child: const Text('Skip'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _openClusterPreviewDialog(
    BuildContext context,
    String clusterId,
    int photoCount,
    List<String> sampleUuids,
  ) {
    showFDialog<void>(
      context: context,
      builder: (ctx, _, _) => FDialog(
        constraints: const BoxConstraints(minWidth: 420, maxWidth: 640),
        builder: (dCtx, _) => Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            mainAxisSize: .min,
            crossAxisAlignment: .stretch,
            spacing: 12,
            children: [
              Row(
                mainAxisAlignment: .spaceBetween,
                children: [
                  Text(
                    'Who is this? ($photoCount ${photoCount == 1 ? 'photo' : 'photos'})',
                    style: dCtx.theme.typography.display.sm.copyWith(fontWeight: .w700),
                  ),
                  FButton.icon(
                    variant: .ghost,
                    size: .xs,
                    onPress: () => Navigator.of(ctx).pop(),
                    child: const Icon(FLucideIcons.x, size: 16),
                  ),
                ],
              ),
              SizedBox(
                height: 280,
                child: GridView.builder(
                  itemCount: sampleUuids.length,
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 3,
                    crossAxisSpacing: 8,
                    mainAxisSpacing: 8,
                  ),
                  itemBuilder: (_, idx) {
                    final uid = sampleUuids[idx];
                    final url = widget.thumbnailUrlBuilder?.call(uid) ?? widget.faceUrlBuilder(uid);
                    return ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Image.network(url, fit: .cover),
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
                    onPress: () => Navigator.of(ctx).pop(),
                    child: const Text('Close'),
                  ),
                  if (widget.onNameCluster != null)
                    FButton(
                      variant: .primary,
                      size: .sm,
                      mainAxisSize: .min,
                      onPress: () {
                        Navigator.of(ctx).pop();
                        _openNameClusterDialog(
                          context,
                          clusterId,
                          photoCount,
                          widget.clusterAvatarUrlBuilder?.call(clusterId),
                        );
                      },
                      child: Text('Name All $photoCount Photos'),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _openNameClusterDialog(
    BuildContext context,
    String clusterId,
    int photoCount,
    String? avatarUrl,
  ) {
    final ctrl = TextEditingController();
    final existingNames = (widget.gallery?.people ?? const [])
        .where((p) => p.name != '_UNKNOWN_')
        .map((p) => p.displayName)
        .toList();

    showFDialog<void>(
      context: context,
      builder: (ctx, _, _) => StatefulBuilder(
        builder: (ctx, setModalState) => FDialog(
          constraints: const BoxConstraints(minWidth: 360, maxWidth: 460),
          builder: (dCtx, _) => Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: .min,
              crossAxisAlignment: .stretch,
              spacing: 12,
              children: [
                Row(
                  spacing: 12,
                  children: [
                    if (avatarUrl != null)
                      ClipOval(
                        child: SizedBox(
                          width: 64,
                          height: 64,
                          child: Image.network(avatarUrl, fit: .cover),
                        ),
                      ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: .start,
                        spacing: 2,
                        children: [
                          Text(
                            'Name This Face',
                            style: dCtx.theme.typography.display.sm.copyWith(fontWeight: .w700),
                          ),
                          Text(
                            'Tags all $photoCount ${photoCount == 1 ? 'photo' : 'photos'} of this person in one click!',
                            style: dCtx.theme.typography.body.xs.copyWith(
                              color: dCtx.theme.colors.mutedForeground,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                FTextField(
                  autofocus: true,
                  control: .managed(controller: ctrl),
                  hint: 'e.g. Sunil / Husband / Pati (use / or , for nicknames)',
                  onSubmit: (_) async {
                    final next = ctrl.text.trim();
                    if (next.isEmpty || next == '_UNKNOWN_') return;
                    Navigator.of(ctx).pop();
                    await widget.onNameCluster!(clusterId, next);
                  },
                ),
                if (existingNames.isNotEmpty)
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final n in existingNames.take(8))
                        FButton(
                          variant: .outline,
                          size: .xs,
                          mainAxisSize: .min,
                          onPress: () => setModalState(() => ctrl.text = n),
                          child: Text(n),
                        ),
                    ],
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
                        await widget.onNameCluster!(clusterId, next);
                      },
                      child: Text('Name All $photoCount'),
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

  void _openRenameDialog(BuildContext context, PersonProfile person) {
    final ctrl = TextEditingController(text: person.name);
    final aliasCtrl = TextEditingController(text: person.aliases.join(', '));
    showFDialog<void>(
      context: context,
      builder: (ctx, _, _) => FDialog(
        constraints: const BoxConstraints(minWidth: 360, maxWidth: 480),
        builder: (dCtx, _) => Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: .min,
            crossAxisAlignment: .stretch,
            spacing: 12,
            children: [
              Text(
                'Rename / Nicknames — "${person.displayName}"',
                style: dCtx.theme.typography.display.sm.copyWith(fontWeight: .w700),
              ),
              Text(
                'All nicknames work across Smart Search (e.g. "husband orange shirt"), Best Moments, Command Palette, and People filter.',
                style: dCtx.theme.typography.body.xs.copyWith(color: dCtx.theme.colors.mutedForeground),
              ),
              FTextField(
                label: const Text('Primary Name'),
                control: .managed(controller: ctrl),
                hint: 'e.g. Sunil',
              ),
              if (widget.onSetAliases != null)
                FTextField(
                  label: const Text('Also Known As / Nicknames (separate with / or ,)'),
                  control: .managed(controller: aliasCtrl),
                  hint: 'e.g. Husband, Pati, Hubby',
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
                      final aliasesText = aliasCtrl.text.trim();
                      Navigator.of(ctx).pop();
                      if (next != person.name && widget.onRenamePerson != null) {
                        await widget.onRenamePerson!(person.name, next);
                      }
                      if (widget.onSetAliases != null) {
                        await widget.onSetAliases!(next, aliasesText);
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
    );
  }
}
