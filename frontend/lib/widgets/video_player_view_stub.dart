import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

class VideoPlayerView extends StatelessWidget {
  final String videoUrl;
  final String posterUrl;

  const VideoPlayerView({
    required this.videoUrl,
    required this.posterUrl,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.theme.colors;
    return Stack(
      fit: .expand,
      children: [
        Image.network(posterUrl, fit: .contain),
        Align(
          alignment: Alignment.bottomCenter,
          child: Container(
            margin: const EdgeInsets.all(12),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: colors.background.withValues(alpha: 0.9),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: colors.border),
            ),
            child: Text(
              'Inline HTML5 video playback is active in Chrome/Web mode.',
              style: context.theme.typography.body.xs,
            ),
          ),
        ),
      ],
    );
  }
}
