import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

class CommandAction {
  final String label;
  final String subtitle;
  final IconData icon;
  final VoidCallback onRun;

  const CommandAction({
    required this.label,
    required this.subtitle,
    required this.icon,
    required this.onRun,
  });
}

class CommandPaletteDialog extends StatefulWidget {
  final List<CommandAction> actions;

  const CommandPaletteDialog({required this.actions, super.key});

  @override
  State<CommandPaletteDialog> createState() => _CommandPaletteDialogState();
}

class _CommandPaletteDialogState extends State<CommandPaletteDialog> {
  final TextEditingController _queryController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _queryController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.theme.colors;
    final typography = context.theme.typography;
    final q = _query.trim().toLowerCase();
    final filtered = q.isEmpty
        ? widget.actions
        : widget.actions
            .where((a) =>
                a.label.toLowerCase().contains(q) || a.subtitle.toLowerCase().contains(q))
            .toList();

    return FDialog(
      constraints: const BoxConstraints(minWidth: 420, maxWidth: 560),
      builder: (context, _) => Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: .min,
          crossAxisAlignment: .stretch,
          spacing: 12,
          children: [
            FTextField(
              size: .sm,
              autofocus: true,
              control: .managed(
                controller: _queryController,
                onChange: (v) => setState(() => _query = v.text),
              ),
              hint: 'Jump to a person, album, view, or action...',
              onSubmit: (_) {
                if (filtered.isEmpty) return;
                Navigator.of(context).pop();
                filtered.first.onRun();
              },
              prefixBuilder: (ctx, style, variants) => FTextField.prefixIconBuilder(
                ctx,
                style,
                variants,
                const Icon(FLucideIcons.search),
              ),
            ),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 340),
              child: filtered.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.symmetric(vertical: 20),
                      child: Center(
                        child: Text(
                          'No matching commands.',
                          style: typography.body.sm.copyWith(color: colors.mutedForeground),
                        ),
                      ),
                    )
                  : ListView.builder(
                      shrinkWrap: true,
                      itemCount: filtered.length,
                      itemBuilder: (context, idx) {
                        final action = filtered[idx];
                        return FTappable(
                          onPress: () {
                            Navigator.of(context).pop();
                            action.onRun();
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                            margin: const EdgeInsets.only(bottom: 4),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(8),
                              color: colors.background,
                            ),
                            child: Row(
                              spacing: 10,
                              children: [
                                Icon(action.icon, size: 16, color: colors.mutedForeground),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: .start,
                                    children: [
                                      Text(
                                        action.label,
                                        style: typography.body.sm.copyWith(fontWeight: .w600),
                                      ),
                                      Text(
                                        action.subtitle,
                                        maxLines: 1,
                                        overflow: .ellipsis,
                                        style: typography.body.xs.copyWith(
                                          color: colors.mutedForeground,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
