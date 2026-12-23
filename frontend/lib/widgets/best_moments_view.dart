import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../models/photo_models.dart';

class BestMomentsView extends StatefulWidget {
  final List<PersonSummary> persons;
  final BestPhotosOutcome? outcome;
  final String selectedPerson;
  final bool loading;
  final String Function(String uuid) thumbnailUrlBuilder;
  final ValueChanged<String> onSearchPerson;
  final void Function(List<PhotoItem> items, int index) onInspectItem;
  final ValueChanged<String> onOpenInPhotos;
  final Future<void> Function(String uuid, String status) onSetTriage;

  const BestMomentsView({
    required this.persons,
    required this.outcome,
    required this.selectedPerson,
    required this.loading,
    required this.thumbnailUrlBuilder,
    required this.onSearchPerson,
    required this.onInspectItem,
    required this.onOpenInPhotos,
    required this.onSetTriage,
    super.key,
  });

  @override
  State<BestMomentsView> createState() => _BestMomentsViewState();
}

class _BestMomentsViewState extends State<BestMomentsView> {
  late final TextEditingController _personController =
      TextEditingController(text: widget.selectedPerson);

  @override
  void didUpdateWidget(covariant BestMomentsView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedPerson != widget.selectedPerson &&
        _personController.text != widget.selectedPerson) {
      _personController.text = widget.selectedPerson;
    }
  }

  @override
  void dispose() {
    _personController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.theme.colors;
    final typography = context.theme.typography;
    final picks = widget.outcome?.picks ?? const [];
    final pickItems = picks.map((p) => p.item).toList();

    return Column(
      crossAxisAlignment: .stretch,
      spacing: 12,
      children: [
        FCard(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: .start,
              spacing: 10,
              children: [
                Text(
                  'Best Moments & Status Picks',
                  style: typography.display.sm.copyWith(fontWeight: .w700),
                ),
                Text(
                  'Pick anyone (e.g. for a birthday, WhatsApp status, or profile photo) to instantly surface their sharpest, smiling, well-lit photos — automatically filtering out blinks, dark shots, and blurry frames.',
                  style: typography.body.xs.copyWith(color: colors.mutedForeground),
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: .center,
                  children: [
                    SizedBox(
                      width: 280,
                      child: FTextField(
                        size: .sm,
                        control: .managed(controller: _personController),
                        hint: 'Search person name (e.g. Anjali)...',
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
                    if (widget.selectedPerson.isNotEmpty)
                      FButton(
                        variant: .outline,
                        size: .sm,
                        mainAxisSize: .min,
                        onPress: () {
                          _personController.clear();
                          widget.onSearchPerson('');
                        },
                        child: const Text('Show All People'),
                      ),
                  ],
                ),
                if (widget.persons.isNotEmpty)
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    crossAxisAlignment: .center,
                    children: [
                      Text(
                        'People:',
                        style: typography.body.xs.copyWith(color: colors.mutedForeground),
                      ),
                      for (final p in widget.persons.take(14))
                        FButton(
                          variant: widget.selectedPerson.toLowerCase() == p.name.toLowerCase()
                              ? .secondary
                              : .outline,
                          size: .xs,
                          mainAxisSize: .min,
                          onPress: () {
                            _personController.text = p.name;
                            widget.onSearchPerson(p.name);
                          },
                          child: Text('${p.name} (${p.totalCount})'),
                        ),
                    ],
                  ),
              ],
            ),
          ),
        ),
        if (widget.outcome != null && !widget.loading)
          Text(
            'Top ${picks.length} pick(s) for "${widget.outcome!.person}" from ${widget.outcome!.totalCandidates} candidate photo(s)',
            style: typography.body.xs.copyWith(color: colors.mutedForeground),
          ),
        Expanded(
          child: widget.loading
              ? const Center(child: FCircularProgress())
              : picks.isEmpty
                  ? Center(
                      child: Text(
                        'No matching photos found for this person yet.',
                        style: typography.body.sm.copyWith(color: colors.mutedForeground),
                      ),
                    )
                  : LayoutBuilder(
                      builder: (context, constraints) {
                        final cols = (constraints.maxWidth / 250).floor().clamp(1, 5);
                        return GridView.builder(
                          itemCount: picks.length,
                          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: cols,
                            crossAxisSpacing: 12,
                            mainAxisSpacing: 12,
                            childAspectRatio: 0.78,
                          ),
                          itemBuilder: (context, idx) {
                            final pick = picks[idx];
                            final item = pick.item;
                            return FCard(
                              child: Column(
                                crossAxisAlignment: .stretch,
                                children: [
                                  Expanded(
                                    child: FTappable(
                                      onPress: () => widget.onInspectItem(pickItems, idx),
                                      child: Stack(
                                        fit: .expand,
                                        children: [
                                          ClipRRect(
                                            borderRadius: const BorderRadius.vertical(
                                              top: Radius.circular(8),
                                            ),
                                            child: Image.network(
                                              widget.thumbnailUrlBuilder(item.uuid),
                                              fit: .cover,
                                              errorBuilder: (_, _, _) => ColoredBox(
                                                color: colors.muted,
                                                child: const Icon(FLucideIcons.image, size: 28),
                                              ),
                                            ),
                                          ),
                                          Positioned(
                                            top: 8,
                                            left: 8,
                                            child: FBadge(
                                              variant: .primary,
                                              child: Text('${pick.beautyScore}/100'),
                                            ),
                                          ),
                                          if (item.isFavorite)
                                            const Positioned(
                                              top: 8,
                                              right: 8,
                                              child: Icon(Icons.favorite, size: 18, color: Colors.redAccent),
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
                                          '${formatShortDate(item.dateIso)} • ${item.persons.take(2).join(', ')}',
                                          maxLines: 1,
                                          overflow: .ellipsis,
                                          style: typography.body.xs.copyWith(
                                            color: colors.mutedForeground,
                                          ),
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
                                                variant: item.triageStatus == 'keep'
                                                    ? .primary
                                                    : .outline,
                                                size: .xs,
                                                onPress: () => widget.onSetTriage(item.uuid, 'keep'),
                                                child: const Text('Keep'),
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
                          },
                        );
                      },
                    ),
        ),
      ],
    );
  }
}
