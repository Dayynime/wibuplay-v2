import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../redesign/z_kit.dart';

/// Warna garis tebal ala stiker.
const Color kStreakInk = Color(0xFF2A0A12);

/// Palet api per tingkat: [ujung, terang, tengah, dasar].
const List<List<Color>> kFirePalettes = [
  [Color(0xFFFFF3A8), Color(0xFFFFB11F), Color(0xFFFF5A1F), Color(0xFFD81B3C)], // oranye
  [Color(0xFFFFE3F1), Color(0xFFFF8CC6), Color(0xFFFF3D9A), Color(0xFFB0125E)], // pink
  [Color(0xFFF3E6FF), Color(0xFFC79BFF), Color(0xFF9146FF), Color(0xFF4B14B8)], // ungu
  [Color(0xFFE6FBFF), Color(0xFF7FE0FF), Color(0xFF2FA8FF), Color(0xFF1546D6)], // biru
];
const List<Color> kFireGrey = [Color(0xFFF0F0F5), Color(0xFFC4C4D0), Color(0xFF8A8A9A), Color(0xFF4A4A5A)];

/// Warna glow / aksen per tingkat.
const List<Color> kTierGlow = [Color(0xFFFF8A2A), Color(0xFFFF3D9A), Color(0xFFB07CFF), Color(0xFF3FB8FF)];

List<Color> firePalette(int tier, {bool grey = false}) =>
    grey || tier < 0 ? kFireGrey : kFirePalettes[tier.clamp(0, 3)];

// ================================================================== api

/// Api imut (opsional berwajah). Lebar = [size], tinggi = size * 1.125.
class StreakFire extends StatelessWidget {
  const StreakFire({super.key, required this.size, this.tier = 0, this.grey = false, this.face = true});

  final double size;
  final int tier;
  final bool grey;
  final bool face;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: size,
        height: size * 1.125,
        child: CustomPaint(painter: _FirePainter(firePalette(tier, grey: grey), face && size >= 24)),
      );
}

class _FirePainter extends CustomPainter {
  _FirePainter(this.p, this.face);

  final List<Color> p;
  final bool face;

  static final Path _outer = Path()
    ..moveTo(20, 2)
    ..cubicTo(22, 9, 31, 12, 33, 21)
    ..cubicTo(35, 32, 28, 42, 20, 42)
    ..cubicTo(11, 42, 5, 35, 6.5, 26)
    ..cubicTo(7.3, 21, 10, 19, 11, 13)
    ..cubicTo(14, 16, 14.5, 19, 16, 20)
    ..cubicTo(17, 14, 17, 8, 20, 2)
    ..close();
  static final Path _flick = Path()
    ..moveTo(30, 9)
    ..cubicTo(31, 11, 33, 12, 32.5, 15)
    ..cubicTo(32, 16.5, 30.5, 16.5, 30, 15.5)
    ..cubicTo(29.4, 14, 30.5, 12, 30, 9)
    ..close();
  static final Path _inner = Path()
    ..moveTo(20, 20)
    ..cubicTo(21.5, 24, 26, 26, 26, 31.5)
    ..cubicTo(26, 36.5, 23, 39, 20, 39)
    ..cubicTo(16.2, 39, 14, 36, 14.6, 32.5)
    ..cubicTo(15.2, 28.5, 18.6, 26.5, 20, 20)
    ..close();
  static final Path _shine = Path()
    ..moveTo(11.5, 22)
    ..cubicTo(10.5, 25, 10.5, 28, 11.5, 30);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 40);
    final ink = Paint()
      ..color = kStreakInk
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round;

    canvas.drawPath(
      _outer,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.bottomCenter,
          end: Alignment.topCenter,
          colors: [p[3], p[2], p[1], p[0]],
          stops: const [0, .45, .8, 1],
        ).createShader(const Rect.fromLTWH(0, 2, 40, 40)),
    );
    canvas.drawPath(_outer, ink..strokeWidth = 2);
    canvas.drawPath(_flick, Paint()..color = p[1]);
    canvas.drawPath(_flick, ink..strokeWidth = 1.4);
    canvas.drawPath(
      _inner,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(0, .4),
          radius: .6,
          colors: [Colors.white, p[0], p[1]],
          stops: const [0, .35, 1],
        ).createShader(const Rect.fromLTRB(14.5, 20, 26, 39)),
    );
    canvas.drawPath(
      _shine,
      Paint()
        ..color = Colors.white.withValues(alpha: .75)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..strokeCap = StrokeCap.round,
    );

    if (face) {
      final dark = Paint()..color = kStreakInk;
      final white = Paint()..color = Colors.white;
      canvas.drawOval(Rect.fromCenter(center: const Offset(17, 31), width: 3, height: 3.8), dark);
      canvas.drawOval(Rect.fromCenter(center: const Offset(23, 31), width: 3, height: 3.8), dark);
      canvas.drawCircle(const Offset(17.5, 30.3), .55, white);
      canvas.drawCircle(const Offset(23.5, 30.3), .55, white);
      final mouth = Path()
        ..moveTo(18.4, 34)
        ..quadraticBezierTo(20, 35.7, 21.6, 34);
      canvas.drawPath(mouth, Paint()..color = const Color(0xFFC2185B));
      canvas.drawPath(
        mouth,
        Paint()
          ..color = kStreakInk
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.3
          ..strokeCap = StrokeCap.round,
      );
      final blush = Paint()..color = const Color(0xFFFF4D8D).withValues(alpha: .7);
      canvas.drawOval(Rect.fromCenter(center: const Offset(14.4, 33.6), width: 3.2, height: 1.8), blush);
      canvas.drawOval(Rect.fromCenter(center: const Offset(25.6, 33.6), width: 3.2, height: 1.8), blush);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_FirePainter o) => o.p != p || o.face != face;
}

