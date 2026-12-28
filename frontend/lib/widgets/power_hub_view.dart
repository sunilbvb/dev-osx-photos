import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../models/photo_models.dart';
import '../services/api_client.dart';
import '../services/file_download.dart';

class PowerHubView extends StatefulWidget {
  final PhotosApiClient api;
  final ValueChanged<String> onOpenMoodInTriage;
  final VoidCallback onOpenAlbumSuggestions;
  final Future<void> Function(List<String> uuids, String status) onBatchTriage;

  const PowerHubView({
    required this.api,
    required this.onOpenMoodInTriage,
    required this.onOpenAlbumSuggestions,
    required this.onBatchTriage,
    super.key,
  });

  @override
  State<PowerHubView> createState() => _PowerHubViewState();
}

class _PowerHubViewState extends State<PowerHubView> {
  String _tab = 'wrapped'; // wrapped | cloud | rules | receipts | safety | mood
  bool _busy = false;
  String? _statusMsg;

  // Wrapped
  final TextEditingController _yearCtrl = TextEditingController(text: '2025');
  Map<String, dynamic>? _wrapped;

  // Cloud Backup & Drift
  List<Map<String, dynamic>> _cloudTargets = const [];
  final TextEditingController _cloudDirCtrl = TextEditingController(text: '~/Desktop/dev-osx-photos-cloud-backup');
  Map<String, dynamic>? _cloudPlan;
  Map<String, dynamic>? _driftResult;

  // Rules & Auto-Organize
  List<Map<String, dynamic>> _rules = const [];
  final TextEditingController _ruleNameCtrl = TextEditingController();
  final TextEditingController _ruleMinMbCtrl = TextEditingController(text: '50');
  Map<String, dynamic>? _lastRuleRun;
  Map<String, dynamic>? _autoPlan;

  // Receipts & Family Pack
  Map<String, dynamic>? _expenses;
  final TextEditingController _recipientCtrl = TextEditingController(text: 'Mom');
  final TextEditingController _packPersonCtrl = TextEditingController();
  Map<String, dynamic>? _familyResult;

  // Quarantine / Exact Duplicates / Heavy Live
  Map<String, dynamic>? _quarantine;
  Map<String, dynamic>? _exactDups;
  Map<String, dynamic>? _heavyLive;

  // Mood & Reel
  String _mood = 'warm_sunset';
  Map<String, dynamic>? _moodRes;
  final TextEditingController _reelTitleCtrl = TextEditingController(text: '2025 Memories Reel');
  Map<String, dynamic>? _reelRes;

  @override
  void initState() {
    super.initState();
    _loadTab('wrapped');
  }

