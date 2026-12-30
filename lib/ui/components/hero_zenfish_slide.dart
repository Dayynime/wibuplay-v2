import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import '../../core/lite_mode.dart';

/// Slide promosi ZenFish di carousel Beranda (urutan paling awal).
///
/// Semua gambar berasal dari game aslinya: empat pulau bergantian, pemancing
/// di perahu menarik joran, lalu ikan Leviathan melompat keluar dari air.
/// Animasi cuma jalan saat slide terlihat; di Mode Ringan tampil satu frame.
class HeroZenFishSlide extends StatefulWidget {
  const HeroZenFishSlide({super.key, required this.active, required this.onTap});

  final bool active;
  final VoidCallback onTap;

  @override
  State<HeroZenFishSlide> createState() => _HeroZenFishSlideState();
}

const _dir = 'assets/zenfish_promo';
const _names = ['rumah', 'sakura', 'salju', 'neon'];
const double _per = 4.2; // detik per pulau

class _HeroZenFishSlideState extends State<HeroZenFishSlide> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 16800),
  );
  final Map<String, ui.Image> _img = {};
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _load();
    _sync();
  }

  @override
  void didUpdateWidget(covariant HeroZenFishSlide old) {
    super.didUpdateWidget(old);
    _sync();
  }

  void _sync() {
    if (widget.active && !LiteMode.enabled) {
      if (!_c.isAnimating) _c.repeat();
    } else if (_c.isAnimating) {
      _c.stop();
    }
  }

  Future<void> _load() async {
    try {
      await Future.wait([
        for (final n in [..._names, for (final n in _names) 'ikan_$n', 'perahu']) _one(n),
      ]);
    } catch (_) {
      return; // gambar gagal dibuka: tetap tampil logo, teks, dan warna latar
    }
    if (mounted) setState(() => _ready = true);
  }

  Future<void> _one(String name) async {
    final data = await rootBundle.load('$_dir/$name.webp');
    final codec = await ui.instantiateImageCodec(data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes));
    final frame = await codec.getNextFrame();
    codec.dispose();
    if (mounted) {
      _img[name] = frame.image;
    } else {
      frame.image.dispose();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    for (final i in _img.values) {
      i.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final lite = LiteMode.of(context);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.onTap,
      child: Stack(
        fit: StackFit.expand,
        children: [
          const ColoredBox(color: Color(0xFF14659C)),
          if (_ready)
            RepaintBoundary(
              child: CustomPaint(painter: _ZenFishPainter(_c, _img, lite)),
            ),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0x55030A1C), Color(0x00030A1C), Color(0x00030A1C), Color(0xD9030A1C)],
                stops: [0, 0.3, 0.56, 0.88],
              ),
            ),
          ),
          Positioned(
            left: 10,
            top: 8,
            width: 146,
            child: Image.asset('$_dir/logo.webp', filterQuality: FilterQuality.medium, semanticLabel: 'ZenFish'),
          ),
          Positioned(
            left: 16,
            right: 14,
            bottom: 15,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Mancing bareng di 7 pulau',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: Colors.white, fontSize: 16, height: 1.2, fontWeight: FontWeight.w800),
                      ),
                      SizedBox(height: 3),
                      Text(
                        'Buru 746 jenis ikan dan bos laut',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: Color(0xFFDBE6F5), fontSize: 12, height: 1.3),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Container(
                  height: 38,
                  padding: const EdgeInsets.only(left: 17, right: 11),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(colors: [Color(0xFFFFD970), Color(0xFFFF9A4C)]),
                    borderRadius: BorderRadius.circular(99),
                    boxShadow: const [BoxShadow(color: Color(0xFFB8402F), offset: Offset(0, 3))],
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('Main',
                          style: TextStyle(color: Color(0xFF4A1420), fontSize: 14, fontWeight: FontWeight.w800)),
                      SizedBox(width: 2),
                      Icon(Icons.play_arrow_rounded, size: 19, color: Color(0xFF4A1420)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

const _sea = [Color(0xFF0B3A70), Color(0xFF332A66), Color(0xFF0C2A56), Color(0xFF0E0A38)];
const _glint = [Color(0xFFFFF8D8), Color(0xFFFFEAE0), Color(0xFFE8FCFF), Color(0xFFA8F6FF)];
const _glow = [Color(0xFFFFC24A), Color(0xFF7FE8FF), Color(0xFFFF9A4A), Color(0xFFFF8AE0)];

/// Kanvas 340 x 182 "piksel", dibesarkan sampai menutup kartu.
class _ZenFishPainter extends CustomPainter {
  _ZenFishPainter(this.clock, this.img, this.lite) : super(repaint: clock);

  final Animation<double> clock;
  final Map<String, ui.Image> img;
  final bool lite;

  static const double _w = 340, _h = 182, _wl = 104;

  double _cl(double v) => v.clamp(0.0, 1.0).toDouble();
  double _s(double v) => math.sin(v);
  Color _a(Color c, double o) => c.withValues(alpha: _cl(o));

  void _rect(Canvas g, double x, double y, double w, double h, Color c, double o) {
    if (o <= 0.02) return;
    g.drawRect(Rect.fromLTWH(x, y, w, h), Paint()..color = _a(c, o));
  }

  void _image(Canvas g, String name, Rect to, [double o = 1]) {
    final i = img[name];
    if (i == null) return;
    g.drawImageRect(
      i,
      Rect.fromLTWH(0, 0, i.width.toDouble(), i.height.toDouble()),
      to,
      Paint()
        ..filterQuality = FilterQuality.medium
        ..color = _a(const Color(0xFF000000), o),
    );
  }

  Paint _line(Color c, double w, [double o = 1]) => Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeWidth = w
    ..color = _a(c, o);

  @override
  void paint(Canvas canvas, Size size) {
    final g = canvas;
    final t = lite ? 2.0 : clock.value * _per * 4;
    final scale = math.max(size.width / _w, size.height / _h);
    g.save();
    g.clipRect(Offset.zero & size);
    g.translate((size.width - _w * scale) * 0.6, (size.height - _h * scale) * 0.5);
    g.scale(scale);

    final n = (t / _per).floor() % 4;
    final u = t % _per;
    final prev = (n + 3) % 4;
    const full = Rect.fromLTWH(0, 0, _w, _h);
    if (u < 0.6) _image(g, _names[prev], full);
    _image(g, _names[n], full, _cl(u / 0.6));

    // Kilau di air.
    for (var i = 0; i < 34; i++) {
      final d = (i * 37 % 34) / 34;
      final x = (i * 83.7 + t * (3 + d * 9)) % (_w + 30) - 15;
      _rect(g, x, _wl + 4 + d * d * 70, 4 + d * 12, 1, _glint[n], 0.22 + 0.3 * _s(t * 1.6 + i));
    }

    // Lompatan ikan: detik 1,25 sampai 2,85 di tiap pulau.
    const x0 = 206.0, rr = 40.0, y0 = _wl + 15, hi = 70.0;
    final q = (u - 1.25) / 1.6;
    final qc = _cl(q);
    final air = q > 0 && q < 1;
    final xx = x0 + (qc * 2 - 1) * rr;
    final yy = y0 - _s(qc * math.pi) * hi;

    // Perahu, pemancing, dan joran yang melengkung saat ditarik.
    const bx = 76.0;
    final by = _wl + 15 + _s(t * 1.5) * 1.5;
    final pull = _cl((u - 0.55) / 0.5) * (1 - _cl((u - 2.85) / 0.3));
    final tr = pull * (1 + 0.12 * _s(t * 34) * (q < 0 ? 1.0 : 0.3));
    for (var i = 0; i < 9; i++) {
      _rect(g, bx - 34 + i * 8 + _s(t * 2 + i) * 1.5, by + 8 + i % 2, 5, 1, Colors.white, 0.55);
    }
    final tilt = _s(t * 1.1) * 0.025 + tr * 0.05;
    final tx = 43 + tr * 7, ty = -58 + tr * 13;
    g.save();
    g.translate(bx, by);
    g.rotate(tilt);
    _image(g, 'perahu', const Rect.fromLTWH(-60, -74, 120, 100));
    final rod = Path()
      ..moveTo(5, -20)
      ..quadraticBezierTo(24 + tr * 5, -47 - tr * 5, tx, ty);
    g.drawPath(rod, _line(const Color(0xFF1C1428), 3.4));
    g.drawPath(rod, _line(const Color(0xFFFFB648), 1.8));
    g.drawLine(const Offset(1, -15), const Offset(9, -25), _line(const Color(0xFF1C1428), 5));
    g.drawLine(const Offset(1, -15), const Offset(9, -25), _line(const Color(0xFF8A4A2A), 3));
    g.restore();
    final tipX = bx + tx * math.cos(tilt) - ty * _s(tilt);
    final tipY = by + tx * _s(tilt) + ty * math.cos(tilt);

    // Cahaya di belakang ikan.
    final vis = air ? _s(q * math.pi) : 0.0;
    final glow = _glow[n];
    final an = math.atan2(-math.cos(qc * math.pi) * math.pi * hi, 2 * rr) * 0.62 - 0.12;
    if (vis > 0.05) {
      final c = Offset(xx, yy);
      g.drawCircle(
        c,
        74,
        Paint()
          ..shader = ui.Gradient.radial(
              c, 74, [_a(glow, 0.75 * vis), _a(glow, 0.28 * vis), _a(glow, 0)], const [0, 0.45, 1]),
      );
      final beam = Paint()
        ..shader = ui.Gradient.radial(
            Offset.zero, 92, [_a(Colors.white, 0.3 * vis), _a(Colors.white, 0)]);
      final wedge = Path()
        ..moveTo(0, 0)
        ..lineTo(96, -9)
        ..lineTo(96, 9)
        ..close();
      g.save();
      g.clipRect(const Rect.fromLTWH(0, 0, _w, _wl + 12));
      g.translate(xx, yy);
      g.rotate(t * 0.35);
      for (var i = 0; i < 9; i++) {
        g.rotate(math.pi * 2 / 9);
        g.drawPath(wedge, beam);
      }
      g.restore();
    }

    final fish = img['ikan_${_names[n]}'];
    const fw = 112.0;
    final fh = fish == null ? 74.0 : fw * fish.height / fish.width;

    // Senar dan pelampung.
    if (q < 1) {
      final mx = air
          ? xx + math.cos(an) * fw * 0.42 - _s(an) * 8
          : x0 - rr + _s(t * 3) * 2 * (1 - pull);
      final my = air ? yy + _s(an) * fw * 0.42 + math.cos(an) * 8 : y0 - 3;
      g.drawPath(
        Path()
          ..moveTo(tipX, tipY)
          ..quadraticBezierTo((tipX + mx) / 2, (tipY + my) / 2 + 16 * (1 - pull), mx, my),
        _line(Colors.white, 0.8, 0.85),
      );
      if (!air) {
        final k = pull > 0 ? _s(t * 26) * 1.6 : _s(t * 2.4);
        _rect(g, mx - 2, my - 3 + k + pull * 3, 4, 3, const Color(0xFFFF5A4A), 1);
        _rect(g, mx - 2, my + k + pull * 3, 4, 2, Colors.white, 1);
        if (pull > 0) {
          for (var i = 0; i < 2; i++) {
            _ripple(g, x0 - rr, y0, (t * 1.5 + i * 0.5) % 1, 0.42);
          }
        }
      }
    }

    if (air && fish != null) {
      g.save();
      g.clipRect(const Rect.fromLTWH(0, -60, _w, y0 + 62));
      g.translate(xx, yy);
      g.rotate(an);
      _image(g, 'ikan_${_names[n]}', Rect.fromLTWH(-fw / 2, -fh / 2, fw, fh));
      g.restore();
    }
    _splash(g, x0 - rr + 4, y0, (u - 1.25) / 0.75);
    _splash(g, x0 + rr, y0, (u - 2.7) / 0.85);
    if (air) {
      for (var i = 0; i < 12; i++) {
        final v = (t * 0.9 + i / 12) % 1;
        final b = i * 2.4;
        _rect(g, xx + math.cos(b) * (24 + v * 44), yy + _s(b) * (16 + v * 34) + v * 10, 2, 2,
            i.isEven ? glow : Colors.white, vis * (1 - v));
      }
    }

    // Ombak depan.
    for (var b = 0; b < 2; b++) {
      final wave = Path()..moveTo(0, _h);
      for (var x = 0.0; x <= _w; x += 4) {
        wave.lineTo(
            x, 133 + b * 13 + _s(x * 0.03 + t * (0.8 - b * 0.3) + b * 2) * 3 + _s(x * 0.075 - t * 0.6) * 1.5);
      }
      wave
        ..lineTo(_w, _h)
        ..close();
      g.drawPath(wave, Paint()..color = _a(_sea[n], 0.42 + b * 0.28));
    }
    g.restore();
  }

  void _ripple(Canvas g, double x, double y, double e, double k) {
    if (e < 0 || e > 1) return;
    for (var i = 0; i < 2; i++) {
      final r = (8 + e * 34 - i * 9) * k;
      if (r < 1) continue;
      g.drawOval(Rect.fromCenter(center: Offset(x, y + 1), width: r * 2, height: r * 0.48),
          _line(Colors.white, 1, (1 - e) * 0.8));
    }
  }

  void _splash(Canvas g, double x, double y, double e) {
    if (e < 0 || e > 1) return;
    for (var i = 0; i < 26; i++) {
      final v = ((i * 29 % 26) / 26 - 0.5) * 2;
      final z = 2.0 + i % 3;
      final up = _s(_cl(e * (1.05 + (i % 4) * 0.12)) * math.pi);
      _rect(g, x + v * (8 + e * 46), y - up * (20 + (i * 17 % 26) * 1.7) * (1 - v * v * 0.45), z, z,
          i % 3 == 0 ? const Color(0xFFA8ECFF) : Colors.white, (1 - e) * 1.4);
    }
    _ripple(g, x, y, e, 1.25);
  }

  @override
  bool shouldRepaint(_ZenFishPainter old) => old.lite != lite || old.img != img || old.clock != clock;
}
