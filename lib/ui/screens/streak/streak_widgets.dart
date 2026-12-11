import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/theme/app_colors.dart';
import '../../../data/repository/dm_streak_repository.dart';
import '../../../providers.dart';
import '../../components/app_toast.dart';
import '../../glass/glass.dart';
import '../../redesign/z_kit.dart';
import '../profile/profile_hud.dart';
import 'streak_art.dart';
import 'streak_share_screen.dart';

final dmStreakRepositoryProvider = Provider<DmStreakRepository>(
  (ref) => DmStreakRepository(ref.watch(supabaseDioProvider)),
);

/// Semua api streak milik user yang login, per uid teman.
/// Di-refresh setelah kirim/terima DM ([refreshDmStreaks]).
final dmStreaksProvider = FutureProvider<Map<String, DmStreak>>((ref) async {
  final uid = ref.watch(authUserProvider).valueOrNull?.uid ?? '';
  if (uid.isEmpty) return const {};
  return ref.watch(dmStreakRepositoryProvider).list();
});

final dmStreakOfProvider = Provider.family<DmStreak?, String>(
  (ref, otherUid) => ref.watch(dmStreaksProvider.select((a) => a.valueOrNull?[otherUid])),
);

Timer? _refreshTimer;

/// Muat ulang streak sebentar lagi (beberapa panggilan beruntun digabung jadi satu).
void refreshDmStreaks(Ref ref) {
  _refreshTimer?.cancel();
  _refreshTimer = Timer(const Duration(milliseconds: 1200), () {
    try {
      ref.invalidate(dmStreaksProvider);
    } catch (_) {
      // Layar chat sudah ditutup; streak dimuat ulang saat dibuka lagi.
    }
  });
}

String _fmtCoin(int n) {
  final s = n.toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write('.');
    b.write(s[i]);
  }
  return b.toString();
}

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun', 'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des'];

// ================================================================== lencana kecil

/// Api + angka di daftar chat Teman. Kosong kalau belum ada streak.
class StreakListBadge extends ConsumerWidget {
  const StreakListBadge({super.key, required this.otherUid});

  final String otherUid;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(dmStreakOfProvider(otherUid));
    if (s == null) return const SizedBox.shrink();
    if (!s.alive) {
      return Padding(
        padding: const EdgeInsets.only(left: 8),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          const StreakFire(size: 16, grey: true, face: false),
          const SizedBox(width: 3),
          Text('Padam', style: TextStyle(color: Colors.white.withValues(alpha: .5), fontSize: 11, fontWeight: FontWeight.w800)),
        ]),
      );
    }
    final grey = !s.doneToday;
    return Padding(
      padding: const EdgeInsets.only(left: 8),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        StreakFire(size: 17, tier: s.tier, grey: grey, face: false),
        const SizedBox(width: 2),
        Text(
          '${s.count}',
          style: TextStyle(
            color: grey ? const Color(0xFFB4B4C4) : kTierGlow[s.tier],
            fontSize: 13,
            fontWeight: FontWeight.w900,
          ),
        ),
      ]),
    );
  }
}

/// Tombol api di header ruang DM. Ketuk = detail streak.
class StreakHeaderPill extends ConsumerWidget {
  const StreakHeaderPill({super.key, required this.otherUid, required this.otherName, this.otherAvatar});

  final String otherUid;
  final String otherName;
  final String? otherAvatar;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(dmStreakOfProvider(otherUid));
    if (s == null) return const SizedBox.shrink();
    final grey = !s.alive || !s.doneToday;
    final c = grey ? const Color(0xFFB4B4C4) : kTierGlow[s.tier];
    return GestureDetector(
      onTap: () => showStreakSheet(context, otherUid: otherUid, otherName: otherName, otherAvatar: otherAvatar),
      child: Container(
        margin: const EdgeInsets.only(left: 4),
        padding: const EdgeInsets.fromLTRB(5, 3, 9, 3),
        decoration: BoxDecoration(
          color: c.withValues(alpha: .14),
          borderRadius: BorderRadius.circular(99),
          border: Border.all(color: c.withValues(alpha: .45)),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          StreakFire(size: 18, tier: s.tier, grey: grey, face: false),
          const SizedBox(width: 3),
          Text(
            s.alive ? '${s.count}' : 'Pulihkan',
            style: TextStyle(color: c, fontSize: s.alive ? 13 : 11.5, fontWeight: FontWeight.w900),
          ),
        ]),
      ),
    );
  }
}

/// Kartu di profil publik teman: api streak kalian berdua.
class StreakProfileCard extends ConsumerWidget {
  const StreakProfileCard({super.key, required this.uid, required this.name, this.avatarUrl});