  @override
  void dispose() {
    _yearCtrl.dispose();
    _cloudDirCtrl.dispose();
    _ruleNameCtrl.dispose();
    _ruleMinMbCtrl.dispose();
    _recipientCtrl.dispose();
    _packPersonCtrl.dispose();
    _reelTitleCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadTab(String tab) async {
    setState(() {
      _tab = tab;
      _busy = true;
      _statusMsg = null;
    });
    try {
      if (tab == 'wrapped') {
        _wrapped = await widget.api.getWrapped(_yearCtrl.text.trim().isEmpty ? '2025' : _yearCtrl.text.trim());
      } else if (tab == 'cloud') {
        _cloudTargets = await widget.api.getCloudTargets();
        if (_cloudTargets.isNotEmpty) {
          final firstExisting = _cloudTargets.firstWhere(
            (t) => t['exists'] == true,
            orElse: () => _cloudTargets.first,
          );
          _cloudDirCtrl.text = firstExisting['path']?.toString() ?? _cloudDirCtrl.text;
        }
      } else if (tab == 'rules') {
        _rules = await widget.api.listCustomRules();
        _autoPlan = await widget.api.getAutoOrganizePlan();
      } else if (tab == 'receipts') {
        _expenses = await widget.api.getReceiptExpenses();
      } else if (tab == 'safety') {
        final results = await Future.wait([
          widget.api.getQuarantine(),
          widget.api.getExactDuplicates(),
          widget.api.getHeavyLivePhotos(),
        ]);
        _quarantine = results[0];
        _exactDups = results[1];
        _heavyLive = results[2];
      } else if (tab == 'mood') {
        _moodRes = await widget.api.searchMood(_mood);
      }
    } catch (e) {
      _statusMsg = 'Error: $e';
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.theme.colors;
    final typography = context.theme.typography;

    return Align(
      alignment: Alignment.topCenter,
      child: SingleChildScrollView(
        child: Column(
        crossAxisAlignment: .stretch,
        spacing: 14,
        children: [
          FCard(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: .start,
                spacing: 10,
                children: [
                  Text(
                    'Next-Gen Photo OS (Phase 15)',
                    style: typography.display.sm.copyWith(fontWeight: .w700),
                  ),
                  Text(
                    'Year Wrapped, Cloud Backup & Drift, Custom Rules, Receipt Expenses, Quarantine, Exact Duplicates, Live Photo Space-Saver, Mood Search & MP4 Reel Export.',
                    style: typography.body.xs.copyWith(color: colors.mutedForeground),
                  ),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final (key, label) in const [
                        ('wrapped', 'Year Wrapped'),
                        ('cloud', 'Cloud Backup & Drift'),
                        ('rules', 'Auto-Organize & Rules'),
                        ('receipts', 'Receipts & Family Pack'),
                        ('safety', 'Quarantine & Duplicates'),
                        ('mood', 'Mood & MP4 Reel'),
                      ])
                        FButton(
                          variant: _tab == key ? .primary : .outline,
                          size: .xs,
                          mainAxisSize: .min,
                          onPress: () => _loadTab(key),
                          child: Text(label),
                        ),
                    ],
                  ),
                  if (_statusMsg != null)
                    Text(
                      _statusMsg!,
                      style: typography.body.xs.copyWith(
                        color: _statusMsg!.startsWith('Error:') ? colors.destructive : colors.primary,
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (_busy)
            const Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: FCircularProgress()),
            )
          else
            switch (_tab) {
              'wrapped' => _buildWrapped(context),
              'cloud' => _buildCloud(context),
              'rules' => _buildRules(context),
              'receipts' => _buildReceipts(context),
              'safety' => _buildSafety(context),
              _ => _buildMood(context),
            },
        ],
      ),
      ),
    );
  }

  Widget _buildWrapped(BuildContext context) {
    final w = _wrapped;
    final colors = context.theme.colors;
    final typography = context.theme.typography;
    final year = _yearCtrl.text.trim().isEmpty ? '2025' : _yearCtrl.text.trim();
    return FCard(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: .start,
          spacing: 12,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: .center,
              children: [
                SizedBox(
                  width: 110,
                  child: FTextField(control: .managed(controller: _yearCtrl), hint: '2025'),
                ),
                FButton(
                  variant: .primary,
                  size: .sm,
                  mainAxisSize: .min,
                  onPress: () => _loadTab('wrapped'),
                  child: const Text('Build Wrapped'),
                ),
                FButton(
                  variant: .outline,
                  size: .sm,
                  mainAxisSize: .min,
                  prefix: const Icon(FLucideIcons.download, size: 14),
                  onPress: () => triggerBrowserDownload(
                    widget.api.wrappedCardUrl(year),
                    filename: 'wrapped_$year.png',
                  ),
                  child: const Text('Download Wrapped PNG'),
                ),
              ],
            ),
            if (w != null)
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  _statPill(context, 'Total Moments', '${w['total_items'] ?? 0}'),
                  _statPill(context, 'Photos / Videos', '${w['photo_count'] ?? 0} / ${w['video_count'] ?? 0}'),
                  _statPill(context, 'Size', formatBytes((w['total_bytes'] as num?)?.toInt() ?? 0)),
                  _statPill(context, 'Favorites', '${w['favorite_count'] ?? 0}'),
                  _statPill(context, 'Top Person', '${w['top_person'] ?? '—'}'),
                  _statPill(context, 'Top Place', '${w['top_place'] ?? '—'}'),
                  _statPill(context, 'Busiest Month', '${w['busiest_month'] ?? '—'}'),
                ],
              ),
            if (w != null && (w['highlights'] as List? ?? const []).isEmpty)
              Text(
                'No items found for $year.',
                style: typography.body.xs.copyWith(color: colors.mutedForeground),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildCloud(BuildContext context) {
    final typography = context.theme.typography;
    final colors = context.theme.colors;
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
                Text('Cloud Backup Targets (iCloud Drive, Google Drive, OneDrive, Dropbox, SSD)', style: typography.body.sm.copyWith(fontWeight: .w700)),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final t in _cloudTargets)
                      FButton(
                        variant: _cloudDirCtrl.text == t['path'] ? .primary : .outline,
                        size: .xs,
                        mainAxisSize: .min,
                        onPress: () => setState(() => _cloudDirCtrl.text = t['path'].toString()),
                        child: Text('${t['name']}${t['exists'] == true ? ' ✓' : ''}'),
                      ),
                  ],
                ),
                FTextField(
                  control: .managed(controller: _cloudDirCtrl),
                  label: const Text('Backup Destination Folder'),
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FButton(
                      variant: .outline,
                      size: .sm,
                      mainAxisSize: .min,
                      onPress: () async {
                        final res = await widget.api.planCloudBackup(_cloudDirCtrl.text.trim());
                        if (mounted) setState(() => _cloudPlan = res);
                      },
                      child: const Text('Preview Backup Plan'),
                    ),
                    FButton(
                      variant: .primary,
                      size: .sm,
                      mainAxisSize: .min,
                      onPress: () async {
                        setState(() => _busy = true);
                        try {
                          final res = await widget.api.runCloudBackup(_cloudDirCtrl.text.trim(), limit: 100);
                          if (mounted) setState(() => _statusMsg = res['message']?.toString());
                        } finally {
                          if (mounted) setState(() => _busy = false);
                        }
                      },
                      child: const Text('Run Incremental Cloud Backup'),
                    ),
                    FButton(
                      variant: .secondary,
                      size: .sm,
                      mainAxisSize: .min,
                      onPress: () async {
                        final res = await widget.api.checkBackupDrift(_cloudDirCtrl.text.trim());
                        if (mounted) setState(() => _driftResult = res);
                      },
                      child: const Text('Check Backup Drift'),
                    ),
                  ],
                ),
                if (_cloudPlan != null)
                  Text(
                    'Pending: ${_cloudPlan!['pending_count']} item(s) (${formatBytes((_cloudPlan!['pending_bytes'] as num?)?.toInt() ?? 0)}) • Already backed up: ${_cloudPlan!['already_backed_up']}',
                    style: typography.body.xs.copyWith(color: colors.primary),
                  ),
                if (_driftResult != null)
                  Text(
                    'Drift audit — Library: ${_driftResult!['library_count']} • Present on backup: ${_driftResult!['present_count']} • Missing: ${(_driftResult!['missing_from_backup'] as List).length} • Extra on disk: ${(_driftResult!['extra_on_disk'] as List).length}',
                    style: typography.body.xs.copyWith(color: colors.mutedForeground),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildRules(BuildContext context) {
    final typography = context.theme.typography;
    final colors = context.theme.colors;
    return Column(
      crossAxisAlignment: .stretch,
      spacing: 12,
      children: [
        if (_autoPlan != null)
          FCard(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Wrap(
                spacing: 12,
                runSpacing: 8,
                alignment: .spaceBetween,
                crossAxisAlignment: .center,
                children: [
                  Text(
                    'Auto-Organize Plan: ${_autoPlan!['proposed_albums']} album(s) covering ${_autoPlan!['covered_items']} of ${_autoPlan!['total_un_albumed']} un-albumed photos.',
                    style: typography.body.sm.copyWith(fontWeight: .w600),
                  ),
                  FButton(
                    variant: .primary,
                    size: .xs,
                    mainAxisSize: .min,
                    onPress: widget.onOpenAlbumSuggestions,
                    child: const Text('Review & Approve Albums'),
                  ),
                ],
              ),
            ),
          ),
        FCard(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: .start,
              spacing: 10,
              children: [
                Text('Custom Cleanup Rules Builder', style: typography.body.sm.copyWith(fontWeight: .w700)),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: .center,
                  children: [
                    SizedBox(
                      width: 220,
                      child: FTextField(control: .managed(controller: _ruleNameCtrl), hint: 'Rule name (e.g. Videos > 50 MB)'),
                    ),
                    SizedBox(
                      width: 90,
                      child: FTextField(control: .managed(controller: _ruleMinMbCtrl), hint: 'Min MB'),
                    ),
                    FButton(
                      variant: .primary,
                      size: .sm,
                      mainAxisSize: .min,
                      onPress: () async {
                        final name = _ruleNameCtrl.text.trim();
                        if (name.isEmpty) return;
                        final mb = double.tryParse(_ruleMinMbCtrl.text.trim()) ?? 0;
                        await widget.api.createCustomRule(name, {'min_mb': mb, 'exclude_favorites': true, 'exclude_docs': true});
                        _ruleNameCtrl.clear();
                        await _loadTab('rules');
                      },
                      child: const Text('Save Rule'),
                    ),
                  ],
                ),
                for (final r in _rules)
                  Row(
                    spacing: 8,
                    children: [
                      Expanded(
                        child: Text(
                          '${r['name']}  •  ${r['conditions']}',
                          maxLines: 1,
                          overflow: .ellipsis,
                          style: typography.body.xs,
                        ),
                      ),
                      FButton(
                        variant: .outline,
                        size: .xs,
                        mainAxisSize: .min,
                        onPress: () async {
                          final res = await widget.api.runCustomRule((r['id'] as num).toInt());
                          if (mounted) setState(() => _lastRuleRun = res);
                        },
                        child: const Text('Preview Matches'),
                      ),
                      FButton.icon(
                        variant: .ghost,
                        size: .xs,
                        onPress: () async {
                          await widget.api.deleteCustomRule((r['id'] as num).toInt());
                          await _loadTab('rules');
                        },
                        child: const Icon(FLucideIcons.x, size: 12),
                      ),
                    ],
                  ),
                if (_lastRuleRun != null)
                  Wrap(
                    spacing: 8,
                    crossAxisAlignment: .center,
                    children: [
                      Text(
                        'Rule "${_lastRuleRun!['rule_name']}" matched ${_lastRuleRun!['matched_count']} item(s) (${formatBytes((_lastRuleRun!['matched_bytes'] as num?)?.toInt() ?? 0)})',
                        style: typography.body.xs.copyWith(color: colors.primary),
                      ),
                      if (((_lastRuleRun!['uuids'] as List?) ?? const []).isNotEmpty)
                        FButton(
                          variant: .destructive,
                          size: .xs,
                          mainAxisSize: .min,
                          onPress: () async {
                            final uuids = (_lastRuleRun!['uuids'] as List).map((e) => e.toString()).toList();
                            await widget.onBatchTriage(uuids, 'trash');
                            if (mounted) setState(() => _statusMsg = 'Marked ${uuids.length} rule match(es) as Trash.');
                          },
                          child: const Text('Mark Matches Trash'),
                        ),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildReceipts(BuildContext context) {
    final typography = context.theme.typography;
    final colors = context.theme.colors;
    final rows = (_expenses?['rows'] as List? ?? const []);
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
                  spacing: 10,
                  alignment: .spaceBetween,
                  crossAxisAlignment: .center,
                  children: [
                    Text(
                      'Receipt & Expense Extractor (${_expenses?['receipt_count'] ?? 0} receipts • Total ${_expenses?['total_amount'] ?? 0})',
                      style: typography.body.sm.copyWith(fontWeight: .w700),
                    ),
                    FButton(
                      variant: .outline,
                      size: .xs,
                      mainAxisSize: .min,
                      prefix: const Icon(FLucideIcons.download, size: 12),
                      onPress: () => triggerBrowserDownload(widget.api.expensesExportUrl(), filename: 'receipt_expenses.csv'),
                      child: const Text('Download CSV'),
                    ),
                  ],
                ),
                if (rows.isEmpty)
                  Text('No currency amounts detected in OCR text yet. Run OCR on receipt photos first.', style: typography.body.xs.copyWith(color: colors.mutedForeground))
                else
                  for (final r in rows.take(15))
                    Text(
                      '${r['date_iso']}  •  ${r['vendor']}  •  ${r['currency']} ${r['amount']}',
                      style: typography.body.xs,
                    ),
              ],
            ),
          ),
        ),
        FCard(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: .start,
              spacing: 10,
              children: [
                Text('Family Photo Pack (Zero-Duplicate Incremental Share)', style: typography.body.sm.copyWith(fontWeight: .w700)),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    SizedBox(width: 160, child: FTextField(control: .managed(controller: _recipientCtrl), hint: 'Recipient (e.g. Mom)')),
                    SizedBox(width: 180, child: FTextField(control: .managed(controller: _packPersonCtrl), hint: 'Filter person (optional)')),
                    FButton(
                      variant: .primary,
                      size: .sm,
                      mainAxisSize: .min,
                      onPress: () async {
                        final res = await widget.api.exportFamilyPack(
                          recipient: _recipientCtrl.text.trim().isEmpty ? 'Family' : _recipientCtrl.text.trim(),
                          person: _packPersonCtrl.text.trim(),
                        );
                        if (mounted) setState(() => _familyResult = res);
                      },
                      child: const Text('Export New Photos Only'),
                    ),
                  ],
                ),
                if (_familyResult != null)
                  Text(_familyResult!['message']?.toString() ?? '', style: typography.body.xs.copyWith(color: colors.primary)),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSafety(BuildContext context) {
    final typography = context.theme.typography;
    final colors = context.theme.colors;
    final qItems = (_quarantine?['items'] as List? ?? const []);
    final dupGroups = (_exactDups?['groups'] as List? ?? const []);
    final liveItems = (_heavyLive?['items'] as List? ?? const []);
    return Column(
      crossAxisAlignment: .stretch,
      spacing: 12,
      children: [
        FCard(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: .start,
              spacing: 6,
              children: [
                Text('14-Day Quarantine Waiting Room (${qItems.length} item(s))', style: typography.body.sm.copyWith(fontWeight: .w700)),
                if (qItems.isEmpty)
                  Text('No items currently cooling down.', style: typography.body.xs.copyWith(color: colors.mutedForeground))
                else
                  for (final qi in qItems.take(10))
                    Row(
                      children: [
                        Expanded(child: Text('${qi['item']['filename']} (${qi['days_left']}d left)', style: typography.body.xs)),
                        FButton(
                          variant: .outline,
                          size: .xs,
                          mainAxisSize: .min,
                          onPress: () async {
                            await widget.api.releaseQuarantine([qi['item']['uuid'].toString()]);
                            await _loadTab('safety');
                          },
                          child: const Text('Restore'),
                        ),
                      ],
                    ),
              ],
            ),
          ),
        ),
        FCard(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: .start,
              spacing: 6,
              children: [
                Text(
                  'Exact Duplicates (${dupGroups.length} group(s) • ${formatBytes((_exactDups?['total_recoverable_bytes'] as num?)?.toInt() ?? 0)} recoverable)',
                  style: typography.body.sm.copyWith(fontWeight: .w700),
                ),
                Text(
                  'Heavy Live Photos (${liveItems.length} item(s) • ${formatBytes((_heavyLive?['total_live_video_bytes'] as num?)?.toInt() ?? 0)} paired .MOV overhead)',
                  style: typography.body.xs.copyWith(color: colors.mutedForeground),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildMood(BuildContext context) {
    final typography = context.theme.typography;
    final colors = context.theme.colors;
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
                Text('Color & Mood Search', style: typography.body.sm.copyWith(fontWeight: .w700)),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final m in const ['warm_sunset', 'cool_blue', 'dark_mood', 'celebration', 'food_cafe', 'nature_green'])
                      FButton(
                        variant: _mood == m ? .primary : .outline,
                        size: .xs,
                        mainAxisSize: .min,
                        onPress: () async {
                          _mood = m;
                          final res = await widget.api.searchMood(m);
                          if (mounted) setState(() => _moodRes = res);
                        },
                        child: Text(m.replaceAll('_', ' ')),
                      ),
                  ],
                ),
                if (_moodRes != null)
                  Wrap(
                    spacing: 8,
                    crossAxisAlignment: .center,
                    children: [
                      Text('${_moodRes!['total']} matching item(s)', style: typography.body.xs.copyWith(color: colors.mutedForeground)),
                      FButton(
                        variant: .outline,
                        size: .xs,
                        mainAxisSize: .min,
                        onPress: () => widget.onOpenMoodInTriage(_mood.replaceAll('_', ' ')),
                        child: const Text('Open in Smart Search'),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
        FCard(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: .start,
              spacing: 10,
              children: [
                Text('Memories MP4 Reel Export', style: typography.body.sm.copyWith(fontWeight: .w700)),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    SizedBox(width: 220, child: FTextField(control: .managed(controller: _reelTitleCtrl), hint: 'Reel title')),
                    FButton(
                      variant: .primary,
                      size: .sm,
                      mainAxisSize: .min,
                      onPress: () async {
                        setState(() => _busy = true);
                        try {
                          final res = await widget.api.exportMemoriesReel(title: _reelTitleCtrl.text.trim());
                          if (mounted) setState(() => _reelRes = res);
                        } finally {
                          if (mounted) setState(() => _busy = false);
                        }
                      },
                      child: const Text('Generate Memories Reel'),
                    ),
                  ],
                ),
                if (_reelRes != null)
                  Text(_reelRes!['message']?.toString() ?? '', style: typography.body.xs.copyWith(color: colors.primary)),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _statPill(BuildContext context, String label, String value) => FCard(
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Column(
        crossAxisAlignment: .start,
        children: [
          Text(label, style: context.theme.typography.body.xs.copyWith(color: context.theme.colors.mutedForeground)),
          Text(value, style: context.theme.typography.body.sm.copyWith(fontWeight: .w700)),
        ],
      ),
    ),
  );
}
