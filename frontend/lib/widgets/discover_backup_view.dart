import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../models/photo_models.dart';

class DiscoverBackupView extends StatefulWidget {
  final OnThisDayOutcome? onThisDay;
  final List<PlaceSummary> places;
  final StorageForecast? forecast;
  final VaultDocsOutcome? vaultDocs;
  final BackupPlanOutcome? backupPlan;
  final bool loading;
  final String Function(String uuid) thumbnailUrlBuilder;
  final ValueChanged<String> onSelectPlace;
  final void Function(List<PhotoItem> items, int index) onInspectItem;
  final Future<void> Function(String destDir) onCheckBackupPlan;
  final Future<void> Function(String destDir) onRunBackup;
  final Future<void> Function(String destDir) onBackupVault;

  const DiscoverBackupView({
    this.onThisDay,
    this.places = const [],
    this.forecast,
    this.vaultDocs,
    this.backupPlan,
    required this.loading,
    required this.thumbnailUrlBuilder,
    required this.onSelectPlace,
    required this.onInspectItem,
    required this.onCheckBackupPlan,
    required this.onRunBackup,
    required this.onBackupVault,
    super.key,
  });

  @override
  State<DiscoverBackupView> createState() => _DiscoverBackupViewState();
}

class _DiscoverBackupViewState extends State<DiscoverBackupView> {
  final TextEditingController _destCtrl =
      TextEditingController(text: '~/Desktop/dev-osx-photos-backup');
  final TextEditingController _vaultCtrl =
      TextEditingController(text: '~/Desktop/dev-osx-photos-vault');
  bool _busy = false;

