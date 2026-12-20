import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../data/repository/toku_repository.dart';
import '../../components/net_image.dart';

/// Kartu poster tokusatsu: gambar 2:3, label episode / "Movie", judul, views.
class TokuPosterCard extends StatelessWidget {
  const TokuPosterCard({super.key, required this.post, required this.onTap, this.width});

  final TokuPost post;
  final VoidCallback onTap;

  /// Lebar tetap (untuk baris horizontal); null = ikut grid.
  final double? width;

  @override
  Widget build(BuildContext context) {
    final ep = post.episodeLabel;
    final card = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AspectRatio(
            aspectRatio: 2 / 3,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ColoredBox(
                    color: AppColors.surfaceVariantDark,
                    child: post.poster.isEmpty
                        ? const Icon(Icons.movie_outlined, color: AppColors.textMuted)
                        : NetImage(post.poster),
                  ),
                  Positioned(
                    left: 6,
                    top: 6,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                      decoration: BoxDecoration(
                        color: ep == null ? const Color(0xE6F3BE4A) : const Color(0xE6E5384A),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        ep == null ? 'MOVIE' : 'EP $ep',
                        style: TextStyle(
                          color: ep == null ? const Color(0xFF2A1C05) : Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            post.shortTitle,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: AppColors.textWhite, fontSize: 12.5, fontWeight: FontWeight.w600, height: 1.25),
          ),
          if (post.views != null)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                '${tokuCompact(post.views!)} views',
                style: const TextStyle(color: AppColors.textMuted, fontSize: 11),
              ),
            ),
        ],
      ),
    );
    return width == null ? card : SizedBox(width: width, child: card);
  }
}

/// Kartu series bergaya menu situs: ikon persegi (ikon menu tokusatsuindo
/// kalau ada, kalau tidak sampul postingan terbaru), nama, jumlah video.
class TokuSeriesCard extends ConsumerWidget {
  const TokuSeriesCard({super.key, required this.category, required this.onTap});

  final TokuCategory category;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final icon = ref.watch(tokuHomeProvider).valueOrNull?.iconFor(category);
    final cover = icon == null ? (ref.watch(tokuCoverProvider(category.id)).valueOrNull ?? '') : '';
    return Material(
      color: AppColors.surfaceDark,
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AspectRatio(
                aspectRatio: 1,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: ColoredBox(
                    color: AppColors.surfaceVariantDark,
                    child: icon != null
                        ? NetImage(icon, fit: BoxFit.cover)
                        : cover.isEmpty
                            ? const Icon(Icons.bolt_rounded, color: AppColors.textMuted)
                            : NetImage(cover, fit: BoxFit.cover),
                  ),
                ),
              ),
              const SizedBox(height: 7),
              Text(
                category.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: AppColors.textWhite, fontSize: 12.5, fontWeight: FontWeight.w700, height: 1.2),
              ),
              const SizedBox(height: 2),
              Text(
                '${category.count} video',
                style: const TextStyle(color: AppColors.textMuted, fontSize: 11),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Grid 3 kolom untuk kartu series.
const tokuSeriesGridDelegate = SliverGridDelegateWithFixedCrossAxisCount(
  crossAxisCount: 3,
  childAspectRatio: 0.7,
  crossAxisSpacing: 10,
  mainAxisSpacing: 10,
);

/// Kartu franchise di hub Beranda: warna franchise + ikon menu situs.
class TokuFranchiseTile extends StatelessWidget {
  const TokuFranchiseTile({
    super.key,
    required this.label,
    required this.subtitle,
    required this.icon,
    required this.color,
    required this.onTap,
    this.wide = false,
  });

  final String label;
  final String subtitle;
  final String icon;
  final Color color;
  final VoidCallback onTap;

  /// Versi memanjang (untuk Movie & Special).
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final img = ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: SizedBox(width: wide ? 44 : 46, height: wide ? 44 : 46, child: NetImage(icon, fit: BoxFit.cover)),
    );
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 2),
        Text(subtitle, style: TextStyle(color: Colors.white.withValues(alpha: 0.72), fontSize: 11.5)),
      ],
    );
    return Material(
      color: color,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: wide
              ? Row(
                  children: [
                    img,
                    const SizedBox(width: 12),
                    Expanded(child: text),
                    const Icon(Icons.chevron_right_rounded, color: Colors.white),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [img, const SizedBox(height: 10), text],
                ),
        ),
      ),
    );
  }
}

/// Baris episode terbaru: poster kecil, judul, episode, waktu upload.
class TokuEpisodeRow extends StatelessWidget {
  const TokuEpisodeRow({super.key, required this.post, required this.onTap});

  final TokuPost post;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ep = post.episodeLabel;
    final meta = [
      ep == null ? 'Movie / Special' : 'Episode $ep',
      if (post.date != null) tokuAgo(post.date!),
      if (post.views != null) '${tokuCompact(post.views!)} views',
    ].join(' • ');
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: SizedBox(
                width: 46,
                height: 66,
                child: ColoredBox(
                  color: AppColors.surfaceVariantDark,
                  child: post.poster.isEmpty ? const SizedBox.expand() : NetImage(post.poster),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    post.shortTitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: AppColors.textWhite, fontSize: 13.5, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 3),
                  Text(meta, style: const TextStyle(color: AppColors.textMuted, fontSize: 11.5)),
                ],
              ),
            ),
            const SizedBox(width: 8),
            const Icon(Icons.play_circle_outline_rounded, color: AppColors.textSecondary),
          ],
        ),
      ),
    );
  }
}

/// "2 jam lalu", "kemarin", "3 hari lalu", atau tanggal.
String tokuAgo(DateTime t) {
  final d = DateTime.now().difference(t.toLocal());
  if (d.inMinutes < 1) return 'baru saja';
  if (d.inHours < 1) return '${d.inMinutes} mnt lalu';
  if (d.inHours < 24) return '${d.inHours} jam lalu';
  if (d.inDays == 1) return 'kemarin';
  if (d.inDays < 7) return '${d.inDays} hari lalu';
  final l = t.toLocal();
  const bln = ['Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun', 'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des'];
  return '${l.day} ${bln[l.month - 1]} ${l.year}';
}

String tokuCompact(int n) {
  if (n >= 1000000) return '${(n / 1000000).toStringAsFixed(1).replaceAll('.0', '')}jt';
  if (n >= 1000) return '${(n / 1000).toStringAsFixed(1).replaceAll('.0', '')}rb';
  return '$n';
}

/// Grid 3 kolom untuk poster.
const tokuGridDelegate = SliverGridDelegateWithFixedCrossAxisCount(
  crossAxisCount: 3,
  childAspectRatio: 0.49,
  crossAxisSpacing: 10,
  mainAxisSpacing: 12,
);
