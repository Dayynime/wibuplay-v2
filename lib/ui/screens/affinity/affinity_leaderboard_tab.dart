import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../data/models/affinity_models.dart';
import '../../../providers.dart';
import '../../glass/glass.dart';
import '../../redesign/podium_kit.dart';
import '../profile/profile_screen.dart' show ProfileAvatar;
import '../profile/public_profile_screen.dart' show openPublicProfile;
import 'affinity_fx.dart';
import 'affinity_providers.dart';

/// Tab "Afinitas" di layar Leaderboard: pasangan dengan poin afinitas
/// tertinggi, bisa difilter per jenis. Ketuk baris = pilih profil yang dibuka.
class AffinityLeaderboardTab extends ConsumerStatefulWidget {
  const AffinityLeaderboardTab({super.key});

  @override
  ConsumerState<AffinityLeaderboardTab> createState() => _AffinityLeaderboardTabState();
}

class _AffinityLeaderboardTabState extends ConsumerState<AffinityLeaderboardTab> {
  AffinityType? _type;

  @override
  Widget build(BuildContext context) {
    final board = ref.watch(affinityLeaderboardProvider(_type));
    final myUid = ref.watch(authUserProvider).valueOrNull?.uid;

    return Column(
      children: [
        SizedBox(
          height: 44,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
            children: [
              _chip(null),
              for (final t in AffinityType.values) _chip(t),
            ],
          ),
        ),
        Expanded(
          child: board.when(
            loading: () => const Center(
              child: CircularProgressIndicator(color: AppColors.accentViolet, strokeWidth: 3),
            ),
            error: (e, _) => Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('Gagal ambil leaderboard afinitas',
                      style: TextStyle(color: AppColors.textSecondary)),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: () => ref.invalidate(affinityLeaderboardProvider(_type)),
                    child: const Text('Coba lagi'),
                  ),
                ],
              ),
            ),
            data: (entries) {
              if (entries.isEmpty) {
                return Center(
                  child: Text(
                    _type == null
                        ? 'Belum ada ikatan afinitas.'
                        : 'Belum ada ikatan ${_type!.label}.',
                    style: const TextStyle(color: AppColors.textMuted, fontSize: 13),
                  ),
                );
              }
              return RefreshIndicator(
                color: AppColors.accentViolet,
                onRefresh: () async => ref.refresh(affinityLeaderboardProvider(_type).future),
                child: ListView.builder(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: EdgeInsets.fromLTRB(16, 4, 16, 28 + MediaQuery.paddingOf(context).bottom),
                  itemCount: entries.length,
                  itemBuilder: (_, i) {
                    final e = entries[i];
                    return ZStaggerIn(
                      index: i,
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: _PairCard(
                          rank: i + 1,
                          entry: e,
                          mine: e.has(myUid),
                          onTap: () => _openPair(e),
                        ),
                      ),
                    );
                  },
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _chip(AffinityType? t) {
    final sel = _type == t;
    final c = t?.color ?? AppColors.accentViolet;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: GestureDetector(
        onTap: () => setState(() => _type = t),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: sel ? c.withValues(alpha: 0.22) : AppColors.surfaceDark,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: sel ? c : const Color(0x1AFFFFFF)),
          ),
          child: Text(
            t == null ? 'Semua' : '${t.kanji} ${t.label}',
            style: TextStyle(
              color: sel ? AppColors.textWhite : AppColors.textSecondary,
              fontSize: 12.5,
              fontWeight: sel ? FontWeight.w800 : FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }

  /// Pasangan = 2 orang, jadi tanya dulu profil siapa yang dibuka.
  Future<void> _openPair(AffinityLeaderEntry e) async {
    final uid = await showGlassSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final u in [e.a, e.b])
                ListTile(
                  leading: ProfileAvatar(url: u.avatarUrl, seed: u.uid, label: u.displayName, size: 40),
                  title: Text(u.displayName,
                      style: const TextStyle(color: AppColors.textWhite, fontWeight: FontWeight.w700)),
                  subtitle: affinityRoleLabel(u.role).isEmpty
                      ? null
                      : Text(affinityRoleLabel(u.role),
                          style: const TextStyle(color: AppColors.textSecondary, fontSize: 12)),
                  trailing: const Icon(Icons.chevron_right_rounded, color: AppColors.textSecondary),
                  onTap: () => Navigator.pop(ctx, u.uid),
                ),
            ],
          ),
        ),
      ),
    );
    if (uid != null && mounted) await openPublicProfile(context, uid);
  }
}

