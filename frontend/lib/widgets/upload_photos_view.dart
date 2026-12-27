import 'package:flutter/services.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../models/photo_models.dart';
import 'video_player_view.dart';

class UploadPhotosView extends StatefulWidget {
  final bool isDemo;
  final Future<UploadCheckOutcome> Function(String folderPath) onCheckFolder;
  final Future<UploadCheckOutcome> Function(List<String> filePaths)? onCheckFiles;
  final Future<({bool cancelled, String? folderPath, List<String> filePaths})> Function(
    String mode,
  )? onPickPaths;
  final Future<UploadCommitOutcome> Function({
    required List<Map<String, dynamic>> actions,
    String? targetAlbum,
    bool deleteLocalAfterImport,
  }) onCommitUpload;
  final String Function(String uuid) thumbnailUrlBuilder;
  final String Function(String filePath, {int maxEdge})? uploadPreviewUrlBuilder;
  final String Function(String filePath)? uploadMediaUrlBuilder;

  const UploadPhotosView({
    required this.isDemo,
    required this.onCheckFolder,
    this.onCheckFiles,
    this.onPickPaths,
    required this.onCommitUpload,
    required this.thumbnailUrlBuilder,
    this.uploadPreviewUrlBuilder,
    this.uploadMediaUrlBuilder,
    super.key,
  });

  @override
  State<UploadPhotosView> createState() => _UploadPhotosViewState();
}

class _UploadPhotosViewState extends State<UploadPhotosView> {
  final ScrollController _scrollController = ScrollController();
  final TextEditingController _folderController = TextEditingController(text: '~/Desktop');
  final TextEditingController _albumController =
      TextEditingController(text: 'Imported via dev-osx-photos');

  UploadCheckOutcome? _check;
  UploadCommitOutcome? _lastResult;
  final Map<String, String> _resolutions = {}; // filePath -> 'skip' | 'keep_both' | 'replace'
  bool _checking = false;
  bool _picking = false;
  bool _uploading = false;
  bool _deleteLocalAfterImport = false;
  String? _error;
  String _errorTitle = 'Upload error';

  @override
  void dispose() {
    _scrollController.dispose();
    _folderController.dispose();
    _albumController.dispose();
    super.dispose();
  }

  void _scrollToTop() {
    if (_scrollController.hasClients) {
      _scrollController.animateTo(
        0,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOut,
      );
    }
  }

  void _applyOutcome(UploadCheckOutcome outcome) {
    final map = <String, String>{};
    for (final c in outcome.candidates) {
      map[c.filePath] = c.isDuplicate ? 'skip' : 'keep_both';
    }
    setState(() {
      _check = outcome;
      _resolutions
        ..clear()
        ..addAll(map);
      _checking = false;
    });
  }

