import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/lite_mode.dart';

const _tierColors = <Color>[
  Color(0xFF7C8596),
  Color(0xFFF4AE6C),
  Color(0xFFE2E8F0),
  Color(0xFFFFD86B),
  Color(0xFFE9D5FF),
];

/// Warna aksen tier (dipakai juga oleh chip / progres di UI).
Color achievementTierColor(int tier) => _tierColors[tier.clamp(0, 4).toInt()];

/// Badge achievement dari aset assets/achievements/<id>_<tier>.webp.
/// Tier 0 (terkunci) = gambar Perunggu dibuat abu-abu gelap + gembok.
/// [animate] = cahaya berdenyut, mengambang pelan, dan kilau menyapu seperti
/// lambang rank. Matikan di daftar panjang supaya scroll tetap ringan.
class AchievementEmblem extends StatefulWidget {
  const AchievementEmblem({
    super.key,
    required this.id,
    required this.tier,
    this.size = 120,
    this.animate = true,
    this.locked = false,
  });

  /// AchievementDef.id
  final String id;

  /// 0 = terkunci, 1..4 = Perunggu, Perak, Emas, Legenda.
  final int tier;
  final double size;
  final bool animate;

  /// Tampilkan gambar [tier] ini sebagai terkunci (abu-abu + gembok).
  final bool locked;

  @override
  State<AchievementEmblem> createState() => _AchievementEmblemState();
}

class _AchievementEmblemState extends State<AchievementEmblem> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(seconds: 4));

  bool get _run =>
      widget.animate && !widget.locked && widget.tier > 0 && !(MediaQuery.maybeDisableAnimationsOf(context) ?? false);

  void _sync() {
    if (_run && !_c.isAnimating) {
      _c.liteRepeat();
    } else if (!_run && _c.isAnimating) {
      _c.stop();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(covariant AchievementEmblem old) {
    super.didUpdateWidget(old);
    _sync();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  // Abu-abu gelap untuk badge terkunci.
  static const _locked = ColorFilter.matrix(<double>[
    0.13, 0.38, 0.05, 0, 0, //
    0.14, 0.40, 0.05, 0, 0, //
    0.16, 0.46, 0.06, 0, 0, //
    0, 0, 0, 0.9, 0, //
  ]);

  @override
  Widget build(BuildContext context) {
    final tier = widget.tier.clamp(0, 4).toInt();
    final size = widget.size;
    final image = Image.asset(
      'assets/achievements/${widget.id}_${tier == 0 ? 1 : tier}.webp',
      width: size,
      height: size,
      cacheWidth: math.min(384, (size * MediaQuery.devicePixelRatioOf(context)).ceil()),
      fit: BoxFit.contain,
      filterQuality: FilterQuality.medium,
      gaplessPlayback: true,
    );
    if (tier == 0 || widget.locked) {
      return SizedBox.square(
        dimension: size,
        child: Stack(
          alignment: Alignment.center,
          children: [
            ColorFiltered(colorFilter: _locked, child: image),
            Positioned(
              bottom: size * 0.05,
              child: Container(
                padding: EdgeInsets.all(size * 0.045),
                decoration: BoxDecoration(
                  color: const Color(0xFF151A28),
                  shape: BoxShape.circle,
                  border: Border.all(color: const Color(0xFF4B5263), width: math.max(1.0, size * 0.012)),
                ),
                child: Icon(Icons.lock_rounded, size: size * 0.13, color: const Color(0xFFA3ACBD)),
              ),
            ),
          ],
        ),
      );
    }
    if (!_run) return SizedBox.square(dimension: size, child: image);

    final glow = _tierColors[tier];
    return RepaintBoundary(
      child: SizedBox.square(
        dimension: size,
        child: AnimatedBuilder(
          animation: _c,
          child: image,
          builder: (context, child) {
            final t = _c.value;
            final pulse = 0.5 + 0.5 * math.sin(t * math.pi * 4);
            final sx = -3.0 + 6.0 * t; // kilau lewat sekali per putaran, lalu jeda
            return Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.center,
              children: [
                Container(
                  width: size * 0.5,
                  height: size * 0.5,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: glow.withValues(alpha: (0.05 + 0.05 * tier) * (0.6 + 0.4 * pulse)),
                        blurRadius: size * (0.26 + 0.1 * pulse),
                        spreadRadius: size * 0.03,
                      ),
                    ],
                  ),
                ),
                Transform.translate(
                  offset: Offset(0, math.sin(t * math.pi * 2) * size * 0.02),
                  child: Transform.scale(
                    scale: 1 + 0.015 * pulse,
                    child: ShaderMask(
                      blendMode: BlendMode.srcATop,
                      shaderCallback: (rect) => LinearGradient(
                        begin: Alignment(sx - 0.5, -1),
                        end: Alignment(sx + 0.5, 1),
                        colors: [
                          Colors.white.withValues(alpha: 0),
                          Colors.white.withValues(alpha: 0.42),
                          Colors.white.withValues(alpha: 0),
                        ],
                        stops: const [0.35, 0.5, 0.65],
                      ).createShader(rect),
                      child: child,
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