  @override
  void dispose() {
    _destCtrl.dispose();
    _vaultCtrl.dispose();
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
          _buildForecastCard(context),
          _buildOnThisDayCard(context),
          _buildPlacesCard(context),
          _buildBackupCard(context),
          _buildVaultCard(context),
          const SizedBox(height: 16),
        ],
      ),
    );
  }

  Widget _buildForecastCard(BuildContext context) {
    final fc = widget.forecast;
    final colors = context.theme.colors;
    final typography = context.theme.typography;
    if (fc == null) return const SizedBox.shrink();

    final ratio = fc.nextTierBytes > 0
        ? (fc.currentBytes / fc.nextTierBytes).clamp(0.0, 1.0)
        : 0.0;

    return FCard(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: .start,
          spacing: 10,
          children: [
            Wrap(
              spacing: 10,
              runSpacing: 6,
              alignment: .spaceBetween,
              crossAxisAlignment: .center,
              children: [
                Text(
                  'Storage Forecast & Monthly Trend',
                  style: typography.display.sm.copyWith(fontWeight: .w700),
                ),
                FBadge(
                  variant: .secondary,
                  child: Text(
                    fc.monthsUntilFull != null
                        ? '~${fc.monthsUntilFull} mo until ${fc.nextTierLabel}'
                        : 'Target tier: ${fc.nextTierLabel}',
                  ),
                ),
              ],
            ),
            Text(
              'Current: ${formatBytes(fc.currentBytes)} / ${fc.nextTierLabel} • '
              'Avg growth: ${formatBytes(fc.avgMonthlyBytes)}/month',
              style: typography.body.xs.copyWith(color: colors.mutedForeground),
            ),
            FDeterminateProgress(value: ratio),
            if (fc.monthlyTrend.isNotEmpty)
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final pt in fc.monthlyTrend.take(6))
                    FBadge(
                      variant: .outline,
                      child: Text('${pt.month}: +${formatBytes(pt.addedBytes)} (${pt.count})'),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildOnThisDayCard(BuildContext context) {
    final otd = widget.onThisDay;
    final colors = context.theme.colors;
    final typography = context.theme.typography;

    return FCard(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: .start,
          spacing: 10,
          children: [
            Text(
              'On This Day Throwbacks${otd != null && otd.monthDay.isNotEmpty ? ' (${otd.monthDay})' : ''}',
              style: typography.display.sm.copyWith(fontWeight: .w700),
            ),
            if (otd == null || otd.groups.isEmpty)
              Text(
                'No throwback photos found for today’s date in previous years yet.',
                style: typography.body.xs.copyWith(color: colors.mutedForeground),
              )
            else
              for (final group in otd.groups.take(4)) ...[
                Text(
                  '${group.year} (${group.items.length} photo(s))',
                  style: typography.body.sm.copyWith(fontWeight: .w600),
                ),
                SizedBox(
                  height: 96,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: group.items.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 8),
                    itemBuilder: (ctx, idx) {
                      final item = group.items[idx];
                      return FTappable(
                        onPress: () => widget.onInspectItem(group.items, idx),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: AspectRatio(
                            aspectRatio: 1,
                            child: Image.network(
                              widget.thumbnailUrlBuilder(item.uuid),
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

  Widget _buildPlacesCard(BuildContext context) {
    final colors = context.theme.colors;
    final typography = context.theme.typography;

    return FCard(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: .start,
          spacing: 10,
          children: [
            Text(
              'Places & Locations (${widget.places.length})',
              style: typography.display.sm.copyWith(fontWeight: .w700),
            ),
            if (widget.places.isEmpty)
              Text(
                'No GPS place metadata available in the current scan.',
                style: typography.body.xs.copyWith(color: colors.mutedForeground),
              )
            else
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final p in widget.places.take(16))
                    FButton(
                      variant: .outline,
                      size: .xs,
                      mainAxisSize: .min,
                      onPress: () => widget.onSelectPlace(p.placeName),
                      child: Text(
                        '${p.placeName} • ${p.count} (${formatBytes(p.totalBytes)})',
                      ),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildBackupCard(BuildContext context) {
    final colors = context.theme.colors;
    final typography = context.theme.typography;
    final plan = widget.backupPlan;

    return FCard(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: .start,
          spacing: 10,
          children: [
            Text(
              'Incremental SSD / Folder Backup (YYYY/MM)',
              style: typography.display.sm.copyWith(fontWeight: .w700),
            ),
            Text(
              'Copies only new or unbacked-up items into an organized YYYY/MM/ folder without modifying Apple Photos.',
              style: typography.body.xs.copyWith(color: colors.mutedForeground),
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: .end,
              children: [
                SizedBox(
                  width: 320,
                  child: FTextField(
                    size: .sm,
                    label: const Text('Backup Destination Folder'),
                    control: .managed(controller: _destCtrl),
                  ),
                ),
                FButton(
                  variant: .outline,
                  size: .sm,
                  mainAxisSize: .min,
                  onPress: _busy ? null : () => _run(() => widget.onCheckBackupPlan(_destCtrl.text.trim())),
                  child: const Text('Check Unbacked-Up'),
                ),
                FButton(
                  variant: .primary,
                  size: .sm,
                  mainAxisSize: .min,
                  prefix: const Icon(FLucideIcons.hardDrive, size: 14),
                  onPress: _busy ? null : () => _run(() => widget.onRunBackup(_destCtrl.text.trim())),
                  child: const Text('Run Backup Batch'),
                ),
              ],
            ),
            if (plan != null)
              Text(
                '${plan.unbackedCount} unbacked-up item(s) (${formatBytes(plan.unbackedBytes)}) • '
                '${plan.alreadyBackedCount} already backed up to this destination.',
                style: typography.body.xs.copyWith(color: colors.mutedForeground),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildVaultCard(BuildContext context) {
    final colors = context.theme.colors;
    final typography = context.theme.typography;
    final vault = widget.vaultDocs;

    return FCard(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: .start,
          spacing: 10,
          children: [
            Text(
              'Protected Vault — Sensitive Docs & Receipts',
              style: typography.display.sm.copyWith(fontWeight: .w700),
            ),
            Text(
              vault != null
                  ? '${vault.totalCount} protected doc(s) detected (${formatBytes(vault.totalBytes)}) — IDs, passports, receipts & tickets.'
                  : 'Run AI / OCR to detect sensitive documents automatically.',
              style: typography.body.xs.copyWith(color: colors.mutedForeground),
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: .end,
              children: [
                SizedBox(
                  width: 320,
                  child: FTextField(
                    size: .sm,
                    label: const Text('Docs Backup Folder'),
                    control: .managed(controller: _vaultCtrl),
                  ),
                ),
                FButton(
                  variant: .secondary,
                  size: .sm,
                  mainAxisSize: .min,
                  prefix: const Icon(FLucideIcons.shieldCheck, size: 14),
                  onPress: _busy ? null : () => _run(() => widget.onBackupVault(_vaultCtrl.text.trim())),
                  child: const Text('Backup Docs Folder'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
