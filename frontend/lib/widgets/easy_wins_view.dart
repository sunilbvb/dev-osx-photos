import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../models/photo_models.dart';

class EasyWinsView extends StatelessWidget {
  final EasyWinsOutcome? data;
  final List<PersonBirthday> birthdays;
  final List<PersonSummary> persons;
  final bool loading;
  final String Function(String uuid) thumbnailUrlBuilder;
  final ValueChanged<String> onOpenWinFilter;
  final VoidCallback onStartQuickClean;
  final VoidCallback onOpenTrashReview;
  final ValueChanged<String> onOpenBestMoments;
  final Future<void> Function(String name, int month, int day) onAddBirthday;
  final Future<void> Function(String name) onDeleteBirthday;
  final VoidCallback onRefresh;

  const EasyWinsView({
    required this.data,
    required this.birthdays,
    required this.persons,
    required this.loading,
    required this.thumbnailUrlBuilder,
    required this.onOpenWinFilter,
    required this.onStartQuickClean,
    required this.onOpenTrashReview,
    required this.onOpenBestMoments,
    required this.onAddBirthday,
    required this.onDeleteBirthday,
    required this.onRefresh,
    super.key,
  });

  void _openAddBirthdayDialog(BuildContext context) {
    final nameCtrl = TextEditingController();
    final monthCtrl = TextEditingController(text: '${DateTime.now().month}');
    final dayCtrl = TextEditingController(text: '${DateTime.now().day}');
    showFDialog<void>(
      context: context,
      builder: (ctx, _, _) => FDialog(
        constraints: const BoxConstraints(minWidth: 340, maxWidth: 440),
        builder: (context, _) => Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: .min,
            crossAxisAlignment: .stretch,
            spacing: 12,
            children: [
              Text(
                'Add Birthday Reminder',
                style: context.theme.typography.display.sm.copyWith(fontWeight: .w700),
              ),
              FTextField(
                control: .managed(controller: nameCtrl),
                label: const Text('Person Name'),
                hint: persons.isNotEmpty ? persons.first.name : 'e.g. Anjali Akka',
              ),
              Row(
                spacing: 8,
                children: [
                  Expanded(
                    child: FTextField(
                      control: .managed(controller: monthCtrl),
                      label: const Text('Month (1–12)'),
                    ),
                  ),
                  Expanded(
                    child: FTextField(
                      control: .managed(controller: dayCtrl),
                      label: const Text('Day (1–31)'),
                    ),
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
                      final name = nameCtrl.text.trim();
                      final m = int.tryParse(monthCtrl.text.trim()) ?? 0;
                      final d = int.tryParse(dayCtrl.text.trim()) ?? 0;
                      if (name.isEmpty || m < 1 || m > 12 || d < 1 || d > 31) return;
                      Navigator.of(ctx).pop();
                      await onAddBirthday(name, m, d);
                    },
                    child: const Text('Save Birthday'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.theme.colors;
    final typography = context.theme.typography;

    if (loading && data == null) {
      return const Center(child: FCircularProgress());
    }

    final d = data;
    final score = d?.healthScore ?? 100;
    final scoreColor = score >= 80
        ? const Color(0xFF10B981)
        : score >= 60
            ? const Color(0xFFF59E0B)
            : const Color(0xFFEF4444);

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: .stretch,
        spacing: 14,
        children: [
          FCard(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Wrap(
                spacing: 18,
                runSpacing: 14,
                alignment: .spaceBetween,
                crossAxisAlignment: .center,
                children: [
                  Row(
                    mainAxisSize: .min,
                    spacing: 14,
                    children: [
                      Container(
                        width: 68,
                        height: 68,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(color: scoreColor, width: 4),
                        ),
                        child: Center(
                          child: Text(
                            '$score',
                            style: typography.display.sm.copyWith(
                              fontWeight: .w800,
                              color: scoreColor,
                            ),
                          ),
                        ),
                      ),
                      Flexible(
                        child: Column(
                          crossAxisAlignment: .start,
                          spacing: 3,
                          children: [
                            Text(
                              'Library Health: ${d?.healthLabel ?? 'Good'}',
                              style: typography.display.sm.copyWith(fontWeight: .w700),
                            ),
                            Text(
                              '${d?.totalItems ?? 0} items • ${formatBytes(d?.totalBytes ?? 0)} total • '
                              '${formatBytes(d?.potentialSavingsBytes ?? 0)} easy space to free',
                              style: typography.body.xs.copyWith(color: colors.mutedForeground),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FButton(
                        variant: .primary,
                        size: .sm,
                        mainAxisSize: .min,
                        prefix: const Icon(Icons.bolt, size: 15),
                        onPress: onStartQuickClean,
                        child: const Text('Start Quick Clean'),
                      ),
                      FButton(
                        variant: .outline,
                        size: .sm,
                        mainAxisSize: .min,
                        prefix: const Icon(FLucideIcons.trash2, size: 14),
                        onPress: onOpenTrashReview,
                        child: const Text('Review Trash'),
                      ),
                      FButton.icon(
                        variant: .ghost,
                        size: .sm,
                        semanticsLabel: 'Refresh Easy Wins',
                        onPress: onRefresh,
                        child: const Icon(FLucideIcons.refreshCw, size: 15),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          Text('Easy Wins (Recommended Next Steps)', style: typography.body.md.copyWith(fontWeight: .w700)),
          if ((d?.wins ?? const []).isEmpty)
            FCard(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  'Your library looks spotless! No obvious clutter found.',
                  style: typography.body.sm.copyWith(color: colors.mutedForeground),
                ),
              ),
            )
          else
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final win in d!.wins)
                  SizedBox(
                    width: 310,
                    child: FCard(
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: .start,
                          spacing: 8,
                          children: [
                            Row(
                              mainAxisAlignment: .spaceBetween,
                              children: [
                                FBadge(
                                  variant: win.tone == 'warning'
                                      ? .destructive
                                      : win.tone == 'success'
                                          ? .primary
                                          : .secondary,
                                  child: Text('${win.itemCount} item(s)'),
                                ),
                                if (win.estimatedBytes > 0)
                                  Text(
                                    formatBytes(win.estimatedBytes),
                                    style: typography.body.xs.copyWith(fontWeight: .w700),
                                  ),
                              ],
                            ),
                            Text(win.title, style: typography.body.sm.copyWith(fontWeight: .w700)),
                            Text(
                              win.description,
                              style: typography.body.xs.copyWith(color: colors.mutedForeground),
                            ),
                            FButton(
                              variant: .outline,
                              size: .xs,
                              mainAxisSize: .min,
                              onPress: () => onOpenWinFilter(win.filterKey),
                              child: Text(win.actionLabel),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          const SizedBox(height: 4),
          Row(
            mainAxisAlignment: .spaceBetween,
            children: [
              Text('Upcoming Birthdays (Status Picks)', style: typography.body.md.copyWith(fontWeight: .w700)),
              FButton(
                variant: .outline,
                size: .xs,
                mainAxisSize: .min,
                prefix: const Icon(FLucideIcons.plus, size: 13),
                onPress: () => _openAddBirthdayDialog(context),
                child: const Text('Add Birthday'),
              ),
            ],
          ),
          if (birthdays.isEmpty)
            FCard(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Text(
                  'Save birthdays for friends & family so you can jump straight to their Best Moments for WhatsApp Status!',
                  style: typography.body.xs.copyWith(color: colors.mutedForeground),
                ),
              ),
            )
          else
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final b in birthdays)
                  SizedBox(
                    width: 260,
                    child: FCard(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Row(
                          spacing: 10,
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(20),
                              child: SizedBox(
                                width: 40,
                                height: 40,
                                child: b.sampleUuid == null || thumbnailUrlBuilder(b.sampleUuid!).isEmpty
                                    ? ColoredBox(
                                        color: colors.muted,
                                        child: Icon(FLucideIcons.user, size: 18, color: colors.mutedForeground),
                                      )
                                    : Image.network(
                                        thumbnailUrlBuilder(b.sampleUuid!),
                                        fit: .cover,
                                        errorBuilder: (_, _, _) => ColoredBox(
                                          color: colors.muted,
                                          child: Icon(FLucideIcons.user, size: 18, color: colors.mutedForeground),
                                        ),
                                      ),
                              ),
                            ),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: .start,
                                spacing: 2,
                                children: [
                                  Text(
                                    b.name,
                                    maxLines: 1,
                                    overflow: .ellipsis,
                                    style: typography.body.sm.copyWith(fontWeight: .w700),
                                  ),
                                  Text(
                                    b.daysUntil == 0
                                        ? 'Today! 🎉'
                                        : 'In ${b.daysUntil} day(s) (${b.month}/${b.day})',
                                    style: typography.body.xs.copyWith(
                                      color: b.daysUntil <= 7 ? colors.primary : colors.mutedForeground,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            FButton.icon(
                              variant: .secondary,
                              size: .xs,
                              semanticsLabel: 'Best Moments',
                              onPress: () => onOpenBestMoments(b.name),
                              child: const Icon(FLucideIcons.sparkles, size: 13),
                            ),
                            FButton.icon(
                              variant: .ghost,
                              size: .xs,
                              semanticsLabel: 'Remove birthday',
                              onPress: () => onDeleteBirthday(b.name),
                              child: const Icon(FLucideIcons.x, size: 13),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}
