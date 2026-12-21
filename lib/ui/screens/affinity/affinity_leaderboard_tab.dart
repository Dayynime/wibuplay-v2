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
          height: 50,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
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
              final top = entries.take(3).toList();
              final rest = entries.length > 3 ? entries.sublist(3) : const <AffinityLeaderEntry>[];
              return RefreshIndicator(
                color: AppColors.accentViolet,
                onRefresh: () async => ref.refresh(affinityLeaderboardProvider(_type).future),
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: EdgeInsets.fromLTRB(16, 10, 16, 28 + MediaQuery.paddingOf(context).bottom),
                  children: [
                    _Podium(entries: top, myUid: myUid, onTap: _openPair),
                    if (rest.isNotEmpty) ...[
                      const SizedBox(height: 22),
                      const _Divider(label: 'Pasangan Lainnya'),
                      const SizedBox(height: 12),
                      for (var i = 0; i < rest.length; i++)
                        ZStaggerIn(
                          index: i,
                          child: Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: _PairRow(
                              entry: rest[i],
                              mine: rest[i].has(myUid),
                              onTap: () => _openPair(rest[i]),
                            ),
                          ),
                        ),
                    ],
                  ],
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
            color: sel ? c : AppColors.surfaceDark,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: sel ? c : const Color(0x1AFFFFFF)),
            boxShadow: sel ? [BoxShadow(color: c.withValues(alpha: 0.45), blurRadius: 14)] : null,
          ),
          child: Text(
            t == null ? 'Semua' : '${t.kanji} ${t.label}',
            style: TextStyle(
              color: sel ? Colors.white : AppColors.textSecondary,
              fontSize: 13,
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

// ---------------------------------------------------------------- podium

String _roles(AffinityLeaderEntry e) {
  final r = [
    if (affinityRoleLabel(e.a.role).isNotEmpty) affinityRoleLabel(e.a.role),
    if (affinityRoleLabel(e.b.role).isNotEmpty) affinityRoleLabel(e.b.role),
  ];
  return r.join(' · ');
}

/// Dua avatar bertumpuk + cap jenis afinitas di tengah bawah.
class _PairFaces extends StatelessWidget {
  const _PairFaces({required this.entry, required this.size});

  final AffinityLeaderEntry entry;
  final double size;

  @override
  Widget build(BuildContext context) {
    final t = entry.type;
    Widget face(AffinityLeaderUser u) => Container(
          padding: const EdgeInsets.all(2.5),
          decoration: BoxDecoration(shape: BoxShape.circle, color: t.color),
          child: ProfileAvatar(url: u.avatarUrl, seed: u.uid, label: u.displayName, size: size),
        );
    final w = size + 5;
    return SizedBox(
      width: w * 1.72,
      height: w + size * 0.22,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(left: 0, top: 0, child: face(entry.a)),
          Positioned(right: 0, top: 0, child: face(entry.b)),
          Positioned(
            left: 0,
            right: 0,
            bottom: -2,
            child: Center(child: AffinitySeal(type: t, size: size * 0.42, stamp: false)),
          ),
        ],
      ),
    );
  }
}

class _Podium extends StatelessWidget {
  const _Podium({required this.entries, required this.myUid, required this.onTap});

  final List<AffinityLeaderEntry> entries;
  final String? myUid;
  final ValueChanged<AffinityLeaderEntry> onTap;

  @override
  Widget build(BuildContext context) {
    // Urutan tampil: #2 kiri, #1 tengah (lebih tinggi), #3 kanan.
    Widget slot(int rank) {
      if (entries.length < rank) return const Expanded(child: SizedBox());
      final e = entries[rank - 1];
      return Expanded(
        flex: rank == 1 ? 11 : 10,
        child: Padding(
          padding: EdgeInsets.only(top: rank == 1 ? 0 : 30),
          child: _PodiumCard(rank: rank, entry: e, mine: e.has(myUid), onTap: () => onTap(e)),
        ),
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [slot(2), const SizedBox(width: 8), slot(1), const SizedBox(width: 8), slot(3)],
    );
  }
}

class _PodiumCard extends StatelessWidget {
  const _PodiumCard({required this.rank, required this.entry, required this.mine, required this.onTap});

