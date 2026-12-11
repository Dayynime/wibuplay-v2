import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';

/// Skin bubble chat dari Toko Bubble Chat. Semua digambar dengan kode
/// (tanpa gambar/emoji), id sama dengan tabel `bubble_skin_catalog`.
class BubbleSkin {
  const BubbleSkin({
    required this.id,
    required this.ink,
    required this.muted,
    required this.name,
    required this.decoration,
    this.margin = EdgeInsets.zero,
    this.padding = const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    this.background,
    this.overlays = _none,
    this.textShadow,
  });

  final String id;

  /// Warna teks pesan, teks kecil (jam/Balas), dan nama (kalau user tidak punya warna nama).
  final Color ink;
  final Color muted;
  final Color name;

  /// Latar + tepi bubble. [hl] = sedang disorot (lompat dari kutipan balasan).
  final Decoration Function(bool hl) decoration;

  /// Ruang di luar bubble untuk hiasan (telinga, pita, dll).
  final EdgeInsets margin;
  final EdgeInsets padding;

  /// Pola di dalam bubble, di bawah teks (bintang, biji stroberi).
  final CustomPainter Function()? background;

  /// Hiasan di luar/atas bubble (Positioned di Stack bubble).
  final List<Widget> Function() overlays;
  final List<Shadow>? textShadow;

  static List<Widget> _none() => const [];
}

const Color _ink = Color(0xFF3D2B3F);
const Color _hl = AppColors.accentViolet;

BoxBorder _b(Color c, double w, bool hl) => Border.all(color: hl ? _hl : c, width: w);

