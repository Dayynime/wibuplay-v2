import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';

// Komponen tampilan player bergaya Animo, dipakai bersama oleh player anime,
// donghua, dan film/series (MovieBox) supaya desainnya seragam.

/// Judul besar + satu baris info ("Episode 12 • 912 ditonton • 480p")
/// + baris tambahan opsional (judul episode / season).
class PlayerTitleBlock extends StatelessWidget {
  const PlayerTitleBlock({
    super.key,
    required this.title,
    this.meta = const [],
    this.extra,
    this.extraAccent = false,
    this.error,
  });

  final String title;
  final List<String> meta;
  final String? extra;
  final bool extraAccent;

  /// Pesan error kecil berwarna aksen (mis. video gagal diputar).
  final String? error;

  @override
  Widget build(BuildContext context) {
    final metaText = meta.where((m) => m.trim().isNotEmpty).join(' \u2022 ');
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: AppColors.textWhite,
              fontSize: 18,
              fontWeight: FontWeight.w700,
              height: 1.3,
            ),
          ),
          if (metaText.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              metaText,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: AppColors.textSecondary, fontSize: 12.5),
            ),
          ],
          if ((extra ?? '').trim().isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              extra!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: extraAccent ? AppColors.accentViolet : AppColors.textSecondary,
                fontSize: 12.5,
                fontWeight: extraAccent ? FontWeight.w700 : FontWeight.w400,
              ),
            ),
          ],
          if ((error ?? '').isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              error!,
              style: const TextStyle(color: AppColors.accentViolet, fontSize: 12),
            ),
          ],
        ],
      ),
    );
  }
}

/// Baris tombol pil yang bisa digeser horizontal.
class PlayerActionRow extends StatelessWidget {
  const PlayerActionRow({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
      child: Row(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            children[i],
          ],
        ],
      ),
    );
  }
}