// ================================================================== hiasan

/// Sinar memancar dari tengah, memudar ke luar.
class StreakRays extends StatelessWidget {
  const StreakRays({super.key, required this.color, this.opacity = .3, this.count = 16});

  final Color color;
  final double opacity;
  final int count;

  @override
  Widget build(BuildContext context) => CustomPaint(painter: _RaysPainter(color, opacity, count));
}

class _RaysPainter extends CustomPainter {
  _RaysPainter(this.color, this.opacity, this.count);

  final Color color;
  final double opacity;
  final int count;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2;
    final path = Path();
    final step = 2 * math.pi / count;
    for (var i = 0; i < count; i++) {
      final a = i * step;
      path
        ..moveTo(c.dx, c.dy)
        ..lineTo(c.dx + r * math.cos(a), c.dy + r * math.sin(a))
        ..lineTo(c.dx + r * math.cos(a + step * .4), c.dy + r * math.sin(a + step * .4))
        ..close();
    }
    canvas.drawPath(
      path,
      Paint()
        ..shader = RadialGradient(
          colors: [color.withValues(alpha: opacity), color.withValues(alpha: 0)],
          stops: const [.25, 1],
        ).createShader(Rect.fromCircle(center: c, radius: r)),
    );
  }

  @override
  bool shouldRepaint(_RaysPainter o) => o.color != color || o.opacity != opacity;
}

/// Taburan konfeti (posisi tetap sesuai [seed]).
class StreakConfetti extends StatelessWidget {
  const StreakConfetti({super.key, required this.colors, this.count = 60, this.seed = 7, this.avoid = const []});

  final List<Color> colors;
  final int count;
  final int seed;

  /// Area (pecahan 0..1 dari ukuran) yang dibiarkan kosong.
  final List<Rect> avoid;

  @override
  Widget build(BuildContext context) => CustomPaint(painter: _ConfettiPainter(colors, count, seed, avoid));
}

class _ConfettiPainter extends CustomPainter {
  _ConfettiPainter(this.colors, this.count, this.seed, this.avoid);

  final List<Color> colors;
  final int count;
  final int seed;
  final List<Rect> avoid;

  @override
  void paint(Canvas canvas, Size size) {
    final rnd = math.Random(seed);
    final k = size.width / 360;
    for (var i = 0; i < count; i++) {
      final fx = rnd.nextDouble(), fy = rnd.nextDouble();
      final color = colors[rnd.nextInt(colors.length)];
      final rot = rnd.nextDouble() * math.pi;
      final kind = rnd.nextDouble();
      final w = (6 + rnd.nextDouble() * 6) * k;
      if (avoid.any((r) => r.contains(Offset(fx, fy)))) continue;
      final paint = Paint()..color = color;
      canvas.save();
      canvas.translate(fx * size.width, fy * size.height);
      canvas.rotate(rot);
      if (kind < .5) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromCenter(center: Offset.zero, width: w, height: w * .45), Radius.circular(2 * k)),
          paint,
        );
      } else if (kind < .8) {
        canvas.drawCircle(Offset.zero, w * .4, paint);
      } else {
        final p = Path()
          ..moveTo(-7 * k, 0)
          ..quadraticBezierTo(-3.5 * k, -4 * k, 0, 0)
          ..quadraticBezierTo(3.5 * k, 4 * k, 7 * k, 0);
        canvas.drawPath(
          p,
          paint
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.2 * k
            ..strokeCap = StrokeCap.round,
        );
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter o) => o.seed != seed || o.count != count;
}

/// Bintang kilau 4 sudut.
class StreakSparkle extends StatelessWidget {
  const StreakSparkle({super.key, required this.size, required this.color});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) =>
      SizedBox.square(dimension: size, child: CustomPaint(painter: _SparklePainter(color)));
}

class _SparklePainter extends CustomPainter {
  _SparklePainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size s) {
    final w = s.width, h = s.height;
    final p = Path()
      ..moveTo(w / 2, 0)
      ..cubicTo(w * .55, h * .35, w * .65, h * .45, w, h / 2)
      ..cubicTo(w * .65, h * .55, w * .55, h * .65, w / 2, h)
      ..cubicTo(w * .45, h * .65, w * .35, h * .55, 0, h / 2)
      ..cubicTo(w * .35, h * .45, w * .45, h * .35, w / 2, 0)
      ..close();
    canvas.drawPath(p, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_SparklePainter o) => o.color != color;
}