/// Semua skin yang dikenal app. Skin baru di server tanpa entri di sini = bubble biasa.
final Map<String, BubbleSkin> kBubbleSkins = {
  // ---------------------------------------------------------------- imut
  'matcha': BubbleSkin(
    id: 'matcha',
    ink: const Color(0xFF2D4A1F),
    muted: const Color(0xFF5E7A4E),
    name: const Color(0xFF2F7A22),
    decoration: (hl) => BoxDecoration(
      color: const Color(0xFFE4F3D8),
      borderRadius: const BorderRadius.only(
        topLeft: Radius.circular(4),
        topRight: Radius.circular(18),
        bottomLeft: Radius.circular(18),
        bottomRight: Radius.circular(18),
      ),
      border: Border(left: BorderSide(color: hl ? _hl : const Color(0xFF6BBF59), width: 4)),
    ),
    margin: const EdgeInsets.only(right: 6, bottom: 6),
    overlays: () => const [Positioned(right: -6, bottom: -6, child: _Deco(_LeafPainter(), 22, 22))],
  ),
  'awan': BubbleSkin(
    id: 'awan',
    ink: const Color(0xFF2A3A5A),
    muted: const Color(0xFF6A7A9A),
    name: const Color(0xFF2F6BFF),
    decoration: (hl) => BoxDecoration(
      color: const Color(0xFFEEF6FF),
      borderRadius: BorderRadius.circular(20),
      border: _b(Colors.white, 2, hl),
      boxShadow: const [
        BoxShadow(color: Color(0xFFB9D6FF), spreadRadius: 2),
        BoxShadow(color: Color(0x448CC3FF), blurRadius: 10, offset: Offset(0, 4)),
      ],
    ),
    margin: const EdgeInsets.only(top: 14),
    overlays: () => const [Positioned(left: 10, top: -14, child: _Deco(_CloudPuffPainter(), 44, 18))],
  ),
  'permen': BubbleSkin(
    id: 'permen',
    ink: const Color(0xFF7A1838),
    muted: const Color(0xFF9A4A68),
    name: const Color(0xFFC2185B),
    textShadow: const [Shadow(color: Colors.white, blurRadius: 3), Shadow(color: Colors.white, blurRadius: 3)],
    decoration: (hl) => BoxDecoration(
      borderRadius: BorderRadius.circular(22),
      border: _b(_ink, 2.5, hl),
      gradient: const LinearGradient(
        begin: Alignment(-1, -1),
        end: Alignment(-0.82, -0.82),
        colors: [Colors.white, Colors.white, Color(0xFFFFC2D6), Color(0xFFFFC2D6)],
        stops: [0, 0.5, 0.5, 1],
        tileMode: TileMode.repeated,
      ),
    ),
    margin: const EdgeInsets.symmetric(horizontal: 12),
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
    overlays: () => const [
      Positioned(left: -14, top: 0, bottom: 0, child: Center(child: _Deco(_WrapperPainter(left: true), 16, 18))),
      Positioned(right: -14, top: 0, bottom: 0, child: Center(child: _Deco(_WrapperPainter(left: false), 16, 18))),
    ],
  ),
  'pita': BubbleSkin(
    id: 'pita',
    ink: const Color(0xFF7A2A4A),
    muted: const Color(0xFFA05A78),
    name: const Color(0xFFD6336C),
    decoration: (hl) => BoxDecoration(
      color: const Color(0xFFFFE4EF),
      borderRadius: BorderRadius.circular(16),
      border: _b(_ink, 2.5, hl),
    ),
    margin: const EdgeInsets.only(top: 12),
    overlays: () => const [
      Positioned(left: 0, right: 0, top: -13, child: Center(child: _Deco(_BowPainter(), 36, 22))),
    ],
  ),
  'sakura': BubbleSkin(
    id: 'sakura',
    ink: const Color(0xFF5A1838),
    muted: const Color(0xFF8A4A68),
    name: const Color(0xFFB0124F),
    decoration: (hl) => BoxDecoration(
      gradient: const LinearGradient(colors: [Color(0xFFFFD1E1), Color(0xFFFF9EC4)]),
      borderRadius: const BorderRadius.only(
        topLeft: Radius.circular(16),
        topRight: Radius.circular(16),
        bottomRight: Radius.circular(16),
        bottomLeft: Radius.circular(4),
      ),
      border: hl ? Border.all(color: _hl, width: 1.5) : null,
      boxShadow: const [BoxShadow(color: Color(0x55FF9EC4), blurRadius: 10, offset: Offset(0, 3))],
    ),
    margin: const EdgeInsets.only(top: 8, right: 8),
    overlays: () => const [Positioned(right: -12, top: -12, child: _Deco(_FlowerPainter(), 28, 28))],
  ),
  'kucing': BubbleSkin(
    id: 'kucing',
    ink: const Color(0xFF5A3A20),
    muted: const Color(0xFF8A6A50),
    name: const Color(0xFFB4532A),
    decoration: (hl) => BoxDecoration(
      color: const Color(0xFFFFF3E6),
      borderRadius: BorderRadius.circular(18),
      border: _b(const Color(0xFF3D2B1F), 2, hl),
    ),
    margin: const EdgeInsets.only(top: 13),
    overlays: () => const [Positioned(left: 12, top: -13, child: _Deco(_CatEarsPainter(), 46, 15))],
  ),
  'stroberi': BubbleSkin(
    id: 'stroberi',
    ink: Colors.white,
    muted: const Color(0xFFFFE0E6),
    name: Colors.white,
    textShadow: const [Shadow(color: Color(0xFFA3123A), blurRadius: 2, offset: Offset(0, 1))],
    decoration: (hl) => BoxDecoration(
      color: const Color(0xFFFF6B81),
      borderRadius: const BorderRadius.only(
        topLeft: Radius.circular(20),
        topRight: Radius.circular(20),
        bottomRight: Radius.circular(20),
        bottomLeft: Radius.circular(6),
      ),
      border: _b(_ink, 2.5, hl),
    ),
    margin: const EdgeInsets.only(top: 12),
    background: () => const _SeedsPainter(),
    overlays: () => const [Positioned(left: 14, top: -13, child: _Deco(_StrawLeafPainter(), 36, 18))],
  ),
  'bintang': BubbleSkin(
    id: 'bintang',
    ink: const Color(0xFF6A4A00),
    muted: const Color(0xFF8A7030),
    name: const Color(0xFFB07800),
    decoration: (hl) => BoxDecoration(
      color: const Color(0xFFFFF6C8),
      borderRadius: BorderRadius.circular(16),
      border: _b(_ink, 2.5, hl),
    ),
    margin: const EdgeInsets.only(top: 12, right: 14),
    padding: const EdgeInsets.fromLTRB(12, 8, 24, 8),
    overlays: () => const [Positioned(right: -14, top: -12, child: _Deco(_StarFacePainter(), 34, 34))],
  ),
  'kelinci': BubbleSkin(
    id: 'kelinci',
    ink: const Color(0xFF5A3A4A),
    muted: const Color(0xFF8A6A7A),
    name: const Color(0xFFC2185B),
    decoration: (hl) => BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      border: _b(_ink, 2.5, hl),
    ),
    margin: const EdgeInsets.only(top: 22),
    overlays: () => const [Positioned(left: 12, top: -24, child: _Deco(_BunnyEarsPainter(), 40, 26))],
  ),
  'beruang': BubbleSkin(
    id: 'beruang',
    ink: Colors.white,
    muted: const Color(0xFFF6E2D0),
    name: const Color(0xFFFFF1C2),
    decoration: (hl) => BoxDecoration(
      color: const Color(0xFFC98A5A),
      borderRadius: BorderRadius.circular(18),
      border: _b(const Color(0xFF3D2B1F), 2.5, hl),
    ),
    margin: const EdgeInsets.only(top: 13, right: 10, bottom: 8),
    overlays: () => const [
      Positioned(left: 8, top: -14, child: _Deco(_BearEarsPainter(), 60, 20)),
      Positioned(right: -10, bottom: -8, child: _Deco(_PawPainter(), 22, 22)),
    ],
  ),
  'mochi': BubbleSkin(
    id: 'mochi',
    ink: const Color(0xFF4A3A6A),
    muted: const Color(0xFF7A6A9A),
    name: const Color(0xFF7C3AED),
    decoration: (hl) => BoxDecoration(
      color: const Color(0xFFF3ECFF),
      borderRadius: BorderRadius.circular(22),
      border: _b(_ink, 2.5, hl),
    ),
    padding: const EdgeInsets.fromLTRB(46, 8, 12, 8),
    overlays: () => const [Positioned(left: 8, top: 8, child: _Deco(_MochiPainter(), 32, 30))],
  ),
  'pelangi': BubbleSkin(
    id: 'pelangi',
    ink: const Color(0xFF4A3A5A),
    muted: const Color(0xFF7A6A8A),
    name: const Color(0xFF7C3AED),
    decoration: (hl) => BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      border: _b(_ink, 2.5, hl),
      boxShadow: const [
        BoxShadow(color: Color(0xFFFF9EBD), offset: Offset(0, 4)),
        BoxShadow(color: Color(0xFFFFD96B), offset: Offset(0, 8)),
        BoxShadow(color: Color(0xFF9BE8BF), offset: Offset(0, 12)),
        BoxShadow(color: Color(0xFF8CC3FF), offset: Offset(0, 16)),
      ],
    ),
    margin: const EdgeInsets.only(bottom: 16),
  ),

  // ---------------------------------------------------------------- keren
  'pixel': BubbleSkin(
    id: 'pixel',
    ink: Colors.white,
    muted: const Color(0xFFD6E4FF),
    name: const Color(0xFFFFE066),
    decoration: (hl) => BoxDecoration(
      color: const Color(0xFF3A7BFF),
      border: _b(Colors.white, 3, hl),
      boxShadow: const [BoxShadow(color: Color(0x66000000), offset: Offset(5, 5))],
    ),
    margin: const EdgeInsets.only(right: 5, bottom: 5),
  ),
  'neon': BubbleSkin(
    id: 'neon',
    ink: const Color(0xFFC9F6FF),
    muted: const Color(0xFF7FB8C8),
    name: const Color(0xFF2EE8FF),
    textShadow: const [Shadow(color: Color(0xFF2EE8FF), blurRadius: 6)],
    decoration: (hl) => ShapeDecoration(
      color: const Color(0xFF0D0F1A),
      shape: BeveledRectangleBorder(
        borderRadius: const BorderRadius.only(topLeft: Radius.circular(10), bottomRight: Radius.circular(10)),
        side: BorderSide(color: hl ? _hl : const Color(0xFF2EE8FF), width: 1.5),
      ),
      shadows: const [BoxShadow(color: Color(0x992EE8FF), blurRadius: 10)],
    ),
  ),
  'api': BubbleSkin(
    id: 'api',
    ink: Colors.white,
    muted: const Color(0xFFFFE2D0),
    name: const Color(0xFFFFF1A8),
    decoration: (hl) => BoxDecoration(
      gradient: const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFFFF9A3C), Color(0xFFE4344A)],
      ),
      borderRadius: const BorderRadius.only(
        topLeft: Radius.circular(16),
        topRight: Radius.circular(16),
        bottomRight: Radius.circular(16),
        bottomLeft: Radius.circular(4),
      ),
      border: hl ? Border.all(color: _hl, width: 1.5) : null,
      boxShadow: const [BoxShadow(color: Color(0x55FF5A36), blurRadius: 14)],
    ),
    margin: const EdgeInsets.only(top: 11),
    overlays: () => const [Positioned(left: 12, top: -12, child: _Deco(_FlamesPainter(), 56, 16))],
  ),
  'galaxy': BubbleSkin(
    id: 'galaxy',
    ink: Colors.white,
    muted: const Color(0xFFC9B8FF),
    name: const Color(0xFFE0CCFF),
    decoration: (hl) => BoxDecoration(
      gradient: const RadialGradient(
        center: Alignment.topLeft,
        radius: 1.6,
        colors: [Color(0xFF6A2BD9), Color(0xFF1A0B4A), Color(0xFF0A0620)],
        stops: [0, 0.55, 1],
      ),
      borderRadius: BorderRadius.circular(16),
      border: _b(const Color(0x66B48CFF), 1, hl),
      boxShadow: const [BoxShadow(color: Color(0x667C3AED), blurRadius: 14)],
    ),
    background: () => const _StarsPainter(),
  ),

  // ---------------------------------------------------------------- mewah
  'es': BubbleSkin(
    id: 'es',
    ink: const Color(0xFFE9FBFF),
    muted: const Color(0xFFA9D8E8),
    name: const Color(0xFF9BE7FF),
    decoration: (hl) => BoxDecoration(
      gradient: const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0x38FFFFFF), Color(0x269BE7FF)],
      ),
      borderRadius: BorderRadius.circular(14),
      border: _b(const Color(0xAAC9F4FF), 1, hl),
      boxShadow: const [BoxShadow(color: Color(0x447EE0FF), blurRadius: 14)],
    ),
    margin: const EdgeInsets.only(top: 8, right: 6),
    padding: const EdgeInsets.fromLTRB(12, 8, 20, 8),
    overlays: () => const [Positioned(right: -6, top: -8, child: _Deco(_FrostPainter(), 18, 18))],
  ),
  'royal': BubbleSkin(
    id: 'royal',
    ink: const Color(0xFFFFE9A8),
    muted: const Color(0xFFC9B07A),
    name: const Color(0xFFFFD76A),
    decoration: (hl) => BoxDecoration(
      gradient: const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFF1A1408), Color(0xFF0D0A04)],
      ),
      borderRadius: BorderRadius.circular(6),
      border: _b(const Color(0xFFE8B84A), 1.5, hl),
    ),
    margin: const EdgeInsets.all(4),
    background: () => const _RoyalInnerPainter(),
    overlays: () => const [
      Positioned(left: -4, top: -4, child: _Deco(_CornerPainter(topLeft: true), 12, 12)),
      Positioned(right: -4, bottom: -4, child: _Deco(_CornerPainter(topLeft: false), 12, 12)),
    ],
  ),
};

