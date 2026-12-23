import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../models/photo_models.dart';

class ClustersView extends StatelessWidget {
  final List<PhotoCluster> clusters;
  final int totalRecoverableBytes;
  final bool loading;
  final bool building;
  final AiConfig aiConfig;
  final String Function(String uuid) thumbnailUrlBuilder;
  final VoidCallback onBuildClusters;
  final VoidCallback? onFindDuplicateVideos;
  final ValueChanged<String> onTrashExtras;
  final ValueChanged<String> onAiPick;
  final void Function(List<PhotoItem> items, int index) onInspectItem;

  const ClustersView({
    required this.clusters,
    required this.totalRecoverableBytes,
    required this.loading,
    required this.building,
    required this.aiConfig,
    required this.thumbnailUrlBuilder,
    required this.onBuildClusters,
    this.onFindDuplicateVideos,
    required this.onTrashExtras,
    required this.onAiPick,
    required this.onInspectItem,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.theme.colors;
    final typography = context.theme.typography;

    return Column(
      crossAxisAlignment: .stretch,
      spacing: 14,
      children: [
        FCard(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Wrap(
              spacing: 12,
              runSpacing: 10,
              alignment: .spaceBetween,
              crossAxisAlignment: .center,
              children: [
                Column(
                  crossAxisAlignment: .start,
                  spacing: 3,
                  children: [
                    Text(
                      'Near-Duplicate & Burst Clusters (${clusters.length})',
                      style: typography.body.md.copyWith(fontWeight: .w700),
                    ),
                    Text(
                      'Groups visually similar shots taken within 3 minutes and picks the sharpest winner. '
                      'Potential savings: ${formatBytes(totalRecoverableBytes)}.',
                      style: typography.body.xs.copyWith(color: colors.mutedForeground),
                    ),
                  ],
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    if (onFindDuplicateVideos != null)
                      FButton(
                        variant: .outline,
                        size: .sm,
                        mainAxisSize: .min,
                        prefix: const Icon(FLucideIcons.video, size: 15),
                        onPress: building ? null : onFindDuplicateVideos,
                        child: const Text('Find Duplicate Videos'),
                      ),
                    FButton(
                      variant: .primary,
                      size: .sm,
                      mainAxisSize: .min,
                      prefix: const Icon(FLucideIcons.sparkles, size: 15),
                      onPress: building ? null : onBuildClusters,
                      child: Text(building ? 'Clustering...' : 'Find Duplicate Clusters'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        Expanded(
          child: loading
              ? const Center(child: FCircularProgress())
              : clusters.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisSize: .min,
                        spacing: 10,
                        children: [
                          Icon(FLucideIcons.layers, size: 36, color: colors.mutedForeground),
                          Text(
                            'No clusters built yet. Click "Find Duplicate Clusters" to group similar shots.',
                            style: typography.body.sm.copyWith(color: colors.mutedForeground),
                          ),
                          FButton(
                            variant: .primary,
                            size: .sm,
                            mainAxisSize: .min,
                            onPress: building ? null : onBuildClusters,
                            child: const Text('Find Duplicate Clusters'),
                          ),
                        ],
                      ),
                    )
                  : ListView.separated(
                      itemCount: clusters.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 12),
                      itemBuilder: (context, idx) => _buildClusterCard(context, clusters[idx]),
                    ),
        ),
      ],
    );
  }

  Widget _buildClusterCard(BuildContext context, PhotoCluster cluster) {
    final colors = context.theme.colors;
    final typography = context.theme.typography;
    final chosenWinner = cluster.aiPickUuid ?? cluster.winnerUuid;

    return FCard(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: .stretch,
          spacing: 10,
          children: [
            Wrap(
              spacing: 10,
              runSpacing: 8,
              alignment: .spaceBetween,
              crossAxisAlignment: .center,
              children: [
                Column(
                  crossAxisAlignment: .start,
                  spacing: 2,
                  children: [
                    Text(cluster.title, style: typography.body.md.copyWith(fontWeight: .w700)),
                    Text(
                      '${formatShortDate(cluster.capturedAt)} • Save ${formatBytes(cluster.recoverableBytes)} by trashing ${cluster.extraUuids.length} extra(s)',
                      style: typography.body.xs.copyWith(color: colors.mutedForeground),
                    ),
                  ],
                ),
                Row(
                  mainAxisSize: .min,
                  spacing: 8,
                  children: [
                    FButton(
                      variant: .outline,
                      size: .xs,
                      mainAxisSize: .min,
                      prefix: const Icon(FLucideIcons.sparkles, size: 13),
                      onPress: () => onAiPick(cluster.clusterId),
                      child: Text('AI Pick (${aiConfig.provider})'),
                    ),
                    FButton(
                      variant: .destructive,
                      size: .xs,
                      mainAxisSize: .min,
                      prefix: const Icon(FLucideIcons.trash2, size: 13),
                      onPress: () => onTrashExtras(cluster.clusterId),
                      child: Text('Trash ${cluster.extraUuids.length} Extras'),
                    ),
                  ],
                ),
              ],
            ),
            if (cluster.aiPickReason != null)
              FAlert(
                title: const Text('AI Contact-Sheet Pick'),
                subtitle: Text(cluster.aiPickReason!),
              ),
            SizedBox(
              height: 185,
              child: ListView.separated(
                scrollDirection: .horizontal,
                itemCount: cluster.items.length,
                separatorBuilder: (_, _) => const SizedBox(width: 10),
                itemBuilder: (context, idx) {
                  final item = cluster.items[idx];
                  final isWinner = item.uuid == chosenWinner;
                  return FTappable(
                    onPress: () => onInspectItem(cluster.items, idx),
                    child: Container(
                      width: 165,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: isWinner ? colors.primary : colors.border,
                          width: isWinner ? 2 : 1,
                        ),
                        color: colors.muted,
                      ),
                      clipBehavior: .antiAlias,
                      child: Column(
                        crossAxisAlignment: .stretch,
                        children: [
                          Expanded(
                            child: Stack(
                              fit: .expand,
                              children: [
                                Image.network(thumbnailUrlBuilder(item.uuid), fit: .cover),
                                Positioned(
                                  top: 6,
                                  left: 6,
                                  child: FBadge(
                                    variant: isWinner ? .primary : .secondary,
                                    child: Text(isWinner ? 'Winner' : item.triageStatus == 'trash' ? 'Trash' : 'Extra'),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                            child: Row(
                              mainAxisAlignment: .spaceBetween,
                              children: [
                                Text(
                                  item.scores.overall != null ? item.scores.overall!.toStringAsFixed(2) : 'n/a',
                                  style: typography.body.xs.copyWith(fontWeight: .w600),
                                ),
                                Text(
                                  formatBytes(item.sizeBytes),
                                  style: typography.body.xs.copyWith(color: colors.mutedForeground),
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