/// Hati bergaris tebal.
class StreakHeart extends StatelessWidget {
  const StreakHeart({super.key, required this.size, required this.color, this.angle = 0});

  final double size;
  final Color color;
  final double angle;

  @override
  Widget build(BuildContext context) => Transform.rotate(
        angle: angle * math.pi / 180,
        child: SizedBox.square(dimension: size, child: CustomPaint(painter: _HeartPainter(color))),
      );
}

class _HeartPainter extends CustomPainter {
  _HeartPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size s) {
    canvas.save();
    canvas.scale(s.width / 24);
    final p = Path()
      ..moveTo(12, 21)
      ..cubicTo(5, 16, 2, 12.5, 2, 8.5)
      ..cubicTo(2, 5.5, 4.3, 3, 7.2, 3)
      ..cubicTo(9.3, 3, 11, 4.3, 12, 6)
      ..cubicTo(13, 4.3, 14.7, 3, 16.8, 3)
      ..cubicTo(19.7, 3, 22, 5.5, 22, 8.5)
      ..cubicTo(22, 12.5, 19, 16, 12, 21)
      ..close();
    canvas.drawPath(p, Paint()..color = color);
    canvas.drawPath(
      p,
      Paint()
        ..color = kStreakInk
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_HeartPainter o) => o.color != color;
}

/// Awan putih bergaris (tema Imut).
class StreakCloud extends StatelessWidget {
  const StreakCloud({super.key, required this.width});
  final double width;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: width,
        height: width * 50 / 110,
        child: CustomPaint(painter: _CloudPainter()),
      );
}

class _CloudPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    canvas.save();
    canvas.scale(s.width / 110);
    final p = Path()
      ..moveTo(15, 45)
      ..arcToPoint(const Offset(23, 18), radius: const Radius.circular(15))
      ..arcToPoint(const Offset(61, 12), radius: const Radius.circular(20))
      ..arcToPoint(const Offset(91, 24), radius: const Radius.circular(16))
      ..arcToPoint(const Offset(95, 45), radius: const Radius.circular(11))
      ..close();
    canvas.drawPath(p, Paint()..color = Colors.white);
    canvas.drawPath(
      p,
      Paint()
        ..color = kStreakInk
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_CloudPainter o) => false;
}

// ================================================================== teks stiker

/// Angka/teks besar bergaris tebal + bayangan keras (gaya stiker).
class StickerText extends StatelessWidget {
  const StickerText(
    this.text, {
    super.key,
    required this.size,
    this.fill = Colors.white,
    this.stroke = kStreakInk,
    this.strokeWidth,
    this.shadow,
    this.glow,
  });

  final String text;
  final double size;
  final Color fill;
  final Color stroke;
  final double? strokeWidth;
  final double? shadow;

  /// Kalau diisi: tanpa garis, pakai cahaya neon.
  final Color? glow;

  @override
  Widget build(BuildContext context) {
    final base = ZFont.display(size: size, weight: FontWeight.w800, height: 1, letterSpacing: -size * .03);
    if (glow != null) {
      return Text(
        text,
        style: base.copyWith(
          color: fill,
          shadows: [
            Shadow(color: glow!, blurRadius: size * .12),
            Shadow(color: glow!, blurRadius: size * .3),
            Shadow(color: glow!.withValues(alpha: .7), blurRadius: size * .55),
          ],
        ),
      );
    }
    final sw = strokeWidth ?? size * .09;
    final sh = shadow ?? size * .05;
    Paint outline(Color c) => Paint()
      ..color = c
      ..style = PaintingStyle.stroke
      ..strokeWidth = sw
      ..strokeJoin = StrokeJoin.round;
    return Padding(
      padding: EdgeInsets.all(sw / 2),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: sh,
            top: sh,
            child: Stack(children: [
              Text(text, style: base.copyWith(foreground: outline(stroke))),
              Text(text, style: base.copyWith(color: stroke)),
            ]),
          ),
          Text(text, style: base.copyWith(foreground: outline(stroke))),
          Text(text, style: base.copyWith(color: fill)),
        ],
      ),
    );
  }
}

/// Label miring berbingkai tebal + bayangan keras.
class StickerTag extends StatelessWidget {
  const StickerTag(
    this.text, {
    super.key,
    required this.bg,
    this.fg = kStreakInk,
    this.border = kStreakInk,
    this.shadowColor = kStreakInk,
    this.size = 15,
    this.angle = 0,
  });

  final String text;
  final Color bg;
  final Color fg;
  final Color border;
  final Color shadowColor;
  final double size;
  final double angle;

  @override
  Widget build(BuildContext context) => Transform.rotate(
        angle: angle * math.pi / 180,
        child: Container(
          padding: EdgeInsets.symmetric(horizontal: size * 1.05, vertical: size * .45),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: border, width: 3),
            boxShadow: [BoxShadow(color: shadowColor, offset: const Offset(4, 4))],
          ),
          child: Text(
            text,
            style: ZFont.display(size: size, weight: FontWeight.w800, color: fg, height: 1.1, letterSpacing: size * .12),
          ),
        ),
      );
}
