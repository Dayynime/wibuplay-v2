import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../core/lite_mode.dart';
import '../../core/achievements.dart' show AchShape;

/// Emblem achievement gaya rank game (digambar, tanpa aset):
/// rim metal bergradasi + plat gelap + simbol menyala + pita tier.
/// Tier 2+ dapat sayap, 3+ mahkota, 4 ring hologram. Tier 0 = terkunci (abu-abu + gembok).
/// Ring luar berputar pelan (mati kalau "kurangi animasi" aktif / [animate] false).
class AchievementEmblem extends StatefulWidget {
  const AchievementEmblem({
    super.key,
    required this.shape,
    required this.icon,
    required this.tier,
    this.size = 120,
    this.animate = true,
  });

  final AchShape shape;
  final IconData icon;

  /// 0 = terkunci, 1..4 = Perunggu, Perak, Emas, Legenda.
  final int tier;
  final double size;
  final bool animate;

  @override
  State<AchievementEmblem> createState() => _AchievementEmblemState();
}

class _AchievementEmblemState extends State<AchievementEmblem> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(seconds: 24));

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

  void _sync() {
    final reduce = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final run = widget.animate && widget.tier > 0 && !reduce;
    if (run && !_c.isAnimating) {
      _c.liteRepeat();
    } else if (!run && _c.isAnimating) {
      _c.stop();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Digambar sekali, dipisah 3 lapis. Yang berputar cuma lapis ring, dan
    // diputar lewat Transform (cuma geser layer yang sudah jadi), jadi tidak
    // menggambar ulang blur/teks tiap frame -> scroll profil tetap mulus.
    final icon = widget.tier == 0 ? Icons.lock_rounded : widget.icon;
    final tier = widget.tier.clamp(0, 4);
    _EmblemPainter layer(_EmblemLayer l) => _EmblemPainter(shape: widget.shape, icon: icon, tier: tier, layer: l);
    return RepaintBoundary(
      child: SizedBox.square(
        dimension: widget.size,
        child: Stack(
          fit: StackFit.expand,
          children: [
            CustomPaint(painter: layer(_EmblemLayer.back)),
            RotationTransition(
              turns: _c,
              child: RepaintBoundary(child: CustomPaint(painter: layer(_EmblemLayer.ring))),
            ),
            if (tier == 4)
              AnimatedBuilder(
                animation: _c,
                builder: (_, child) => Transform.rotate(angle: -_c.value * 2 * math.pi * 0.66, child: child),
                child: RepaintBoundary(child: CustomPaint(painter: layer(_EmblemLayer.outerRing))),
              ),
            CustomPaint(painter: layer(_EmblemLayer.front)),
          ],
        ),
      ),
    );
  }
}

class _TierStyle {
  const _TierStyle(this.metal, this.accent, this.edge, this.sym, this.num, {this.diagonal = false});

  final List<Color> metal;
  final Color accent;
  final Color edge;
  final Color sym;
  final String num;
  final bool diagonal;
}

const _metalStops = [0.0, 0.35, 0.55, 0.8, 1.0];

const _styles = <_TierStyle>[
  _TierStyle(
    [Color(0xFF4B5263), Color(0xFF2C3240), Color(0xFF1D2230), Color(0xFF3A4150), Color(0xFF151923)],
    Color(0xFF7C8596),
    Color(0xFF2A2F3B),
    Color(0xFF8A93A5),
    'LOCK',
  ),
  _TierStyle(
    [Color(0xFFFFD9B0), Color(0xFFC9803F), Color(0xFF7E4519), Color(0xFFE0A066), Color(0xFF5E3112)],
    Color(0xFFF4AE6C),
    Color(0xFF4A250C),
    Color(0xFFFFF4E6),
    'I',
  ),
  _TierStyle(
    [Color(0xFFFFFFFF), Color(0xFFC9D2DC), Color(0xFF6F7A89), Color(0xFFE6ECF2), Color(0xFF4A5563)],
    Color(0xFFE2E8F0),
    Color(0xFF3E4856),
    Color(0xFFFFFFFF),
    'II',
  ),
  _TierStyle(
    [Color(0xFFFFF6C2), Color(0xFFF2C14E), Color(0xFF9C6A0C), Color(0xFFFFDB70), Color(0xFF6E4906)],
    Color(0xFFFFD86B),
    Color(0xFF5C3D04),
    Color(0xFFFFFBEB),
    'III',
  ),
  _TierStyle(
    [Color(0xFFF5D0FE), Color(0xFFC084FC), Color(0xFF5B21B6), Color(0xFF67E8F9), Color(0xFF312E81)],
    Color(0xFFE9D5FF),
    Color(0xFF2E0A5C),
    Color(0xFFFFFFFF),
    'IV',
    diagonal: true,
  ),
];

