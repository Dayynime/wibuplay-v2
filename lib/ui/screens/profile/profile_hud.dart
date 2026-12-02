import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../redesign/z_kit.dart';

/// Komponen bergaya "HUD" untuk halaman Profil (pribadi & publik):
/// kartu gelap dengan sudut kiri-atas & kanan-bawah terpotong miring,
/// aksen garis merah di dua sudut itu, opsional garis-garis kecil di kanan bawah.

const double _kCut = 14;

class HudCard extends StatelessWidget {
  const HudCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.fromLTRB(14, 12, 14, 12),
    this.stripes = false,
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final bool stripes;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final card = CustomPaint(
      painter: _HudPainter(stripes: stripes),
      child: ClipPath(
        clipper: const _HudClipper(),
        child: Padding(padding: padding, child: child),
      ),
    );
    if (onTap == null) return card;
    return ZPress(onTap: onTap, child: card);
  }
}

Path _hudPath(Size s) {
  return Path()
    ..moveTo(_kCut, 0)
    ..lineTo(s.width, 0)
    ..lineTo(s.width, s.height - _kCut)
    ..lineTo(s.width - _kCut, s.height)
    ..lineTo(0, s.height)
    ..lineTo(0, _kCut)
    ..close();
}

class _HudClipper extends CustomClipper<Path> {
  const _HudClipper();
  @override
  Path getClip(Size size) => _hudPath(size);
  @override
  bool shouldReclip(covariant CustomClipper<Path> oldClipper) => false;
}

class _HudPainter extends CustomPainter {
  _HudPainter({required this.stripes});
  final bool stripes;

  @override
  void paint(Canvas canvas, Size s) {
    final path = _hudPath(s);
    canvas.drawPath(path, Paint()..color = const Color(0xFF141821));
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = const Color(0x1FFFFFFF),
    );
    final red = Paint()
      ..color = AppColors.accentViolet
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    // Aksen sudut kiri atas: menempel di garis potong + sedikit memanjang.
    canvas.drawLine(const Offset(0, _kCut), const Offset(_kCut, 0), red);
    canvas.drawLine(const Offset(_kCut, 0), const Offset(_kCut + 26, 0), red..strokeWidth = 2.4);
    // Aksen sudut kanan bawah.
    red.strokeWidth = 3;
    canvas.drawLine(Offset(s.width, s.height - _kCut), Offset(s.width - _kCut, s.height), red);
    canvas.drawLine(Offset(s.width - _kCut, s.height), Offset(s.width - _kCut - 26, s.height), red..strokeWidth = 2.4);
    if (stripes) {
      final p = Paint()
        ..color = AppColors.accentViolet
        ..strokeWidth = 2.2;
      for (var i = 0; i < 4; i++) {
        final x = s.width - _kCut - 34 - i * 7.0;
        canvas.drawLine(Offset(x, s.height - 2), Offset(x + 5, s.height - 7), p);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _HudPainter old) => old.stripes != stripes;
}

/// Label miring merah di pojok kanan atas kartu (mis. persentase level).
class HudCornerTag extends StatelessWidget {
  const HudCornerTag({super.key, required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    return ClipPath(
      clipper: const _SlantLeftClipper(),
      child: Container(
        color: AppColors.accentViolet,
        padding: const EdgeInsets.fromLTRB(16, 4, 12, 4),
        child: Text(
          text,
          style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w900),
        ),
      ),
    );
  }
}

class _SlantLeftClipper extends CustomClipper<Path> {
  const _SlantLeftClipper();
  @override
  Path getClip(Size s) => Path()
    ..moveTo(10, 0)
    ..lineTo(s.width, 0)
    ..lineTo(s.width, s.height)
    ..lineTo(0, s.height)
    ..close();
  @override
  bool shouldReclip(covariant CustomClipper<Path> oldClipper) => false;
}

/// Satu baris menu di kartu menu profil (Clan / Pohon / Leaderboard).
class HudMenuItem {
  const HudMenuItem({required this.icon, required this.label, required this.color, required this.onTap});
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;
}

class HudMenuCard extends StatelessWidget {
  const HudMenuCard({super.key, required this.items});
  final List<HudMenuItem> items;

  @override
  Widget build(BuildContext context) {
    return HudCard(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
      child: Column(
        children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) const Divider(height: 1, thickness: 1, indent: 14, endIndent: 14, color: Color(0x12FFFFFF)),
            _row(items[i]),
          ],
        ],
      ),
    );
  }

  Widget _row(HudMenuItem it) {
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: it.onTap,
        borderRadius: BorderRadius.circular(10),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 4, 8, 4),
          child: Row(
            children: [
              Container(
                width: 3,
                height: 18,
                decoration: BoxDecoration(color: AppColors.accentViolet, borderRadius: BorderRadius.circular(2)),
              ),
              const SizedBox(width: 10),
              Container(
                width: 34,
                height: 23,
                decoration: BoxDecoration(
                  color: it.color.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Icon(it.icon, size: 16, color: it.color),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  it.label,
                  maxLines: 1,
                  style: const TextStyle(color: AppColors.textWhite, fontSize: 14.5, fontWeight: FontWeight.w800),
                ),
              ),
              const Icon(Icons.chevron_right_rounded, size: 20, color: AppColors.textSecondary),
            ],
          ),
        ),
      ),
    );
  }
}