  final String uid;
  final String name;
  final String? avatarUrl;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(dmStreakOfProvider(uid));
    if (s == null) return const SizedBox.shrink();
    final grey = !s.alive || !s.doneToday;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      child: HudCard(
        onTap: () => showStreakSheet(context, otherUid: uid, otherName: name, otherAvatar: avatarUrl),
        child: Row(
          children: [
            StreakFire(size: 38, tier: s.tier, grey: grey),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Api Streak kalian',
                      style: TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 2),
                  Text(
                    s.alive
                        ? '${s.count} hari nonstop chat · rekor ${s.best}'
                        : 'Api padam, masih bisa dipulihkan',
                    style: const TextStyle(color: AppColors.textSecondary, fontSize: 11.5),
                  ),
                ],
              ),
            ),
            if (s.alive)
              Text('${s.count}',
                  style: ZFont.display(size: 24, weight: FontWeight.w800, color: grey ? const Color(0xFFB4B4C4) : kTierGlow[s.tier])),
            const Icon(Icons.chevron_right_rounded, color: AppColors.textMuted),
          ],
        ),
      ),
    );
  }
}

// ================================================================== detail

Future<void> showStreakSheet(
  BuildContext context, {
  required String otherUid,
  required String otherName,
  String? otherAvatar,
}) {
  return showGlassSheet<void>(
    context: context,
    backgroundColor: AppColors.surfaceDark,
    isScrollControlled: true,
    builder: (_) => _StreakSheet(otherUid: otherUid, otherName: otherName, otherAvatar: otherAvatar),
  );
}

class _StreakSheet extends ConsumerStatefulWidget {
  const _StreakSheet({required this.otherUid, required this.otherName, this.otherAvatar});

  final String otherUid;
  final String otherName;
  final String? otherAvatar;

  @override
  ConsumerState<_StreakSheet> createState() => _StreakSheetState();
}

class _StreakSheetState extends ConsumerState<_StreakSheet> {
  bool _busy = false;

  Future<void> _restore(DmStreak s) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surfaceDark,
        title: const Text('Pulihkan api streak?', style: TextStyle(color: Colors.white)),
        content: Text(
          'Api ${s.restoreCount} hari bareng ${widget.otherName} menyala lagi. '
          'Biaya ${_fmtCoin(s.restorePrice)} ZCoin, dipotong dari saldomu.',
          style: const TextStyle(color: AppColors.textSecondary),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('Bayar ${_fmtCoin(s.restorePrice)} ZCoin', style: const TextStyle(color: Color(0xFFFFC53D))),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    try {
      final n = await ref.read(dmStreakRepositoryProvider).restore(widget.otherUid);
      ref.invalidate(dmStreaksProvider);
      final me = ref.read(authRepositoryProvider).currentUser?.uid ?? '';
      if (me.isNotEmpty) ref.invalidate(coinBalanceProvider(me));
      if (mounted) showAppToast(context, 'Api $n hari menyala lagi! Jangan lupa saling chat hari ini', kind: ToastKind.success);
    } catch (e) {
      if (mounted) showAppToast(context, e.toString(), kind: ToastKind.error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(dmStreakOfProvider(widget.otherUid));
    if (s == null) {
      return const SafeArea(
        child: Padding(
          padding: EdgeInsets.all(28),
          child: Text('Belum ada api streak. Saling chat tiap hari biar apinya nyala!',
              textAlign: TextAlign.center, style: TextStyle(color: AppColors.textSecondary)),
        ),
      );
    }
    final grey = !s.alive || !s.doneToday;
    final glow = grey ? const Color(0xFF8A8A9A) : kTierGlow[s.tier];
    final until = s.restoreUntil;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(4)),
            ),
            const SizedBox(height: 14),
            DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                boxShadow: [BoxShadow(color: glow.withValues(alpha: .5), blurRadius: 36)],
              ),
              child: StreakFire(size: 86, tier: s.tier, grey: grey),
            ),
            const SizedBox(height: 6),
            Text(s.alive ? '${s.count} hari' : 'Api padam', style: ZFont.display(size: 26, weight: FontWeight.w800)),
            Text(
              'Api streak bareng ${widget.otherName} · rekor ${s.best} hari',
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.textSecondary, fontSize: 12.5),
            ),
            const SizedBox(height: 14),
            if (s.alive) ...[
              Row(children: [
                Expanded(child: _TodayChip(label: 'Kamu', done: s.meToday)),
                const SizedBox(width: 8),
                Expanded(child: _TodayChip(label: widget.otherName, done: s.otherToday)),
              ]),
              const SizedBox(height: 8),
              Text(
                s.doneToday
                    ? 'Api hari ini sudah aman. Besok saling chat lagi ya!'
                    : 'Saling kirim DM sebelum jam 00.00 WIB biar api nggak padam',
                textAlign: TextAlign.center,
                style: TextStyle(color: s.doneToday ? const Color(0xFF7BE0A8) : const Color(0xFFFFB020), fontSize: 12),
              ),
            ],
            if (s.canRestore) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0x22FFB020),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0x66FFB020)),
                ),
                child: Text(
                  'Api ${s.restoreCount} hari kalian sempat padam. '
                  '${until == null ? 'Pulihkan' : 'Bisa dipulihkan sampai ${until.day} ${_months[until.month - 1]}'} '
                  'pakai ZCoin.',
                  style: const TextStyle(color: Color(0xFFFFD27A), fontSize: 12.5, height: 1.35),
                ),
              ),
              const SizedBox(height: 10),
              _BigButton(
                label: 'PULIHKAN · ${_fmtCoin(s.restorePrice)} ZCOIN',
                colors: const [Color(0xFFFFD25A), Color(0xFFFF9A3C)],
                busy: _busy,
                onTap: () => _restore(s),
              ),
            ],
            const SizedBox(height: 16),
            _TierRow(current: s.alive ? s.tier : -1),
            if (s.alive) ...[
              const SizedBox(height: 16),
              _BigButton(
                label: 'PAMERIN KE STORY',
                colors: const [Color(0xFFFF8CC6), Color(0xFFFF3D9A)],
                icon: Icons.ios_share_rounded,
                onTap: () {
                  final nav = Navigator.of(context)..pop();
                  openStreakShare(nav,
                      count: s.count, doneToday: s.doneToday, otherName: widget.otherName, otherAvatar: widget.otherAvatar);
                },
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _TodayChip extends StatelessWidget {
  const _TodayChip({required this.label, required this.done});

  final String label;
  final bool done;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: (done ? const Color(0xFF7BE0A8) : Colors.white).withValues(alpha: .08),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(children: [
          Icon(done ? Icons.check_circle_rounded : Icons.schedule_rounded,
              size: 16, color: done ? const Color(0xFF7BE0A8) : Colors.white38),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              '$label ${done ? 'sudah' : 'belum'}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700),
            ),
          ),
        ]),
      );
}