/// Warna aksen tier (dipakai juga oleh chip / progres di UI).
Color achievementTierColor(int tier) => _styles[tier.clamp(0, 4)].accent;

/// Lapis emblem: belakang (aura, sayap), ring berputar, ring luar (tier IV,
/// berputar berlawanan), depan (mahkota, inti, simbol, pita).
enum _EmblemLayer { back, ring, outerRing, front }

class _EmblemPainter extends CustomPainter {
  _EmblemPainter({required this.shape, required this.icon, required this.tier, required this.layer});

  final AchShape shape;
  final IconData icon;
  final int tier;
  final _EmblemLayer layer;

  static const Offset _c = Offset(100, 100);
  static const Rect _box = Rect.fromLTWH(0, 0, 200, 200);

  // Matriks (column-major): cermin horizontal di x=100, dan skala 0.84 ke tengah.
  static final Float64List _mirror = Float64List.fromList([-1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 200, 0, 0, 1]);
  static final Float64List _inner = Float64List.fromList([0.84, 0, 0, 0, 0, 0.84, 0, 0, 0, 0, 1, 0, 16, 16, 0, 1]);

  static final Path _wing = Path()
    ..moveTo(66, 84)
    ..cubicTo(46, 72, 26, 62, 8, 42)
    ..cubicTo(16, 70, 26, 86, 40, 96)
    ..cubicTo(26, 98, 14, 98, 2, 94)
    ..cubicTo(16, 110, 36, 118, 56, 116)
    ..cubicTo(44, 124, 32, 130, 20, 134)
    ..cubicTo(40, 142, 58, 140, 72, 128)
    ..close();

  static final Path _crown = Path()
    ..moveTo(70, 46)
    ..lineTo(76, 20)
    ..lineTo(89, 36)
    ..lineTo(100, 10)
    ..lineTo(111, 36)
    ..lineTo(124, 20)
    ..lineTo(130, 46)
    ..close();

  static final Path _ribbon = Path()
    ..moveTo(56, 152)
    ..lineTo(144, 152)
    ..lineTo(154, 162)
    ..lineTo(144, 172)
    ..lineTo(56, 172)
    ..lineTo(46, 162)
    ..close();

  static Path _core(AchShape s) {
    switch (s) {
      case AchShape.shield:
        return Path()
          ..moveTo(100, 30)
          ..lineTo(148, 50)
          ..lineTo(148, 98)
          ..cubicTo(148, 130, 126, 152, 100, 166)
          ..cubicTo(74, 152, 52, 130, 52, 98)
          ..lineTo(52, 50)
          ..close();
      case AchShape.star:
        final p = Path();
        for (var i = 0; i < 16; i++) {
          final r = i.isEven ? 66.0 : 42.0;
          final a = -math.pi / 2 + i * math.pi / 8;
          final o = Offset(100 + r * math.cos(a), 100 + r * math.sin(a));
          if (i == 0) {
            p.moveTo(o.dx, o.dy);
          } else {
            p.lineTo(o.dx, o.dy);
          }
        }
        return p..close();
      case AchShape.hex:
        return Path()
          ..moveTo(100, 30)
          ..lineTo(152, 60)
          ..lineTo(152, 140)
          ..lineTo(100, 170)
          ..lineTo(48, 140)
          ..lineTo(48, 60)
          ..close();
      case AchShape.pent:
        return Path()
          ..moveTo(100, 28)
          ..lineTo(160, 68)
          ..lineTo(142, 152)
          ..lineTo(58, 152)
          ..lineTo(40, 68)
          ..close();
      case AchShape.circle:
        return Path()..addOval(Rect.fromCircle(center: _c, radius: 64));
      case AchShape.diamond:
        return Path()
          ..moveTo(100, 26)
          ..lineTo(168, 100)
          ..lineTo(100, 174)
          ..lineTo(32, 100)
          ..close();
    }
  }

  static Path _plate(AchShape s) {
    switch (s) {
      case AchShape.star:
        return Path()..addOval(Rect.fromCircle(center: _c, radius: 40));
      case AchShape.circle:
        return Path()..addOval(Rect.fromCircle(center: _c, radius: 52));
      default:
        return _core(s).transform(_inner);
    }
  }

