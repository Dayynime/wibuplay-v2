import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/decor_tick.dart';
import '../../../core/theme/app_colors.dart';
import '../../../data/models/xp_models.dart';
import '../../../providers.dart';
import '../../app_routes.dart';
import '../xp/xp_leaderboard_screen.dart';
import '../../../core/lite_mode.dart';
import 'profile_hud.dart';

/// Kartu Level (gaya HUD) di Profil: level, persentase di label miring,
/// bar XP merah beranimasi + kilau, dan sisa XP. Tap = buka leaderboard.
class MyXpCard extends ConsumerStatefulWidget {
  const MyXpCard({super.key, required this.firebaseUid});

  final String firebaseUid;

  @override
  ConsumerState<MyXpCard> createState() => _MyXpCardState();
}

class _MyXpCardState extends ConsumerState<MyXpCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _shine = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2200),
  )..liteRepeat();

  /// Kilau digambar ulang maks DecorTick.fps (animasi tetap jalan).
  late final Listenable _tick = DecorTick(_shine);

  @override
  void dispose() {
    _shine.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(myXpProvider(widget.firebaseUid));
    // Masih memuat pertama kali: jangan tampilkan Level 1 lalu berubah.
    if (async.isLoading && !async.hasValue) return const SizedBox.shrink();
    final xp = async.valueOrNull;
    final level = xp?.level ?? 1;
    final totalXp = xp?.totalXp ?? 0;
    final p = XpLevelFormula.progress(totalXp, level);
    final pct = (p.fraction * 100).clamp(0, 100).toStringAsFixed(2).replaceAll('.', ',');

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: HudCard(
        stripes: true,
        padding: EdgeInsets.zero,
        onTap: () => Navigator.of(context)
            .push<void>(fadeRoute(const XpLeaderboardScreen())),
        child: Stack(
          children: [
            Positioned(top: 0, right: 0, child: HudCornerTag(text: '$pct%')),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 26,
                        height: 26,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(color: AppColors.accentViolet, width: 2),
                        ),
                        child: const Icon(Icons.star_rounded, size: 15, color: AppColors.accentViolet),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        'Level $level',
                        style: const TextStyle(color: AppColors.textWhite, fontSize: 18, fontWeight: FontWeight.w900),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  // Bar merah membulat + kilau yang menyapu.
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: SizedBox(
                      height: 10,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          const ColoredBox(color: Color(0x1AFFFFFF)),
                          TweenAnimationBuilder<double>(
                            tween: Tween<double>(begin: 0, end: p.fraction),
                            duration: const Duration(milliseconds: 1100),
                            curve: Curves.easeOutCubic,
                            builder: (context, v, _) => FractionallySizedBox(
                              alignment: Alignment.centerLeft,
                              widthFactor: v,
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: Stack(
                                  fit: StackFit.expand,
                                  children: [
                                    const DecoratedBox(
                                      decoration: BoxDecoration(
                                        gradient: LinearGradient(
                                          colors: [AppColors.accentVioletDark, AppColors.accentViolet],
                                        ),
                                      ),
                                    ),
                                    AnimatedBuilder(
                                      animation: _tick,
                                      builder: (context, _) => FractionallySizedBox(
                                        alignment: Alignment(-1 + 3 * _shine.value, 0),
                                        widthFactor: 0.35,
                                        child: const DecoratedBox(
                                          decoration: BoxDecoration(
                                            gradient: LinearGradient(
                                              colors: [Color(0x00FFFFFF), Color(0x55FFFFFF), Color(0x00FFFFFF)],
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 9),
                  TweenAnimationBuilder<int>(
                    tween: IntTween(begin: 0, end: p.xpIntoLevel),
                    duration: const Duration(milliseconds: 1100),
                    curve: Curves.easeOutCubic,
                    builder: (context, into, _) => Text(
                      '$into / ${p.xpNeededForLevel} XP  ·  '
                      '${(p.xpNeededForLevel - into).clamp(0, p.xpNeededForLevel)} XP lagi',
                      style: const TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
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