class _TierRow extends StatelessWidget {
  const _TierRow({required this.current});

  final int current;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (var i = 0; i < 4; i++)
            Opacity(
              opacity: i <= current ? 1 : .35,
              child: Column(children: [
                Container(
                  decoration: i == current
                      ? BoxDecoration(shape: BoxShape.circle, boxShadow: [BoxShadow(color: kTierGlow[i].withValues(alpha: .6), blurRadius: 14)])
                      : null,
                  child: StreakFire(size: i == current ? 44 : 34, tier: i, face: i == current),
                ),
                const SizedBox(height: 4),
                Text('${kStreakTierAt[i]}+',
                    style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w900)),
              ]),
            ),
        ],
      );
}

class _BigButton extends StatelessWidget {
  const _BigButton({required this.label, required this.colors, required this.onTap, this.icon, this.busy = false});

  final String label;
  final List<Color> colors;
  final VoidCallback onTap;
  final IconData? icon;
  final bool busy;

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: busy ? null : onTap,
        child: Opacity(
          opacity: busy ? .6 : 1,
          child: Container(
            height: 52,
            decoration: BoxDecoration(
              gradient: LinearGradient(colors: colors),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: kStreakInk, width: 3),
              boxShadow: const [BoxShadow(color: kStreakInk, offset: Offset(0, 5))],
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (busy)
                  const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.5, color: kStreakInk))
                else if (icon != null)
                  Icon(icon, size: 19, color: kStreakInk),
                if (busy || icon != null) const SizedBox(width: 8),
                Text(label, style: const TextStyle(color: kStreakInk, fontSize: 15, fontWeight: FontWeight.w900)),
              ],
            ),
          ),
        ),
      );
}

// ================================================================== popup naik level

/// Dipasang di ruang DM: munculkan popup saat api baru menyala / naik tingkat.
class StreakLevelWatcher extends ConsumerStatefulWidget {
  const StreakLevelWatcher({super.key, required this.myUid, required this.otherUid, required this.otherName, this.otherAvatar});

  final String myUid;
  final String otherUid;
  final String otherName;
  final String? otherAvatar;

  @override
  ConsumerState<StreakLevelWatcher> createState() => _StreakLevelWatcherState();
}