Color _medal(int rank) => switch (rank) {
      1 => ZMedal.gold,
      2 => ZMedal.silver,
      3 => ZMedal.bronze,
      _ => ZMedal.laurel,
    };

class _PairCard extends StatelessWidget {
  const _PairCard({required this.rank, required this.entry, required this.mine, required this.onTap});

  final int rank;
  final AffinityLeaderEntry entry;
  final bool mine;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final top = rank <= 3;
    final medal = _medal(rank);
    final t = entry.type;
    final avatar = top ? 46.0 : 38.0;

    Widget face(AffinityLeaderUser u) => Container(
          padding: const EdgeInsets.all(2),
          decoration: BoxDecoration(shape: BoxShape.circle, color: t.color.withValues(alpha: 0.9)),
          child: ProfileAvatar(url: u.avatarUrl, seed: u.uid, label: u.displayName, size: avatar),
        );

    final roles = [
      if (affinityRoleLabel(entry.a.role).isNotEmpty) affinityRoleLabel(entry.a.role),
      if (affinityRoleLabel(entry.b.role).isNotEmpty) affinityRoleLabel(entry.b.role),
    ];

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Ink(
          padding: EdgeInsets.fromLTRB(10, top ? 12 : 9, 12, top ? 12 : 9),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            gradient: LinearGradient(
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
              colors: [
                (top ? medal : t.color).withValues(alpha: top ? 0.20 : 0.10),
                AppColors.surfaceDark,
              ],
            ),
            border: Border.all(
              color: mine
                  ? AppColors.accentViolet
                  : (top ? medal.withValues(alpha: 0.7) : const Color(0x14FFFFFF)),
              width: mine || top ? 1.4 : 1,
            ),
          ),
          child: Row(
            children: [
              SizedBox(
                width: top ? 40 : 30,
                child: top
                    ? ZLaurelRank(rank: rank, size: 40, color: medal, glow: rank == 1)
                    : Text(
                        '$rank',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 15,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
              ),
              const SizedBox(width: 8),
              // Dua avatar bertumpuk + cap jenis afinitas di tengah bawah.
              SizedBox(
                width: avatar * 1.7 + 4,
                height: avatar + 8,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned(left: 0, top: 0, child: face(entry.a)),
                    Positioned(right: 0, top: 0, child: face(entry.b)),
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: -2,
                      child: Center(child: AffinitySeal(type: t, size: top ? 22 : 18, stamp: false)),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${entry.a.displayName} & ${entry.b.displayName}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: AppColors.textWhite,
                        fontSize: top ? 14.5 : 13.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        Text(
                          t.label,
                          style: TextStyle(color: t.color, fontSize: 11.5, fontWeight: FontWeight.w800),
                        ),
                        Flexible(
                          child: Text(
                            '  ·  Lv ${entry.level} ${AffinityLevels.name(entry.level)}'
                            '${roles.isEmpty ? '' : '  ·  ${roles.join('/')}'}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: AppColors.textSecondary, fontSize: 11.5),
                          ),
                        ),
                      ],
                    ),
                    if (entry.days > 0) ...[
                      const SizedBox(height: 2),
                      Text(
                        'Bersama ${entry.days} hari',
                        style: const TextStyle(color: AppColors.textMuted, fontSize: 10.5),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              ZGemValue(zGroupInt(entry.points), size: top ? 15 : 13.5, color: t.color, icon: Icons.favorite_rounded),
            ],
          ),
        ),
      ),
    );
  }
}