/// Bubble chat dengan skin. [width] = lebar total yang tersedia (hiasan ikut di dalamnya).
class SkinnedBubble extends StatelessWidget {
  const SkinnedBubble({
    super.key,
    required this.skin,
    required this.child,
    this.width,
    this.highlighted = false,
  });

  final BubbleSkin skin;
  final Widget child;
  final double? width;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final inner = width == null ? null : math.max(60.0, width! - skin.margin.horizontal);
    final bg = skin.background;
    return Padding(
      padding: skin.margin,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            width: inner,
            decoration: skin.decoration(highlighted),
            child: CustomPaint(
              painter: bg?.call(),
              child: Padding(padding: skin.padding, child: child),
            ),
          ),
          ...skin.overlays(),
        ],
      ),
    );
  }
}

// ================================================================== hiasan

class _Deco extends StatelessWidget {
  const _Deco(this.painter, this.w, this.h);

  final CustomPainter painter;
  final double w;
  final double h;

  @override
  Widget build(BuildContext context) =>
      IgnorePointer(child: CustomPaint(size: Size(w, h), painter: painter));
}

Paint _fill(Color c) => Paint()..color = c;
Paint _line(Color c, double w) => Paint()
  ..color = c
  ..style = PaintingStyle.stroke
  ..strokeWidth = w
  ..strokeJoin = StrokeJoin.round
  ..strokeCap = StrokeCap.round;

