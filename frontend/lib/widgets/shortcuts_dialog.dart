import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

class ShortcutsDialog extends StatelessWidget {
  const ShortcutsDialog({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = context.theme.colors;
    final typography = context.theme.typography;

    const rows = [
      ('Cmd + K / Cmd + Shift + K', 'Open Universal Search & Command Palette (outfit colors, people, albums, actions)'),
      ('Cmd + B', 'Collapse / expand left navigation sidebar'),
      ('Cmd + J', 'Open Background Processes & Jobs monitor'),
      ('Z', 'Undo last Keep / Trash / Protect triage action'),
      ('K', 'Mark current photo as Keep and advance'),
      ('D', 'Mark current photo as Trash and advance'),
      ('P', 'Mark current photo as Protect and advance'),
      ('O', 'Open & highlight item directly in Photos.app'),
      ('S', 'Download original photo or video in viewer'),
      ('F', 'Toggle HD Original image in viewer'),
      ('I', 'Show / hide Info inspector panel in viewer'),
      ('Space / V', 'Play or close video player in viewer'),
      ('+ / - / 0', 'Zoom in / zoom out / reset image zoom'),
      ('← / →', 'Previous / Next item in detail viewer'),
      ('?', 'Open this keyboard shortcuts cheat sheet'),
      ('Esc', 'Close active dialog'),
    ];

    return FDialog(
      constraints: const BoxConstraints(minWidth: 380, maxWidth: 520),
      builder: (context, _) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: .min,
          crossAxisAlignment: .stretch,
          spacing: 12,
          children: [
            Row(
              mainAxisAlignment: .spaceBetween,
              children: [
                Text(
                  'Keyboard Shortcuts',
                  style: typography.display.sm.copyWith(fontWeight: .w700),
                ),
                FButton.icon(
                  variant: .ghost,
                  size: .sm,
                  onPress: () => Navigator.of(context).pop(),
                  child: const Icon(FLucideIcons.x, size: 16),
                ),
              ],
            ),
            for (final (key, desc) in rows)
              Row(
                spacing: 12,
                children: [
                  SizedBox(
                    width: 148,
                    child: FBadge(variant: .secondary, child: Text(key)),
                  ),
                  Expanded(
                    child: Text(
                      desc,
                      style: typography.body.xs.copyWith(color: colors.mutedForeground),
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
