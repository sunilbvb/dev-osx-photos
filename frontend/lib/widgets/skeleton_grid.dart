import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

class SkeletonPhotoGrid extends StatefulWidget {
  final int count;
  final bool compact;

  const SkeletonPhotoGrid({
    this.count = 15,
    this.compact = false,
    super.key,
  });

  @override
  State<SkeletonPhotoGrid> createState() => _SkeletonPhotoGridState();
}

class _SkeletonPhotoGridState extends State<SkeletonPhotoGrid>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final base = context.theme.colors.muted;
    final highlight = context.theme.colors.border;

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final tone = Color.lerp(base, highlight, _controller.value * 0.45) ?? base;
        return LayoutBuilder(
          builder: (context, constraints) {
            final targetWidth = widget.compact ? 148 : 250;
            final cols = (constraints.maxWidth / targetWidth)
                .floor()
                .clamp(widget.compact ? 3 : 1, widget.compact ? 10 : 5);
            return GridView.builder(
              physics: const NeverScrollableScrollPhysics(),
              itemCount: widget.count,
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: cols,
                crossAxisSpacing: widget.compact ? 4 : 12,
                mainAxisSpacing: widget.compact ? 4 : 12,
                childAspectRatio: widget.compact ? 1.0 : 0.78,
              ),
              itemBuilder: (_, _) => ClipRRect(
                borderRadius: BorderRadius.circular(widget.compact ? 8 : 12),
                child: widget.compact
                    ? ColoredBox(color: tone)
                    : DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: context.theme.colors.border.withValues(alpha: 0.45)),
                          color: context.theme.colors.background,
                        ),
                        child: Column(
                          crossAxisAlignment: .stretch,
                          children: [
                            Expanded(child: ColoredBox(color: tone)),
                            Padding(
                              padding: const EdgeInsets.all(10),
                              child: Column(
                                crossAxisAlignment: .start,
                                spacing: 7,
                                children: [
                                  Container(
                                    height: 11,
                                    width: 130,
                                    decoration: BoxDecoration(
                                      color: tone,
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                  ),
                                  Container(
                                    height: 9,
                                    width: 85,
                                    decoration: BoxDecoration(
                                      color: tone,
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                  ),
                                  Row(
                                    spacing: 6,
                                    children: [
                                      Expanded(
                                        child: Container(
                                          height: 24,
                                          decoration: BoxDecoration(
                                            color: tone,
                                            borderRadius: BorderRadius.circular(6),
                                          ),
                                        ),
                                      ),
                                      Expanded(
                                        child: Container(
                                          height: 24,
                                          decoration: BoxDecoration(
                                            color: tone,
                                            borderRadius: BorderRadius.circular(6),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
              ),
            );
          },
        );
      },
    );
  }
}