  Future<void> _pickNative(String mode) async {
    final picker = widget.onPickPaths;
    if (picker == null || _picking || _checking) return;

    setState(() {
      _picking = true;
      _error = null;
      _lastResult = null;
    });
    try {
      final picked = await picker(mode);
      if (!mounted) return;
      setState(() => _picking = false);
      if (picked.cancelled) return;

      if (mode == 'folder' && picked.folderPath != null && picked.folderPath!.isNotEmpty) {
        _folderController.text = picked.folderPath!;
        await _scanFolder();
      } else if (picked.filePaths.isNotEmpty) {
        setState(() => _checking = true);
        final checkFiles = widget.onCheckFiles;
        final outcome = checkFiles != null
            ? await checkFiles(picked.filePaths)
            : await widget.onCheckFolder(_folderController.text.trim());
        if (!mounted) return;
        _applyOutcome(outcome);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorTitle = 'Could not open Finder picker';
        _error = e.toString();
        _picking = false;
        _checking = false;
      });
    }
  }

  Future<void> _scanFolder([String? preset]) async {
    if (preset != null) {
      _folderController.text = preset;
    }
    final path = _folderController.text.trim();
    if (path.isEmpty || _checking) return;

    setState(() {
      _checking = true;
      _error = null;
      _lastResult = null;
    });
    try {
      final outcome = await widget.onCheckFolder(path);
      if (!mounted) return;
      _applyOutcome(outcome);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorTitle = 'Could not check folder';
        _error = e.toString();
        _checking = false;
      });
    }
  }

  void _applyToAllDuplicates(String action) {
    final check = _check;
    if (check == null) return;
    var updated = 0;
    setState(() {
      for (final c in check.candidates) {
        if (!c.isDuplicate) continue;
        final isUploadOnly = c.duplicate?.uuid.startsWith('UPLOAD-') ?? false;
        final resolved = (action == 'replace' && isUploadOnly) ? 'skip' : action;
        _resolutions[c.filePath] = resolved;
        updated++;
      }
    });
    final label = switch (action) {
      'skip' => 'All $updated duplicate(s) set to Skip',
      'keep_both' => 'All $updated duplicate(s) set to Import as Copy',
      'replace' => 'Duplicates set to Replace (Safe)',
      _ => 'Updated $updated duplicate(s)',
    };
    showFToast(
      context: context,
      icon: Icon(action == 'skip' ? FLucideIcons.check : FLucideIcons.layers),
      title: Text(label),
      description: action == 'skip'
          ? const Text('Skipped items will not be uploaded. Click "Clear List" to dismiss them.')
          : null,
    );
  }

  void _clearList() {
    setState(() {
      _check = null;
      _resolutions.clear();
      _error = null;
    });
    _scrollToTop();
  }

  Future<void> _commit() async {
    final check = _check;
    if (check == null || _uploading) return;

    final actions = <Map<String, dynamic>>[
      for (final c in check.candidates)
        {
          'file_path': c.filePath,
          'action': _resolutions[c.filePath] ?? (c.isDuplicate ? 'skip' : 'keep_both'),
          if ((_resolutions[c.filePath] ?? 'skip') == 'replace' &&
              c.duplicate != null &&
              !c.duplicate!.uuid.startsWith('UPLOAD-'))
            'replace_uuid': c.duplicate!.uuid,
        },
    ];

    setState(() {
      _uploading = true;
      _error = null;
    });
    try {
      final res = await widget.onCommitUpload(
        actions: actions,
        targetAlbum: _albumController.text.trim(),
        deleteLocalAfterImport: _deleteLocalAfterImport,
      );
      if (!mounted) return;
      setState(() {
        _lastResult = res;
        _check = null;
        _resolutions.clear();
        _uploading = false;
      });
      _scrollToTop();
      showFToast(
        context: context,
        icon: const Icon(FLucideIcons.check),
        title: Text(
          res.simulated
              ? 'Demo upload complete (${res.importedCount} item(s))'
              : 'Uploaded ${res.importedCount} item(s) to Apple Photos',
        ),
        description: Text(res.message),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorTitle = 'Upload failed';
        _error = e.toString();
        _uploading = false;
      });
      _scrollToTop();
      showFToast(
        context: context,
        variant: .destructive,
        icon: const Icon(FLucideIcons.circleAlert),
        title: const Text('Upload failed'),
        description: Text(e.toString()),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.theme.colors;
    final typography = context.theme.typography;
    final check = _check;

    final readyToImport = check == null
        ? 0
        : check.candidates
            .where((c) => (_resolutions[c.filePath] ?? 'skip') != 'skip')
            .length;
    final skippedCount = check == null
        ? 0
        : check.candidates
            .where((c) => (_resolutions[c.filePath] ?? 'skip') == 'skip')
            .length;
    final replaceCount = check == null
        ? 0
        : check.candidates
            .where((c) => (_resolutions[c.filePath] ?? 'skip') == 'replace')
            .length;

    return CustomScrollView(
      controller: _scrollController,
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: _buildSourceCard(context),
          ),
        ),
        if (_error != null)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: FAlert(
                variant: .destructive,
                title: Text(_errorTitle),
                subtitle: Text(_error!),
              ),
            ),
          ),
        if (_lastResult != null)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFF10B981).withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFF10B981).withValues(alpha: 0.5)),
                ),
                child: Column(
                  crossAxisAlignment: .start,
                  spacing: 6,
                  children: [
                    Row(
                      spacing: 8,
                      children: [
                        const Icon(FLucideIcons.check, size: 18, color: Color(0xFF10B981)),
                        Expanded(
                          child: Text(
                            _lastResult!.simulated
                                ? 'Demo Upload Complete'
                                : 'Uploaded to Apple Photos (Syncing to iCloud)',
                            style: typography.body.sm.copyWith(
                              fontWeight: .w700,
                              color: const Color(0xFF10B981),
                            ),
                          ),
                        ),
                      ],
                    ),
                    Text(_lastResult!.message, style: typography.body.xs),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        _statPill(
                          context,
                          label: 'Imported',
                          value: '${_lastResult!.importedCount}',
                          color: const Color(0xFF10B981),
                        ),
                        if (_lastResult!.skippedCount > 0)
                          _statPill(
                            context,
                            label: 'Skipped',
                            value: '${_lastResult!.skippedCount}',
                            color: const Color(0xFFF59E0B),
                          ),
                        if (_lastResult!.replacedCount > 0)
                          _statPill(
                            context,
                            label: 'Replaced',
                            value: '${_lastResult!.replacedCount}',
                            color: const Color(0xFF3B82F6),
                          ),
                        if (_lastResult!.failedCount > 0)
                          _statPill(
                            context,
                            label: 'Failed',
                            value: '${_lastResult!.failedCount}',
                            color: const Color(0xFFEF4444),
                          ),
                      ],
                    ),
                    if (_lastResult!.errors.isNotEmpty)
                      Text(
                        _lastResult!.errors.join('\n'),
                        style: typography.body.xs.copyWith(color: colors.destructive),
                      ),
                  ],
                ),
              ),
            ),
          ),
        if (check != null) ...[
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _buildSummaryStrip(
                context,
                check: check,
                readyToImport: readyToImport,
                skippedCount: skippedCount,
                replaceCount: replaceCount,
              ),
            ),
          ),
          if (check.duplicateCount > 0)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: _buildBulkDuplicateBar(context, check.duplicateCount),
              ),
            ),
          if (check.candidates.isEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 36),
                child: Center(
                  child: Text(
                    'No supported photos or videos (.jpg, .heic, .png, .mov, .mp4) found in this folder.',
                    style: typography.body.sm.copyWith(color: colors.mutedForeground),
                  ),
                ),
              ),
            )
          else
            SliverList.separated(
              itemCount: check.candidates.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (context, idx) => _buildCandidateRow(context, check.candidates[idx]),
            ),
          const SliverToBoxAdapter(child: SizedBox(height: 24)),
        ] else if (!_checking)
          SliverFillRemaining(
            hasScrollBody: false,
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: .min,
                  spacing: 10,
                  children: [
                    Icon(FLucideIcons.upload, size: 40, color: colors.mutedForeground),
                    Text(
                      'Import photos safely into iCloud Photos',
                      style: typography.body.md.copyWith(fontWeight: .w600),
                    ),
                    Text(
                      'Enter a folder path above and click "Scan & Check Duplicates". '
                      'We will warn you before uploading any file that already exists in your library.',
                      textAlign: TextAlign.center,
                      style: typography.body.xs.copyWith(color: colors.mutedForeground),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildSourceCard(BuildContext context) {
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
                  child: Icon(FLucideIcons.upload, size: 18, color: colors.primary),
                ),
                Column(
                  crossAxisAlignment: .start,
                  spacing: 2,
                  children: [
                    Text(
                      'Upload to iCloud Photos',
                      style: typography.display.sm.copyWith(fontWeight: .w700),
                    ),
                    Text(
                      'Imports directly into Apple Photos via PhotoKit so macOS syncs to iCloud automatically — with duplicate detection before uploading.',
                      style: typography.body.xs.copyWith(color: colors.mutedForeground),
                    ),
                  ],
                ),
              ],
            ),
            if (widget.onPickPaths != null)
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: colors.muted.withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: colors.border),
                ),
                child: Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  crossAxisAlignment: .center,
                  alignment: .spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: .start,
                      spacing: 2,
                      children: [
                        Text(
                          'Pick directly from Finder',
                          style: typography.body.sm.copyWith(fontWeight: .w600),
                        ),
                        Text(
                          'Select photos or multi-GB videos with zero browser copying.',
                          style: typography.body.xs.copyWith(color: colors.mutedForeground),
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
                          prefix: const Icon(FLucideIcons.image, size: 14),
                          onPress: (_picking || _checking) ? null : () => _pickNative('files'),
                          child: Text(_picking ? 'Opening Finder...' : 'Choose Files...'),
                        ),
                        FButton(
                          variant: .secondary,
                          size: .sm,
                          mainAxisSize: .min,
                          prefix: const Icon(FLucideIcons.folder, size: 14),
                          onPress: (_picking || _checking) ? null : () => _pickNative('folder'),
                          child: const Text('Choose Folder...'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              crossAxisAlignment: .end,
              children: [
                SizedBox(
                  width: 340,
                  child: FTextField(
                    size: .sm,
                    label: const Text('Or enter a local folder path'),
                    control: .managed(controller: _folderController),
                    hint: '~/Desktop/MyPhotos',
                    prefixBuilder: (ctx, style, variants) => FTextField.prefixIconBuilder(
                      ctx,
                      style,
                      variants,
                      const Icon(FLucideIcons.folder),
                    ),
                  ),
                ),
                SizedBox(
                  width: 240,
                  child: FTextField(
                    size: .sm,
                    label: const Text('Target Album (optional)'),
                    control: .managed(controller: _albumController),
                    hint: 'Imported via dev-osx-photos',
                  ),
                ),
                FButton(
                  variant: widget.onPickPaths != null ? .outline : .primary,
                  size: .sm,
                  mainAxisSize: .min,
                  prefix: const Icon(FLucideIcons.search, size: 14),
                  onPress: (_checking || _picking) ? null : () => _scanFolder(),
                  child: Text(_checking ? 'Checking...' : 'Scan & Check Duplicates'),
                ),
              ],
            ),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              crossAxisAlignment: .center,
              children: [
                Text(
                  'Quick folders:',
                  style: typography.body.xs.copyWith(color: colors.mutedForeground),
                ),
                for (final preset in const [
                  ('Desktop', '~/Desktop'),
                  ('Downloads', '~/Downloads'),
                  ('Pictures', '~/Pictures'),
                ])
                  FButton(
                    variant: .outline,
                    size: .xs,
                    mainAxisSize: .min,
                    onPress: _checking ? null : () => _scanFolder(preset.$2),
                    child: Text(preset.$1),
                  ),
                FButton(
                  variant: .secondary,
                  size: .xs,
                  mainAxisSize: .min,
                  prefix: const Icon(FLucideIcons.clipboardPaste, size: 12),
                  onPress: _checking
                      ? null
                      : () async {
                          final data = await Clipboard.getData('text/plain');
                          final pasted = data?.text?.trim() ?? '';
                          if (pasted.isEmpty) return;
                          _folderController.text = pasted;
                          _scanFolder(pasted);
                        },
                  child: const Text('Paste Path'),
                ),
              ],
            ),
            FTappable(
              onPress: () => setState(() => _deleteLocalAfterImport = !_deleteLocalAfterImport),
              child: Row(
                spacing: 10,
                children: [
                  FCheckbox(
                    value: _deleteLocalAfterImport,
                    onChange: (v) => setState(() => _deleteLocalAfterImport = v),
                  ),
                  Expanded(
                    child: Text(
                      'Move local source files to macOS Trash after verified upload',
                      style: typography.body.xs,
                    ),
                  ),
                ],
              ),
            ),
            if (widget.isDemo)
              FAlert(
                title: const Text('Demo Mode Active'),
                subtitle: const Text('Uploads are simulated until you scan your live Apple Photos library.'),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildSummaryStrip(
    BuildContext context, {
    required UploadCheckOutcome check,
    required int readyToImport,
    required int skippedCount,
    required int replaceCount,
  }) {
    return Wrap(
      spacing: 12,
      runSpacing: 10,
      crossAxisAlignment: .center,
      alignment: .spaceBetween,
      children: [
        Wrap(
          spacing: 10,
          runSpacing: 8,
          children: [
            _statPill(
              context,
              label: 'New Photos',
              value: '${check.newCount}',
              color: const Color(0xFF10B981),
            ),
            _statPill(
              context,
              label: 'Already Exist',
              value: '${check.duplicateCount}',
              color: const Color(0xFFF59E0B),
            ),
            _statPill(
              context,
              label: 'Will Replace (Safe)',
              value: '$replaceCount',
              color: const Color(0xFFEF4444),
            ),
            if (check.unsupportedCount > 0)
              _statPill(
                context,
                label: 'Ignored Non-Media',
                value: '${check.unsupportedCount}',
                color: const Color(0xFF94A3B8),
              ),
          ],
        ),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            FButton(
              variant: .ghost,
              size: .sm,
              mainAxisSize: .min,
              prefix: const Icon(FLucideIcons.x, size: 14),
              onPress: _uploading ? null : _clearList,
              child: const Text('Clear List'),
            ),
            FButton(
              variant: readyToImport > 0 ? .primary : .outline,
              size: .sm,
              mainAxisSize: .min,
              prefix: const Icon(FLucideIcons.upload, size: 14),
              onPress: (_uploading || readyToImport == 0) ? null : _commit,
              child: Text(
                _uploading
                    ? 'Uploading...'
                    : readyToImport == 0
                        ? 'All Skipped (0 to Upload)'
                        : 'Upload $readyToImport Item(s) ($skippedCount skipped)',
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _statPill(
    BuildContext context, {
    required String label,
    required String value,
    required Color color,
  }) {
    final typography = context.theme.typography;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Row(
        mainAxisSize: .min,
        spacing: 6,
        children: [
          Text(value, style: typography.body.sm.copyWith(fontWeight: .w700, color: color)),
          Text(label, style: typography.body.xs.copyWith(fontWeight: .w500)),
        ],
      ),
    );
  }

  Widget _buildBulkDuplicateBar(BuildContext context, int duplicateCount) {
    final colors = context.theme.colors;
    final typography = context.theme.typography;

    return FCard(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Wrap(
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
                  '$duplicateCount item(s) already exist in your library',
                  style: typography.body.sm.copyWith(fontWeight: .w600),
                ),
                Text(
                  'Choose once for all duplicates. "Replace (Safe)" moves the old copy to Recently Deleted for 30 days.',
                  style: typography.body.xs.copyWith(color: colors.mutedForeground),
                ),
              ],
            ),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                FButton(
                  variant: .secondary,
                  size: .xs,
                  mainAxisSize: .min,
                  onPress: () => _applyToAllDuplicates('skip'),
                  child: const Text('Skip All'),
                ),
                FButton(
                  variant: .outline,
                  size: .xs,
                  mainAxisSize: .min,
                  onPress: () => _applyToAllDuplicates('keep_both'),
                  child: const Text('Import All as Copy'),
                ),
                FButton(
                  variant: .destructive,
                  size: .xs,
                  mainAxisSize: .min,
                  onPress: () => _applyToAllDuplicates('replace'),
                  child: const Text('Replace All (Safe)'),
                ),
                FButton(
                  variant: .ghost,
                  size: .xs,
                  mainAxisSize: .min,
                  onPress: _clearList,
                  child: const Text('Clear List'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _openPreview(int initialIndex) {
    final check = _check;
    if (check == null || check.candidates.isEmpty) return;
    showFDialog<void>(
      context: context,
      builder: (ctx, _, _) => _UploadPreviewDialog(
        candidates: check.candidates,
        initialIndex: initialIndex,
        resolutions: _resolutions,
        previewUrlBuilder: widget.uploadPreviewUrlBuilder,
        mediaUrlBuilder: widget.uploadMediaUrlBuilder,
        thumbnailUrlBuilder: widget.thumbnailUrlBuilder,
        onSetResolution: (filePath, action) {
          setState(() => _resolutions[filePath] = action);
        },
      ),
    );
  }

  Widget _buildCandidateRow(BuildContext context, UploadCandidate c) {
    final colors = context.theme.colors;
    final typography = context.theme.typography;
    final choice = _resolutions[c.filePath] ?? (c.isDuplicate ? 'skip' : 'keep_both');
    final accent = c.isDuplicate ? const Color(0xFFF59E0B) : const Color(0xFF10B981);
    final idx = _check?.candidates.indexOf(c) ?? 0;

    final thumbUrl = widget.uploadPreviewUrlBuilder != null
        ? widget.uploadPreviewUrlBuilder!(c.filePath, maxEdge: 240)
        : (c.duplicate != null && !c.duplicate!.uuid.startsWith('UPLOAD-')
            ? widget.thumbnailUrlBuilder(c.duplicate!.uuid)
            : '');

    return FCard(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Wrap(
          spacing: 12,
          runSpacing: 8,
          alignment: .spaceBetween,
          crossAxisAlignment: .center,
          children: [
            FTappable(
              onPress: () => _openPreview(idx),
              child: Row(
                mainAxisSize: .min,
                spacing: 12,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: SizedBox(
                      width: 60,
                      height: 60,
                      child: Stack(
                        fit: .expand,
                        children: [
                          if (thumbUrl.isNotEmpty)
                            Image.network(
                              thumbUrl,
                              fit: .cover,
                              errorBuilder: (_, _, _) => ColoredBox(
                                color: colors.muted,
                                child: Icon(
                                  c.mediaType == 'video'
                                      ? FLucideIcons.video
                                      : FLucideIcons.image,
                                  size: 20,
                                  color: colors.mutedForeground,
                                ),
                              ),
                            )
                          else
                            ColoredBox(
                              color: colors.muted,
                              child: Icon(
                                c.mediaType == 'video'
                                    ? FLucideIcons.video
                                    : FLucideIcons.image,
                                size: 20,
                                color: colors.mutedForeground,
                              ),
                            ),
                          if (c.mediaType == 'video')
                            Center(
                              child: Container(
                                padding: const EdgeInsets.all(4),
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: 0.65),
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(
                                  Icons.play_arrow,
                                  size: 16,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 420),
                    child: Column(
                      crossAxisAlignment: .start,
                      spacing: 3,
                      children: [
                        Wrap(
                          spacing: 6,
                          crossAxisAlignment: .center,
                          children: [
                            Text(
                              c.filename,
                              style: typography.body.sm.copyWith(fontWeight: .w600),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                              decoration: BoxDecoration(
                                color: accent.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                c.isDuplicate ? 'Already Exists' : 'New',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: accent,
                                ),
                              ),
                            ),
                          ],
                        ),
                        Text(
                          '${c.mediaType.toUpperCase()} • ${formatBytes(c.sizeBytes)}'
                          '${c.duplicate != null ? ' • ${c.duplicate!.matchReason} (${formatShortDate(c.duplicate!.dateIso)})' : ' • Click to preview'}',
                          maxLines: 2,
                          overflow: .ellipsis,
                          style: typography.body.xs.copyWith(color: colors.mutedForeground),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                FButton(
                  variant: choice == 'skip' ? .secondary : .outline,
                  size: .xs,
                  mainAxisSize: .min,
                  onPress: () => setState(() => _resolutions[c.filePath] = 'skip'),
                  child: const Text('Skip'),
                ),
                FButton(
                  variant: choice == 'keep_both' ? .primary : .outline,
                  size: .xs,
                  mainAxisSize: .min,
                  onPress: () => setState(() => _resolutions[c.filePath] = 'keep_both'),
                  child: Text(c.isDuplicate ? 'Import as Copy' : 'Upload'),
                ),
                if (c.isDuplicate &&
                    c.duplicate != null &&
                    !c.duplicate!.uuid.startsWith('UPLOAD-'))
                  FButton(
                    variant: choice == 'replace' ? .destructive : .outline,
                    size: .xs,
                    mainAxisSize: .min,
                    onPress: () => setState(() => _resolutions[c.filePath] = 'replace'),
                    child: const Text('Replace (Safe)'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _UploadPreviewDialog extends StatefulWidget {
  final List<UploadCandidate> candidates;
  final int initialIndex;
  final Map<String, String> resolutions;
  final String Function(String filePath, {int maxEdge})? previewUrlBuilder;
  final String Function(String filePath)? mediaUrlBuilder;
  final String Function(String uuid) thumbnailUrlBuilder;
  final void Function(String filePath, String action) onSetResolution;

  const _UploadPreviewDialog({
    required this.candidates,
    required this.initialIndex,
    required this.resolutions,
    required this.previewUrlBuilder,
    required this.mediaUrlBuilder,
    required this.thumbnailUrlBuilder,
    required this.onSetResolution,
  });

  @override
  State<_UploadPreviewDialog> createState() => _UploadPreviewDialogState();
}

class _UploadPreviewDialogState extends State<_UploadPreviewDialog> {
  late int _index = widget.initialIndex.clamp(0, widget.candidates.length - 1);

  UploadCandidate get _current => widget.candidates[_index];

  void _step(int delta) {
    final next = _index + delta;
    if (next >= 0 && next < widget.candidates.length) {
      setState(() => _index = next);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = _current;
    final colors = context.theme.colors;
    final typography = context.theme.typography;
    final choice = widget.resolutions[c.filePath] ?? (c.isDuplicate ? 'skip' : 'keep_both');
    final canReplace =
        c.isDuplicate && c.duplicate != null && !c.duplicate!.uuid.startsWith('UPLOAD-');
    final mediaUrl = widget.mediaUrlBuilder?.call(c.filePath) ?? '';
    final posterUrl = widget.previewUrlBuilder?.call(c.filePath, maxEdge: 960) ??
        (c.duplicate != null && !c.duplicate!.uuid.startsWith('UPLOAD-')
            ? widget.thumbnailUrlBuilder(c.duplicate!.uuid)
            : '');

    return FDialog(
      constraints: const BoxConstraints(minWidth: 640, maxWidth: 980),
      builder: (context, _) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: .min,
          crossAxisAlignment: .stretch,
          spacing: 12,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: .start,
                    spacing: 2,
                    children: [
                      Text(
                        c.filename,
                        maxLines: 1,
                        overflow: .ellipsis,
                        style: typography.display.sm.copyWith(fontWeight: .w600),
                      ),
                      Text(
                        '${c.mediaType.toUpperCase()} • ${formatBytes(c.sizeBytes)} • '
                        '${_index + 1} of ${widget.candidates.length}'
                        '${c.isDuplicate ? ' • Already Exists' : ' • New'}',
                        style: typography.body.xs.copyWith(color: colors.mutedForeground),
                      ),
                    ],
                  ),
                ),
                FButton.icon(
                  variant: .outline,
                  size: .sm,
                  semanticsLabel: 'Previous file',
                  onPress: _index > 0 ? () => _step(-1) : null,
                  child: const Icon(FLucideIcons.chevronLeft, size: 16),
                ),
                const SizedBox(width: 6),
                FButton.icon(
                  variant: .outline,
                  size: .sm,
                  semanticsLabel: 'Next file',
                  onPress: _index < widget.candidates.length - 1 ? () => _step(1) : null,
                  child: const Icon(FLucideIcons.chevronRight, size: 16),
                ),
                const SizedBox(width: 8),
                FButton.icon(
                  variant: .ghost,
                  size: .sm,
                  semanticsLabel: 'Close preview',
                  onPress: () => Navigator.of(context).pop(),
                  child: const Icon(FLucideIcons.x, size: 16),
                ),
              ],
            ),
            Container(
              height: 440,
              decoration: BoxDecoration(
                color: const Color(0xFF09090B),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: colors.border),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: c.mediaType == 'video' && mediaUrl.isNotEmpty
                    ? VideoPlayerView(videoUrl: mediaUrl, posterUrl: posterUrl)
                    : (mediaUrl.isNotEmpty || posterUrl.isNotEmpty)
                        ? InteractiveViewer(
                            minScale: 1.0,
                            maxScale: 6.0,
                            child: Image.network(
                              mediaUrl.isNotEmpty ? mediaUrl : posterUrl,
                              key: ValueKey(mediaUrl.isNotEmpty ? mediaUrl : posterUrl),
                              fit: .contain,
                              loadingBuilder: (ctx, child, progress) => progress == null
                                  ? child
                                  : const Center(
                                      child: CircularProgressIndicator(
                                        color: Colors.white,
                                        strokeWidth: 2.5,
                                      ),
                                    ),
                              errorBuilder: (_, _, _) => Center(
                                child: Text(
                                  'Preview unavailable',
                                  style: typography.body.xs.copyWith(color: colors.mutedForeground),
                                ),
                              ),
                            ),
                          )
                        : Center(
                            child: Icon(
                              c.mediaType == 'video' ? FLucideIcons.video : FLucideIcons.image,
                              size: 40,
                              color: colors.mutedForeground,
                            ),
                          ),
              ),
            ),
            Row(
              mainAxisAlignment: .spaceBetween,
              children: [
                Text(
                  c.mediaType == 'video'
                      ? 'Playing local video clip directly from disk'
                      : 'Pinch or scroll to zoom • Previewing local file before upload',
                  style: typography.body.xs.copyWith(color: colors.mutedForeground),
                ),
                Wrap(
                  spacing: 6,
                  children: [
                    FButton(
                      variant: choice == 'skip' ? .secondary : .outline,
                      size: .sm,
                      mainAxisSize: .min,
                      onPress: () {
                        widget.onSetResolution(c.filePath, 'skip');
                        setState(() {});
                      },
                      child: const Text('Skip'),
                    ),
                    FButton(
                      variant: choice == 'keep_both' ? .primary : .outline,
                      size: .sm,
                      mainAxisSize: .min,
                      onPress: () {
                        widget.onSetResolution(c.filePath, 'keep_both');
                        setState(() {});
                      },
                      child: Text(c.isDuplicate ? 'Import as Copy' : 'Upload'),
                    ),
                    if (canReplace)
                      FButton(
                        variant: choice == 'replace' ? .destructive : .outline,
                        size: .sm,
                        mainAxisSize: .min,
                        onPress: () {
                          widget.onSetResolution(c.filePath, 'replace');
                          setState(() {});
                        },
                        child: const Text('Replace (Safe)'),
                      ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