class _StreakLevelWatcherState extends ConsumerState<StreakLevelWatcher> {
  bool _checking = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _check(ref.read(dmStreakOfProvider(widget.otherUid))));
  }

  Future<void> _check(DmStreak? s) async {
    if (s == null || !s.alive || _checking || widget.myUid.isEmpty) return;
    _checking = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final key = 'dm_streak_tier_${widget.myUid}_${widget.otherUid}';
      final stored = prefs.getInt(key);
      final tier = s.tier;
      final show = stored == null ? s.count == kStreakTierAt[tier] : tier > stored;
      if (stored != tier) await prefs.setInt(key, tier);
      if (!show || !mounted) return;
      if (ModalRoute.of(context)?.isCurrent == false) return;
      await showStreakLevelUp(context, s, otherName: widget.otherName, otherAvatar: widget.otherAvatar);
    } catch (_) {
      // Popup cuma hiasan; gagal tidak mengganggu chat.
    } finally {
      _checking = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<DmStreak?>(dmStreakOfProvider(widget.otherUid), (prev, next) => _check(next));
    return const SizedBox.shrink();
  }
}

Future<void> showStreakLevelUp(BuildContext context, DmStreak s, {required String otherName, String? otherAvatar}) {
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Tutup',
    barrierColor: Colors.black.withValues(alpha: .75),
    transitionDuration: const Duration(milliseconds: 380),
    pageBuilder: (ctx, _, __) => _LevelUpView(s: s, otherName: otherName, otherAvatar: otherAvatar),
    transitionBuilder: (ctx, a, _, child) => FadeTransition(
      opacity: a,
      child: ScaleTransition(scale: CurvedAnimation(parent: a, curve: Curves.easeOutBack), child: child),
    ),
  );
}

class _LevelUpView extends StatelessWidget {
  const _LevelUpView({required this.s, required this.otherName, this.otherAvatar});

  final DmStreak s;
  final String otherName;
  final String? otherAvatar;

  @override
  Widget build(BuildContext context) {
    final tier = s.tier;
    final first = tier == 0;
    final glow = kTierGlow[tier];
    return Material(
      type: MaterialType.transparency,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned.fill(
            child: IgnorePointer(
              child: LayoutBuilder(builder: (_, c) {
                final d = math.max(c.maxWidth, c.maxHeight) * 1.1;
                return OverflowBox(
                  maxWidth: d,
                  maxHeight: d,
                  child: SizedBox.square(dimension: d, child: const StreakRays(color: Color(0xFFFFD25A), opacity: .32, count: 18)),
                );
              }),
            ),
          ),
          const Positioned.fill(
            child: IgnorePointer(
              child: StreakConfetti(
                colors: [Color(0xFFFFD25A), Color(0xFFFF3D9A), Color(0xFF7FE0FF), Color(0xFF9146FF), Colors.white, Color(0xFF5DFF9D)],
                count: 80,
                seed: 3,
              ),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 26),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  StickerTag(first ? 'API MENYALA!' : 'NAIK LEVEL!', bg: const Color(0xFFFFD25A), angle: -3),
                  const SizedBox(height: 10),
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      DecoratedBox(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          boxShadow: [BoxShadow(color: glow.withValues(alpha: .7), blurRadius: 50)],
                        ),
                        child: StreakFire(size: 140, tier: tier),
                      ),
                      const Positioned(left: -30, top: 10, child: StreakSparkle(size: 26, color: Colors.white)),
                      const Positioned(right: -24, top: 46, child: StreakSparkle(size: 20, color: Color(0xFFFFD25A))),
                      Positioned(left: -40, bottom: 30, child: StreakHeart(size: 26, color: glow, angle: -15)),
                      const Positioned(right: -36, bottom: 16, child: StreakHeart(size: 22, color: Color(0xFFFF8CC6), angle: 12)),
                    ],
                  ),
                  StickerText('${s.count}', size: 104, strokeWidth: 12, shadow: 7),
                  const SizedBox(height: 4),
                  StickerTag('HARI BERTURUT-TURUT', bg: glow, fg: Colors.white, size: 16, angle: 2),
                  const SizedBox(height: 14),
                  Text(
                    first
                        ? 'Kamu & $otherName mulai api streak. Saling chat tiap hari ya!'
                        : 'Api kamu & $otherName jadi ${kStreakTierNames[tier]}!',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Color(0xFFE6DCFF), fontSize: 13.5, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 18),
                  _TierRow(current: tier),
                  const SizedBox(height: 22),
                  _BigButton(
                    label: 'PAMERIN KE STORY',
                    colors: const [Color(0xFFFFD25A), Color(0xFFFF9A3C)],
                    icon: Icons.ios_share_rounded,
                    onTap: () {
                      final nav = Navigator.of(context)..pop();
                      openStreakShare(nav,
                          count: s.count, doneToday: s.doneToday, otherName: otherName, otherAvatar: otherAvatar);
                    },
                  ),
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Nanti saja', style: TextStyle(color: Color(0xFF9A9AB0), fontWeight: FontWeight.w700)),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