/// Tab profil bergaya garis bawah merah (indikator bergeser).
class ProfileUnderlineTabs extends StatelessWidget {
  const ProfileUnderlineTabs({super.key, required this.tabs, required this.selected, required this.onChanged});

  final List<String> tabs;
  final int selected;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final n = tabs.length;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: SizedBox(
        height: 44,
        child: LayoutBuilder(
          builder: (context, c) {
            final w = c.maxWidth / n;
            return Stack(
              children: [
                const Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: SizedBox(height: 1, child: ColoredBox(color: Color(0x1AFFFFFF))),
                ),
                AnimatedPositioned(
                  duration: const Duration(milliseconds: 260),
                  curve: Curves.easeOutQuint,
                  left: selected * w + w * 0.14,
                  width: w * 0.72,
                  bottom: 0,
                  height: 3,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: AppColors.accentViolet,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                Row(
                  children: [
                    for (var i = 0; i < n; i++)
                      Expanded(
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => onChanged(i),
                          child: Center(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 4),
                                child: AnimatedDefaultTextStyle(
                                  duration: const Duration(milliseconds: 200),
                                  style: TextStyle(
                                    color: selected == i ? AppColors.textWhite : AppColors.textSecondary,
                                    fontSize: 13.5,
                                    fontWeight: selected == i ? FontWeight.w800 : FontWeight.w600,
                                  ),
                                  child: Text(tabs[i]),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Satu stat di kartu statistik profil: ikon merah di kiri, angka besar
/// dengan label kecil di bawahnya. Mengecil sendiri kalau tempatnya sempit.
class HudStat extends StatelessWidget {
  const HudStat({super.key, required this.icon, required this.value, required this.label});

  final IconData icon;
  final Widget value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 19, color: AppColors.accentViolet),
            const SizedBox(width: 6),
            Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                value,
                Text(
                  label,
                  maxLines: 1,
                  style: const TextStyle(color: AppColors.textSecondary, fontSize: 10.5, fontWeight: FontWeight.w500),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Garis aksen HUD di tepi kartu (dipakai kartu Rank & Afinitas):
/// [topRight] = garis di tepi atas sisi kanan, [bottomLeft] / [bottomRight]
/// = garis di tepi bawah. Digambar di atas kartu, tidak menangkap sentuhan.
class HudEdgeAccents extends StatelessWidget {
  const HudEdgeAccents({
    super.key,
    required this.child,
    required this.color,
    this.topRight = false,
    this.bottomLeft = false,
    this.bottomRight = false,
    this.radius = 12,
  });

  final Widget child;
  final Color color;
  final bool topRight;
  final bool bottomLeft;
  final bool bottomRight;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      foregroundPainter: _EdgeAccentPainter(color, topRight, bottomLeft, bottomRight, radius),
      child: child,
    );
  }
}

class _EdgeAccentPainter extends CustomPainter {
  _EdgeAccentPainter(this.color, this.topRight, this.bottomLeft, this.bottomRight, this.radius);

  final Color color;
  final bool topRight;
  final bool bottomLeft;
  final bool bottomRight;
  final double radius;

  @override
  void paint(Canvas canvas, Size s) {
    final p = Paint()
      ..color = color
      ..strokeWidth = 3
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    final len = (s.width * 0.28).clamp(28.0, 70.0);
    final r = radius;
    if (topRight) {
      final path = Path()
        ..moveTo(s.width - r - len, 1)
        ..lineTo(s.width - r, 1)
        ..arcToPoint(Offset(s.width - 1, r), radius: Radius.circular(r - 1));
      canvas.drawPath(path, p);
    }
    if (bottomLeft) {
      final path = Path()
        ..moveTo(1, s.height - r)
        ..arcToPoint(Offset(r, s.height - 1), radius: Radius.circular(r - 1), clockwise: false)
        ..lineTo(r + len, s.height - 1);
      canvas.drawPath(path, p);
    }
    if (bottomRight) {
      final path = Path()
        ..moveTo(s.width - r - len, s.height - 1)
        ..lineTo(s.width - r, s.height - 1)
        ..arcToPoint(Offset(s.width - 1, s.height - r), radius: Radius.circular(r - 1), clockwise: false);
      canvas.drawPath(path, p);
    }
  }

  @override
  bool shouldRepaint(covariant _EdgeAccentPainter o) =>
      o.color != color || o.topRight != topRight || o.bottomLeft != bottomLeft || o.bottomRight != bottomRight;
}