/// Tombol aksi berbentuk pil: ikon + label sebaris.
class PlayerActionPill extends StatelessWidget {
  const PlayerActionPill({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.active = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final fg = active ? AppColors.accentViolet : AppColors.textWhite;
    return Material(
      color: AppColors.surfaceDark,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 18, color: fg),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(color: fg, fontSize: 13, fontWeight: FontWeight.w600),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Kartu poster kecil + judul + "Lihat detail", dengan sinopsis ringkas
/// yang bisa dibuka-tutup.
class PlayerInfoCard extends StatelessWidget {
  const PlayerInfoCard({
    super.key,
    required this.poster,
    required this.title,
    this.subtitle = 'Lihat detail',
    this.onTap,
    this.synopsis,
    this.expanded = false,
    this.onToggleSynopsis,
  });

  /// Gambar poster (sudah dibungkus widget gambar milik masing-masing sumber).
  final Widget? poster;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;
  final String? synopsis;
  final bool expanded;
  final VoidCallback? onToggleSynopsis;

  @override
  Widget build(BuildContext context) {
    final syn = synopsis?.trim() ?? '';
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: Material(
        color: AppColors.surfaceDark,
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: SizedBox(
                        width: 40,
                        height: 56,
                        child: ColoredBox(
                          color: AppColors.surfaceVariantDark,
                          child: poster ?? const SizedBox.expand(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: AppColors.textWhite,
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            subtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: AppColors.textSecondary, fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                    if (onTap != null)
                      const Icon(Icons.chevron_right_rounded, color: AppColors.textSecondary),
                  ],
                ),
                if (syn.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  AnimatedSize(
                    duration: const Duration(milliseconds: 250),
                    curve: Curves.easeOut,
                    alignment: Alignment.topCenter,
                    child: Text(
                      syn,
                      maxLines: expanded ? null : 2,
                      overflow: expanded ? TextOverflow.visible : TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 12.5,
                        height: 1.5,
                      ),
                    ),
                  ),
                  if (onToggleSynopsis != null)
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: onToggleSynopsis,
                      child: Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          expanded ? 'Sembunyikan' : 'Selengkapnya',
                          style: const TextStyle(
                            color: AppColors.accentViolet,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Tab pil (mis. "Episode 68" | "Komentar"): putih kalau aktif.
class PlayerDetailTabs extends StatelessWidget {
  const PlayerDetailTabs({
    super.key,
    required this.labels,
    required this.selected,
    required this.onSelect,
  });

  final List<String> labels;
  final int selected;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 22, 16, 10),
      child: Row(
        children: [
          for (var i = 0; i < labels.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            Material(
              color: i == selected ? Colors.white : AppColors.surfaceDark,
              borderRadius: BorderRadius.circular(10),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => onSelect(i),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  child: Text(
                    labels[i],
                    style: TextStyle(
                      color: i == selected ? Colors.black : AppColors.textWhite,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Grid nomor episode yang ringkas (tanpa thumbnail).
Widget playerEpisodeGrid({
  required int count,
  required Widget Function(BuildContext context, int index) itemBuilder,
}) {
  return SliverPadding(
    padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
    sliver: SliverGrid(
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 72,
        mainAxisExtent: 46,
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
      ),
      delegate: SliverChildBuilderDelegate(itemBuilder, childCount: count),
    ),
  );
}

/// Satu kotak episode di grid: nomor + status (diputar / ditonton / terkunci).
class EpisodeGridTile extends StatelessWidget {
  const EpisodeGridTile({
    super.key,
    required this.label,
    required this.isCurrent,
    this.watched = false,
    this.locked = false,
    this.onTap,
  });

  final String label;
  final bool isCurrent;
  final bool watched;
  final bool locked;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final bg = isCurrent ? AppColors.accentViolet : AppColors.surfaceDark;
    final fg = isCurrent
        ? Colors.white
        : (watched ? AppColors.textSecondary : AppColors.textWhite);
    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(10),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: isCurrent ? null : onTap,
        child: Stack(
          children: [
            Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    maxLines: 1,
                    style: TextStyle(
                      color: fg,
                      fontSize: 14,
                      fontWeight: isCurrent ? FontWeight.w800 : FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ),
            if (locked)
              const Positioned(
                top: 4,
                right: 4,
                child: Icon(Icons.lock_rounded, size: 11, color: AppColors.accentViolet),
              )
            else if (watched)
              const Positioned(
                top: 4,
                right: 4,
                child: Icon(Icons.check_rounded, size: 11, color: AppColors.textSecondary),
              ),
            if (isCurrent)
              const Positioned(
                left: 0,
                right: 0,
                bottom: 4,
                child: Center(
                  child: SizedBox(
                    width: 14,
                    height: 2,
                    child: ColoredBox(color: Colors.white),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Tombol "Muat lebih banyak episode" di bawah grid.
class PlayerLoadMoreButton extends StatelessWidget {
  const PlayerLoadMoreButton({super.key, required this.loading, required this.onTap});

  final bool loading;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: SizedBox(
        height: 44,
        child: TextButton(
          onPressed: loading ? null : onTap,
          style: TextButton.styleFrom(
            backgroundColor: AppColors.surfaceDark,
            foregroundColor: AppColors.textWhite,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
          ),
          child: loading
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.expand_more_rounded, size: 20),
                    SizedBox(width: 4),
                    Text('Muat lebih banyak episode', style: TextStyle(fontWeight: FontWeight.w600)),
                  ],
                ),
        ),
      ),
    );
  }
}

/// Pil kecil "2x ⏩" di atas video selama video ditahan.
class HoldSpeedPill extends StatelessWidget {
  const HoldSpeedPill({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0x99000000),
        borderRadius: BorderRadius.circular(16),
      ),
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '2x',
            style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w700),
          ),
          SizedBox(width: 4),
          Icon(Icons.fast_forward_rounded, color: Colors.white, size: 18),
        ],
      ),
    );
  }
}

/// Garis progres tipis yang selalu terlihat di tepi bawah video saat kontrol
/// tersembunyi (portrait).
class PlayerMiniProgress extends StatelessWidget {
  const PlayerMiniProgress({super.key, required this.positionMs, required this.durationMs});

  final int positionMs;
  final int durationMs;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.bottomCenter,
      child: IgnorePointer(
        child: YtSeekBar(
          positionMs: positionMs,
          durationMs: durationMs,
          showThumb: false,
          onSeek: (_) {},
        ),
      ),
    );
  }
}

/// Seek bar tipis gaya YouTube: garis merah + bulatan, ketuk/geser = lompat.
/// [introMs] > 0 menandai bagian Opening dengan warna kuning tipis.
class YtSeekBar extends StatefulWidget {
  const YtSeekBar({
    super.key,
    required this.positionMs,
    required this.durationMs,
    required this.onSeek,
    this.introMs = 0,
    this.showThumb = true,
  });

  final int positionMs;
  final int durationMs;
  final int introMs;
  final bool showThumb;
  final ValueChanged<int> onSeek;

  @override
  State<YtSeekBar> createState() => _YtSeekBarState();
}

class _YtSeekBarState extends State<YtSeekBar> {
  bool _dragging = false;
  double? _dragFrac;

  int _msAt(double dx, double w) {
    final f = (dx / (w <= 0 ? 1 : w)).clamp(0.0, 1.0);
    _dragFrac = f;
    return (f * widget.durationMs).round();
  }

  void _stop() => setState(() {
        _dragging = false;
        _dragFrac = null;
      });

  @override
  Widget build(BuildContext context) {
    final dur = widget.durationMs <= 0 ? 1 : widget.durationMs;
    final posFrac = _dragging && _dragFrac != null
        ? _dragFrac!
        : (widget.positionMs / dur).clamp(0.0, 1.0);
    final introFrac = widget.introMs <= 0 ? 0.0 : (widget.introMs / dur).clamp(0.0, 1.0);
    final canSeek = widget.durationMs > 0;
    return LayoutBuilder(
      builder: (context, c) {
        final w = c.maxWidth;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: canSeek ? (d) => widget.onSeek(_msAt(d.localPosition.dx, w)) : null,
          onHorizontalDragStart: canSeek
              ? (d) {
                  setState(() => _dragging = true);
                  widget.onSeek(_msAt(d.localPosition.dx, w));
                }
              : null,
          onHorizontalDragUpdate: canSeek
              ? (d) {
                  final ms = _msAt(d.localPosition.dx, w);
                  setState(() {});
                  widget.onSeek(ms);
                }
              : null,
          onHorizontalDragEnd: (_) => _stop(),
          onHorizontalDragCancel: _stop,
          child: SizedBox(
            height: 20,
            width: w,
            child: CustomPaint(
              painter: _YtSeekPainter(
                pos: posFrac,
                intro: introFrac,
                thick: _dragging ? 5 : 3,
                thumb: widget.showThumb ? (_dragging ? 8 : 6) : 0,
              ),
            ),
          ),
        );
      },
    );
  }
}

class _YtSeekPainter extends CustomPainter {
  _YtSeekPainter({required this.pos, required this.intro, required this.thick, required this.thumb});

  final double pos;
  final double intro;
  final double thick;
  final double thumb;

  @override
  void paint(Canvas canvas, Size size) {
    final y = size.height / 2;
    final w = size.width;
    final p = Paint()
      ..strokeWidth = thick
      ..strokeCap = StrokeCap.butt;
    canvas.drawLine(Offset(0, y), Offset(w, y), p..color = const Color(0x4DFFFFFF));
    if (intro > 0) {
      canvas.drawLine(Offset(0, y), Offset(w * intro, y), p..color = const Color(0x99F6BE4F));
    }
    canvas.drawLine(Offset(0, y), Offset(w * pos, y), p..color = AppColors.accentViolet);
    if (thumb > 0) {
      canvas.drawCircle(Offset(w * pos, y), thumb, Paint()..color = AppColors.accentViolet);
    }
  }

  @override
  bool shouldRepaint(_YtSeekPainter o) =>
      o.pos != pos || o.intro != intro || o.thick != thick || o.thumb != thumb;
}
