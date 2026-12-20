import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/error_message.dart';
import '../../../core/theme/app_colors.dart';
import '../../../data/repository/toku_repository.dart';
import '../../../providers.dart';
import '../../components/common_components.dart';
import '../../components/net_image.dart';
import '../../glass/glass.dart';
import '../player/player_ui_kit.dart';
import 'toku_player_screen.dart' show kTokuEpisodePrefix;

/// Halaman satu series tokusatsu: sampul, tombol mulai dari Episode 1, grid
/// episode, lalu Movie & Special milik series itu.
class TokuSeriesScreen extends ConsumerWidget {
  const TokuSeriesScreen({
    super.key,
    required this.category,
    required this.onBackClick,
    required this.onPostClick,
  });

  final TokuCategory category;
  final VoidCallback onBackClick;
  final ValueChanged<String> onPostClick;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(tokuSeriesPostsProvider(category.id));
    final cover = ref.watch(tokuCoverProvider(category.id)).valueOrNull ?? '';
    final bottom = MediaQuery.paddingOf(context).bottom;

    return GlassScaffold(
      backgroundColor: AppColors.backgroundDark,
      appBar: GlassAppBar(
        leading: IconButton(onPressed: onBackClick, icon: const Icon(Icons.arrow_back_rounded)),
        title: Text(category.name, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator(color: AppColors.accentViolet)),
        error: (e, _) => Center(
          child: ErrorState(
            message: errorMessage(e, 'Gagal memuat episode.'),
            onRetry: () => ref.invalidate(tokuSeriesPostsProvider(category.id)),
          ),
        ),
        data: (posts) {
          final eps = posts.where((p) => p.episodeNum != null).toList();
          final specials = posts.where((p) => p.episodeNum == null).toList();
          final watchedIds = {
            for (final h in ref.read(localStoreProvider).history)
              if (h.episodeId.startsWith(kTokuEpisodePrefix)) h.episodeId,
          };
          final first = eps.isNotEmpty ? eps.first : (posts.isNotEmpty ? posts.first : null);
          // Siapkan link episode tombol "Mulai" supaya langsung jalan saat ditekan.
          if (first != null) ref.read(tokuRepositoryProvider).prefetch(first.slug);
          return CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: SizedBox(
                          width: 110,
                          height: 165,
                          child: ColoredBox(
                            color: AppColors.surfaceVariantDark,
                            child: cover.isEmpty ? const SizedBox.expand() : NetImage(cover),
                          ),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              category.name,
                              style: const TextStyle(
                                color: AppColors.textWhite,
                                fontSize: 19,
                                fontWeight: FontWeight.w800,
                                height: 1.25,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              [
                                if (eps.isNotEmpty) '${eps.length} episode',
                                if (specials.isNotEmpty) '${specials.length} movie/special',
                              ].join(' • '),
                              style: const TextStyle(color: AppColors.textSecondary, fontSize: 12.5),
                            ),
                            const SizedBox(height: 4),
                            const Text(
                              'Sub Indonesia • tokusatsuindo.com',
                              style: TextStyle(color: AppColors.textMuted, fontSize: 11.5),
                            ),
                            const SizedBox(height: 14),
                            if (first != null)
                              SizedBox(
                                height: 42,
                                child: FilledButton.icon(
                                  onPressed: () => onPostClick(first.slug),
                                  style: FilledButton.styleFrom(
                                    backgroundColor: AppColors.accentViolet,
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                  ),
                                  icon: const Icon(Icons.play_arrow_rounded),
                                  label: Text(
                                    first.episodeLabel == null ? 'Tonton' : 'Mulai Episode ${first.episodeLabel}',
                                    style: const TextStyle(fontWeight: FontWeight.w700),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (eps.isNotEmpty) ...[
                SliverToBoxAdapter(
                  child: PlayerDetailTabs(
                    labels: ['Episode ${eps.length}'],
                    selected: 0,
                    onSelect: (_) {},
                  ),
                ),
                playerEpisodeGrid(
                  count: eps.length,
                  itemBuilder: (_, i) {
                    final e = eps[i];
                    final watched = watchedIds.contains('$kTokuEpisodePrefix${e.slug}');
                    return EpisodeGridTile(
                      label: e.episodeLabel ?? '-',
                      isCurrent: false,
                      watched: watched,
                      onTap: () => onPostClick(e.slug),
                    );
                  },
                ),
              ],
              if (specials.isNotEmpty) ...[
                const SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(16, 24, 16, 10),
                    child: Text(
                      'Movie & Special',
                      style: TextStyle(color: AppColors.textWhite, fontSize: 16, fontWeight: FontWeight.w800),
                    ),
                  ),
                ),
                SliverList.builder(
                  itemCount: specials.length,
                  itemBuilder: (_, i) {
                    final p = specials[i];
                    return ListTile(
                      onTap: () => onPostClick(p.slug),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
                      leading: ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: SizedBox(
                          width: 44,
                          height: 64,
                          child: ColoredBox(
                            color: AppColors.surfaceVariantDark,
                            child: p.poster.isEmpty ? const SizedBox.expand() : NetImage(p.poster),
                          ),
                        ),
                      ),
                      title: Text(
                        p.shortTitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: AppColors.textWhite, fontSize: 13.5, fontWeight: FontWeight.w600),
                      ),
                      trailing: const Icon(Icons.play_circle_outline_rounded, color: AppColors.textSecondary),
                    );
                  },
                ),
              ],
              SliverToBoxAdapter(child: SizedBox(height: 28 + bottom)),
            ],
          );
        },
      ),
    );
  }
}
