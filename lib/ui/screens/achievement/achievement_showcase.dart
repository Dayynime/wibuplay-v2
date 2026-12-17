import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../core/achievements.dart';
import '../../../data/repository/achievement_repository.dart';
import '../../app_routes.dart' show fadeRoute;
import '../../components/achievement_emblem.dart';
import 'achievement_screen.dart';

const Color _cyan = Color(0xFF67E8F9);
const Color _muted = Color(0xFF94A3B8);

/// Kartu "Achievement" di profil publik: emblem tier tertinggi user.
/// Profil sendiri memakai data lokal (paling baru); profil orang lain dari server.
class AchievementShowcase extends ConsumerWidget {
  const AchievementShowcase({super.key, required this.uid, required this.isMe});

  final String uid;
  final bool isMe;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tr = AchievementTracker.instance;
    if (isMe && tr != null) {
      return AnimatedBuilder(
        animation: tr,
        builder: (context, _) => _card(context, {for (final d in kAchievements) d.id: tr.tierOf(d)}),
      );
    }
    final tiers = ref.watch(userAchievementsProvider(uid)).valueOrNull;
    if (tiers == null || tiers.isEmpty) return const SizedBox.shrink();
    return _card(context, tiers);
  }

  Widget _card(BuildContext context, Map<String, int> tiers) {
    final unlocked = [
      for (final d in kAchievements)
        if ((tiers[d.id] ?? 0) > 0) d,
    ]..sort((a, b) => (tiers[b.id] ?? 0).compareTo(tiers[a.id] ?? 0));
    final total = unlocked.fold<int>(0, (a, d) => a + (tiers[d.id] ?? 0));
    final top = unlocked.take(5).toList();

    void open() {
      if (isMe) {
        Navigator.of(context).push<void>(fadeRoute(const AchievementScreen()));
      } else {
        _showAll(context, tiers);
      }
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
      child: Material(
        color: const Color(0xEB0C1120),
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: open,
          child: Container(
            padding: const EdgeInsets.fromLTRB(14, 12, 10, 14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: _cyan.withValues(alpha: 0.22)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.military_tech_rounded, color: _cyan, size: 18),
                    const SizedBox(width: 8),
                    Text(
                      'ACHIEVEMENT',
                      style: GoogleFonts.orbitron(fontSize: 12, fontWeight: FontWeight.w700, color: Colors.white, letterSpacing: 1.6),
                    ),
                    const Spacer(),
                    Text(
                      '$total tier',
                      style: GoogleFonts.orbitron(fontSize: 11, color: _cyan, letterSpacing: 1),
                    ),
                    const Icon(Icons.chevron_right_rounded, color: _muted, size: 20),
                  ],
                ),
                const SizedBox(height: 12),
                if (top.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 6),
                    child: Text(
                      'Belum ada achievement. Mulai nonton untuk membuka emblem pertama!',
                      style: TextStyle(color: _muted, fontSize: 12.5),
                    ),
                  )
                else
                  SizedBox(
                    height: 92,
                    child: Row(
                      children: [
                        for (final d in top)
                          Expanded(
                            child: Column(
                              children: [
                                AchievementEmblem(shape: d.shape, icon: d.icon, tier: tiers[d.id] ?? 0, size: 62),
                                const SizedBox(height: 6),
                                Text(
                                  d.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w600),
                                ),
                              ],
                            ),
                          ),
                        for (var i = top.length; i < 5; i++) const Expanded(child: SizedBox()),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showAll(BuildContext context, Map<String, int> tiers) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF0A0F1C),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.7,
        maxChildSize: 0.92,
        builder: (_, sc) => ListView(
          controller: sc,
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                margin: const EdgeInsets.only(bottom: 14),
                decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(2)),
              ),
            ),
            Text(
              'ACHIEVEMENT',
              style: GoogleFonts.orbitron(fontSize: 15, fontWeight: FontWeight.w800, color: Colors.white, letterSpacing: 2),
            ),
            const SizedBox(height: 14),
            GridView.count(
              crossAxisCount: 3,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 14,
              crossAxisSpacing: 8,
              childAspectRatio: 0.74,
              children: [
                for (final d in kAchievements)
                  Column(
                    children: [
                      AchievementEmblem(
                        shape: d.shape,
                        icon: d.icon,
                        tier: tiers[d.id] ?? 0,
                        size: 84,
                        animate: false,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        d.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w600),
                      ),
                      Text(
                        kAchTierNames[tiers[d.id] ?? 0],
                        style: TextStyle(color: achievementTierColor(tiers[d.id] ?? 0), fontSize: 10.5),
                      ),
                    ],
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
