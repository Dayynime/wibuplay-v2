import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../data/repository/xp_repository.dart';
import '../../../providers.dart';
import '../../components/role_badges.dart';
import '../profile/public_profile_screen.dart';
import '../../components/clan_tag_badge.dart';
import '../../components/user_level_badge.dart';
import '../../components/rank_emblem.dart';
import '../../redesign/podium_kit.dart';
import '../../redesign/podium_v2.dart';
import '../affinity/affinity_leaderboard_tab.dart';

/// Leaderboard XP (redesain): tiga kartu podium tinggi bergradien (perak,
/// emas, perunggu) dengan karangan daun + peringkat, lalu panel daftar
/// peringkat 4+ dengan lencana karangan daun di kanan. XP yang tampil adalah
/// XP nonton HARI / MINGGU / BULAN berjalan (WIB, pilih lewat segmen);
/// level tetap kumulatif.
class XpLeaderboardScreen extends ConsumerStatefulWidget {
  const XpLeaderboardScreen({super.key, this.initialTab = 0});

  /// 0 = XP, 1 = Afinitas.
  final int initialTab;

  @override
  ConsumerState<XpLeaderboardScreen> createState() => _XpLeaderboardScreenState();
}

class _XpLeaderboardScreenState extends ConsumerState<XpLeaderboardScreen> {
  late int _tab = widget.initialTab.clamp(0, 1).toInt();

  /// Periode XP: 0 = harian, 1 = mingguan, 2 = bulanan (default).
  int _period = 2;

  static const _periods = [XpPeriod.daily, XpPeriod.weekly, XpPeriod.monthly];
  static const _periodChip = ['Hari Ini', 'Minggu Ini', 'Bulan Ini'];
  static const _periodSub = [
    'XP nonton hari ini · reset tiap 00.00 WIB',
    'XP nonton minggu ini · reset tiap Senin',
    'XP nonton bulan ini · reset tiap tanggal 1',
  ];
  static const _periodEmpty = ['hari ini', 'minggu ini', 'bulan ini'];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0D111B),
      body: LbBackground(
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              LbHeader(
                title: _tab == 0 ? 'Top XP' : 'Afinitas',
                subtitle: _tab == 0 ? _periodSub[_period] : 'Pasangan dengan poin afinitas tertinggi',
                chip: _tab == 0 ? _periodChip[_period] : null,
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
                child: ZPanelSegment(
                  labels: const ['XP', 'Afinitas'],
                  index: _tab,
                  onChanged: (i) => setState(() => _tab = i),
                ),
              ),
              if (_tab == 0)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
                  child: ZPanelSegment(
                    labels: const ['Harian', 'Mingguan', 'Bulanan'],
                    index: _period,
                    onChanged: (i) => setState(() => _period = i),
                  ),
                ),
              Expanded(child: _tab == 0 ? _xpBody(context) : const AffinityLeaderboardTab()),
            ],
          ),
        ),
      ),
    );
  }

  Widget _xpBody(BuildContext context) {
    final provider = xpLeaderboardByPeriodProvider(_periods[_period]);
    final board = ref.watch(provider);
    final myUid = ref.watch(authUserProvider).valueOrNull?.uid;
    return board.when(
        loading: () => const Center(
          child: CircularProgressIndicator(color: AppColors.accentViolet, strokeWidth: 3),
        ),
        error: (e, _) => Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Gagal ambil leaderboard', style: TextStyle(color: AppColors.textSecondary)),
              const SizedBox(height: 8),
              TextButton(
                onPressed: () => ref.invalidate(provider),
                child: const Text('Coba lagi'),
              ),
            ],
          ),
        ),
        data: (entries) {
          if (entries.isEmpty) {
            return Center(
              child: Text(
                'Belum ada yang nonton ${_periodEmpty[_period]}.\nJadi yang pertama naik XP!',
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.textMuted, fontSize: 13),
              ),
            );
          }
          final top3 = entries.take(3).toList();
          final rest = entries.skip(3).toList();
          return RefreshIndicator(
            color: AppColors.accentViolet,
            onRefresh: () async => ref.refresh(provider.future),
            child: ListView.builder(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.fromLTRB(16, 12, 16, 28 + MediaQuery.paddingOf(context).bottom),
              // 0 = podium, 1 = judul "Peringkat Lainnya", lalu kartu 4+.
              itemCount: 2 + rest.length,
              itemBuilder: (context, i) {
                if (i == 0) {
                  return LbPodium(
                    items: [
                      for (var k = 0; k < top3.length; k++)
                        ZPodiumItem(
                          rank: k + 1,
                          uid: top3[k].firebaseUid,
                          username: top3[k].username,
                          avatarUrl: top3[k].avatarUrl,
                          isMe: top3[k].firebaseUid == myUid,
                          value: top3[k].xp,
                          valueText: (v) => '${zGroupInt(v)} XP',
                          icon: Icons.bolt_rounded,
                          nameTrailing: UserCheckBadge(
                            firebaseUid: top3[k].firebaseUid,
                            isPremium: top3[k].isPremium,
                            size: 13,
                          ),
                          extra: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              UserLevelBadge(uid: top3[k].firebaseUid, level: top3[k].level),
                              if (top3[k].clanTag != null && top3[k].clanTag!.isNotEmpty) ...[
                                const SizedBox(width: 4),
                                ClanTagBadge(text: top3[k].clanTag!),
                              ],
                            ],
                          ),
                        ),
                    ],
                    onTap: (it) => openPublicProfile(context, it.uid),
                  );
                }
                if (i == 1) {
                  return rest.isEmpty
                      ? const SizedBox.shrink()
                      : LbSectionTitle(title: 'Peringkat Lainnya', subtitle: 'Top ${entries.length} XP');
                }
                final idx = i - 2;
                final e = rest[idx];
                return ZStaggerIn(
                  index: idx,
                  child: LbRankCard(
                    rank: idx + 4,
                    uid: e.firebaseUid,
                    username: e.username,
                    avatarUrl: e.avatarUrl,
                    isMe: e.firebaseUid == myUid,
                    nameTrailing: UserCheckBadge(firebaseUid: e.firebaseUid, isPremium: e.isPremium, size: 15),
                    valueText: '${zGroupInt(e.xp)} XP',
                    valueIcon: Icons.bolt_rounded,
                    badges: [
                      UserLevelBadge(uid: e.firebaseUid, level: e.level),
                      if (e.clanTag != null && e.clanTag!.isNotEmpty) ClanTagBadge(text: e.clanTag!),
                    ],
                    // Kanan: lambang rank sesuai level; XP pindah ke bawah nama.
                    trailing: _RankTrailing(level: e.level),
                    onTap: () => openPublicProfile(context, e.firebaseUid),
                  ),
                );
              },
            ),
          );
        },
    );
  }
}

/// Warna medali & aksen.

/// Lambang rank (Rookie–Eternal) + namanya, di kanan baris peringkat 4+.
class _RankTrailing extends StatelessWidget {
  const _RankTrailing({required this.level});

  final int level;

  @override
  Widget build(BuildContext context) {
    final i = rankIndexForLevel(level);
    final tier = kRankTiers[i];
    return SizedBox(
      width: 60,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          RankEmblem(tier: i, size: 50),
          Text(
            tier.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: tier.hi, fontSize: 9.5, fontWeight: FontWeight.w800),
          ),
        ],
      ),
    );
  }
}