  void _dashedRing(Canvas canvas, double r, double dash, double gap, double start, Paint paint) {
    final n = (2 * math.pi * r / (dash + gap)).floor();
    final step = 2 * math.pi / n;
    final sweep = dash / r;
    final rect = Rect.fromCircle(center: _c, radius: r);
    for (var i = 0; i < n; i++) {
      canvas.drawArc(rect, start + i * step, sweep, false, paint);
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    final st = _styles[tier];
    final s = size.width / 200;
    const spin = 0.0;
    canvas.save();
    canvas.scale(s);

    final metal = Paint()
      ..shader = LinearGradient(
        begin: st.diagonal ? Alignment.topLeft : Alignment.topCenter,
        end: st.diagonal ? Alignment.bottomRight : Alignment.bottomCenter,
        colors: st.metal,
        stops: _metalStops,
      ).createShader(_box);
    final dark = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFF1E2748), Color(0xFF070B18)],
      ).createShader(_box);
    Paint stroke(Color c, double w) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = w
      ..strokeJoin = StrokeJoin.round
      ..color = c;

    if (layer == _EmblemLayer.back) {
    // Aura
    if (tier > 0) {
      canvas.drawCircle(
        _c,
        72,
        Paint()
          ..color = st.accent.withValues(alpha: 0.22)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 26),
      );
    }

    // Sayap (Perak ke atas)
    if (tier >= 2) {
      final r = _wing.transform(_mirror);
      for (final w in [_wing, r]) {
        canvas.drawPath(w, metal);
        canvas.drawPath(w, stroke(st.edge, 1));
      }
    }

    // Ring HUD
    canvas.drawCircle(_c, 90, stroke(st.accent.withValues(alpha: 0.28), 1));
    }
    if (layer == _EmblemLayer.ring) {
    final ring = stroke(st.accent, 3)..strokeCap = StrokeCap.round;
    if (tier > 0) {
      _dashedRing(
        canvas,
        83,
        3,
        11,
        spin,
        stroke(st.accent.withValues(alpha: 0.7), 3)
          ..strokeCap = StrokeCap.round
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
      );
    }
    _dashedRing(canvas, 83, 3, 11, spin, ring);
    }
    if (layer == _EmblemLayer.outerRing && tier == 4) {
      _dashedRing(canvas, 96, 22, 14, 0, stroke(const Color(0xCC67E8F9), 1.5));
    }
    if (layer == _EmblemLayer.front) {

    // Mahkota (Emas ke atas)
    if (tier >= 3) {
      canvas.drawPath(_crown, metal);
      canvas.drawPath(_crown, stroke(st.edge, 1.5));
      canvas.drawCircle(const Offset(100, 24), 3.5, Paint()..color = st.accent);
    }

    // Inti + plat dalam
    final core = _core(shape);
    canvas.drawPath(core, metal);
    canvas.drawPath(core, stroke(st.edge, 2));
    final plate = _plate(shape);
    canvas.drawPath(plate, dark);
    canvas.drawPath(plate, stroke(st.accent.withValues(alpha: 0.7), 1.5));

    // Simbol menyala
    const pulse = 1.0;
    final tp = TextPainter(
      textDirection: TextDirection.ltr,
      text: TextSpan(
        text: String.fromCharCode(icon.codePoint),
        style: TextStyle(
          fontFamily: icon.fontFamily,
          package: icon.fontPackage,
          fontSize: 46,
          height: 1,
          color: st.sym.withValues(alpha: pulse),
          shadows: tier == 0 ? null : [Shadow(color: st.accent, blurRadius: 12)],
        ),
      ),
    )..layout();
    tp.paint(canvas, Offset(100 - tp.width / 2, 97 - tp.height / 2));

    // Pita tier
    canvas.drawPath(_ribbon, dark);
    canvas.drawPath(_ribbon, stroke(st.accent, 1.5));
    final num = TextPainter(
      textDirection: TextDirection.ltr,
      text: TextSpan(
        text: st.num,
        style: GoogleFonts.orbitron(
          fontSize: 12,
          fontWeight: FontWeight.w800,
          letterSpacing: 3,
          height: 1,
          color: st.accent,
        ),
      ),
    )..layout();
    num.paint(canvas, Offset(100 - num.width / 2 + 1.5, 162 - num.height / 2));
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _EmblemPainter old) =>
      old.shape != shape || old.icon != icon || old.tier != tier || old.layer != layer;
}
