import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/lite_mode.dart';
import '../../data/repository/toku_repository.dart';
import 'net_image.dart';

/// Slide promosi Tokusatsu di carousel Beranda (gaya banner streaming):
/// tiga kolom poster asli (Series Tayang + Movie & Special) miring di kanan
/// yang bergeser pelan naik/turun, teks "Sekarang streaming" di kiri.
/// Animasi cuma jalan saat slide terlihat (dan diam di Mode Ringan).
class HeroTokuSlide extends ConsumerStatefulWidget {
  const HeroTokuSlide({super.key, required this.active, required this.onTap});

  final bool active;
  final VoidCallback onTap;

  @override
  ConsumerState<HeroTokuSlide> createState() => _HeroTokuSlideState();
}

const _posterW = 62.0;
const _posterH = 92.0;
const _gap = 6.0;
const _placeholder = [Color(0xFF1D5E3A), Color(0xFF8A2C2C), Color(0xFF24508A), Color(0xFF6B4A12), Color(0xFF4A3A7A)];

class _HeroTokuSlideState extends ConsumerState<HeroTokuSlide> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(seconds: 18));

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(covariant HeroTokuSlide old) {
    super.didUpdateWidget(old);
    _sync();
  }

  void _sync() {
    if (widget.active && !_c.isAnimating) {
      _c.liteRepeat();
    } else if (!widget.active && _c.isAnimating) {
      _c.stop();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Widget _poster(String? url, int i) => ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: SizedBox(
          width: _posterW,
          height: _posterH,
          child: ColoredBox(
            color: _placeholder[i % _placeholder.length],
            child: url == null || url.isEmpty ? null : NetImage(url),
          ),
        ),
      );

  /// Satu kolom poster yang berulang mulus; [dir] 1 = naik, -1 = turun.
  Widget _column(List<String?> posters, int seed, double dir) {
    const per = 4;
    final list = [for (var i = 0; i < per; i++) posters.isEmpty ? null : posters[(seed + i) % posters.length]];
    const setH = per * (_posterH + _gap);
    return AnimatedBuilder(
      animation: _c,
      builder: (context, child) {
        final v = _c.value;
        final dy = dir > 0 ? -v * setH : -(1 - v) * setH;
        return Transform.translate(offset: Offset(0, dy), child: child);
      },
      child: Column(
        children: [
          for (var r = 0; r < 2; r++)
            for (var i = 0; i < per; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: _gap),
                child: _poster(list[i], seed + i),
              ),
        ],
      ),
    );
  }

  Widget _pill(IconData icon, String text, {required Color bg, Color fg = Colors.white}) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(99)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: fg),
            const SizedBox(width: 5),
            Text(text, style: TextStyle(color: fg, fontSize: 12.5, fontWeight: FontWeight.w800)),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final home = ref.watch(tokuHomeProvider).valueOrNull;
    final posters = <String?>[
      for (final p in [...?home?.airing, ...?home?.specials])
        if (p.poster.isNotEmpty) p.poster,
    ];
    // Jumlah video sub Indo di situs (dibulatkan ke bawah per seribu).
    int? total;
    for (final c in ref.watch(tokuCategoriesProvider).valueOrNull ?? const <TokuCategory>[]) {
      if (c.slug == 'sub-indonesia') total = c.count;
    }
    final subtitle = total != null && total >= 1000
        ? '${total ~/ 1000}.000+ video sub Indo. Rider, Sentai, Ultraman.'
        : 'Kamen Rider, Super Sentai, Ultraman. Sub Indo.';

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.onTap,
      child: ColoredBox(
        color: const Color(0xFF08080C),
        child: Stack(
          fit: StackFit.expand,
          children: [
            // Kolom poster miring di kanan.
            Positioned(
              right: -34,
              top: -70,
              bottom: -70,
              child: Transform.rotate(
                angle: -0.21,
                child: ClipRect(
                  child: SizedBox(
                    width: _posterW * 3 + _gap * 2,
                    child: OverflowBox(
                      alignment: Alignment.topCenter,
                      maxHeight: double.infinity,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _column(posters, 0, 1),
                          const SizedBox(width: _gap),
                          Padding(
                            padding: const EdgeInsets.only(top: 34),
                            child: _column(posters, 4, -1),
                          ),
                          const SizedBox(width: _gap),
                          _column(posters, 8, 1),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            // Gelap di kiri supaya teks terbaca.
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                  colors: [Color(0xFF08080C), Color(0xF208080C), Color(0x8008080C), Color(0x0008080C)],
                  stops: [0, 0.45, 0.66, 0.85],
                ),
              ),
            ),
            Positioned(
              left: 16,
              top: 16,
              bottom: 14,
              width: 200,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'SEKARANG STREAMING',
                    style: TextStyle(
                      color: Color(0xFFFF3B5C),
                      fontSize: 10.5,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 2.6,
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Dunia\nTokusatsu',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 27,
                      height: 1.02,
                      fontWeight: FontWeight.w900,
                      letterSpacing: -0.3,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    subtitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Color(0xFFB9B9C4), fontSize: 12, height: 1.3),
                  ),
                  const Spacer(),
                  Row(
                    children: [
                      _pill(Icons.play_arrow_rounded, 'Tonton', bg: const Color(0xFFE4344A)),
                      const SizedBox(width: 6),
                      _pill(Icons.groups_rounded, 'Nobar', bg: Colors.white.withValues(alpha: 0.14)),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
