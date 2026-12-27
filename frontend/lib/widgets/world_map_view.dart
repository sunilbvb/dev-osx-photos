import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../models/photo_models.dart';

class WorldMapView extends StatefulWidget {
  final MapClustersOutcome? data;
  final bool loading;
  final String Function(String uuid) thumbnailUrlBuilder;
  final ValueChanged<MapClusterPin> onSelectPin;
  final VoidCallback onRefresh;

  const WorldMapView({
    required this.data,
    required this.loading,
    required this.thumbnailUrlBuilder,
    required this.onSelectPin,
    required this.onRefresh,
    super.key,
  });

  @override
  State<WorldMapView> createState() => _WorldMapViewState();
}

class _WorldMapViewState extends State<WorldMapView> {
  MapClusterPin? _selected;

  @override
  Widget build(BuildContext context) {
    final colors = context.theme.colors;
    final typography = context.theme.typography;
    final pins = widget.data?.pins ?? const [];
    final activePin = _selected ?? (pins.isNotEmpty ? pins.first : null);

    return Column(
      crossAxisAlignment: .stretch,
      spacing: 12,
      children: [
        FCard(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Wrap(
              spacing: 12,
              runSpacing: 8,
              alignment: .spaceBetween,
              crossAxisAlignment: .center,
              children: [
                Column(
                  crossAxisAlignment: .start,
                  spacing: 3,
                  children: [
                    Text(
                      'Interactive World Map (${widget.data?.totalGeotagged ?? 0} geotagged items)',
                      style: typography.body.md.copyWith(fontWeight: .w700),
                    ),
                    Text(
                      'Clustered by GPS coordinates. Tap any pin or card to jump straight to photos from that place.',
                      style: typography.body.xs.copyWith(color: colors.mutedForeground),
                    ),
                  ],
                ),
                FButton(
                  variant: .outline,
                  size: .sm,
                  mainAxisSize: .min,
                  prefix: const Icon(FLucideIcons.refreshCw, size: 14),
                  onPress: widget.loading ? null : widget.onRefresh,
                  child: const Text('Refresh Map'),
                ),
              ],
            ),
          ),
        ),
        if (widget.loading)
          const Expanded(child: Center(child: FCircularProgress()))
        else if (pins.isEmpty)
          Expanded(
            child: Center(
              child: Column(
                mainAxisSize: .min,
                spacing: 8,
                children: [
                  Icon(FLucideIcons.mapPin, size: 36, color: colors.mutedForeground),
                  Text(
                    'No geotagged photos found in this scan.',
                    style: typography.body.sm.copyWith(color: colors.mutedForeground),
                  ),
                ],
              ),
            ),
          )
        else ...[
          Expanded(
            flex: 3,
            child: FCard(
              clipBehavior: .antiAlias,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final w = constraints.maxWidth;
                  final h = constraints.maxHeight;
                  return Stack(
                    children: [
                      Positioned.fill(
                        child: CustomPaint(
                          painter: _WorldGridPainter(
                            lineColor: colors.border.withValues(alpha: 0.45),
                            bgColor: colors.muted.withValues(alpha: 0.35),
                          ),
                        ),
                      ),
                      for (final pin in pins) ...[
                        Positioned(
                          left: (((pin.longitude + 180.0) / 360.0) * w - 16).clamp(8.0, w - 40.0),
                          top: (((90.0 - pin.latitude) / 180.0) * h - 16).clamp(8.0, h - 40.0),
                          child: FTappable(
                            onPress: () => setState(() => _selected = pin),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
                              decoration: BoxDecoration(
                                color: activePin?.sampleUuid == pin.sampleUuid
                                    ? colors.primary
                                    : colors.background.withValues(alpha: 0.92),
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(
                                  color: activePin?.sampleUuid == pin.sampleUuid
                                      ? colors.primaryForeground
                                      : colors.primary,
                                  width: 1.5,
                                ),
                                boxShadow: const [
                                  BoxShadow(color: Colors.black26, blurRadius: 6, offset: Offset(0, 2)),
                                ],
                              ),
                              child: Row(
                                mainAxisSize: .min,
                                spacing: 4,
                                children: [
                                  Icon(
                                    FLucideIcons.mapPin,
                                    size: 11,
                                    color: activePin?.sampleUuid == pin.sampleUuid
                                        ? colors.primaryForeground
                                        : colors.primary,
                                  ),
                                  Text(
                                    '${pin.count}',
                                    style: typography.body.xs.copyWith(
                                      fontWeight: .w700,
                                      fontSize: 10,
                                      color: activePin?.sampleUuid == pin.sampleUuid
                                          ? colors.primaryForeground
                                          : colors.foreground,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                      if (activePin != null)
                        Positioned(
                          left: 14,
                          bottom: 14,
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 340),
                            child: FCard(
                              child: Padding(
                                padding: const EdgeInsets.all(10),
                                child: Row(
                                  spacing: 10,
                                  children: [
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(6),
                                      child: SizedBox(
                                        width: 56,
                                        height: 56,
                                        child: widget.thumbnailUrlBuilder(activePin.sampleUuid).isEmpty
                                            ? ColoredBox(
                                                color: colors.muted,
                                                child: Icon(FLucideIcons.mapPin, size: 18, color: colors.mutedForeground),
                                              )
                                            : Image.network(
                                                widget.thumbnailUrlBuilder(activePin.sampleUuid),
                                                fit: .cover,
                                                cacheWidth: 160,
                                                errorBuilder: (_, _, _) => ColoredBox(
                                                  color: colors.muted,
                                                  child: Icon(FLucideIcons.mapPin, size: 18, color: colors.mutedForeground),
                                                ),
                                              ),
                                      ),
                                    ),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: .start,
                                        spacing: 3,
                                        children: [
                                          Text(
                                            activePin.label,
                                            maxLines: 1,
                                            overflow: .ellipsis,
                                            style: typography.body.sm.copyWith(fontWeight: .w700),
                                          ),
                                          Text(
                                            '${activePin.count} items • ${formatBytes(activePin.totalBytes)}',
                                            style: typography.body.xs.copyWith(color: colors.mutedForeground),
                                          ),
                                          Text(
                                            '${activePin.latitude.toStringAsFixed(3)}, ${activePin.longitude.toStringAsFixed(3)}',
                                            style: typography.body.xs.copyWith(
                                              color: colors.mutedForeground,
                                              fontSize: 10,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    FButton(
                                      variant: .primary,
                                      size: .xs,
                                      mainAxisSize: .min,
                                      onPress: () => widget.onSelectPin(activePin),
                                      child: const Text('Browse'),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  );
                },
              ),
            ),
          ),
          Expanded(
            flex: 1,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: pins.length,
              separatorBuilder: (_, _) => const SizedBox(width: 10),
              itemBuilder: (context, idx) {
                final pin = pins[idx];
                final isActive = activePin?.sampleUuid == pin.sampleUuid;
                return SizedBox(
                  width: 210,
                  child: FTappable(
                    onPress: () => setState(() => _selected = pin),
                    child: FCard(
                      style: isActive
                          ? .delta(
                              decoration: .shapeDelta(
                                shape: RoundedSuperellipseBorder(
                                  side: BorderSide(color: colors.primary, width: 2),
                                  borderRadius: context.theme.style.borderRadius.md,
                                ),
                              ),
                            )
                          : const .context(),
                      child: Padding(
                        padding: const EdgeInsets.all(10),
                        child: Column(
                          crossAxisAlignment: .start,
                          mainAxisAlignment: .center,
                          spacing: 4,
                          children: [
                            Text(
                              pin.label,
                              maxLines: 1,
                              overflow: .ellipsis,
                              style: typography.body.sm.copyWith(fontWeight: .w600),
                            ),
                            Text(
                              '${pin.count} item(s) • ${formatBytes(pin.totalBytes)}',
                              style: typography.body.xs.copyWith(color: colors.mutedForeground),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ],
    );
  }
}

class _WorldGridPainter extends CustomPainter {
  final Color lineColor;
  final Color bgColor;

  _WorldGridPainter({required this.lineColor, required this.bgColor});

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = bgColor);
    final linePaint = Paint()
      ..color = lineColor
      ..strokeWidth = 0.8;
    for (int i = 1; i < 12; i++) {
      final x = size.width * i / 12;
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), linePaint);
    }
    for (int i = 1; i < 6; i++) {
      final y = size.height * i / 6;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), linePaint);
    }
    // Equator accent
    final eqPaint = Paint()
      ..color = lineColor.withValues(alpha: 0.9)
      ..strokeWidth = 1.3;
    canvas.drawLine(Offset(0, size.height / 2), Offset(size.width, size.height / 2), eqPaint);
    // Prime meridian accent
    canvas.drawLine(Offset(size.width / 2, 0), Offset(size.width / 2, size.height), eqPaint);
  }

  @override
  bool shouldRepaint(covariant _WorldGridPainter oldDelegate) =>
      oldDelegate.lineColor != lineColor || oldDelegate.bgColor != bgColor;
}