  final int rank;
  final AffinityLeaderEntry entry;
  final bool mine;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = entry.type;
    final first = rank == 1;
    final c = t.color;
    final roles = _roles(entry);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: first ? 300 : 280,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color.lerp(AppColors.surfaceDark, c, first ? 0.55 : 0.42)!,
              Color.lerp(AppColors.surfaceDark, c, first ? 0.22 : 0.14)!,
            ],
          ),
          border: Border.all(
            color: mine ? Colors.white : c.withValues(alpha: first ? 0.95 : 0.7),
            width: first || mine ? 1.6 : 1.2,
          ),
          boxShadow: [BoxShadow(color: c.withValues(alpha: first ? 0.5 : 0.28), blurRadius: first ? 26 : 16)],
        ),
        child: Stack(
          children: [
            // Hati besar samar di belakang avatar + kilau kecil.
            Positioned(
              top: 6,
              left: 0,
              right: 0,
              child: Icon(Icons.favorite_border_rounded, size: first ? 118 : 104, color: c.withValues(alpha: 0.35)),
            ),
            Positioned(
              top: 14,
              right: 14,
              child: Icon(Icons.favorite_rounded, size: 15, color: Colors.white.withValues(alpha: 0.55)),
            ),
            Positioned(
              top: 12,
              left: 12,
              child: Text(
                '#$rank',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.75),
                  fontSize: 12,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(10, first ? 34 : 30, 10, 16),
              child: Column(
                children: [
                  FittedBox(fit: BoxFit.scaleDown, child: _PairFaces(entry: entry, size: first ? 50 : 44)),
                  const Spacer(),
                  Text(
                    '${entry.a.displayName} × ${entry.b.displayName}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: c.withValues(alpha: 0.22),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      '${t.label} · Lv ${entry.level} ${AffinityLevels.name(entry.level)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Color.lerp(c, Colors.white, 0.35),
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (roles.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      roles,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: AppColors.textSecondary, fontSize: 10.5),
                    ),
                  ],
                  const SizedBox(height: 6),
                  Text(
                    entry.days > 0 ? 'Bersama ${entry.days} hari' : 'Baru terikat',
                    style: const TextStyle(color: AppColors.textSecondary, fontSize: 11),
                  ),
                  const Spacer(),
                  FittedBox(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.favorite_rounded, size: 17, color: Color(0xFFFF5C7A)),
                        const SizedBox(width: 5),
                        Text(
                          zGroupInt(entry.points),
                          style: TextStyle(
                            color: const Color(0xFFFF7A90),
                            fontSize: first ? 18 : 16,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ],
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

class _Divider extends StatelessWidget {
  const _Divider({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    const line = Expanded(child: Divider(color: Color(0x1FFFFFFF), height: 1));
    return Row(
      children: [
        line,
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Text(label, style: const TextStyle(color: AppColors.textSecondary, fontSize: 13)),
        ),
        line,
      ],
    );
  }
}

/// Baris peringkat 4 ke bawah.
class _PairRow extends StatelessWidget {
  const _PairRow({required this.entry, required this.mine, required this.onTap});

  final AffinityLeaderEntry entry;
  final bool mine;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = entry.type;
    final soulmate = t == AffinityType.soulmate;
    return Material(
      color: AppColors.surfaceDark,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: mine ? AppColors.accentViolet : const Color(0x14FFFFFF), width: mine ? 1.4 : 1),
          ),
          child: Row(
            children: [
              _PairFaces(entry: entry, size: 40),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${entry.a.displayName} & ${entry.b.displayName}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: AppColors.textWhite, fontSize: 15, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 4),
                    Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: t.label,
                            style: TextStyle(
                              color: soulmate ? AppColors.textSecondary : t.color,
                              fontWeight: soulmate ? FontWeight.w500 : FontWeight.w700,
                            ),
                          ),
                          TextSpan(
                            text: ' · Lv ${entry.level} ${AffinityLevels.name(entry.level)}'
                                '${entry.days > 0 ? ' · Bersama ${entry.days} hari' : ''}',
                          ),
                        ],
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: AppColors.textSecondary, fontSize: 11.5),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              const Icon(Icons.favorite_rounded, size: 15, color: Color(0xFFFF5C7A)),
              const SizedBox(width: 5),
              Text(
                zGroupInt(entry.points),
                style: const TextStyle(color: Color(0xFFFF7A90), fontSize: 15, fontWeight: FontWeight.w900),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
