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
        padding: const EdgeInsets.fromLTRB(18, 5, 14, 5),
        child: Text(
          text,
          style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w900),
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
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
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
          padding: const EdgeInsets.fromLTRB(10, 9, 8, 9),
          child: Row(
            children: [
              Container(
                width: 3,
                height: 22,
                decoration: BoxDecoration(color: AppColors.accentViolet, borderRadius: BorderRadius.circular(2)),
              ),
              const SizedBox(width: 10),
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: it.color.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Icon(it.icon, size: 19, color: it.color),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  it.label,
                  style: const TextStyle(color: AppColors.textWhite, fontSize: 14.5, fontWeight: FontWeight.w800),
                ),
              ),
              const Icon(Icons.chevron_right_rounded, color: AppColors.textSecondary),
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