void _face(Canvas c, Offset o, double s) {
  final eye = _fill(_ink);
  c.drawOval(Rect.fromCenter(center: o + Offset(-5 * s, 0), width: 3.6 * s, height: 4.6 * s), eye);
  c.drawOval(Rect.fromCenter(center: o + Offset(5 * s, 0), width: 3.6 * s, height: 4.6 * s), eye);
  final m = Path()
    ..moveTo(o.dx - 2 * s, o.dy + 2.5 * s)
    ..quadraticBezierTo(o.dx - 1 * s, o.dy + 4 * s, o.dx, o.dy + 2.5 * s)
    ..quadraticBezierTo(o.dx + 1 * s, o.dy + 4 * s, o.dx + 2 * s, o.dy + 2.5 * s);
  c.drawPath(m, _line(_ink, 1.2 * s));
  final blush = _fill(const Color(0x99FF7AA2));
  c.drawOval(Rect.fromCenter(center: o + Offset(-8 * s, 3 * s), width: 4.8 * s, height: 2.8 * s), blush);
  c.drawOval(Rect.fromCenter(center: o + Offset(8 * s, 3 * s), width: 4.8 * s, height: 2.8 * s), blush);
}

abstract class _P extends CustomPainter {
  const _P();
  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

class _LeafPainter extends _P {
  const _LeafPainter();
  @override
  void paint(Canvas c, Size s) {
    final p = Path()
      ..moveTo(3, 19)
      ..cubicTo(3, 9, 9, 3, 19, 3)
      ..cubicTo(19, 13, 13, 19, 3, 19)
      ..close();
    c.drawPath(p, _fill(const Color(0xFF6BBF59)));
    c.drawPath(p, _line(const Color(0xFF2D4A1F), 1.2));
    c.drawLine(const Offset(4, 18), const Offset(15, 7), _line(const Color(0xFF2D4A1F), 1.2));
  }
}

class _CloudPuffPainter extends _P {
  const _CloudPuffPainter();
  @override
  void paint(Canvas c, Size s) {
    // Dua gumpalan; bagian bawah tertutup bubble.
    c.save();
    c.clipRect(Rect.fromLTWH(-4, -4, s.width + 8, s.height + 1));
    for (final (cx, r) in const [(13.0, 11.0), (31.0, 8.0)]) {
      final o = Offset(cx, s.height + 1);
      c.drawCircle(o, r + 2, _fill(const Color(0xFFB9D6FF)));
      c.drawCircle(o, r, _fill(Colors.white));
      c.drawCircle(o, r - 2, _fill(const Color(0xFFEEF6FF)));
    }
    c.restore();
  }
}

class _WrapperPainter extends _P {
  const _WrapperPainter({required this.left});
  final bool left;
  @override
  void paint(Canvas c, Size s) {
    final p = left
        ? (Path()
          ..moveTo(s.width, 1)
          ..lineTo(1, s.height / 2)
          ..lineTo(s.width, s.height - 1)
          ..close())
        : (Path()
          ..moveTo(0, 1)
          ..lineTo(s.width - 1, s.height / 2)
          ..lineTo(0, s.height - 1)
          ..close());
    c.drawPath(p, _fill(const Color(0xFFFFC2D6)));
    c.drawPath(p, _line(_ink, 2));
  }
}

class _BowPainter extends _P {
  const _BowPainter();
  @override
  void paint(Canvas c, Size s) {
    final l = Path()
      ..moveTo(18, 11)
      ..cubicTo(10, 2, 2, 3, 3, 11)
      ..cubicTo(4, 18, 11, 17, 18, 11)
      ..close();
    final r = Path()
      ..moveTo(18, 11)
      ..cubicTo(26, 2, 34, 3, 33, 11)
      ..cubicTo(32, 18, 25, 17, 18, 11)
      ..close();
    for (final p in [l, r]) {
      c.drawPath(p, _fill(const Color(0xFFFF8FB8)));
      c.drawPath(p, _line(_ink, 2.2));
    }
    c.drawCircle(const Offset(18, 11), 4, _fill(const Color(0xFFFF6FA3)));
    c.drawCircle(const Offset(18, 11), 4, _line(_ink, 2.2));
  }
}

class _FlowerPainter extends _P {
  const _FlowerPainter();
  @override
  void paint(Canvas c, Size s) {
    final o = Offset(s.width / 2, s.height / 2);
    for (var i = 0; i < 5; i++) {
      c.save();
      c.translate(o.dx, o.dy);
      c.rotate(i * 2 * math.pi / 5);
      final r = Rect.fromCenter(center: const Offset(0, -6.5), width: 8.6, height: 13);
      c.drawOval(r, _fill(const Color(0xFFFFE3EE)));
      c.drawOval(r, _line(const Color(0xFFE86A9A), 1));
      c.restore();
    }
    c.drawCircle(o, 2.8, _fill(const Color(0xFFFFD76A)));
  }
}

class _CatEarsPainter extends _P {
  const _CatEarsPainter();
  @override
  void paint(Canvas c, Size s) {
    for (final x in const [0.0, 24.0]) {
      final ear = Path()
        ..moveTo(x, s.height + 1)
        ..lineTo(x + 9, 0)
        ..lineTo(x + 18, s.height + 1)
        ..close();
      c.drawPath(ear, _fill(const Color(0xFF3D2B1F)));
      final inner = Path()
        ..moveTo(x + 4.5, s.height + 1)
        ..lineTo(x + 9, 5)
        ..lineTo(x + 13.5, s.height + 1)
        ..close();
      c.drawPath(inner, _fill(const Color(0xFFFFB8C8)));
    }
  }
}

class _StrawLeafPainter extends _P {
  const _StrawLeafPainter();
  @override
  void paint(Canvas c, Size s) {
    final p = Path()
      ..moveTo(18, 14)
      ..cubicTo(12, 4, 4, 8, 2, 12)
      ..cubicTo(8, 11, 12, 13, 18, 14)
      ..cubicTo(24, 13, 28, 11, 34, 12)
      ..cubicTo(32, 8, 24, 4, 18, 14)
      ..close()
      ..moveTo(18, 14)
      ..lineTo(16, 2)
      ..lineTo(20, 2)
      ..close();
    c.drawPath(p, _fill(const Color(0xFF6BD17A)));
    c.drawPath(p, _line(_ink, 2));
  }
}

class _SeedsPainter extends _P {
  const _SeedsPainter();
  @override
  void paint(Canvas c, Size s) {
    final p = _fill(const Color(0xCCFFE08A));
    for (var y = 6.0; y < s.height - 3; y += 12) {
      final off = ((y / 12).floor() % 2) * 7.0;
      for (var x = 8.0 + off; x < s.width - 4; x += 14) {
        c.drawOval(Rect.fromCenter(center: Offset(x, y), width: 2.2, height: 3), p);
      }
    }
  }
}

Path _star(Offset o, double r) {
  final p = Path();
  for (var i = 0; i < 10; i++) {
    final a = -math.pi / 2 + i * math.pi / 5;
    final rr = i.isEven ? r : r * 0.47;
    final pt = o + Offset(math.cos(a) * rr, math.sin(a) * rr);
    if (i == 0) {
      p.moveTo(pt.dx, pt.dy);
    } else {
      p.lineTo(pt.dx, pt.dy);
    }
  }
  return p..close();
}

class _StarFacePainter extends _P {
  const _StarFacePainter();
  @override
  void paint(Canvas c, Size s) {
    final p = _star(Offset(s.width / 2, s.height / 2 + 1), s.width / 2 - 2);
    c.drawPath(p, _fill(const Color(0xFFFFD96B)));
    c.drawPath(p, _line(_ink, 2.2));
    _face(c, Offset(s.width / 2, s.height / 2 + 3), 0.8);
  }
}

class _BunnyEarsPainter extends _P {
  const _BunnyEarsPainter();
  @override
  void paint(Canvas c, Size s) {
    for (final (x, a) in const [(10.0, -0.21), (29.0, 0.17)]) {
      c.save();
      c.translate(x, 13);
      c.rotate(a);
      final outer = Rect.fromCenter(center: Offset.zero, width: 11, height: 24);
      c.drawOval(outer, _fill(Colors.white));
      c.drawOval(outer, _line(_ink, 2.4));
      c.drawOval(Rect.fromCenter(center: const Offset(0, 1), width: 4.8, height: 15), _fill(const Color(0xFFFFB8CF)));
      c.restore();
    }
  }
}

class _BearEarsPainter extends _P {
  const _BearEarsPainter();
  @override
  void paint(Canvas c, Size s) {
    for (final x in const [10.0, 48.0]) {
      c.drawCircle(Offset(x, 11), 8, _fill(const Color(0xFFC98A5A)));
      c.drawCircle(Offset(x, 11), 8, _line(const Color(0xFF3D2B1F), 2.4));
      c.drawCircle(Offset(x, 11), 4, _fill(const Color(0xFFF2C39A)));
    }
  }
}

class _PawPainter extends _P {
  const _PawPainter();
  @override
  void paint(Canvas c, Size s) {
    const ink = Color(0xFF3D2B1F);
    const fill = Color(0xFFF2C39A);
    c.drawCircle(const Offset(11, 13), 7, _fill(fill));
    c.drawCircle(const Offset(11, 13), 7, _line(ink, 2));
    for (final o in const [Offset(5, 6), Offset(11, 4), Offset(17, 6)]) {
      c.drawCircle(o, 2.6, _fill(fill));
      c.drawCircle(o, 2.6, _line(ink, 1.6));
    }
  }
}

class _MochiPainter extends _P {
  const _MochiPainter();
  @override
  void paint(Canvas c, Size s) {
    final p = Path()
      ..moveTo(3, 20)
      ..cubicTo(3, 8, 9, 3, 16, 3)
      ..cubicTo(23, 3, 29, 8, 29, 20)
      ..cubicTo(29, 26, 24, 27, 16, 27)
      ..cubicTo(8, 27, 3, 26, 3, 20)
      ..close();
    c.drawPath(p, _fill(Colors.white));
    c.drawPath(p, _line(_ink, 2.2));
    _face(c, const Offset(16, 17), 0.9);
  }
}

class _FlamesPainter extends _P {
  const _FlamesPainter();
  @override
  void paint(Canvas c, Size s) {
    var i = 0;
    for (final x in const [0.0, 20.0, 40.0]) {
      final p = Path()
        ..moveTo(x + 7, 1)
        ..cubicTo(x + 9, 5, x + 13, 7, x + 12, 11)
        ..cubicTo(x + 11, 15, x + 3, 15, x + 2, 11)
        ..cubicTo(x + 1, 8, x + 4, 7, x + 5, 4)
        ..cubicTo(x + 6, 6, x + 7, 6, x + 7, 1)
        ..close();
      c.drawPath(p, _fill(i == 1 ? const Color(0xFFFFD76A) : const Color(0xFFFF9A3C)));
      i++;
    }
  }
}

class _StarsPainter extends _P {
  const _StarsPainter();
  @override
  void paint(Canvas c, Size s) {
    final r = math.Random(7);
    final p = Paint();
    final n = (s.width * s.height / 900).clamp(6, 40).round();
    for (var i = 0; i < n; i++) {
      final o = Offset(r.nextDouble() * s.width, r.nextDouble() * s.height);
      p.color = (i % 4 == 0 ? const Color(0xFFFFD6FF) : Colors.white).withValues(alpha: 0.5 + r.nextDouble() * 0.5);
      c.drawCircle(o, 0.6 + r.nextDouble() * 0.9, p);
    }
  }
}

class _FrostPainter extends _P {
  const _FrostPainter();
  @override
  void paint(Canvas c, Size s) {
    final p = _line(const Color(0xFFE9FBFF), 1.6);
    final m = s.width / 2;
    c.drawLine(Offset(m, 1), Offset(m, s.height - 1), p);
    c.drawLine(Offset(1, m), Offset(s.width - 1, m), p);
    c.drawLine(const Offset(3.3, 3.3), Offset(s.width - 3.3, s.height - 3.3), p);
    c.drawLine(Offset(s.width - 3.3, 3.3), Offset(3.3, s.height - 3.3), p);
  }
}

class _RoyalInnerPainter extends _P {
  const _RoyalInnerPainter();
  @override
  void paint(Canvas c, Size s) {
    c.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(3, 3, s.width - 6, s.height - 6), const Radius.circular(3)),
      _line(const Color(0x66E8B84A), 1),
    );
  }
}

class _CornerPainter extends _P {
  const _CornerPainter({required this.topLeft});
  final bool topLeft;
  @override
  void paint(Canvas c, Size s) {
    final p = _line(const Color(0xFFFFD76A), 2)..strokeCap = StrokeCap.square;
    final path = topLeft
        ? (Path()
          ..moveTo(1, s.height - 1)
          ..lineTo(1, 1)
          ..lineTo(s.width - 1, 1))
        : (Path()
          ..moveTo(1, s.height - 1)
          ..lineTo(s.width - 1, s.height - 1)
          ..lineTo(s.width - 1, 1));
    c.drawPath(path, p);
  }
}
