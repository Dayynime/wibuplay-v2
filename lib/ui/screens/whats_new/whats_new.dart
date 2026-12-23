import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../providers.dart';
import '../../redesign/z_kit.dart';
import '../clan/clan_browse_screen.dart';
import '../store/coin_screen.dart';
import '../store/premium_screen.dart';
import '../xp/xp_leaderboard_screen.dart';

// -----------------------------------------------------------------------------
// "Yang baru": petunjuk singkat fitur baru, muncul SEKALI setelah update.
// Tampil sebagai kartu kecil melayang di bawah (bukan satu layar penuh);
// app di belakangnya tetap terlihat. Ketuk luar kartu / ✕ = tutup.
//
// Cara pakai di update berikutnya: ganti [kWhatsNewId] dan isi [_tips].
// 3.3.0: Pilih metode QRIS, Top up ZCoin di app, Tokusatsu, DM, cari teman
// nama/ID, Nobar Mode Bioskop, Nobar donghua, XP Harian/Mingguan, Clan baru,
// notif di atas.
// User yang id tersimpannya beda akan melihatnya sekali; install baru
// langsung ditandai sudah lihat (lewat OnboardingGate).
// -----------------------------------------------------------------------------

const String kWhatsNewId = '3.3.0';

/// Dipasang di dalam AuthGate (user sudah login), membungkus AppShell.
class WhatsNewHost extends ConsumerStatefulWidget {
  const WhatsNewHost({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<WhatsNewHost> createState() => _WhatsNewHostState();
}

class _WhatsNewHostState extends ConsumerState<WhatsNewHost> {
  @override
  void initState() {
    super.initState();
    final store = ref.read(localStoreProvider);
    if (store.whatsNewSeenId == kWhatsNewId) return;
    // Tandai dulu, jadi tetap sekali walau app ditutup di tengah petunjuk.
    unawaited(store.setWhatsNewSeenId(kWhatsNewId));
    Timer(const Duration(milliseconds: 1200), () {
      if (!mounted) return;
      _show(context);
    });
  }

  Future<void> _show(BuildContext context) async {
    final nav = Navigator.of(context);
    final open = await showGeneralDialog<WidgetBuilder>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Tutup',
      barrierColor: const Color(0x59000000),
      transitionDuration: const Duration(milliseconds: 320),
      pageBuilder: (_, __, ___) => const _WhatsNewTip(),
      transitionBuilder: (_, a, __, child) {
        final c = CurvedAnimation(parent: a, curve: Curves.easeOutCubic);
        return FadeTransition(
          opacity: c,
          child: SlideTransition(
            position: Tween(begin: const Offset(0, 0.12), end: Offset.zero).animate(c),
            child: child,
          ),
        );
      },
    );
    if (open != null && mounted) {
      await nav.push(MaterialPageRoute<void>(builder: open));
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

// -----------------------------------------------------------------------------
// Isi petunjuk
// -----------------------------------------------------------------------------

class _Tip {
  const _Tip({
    required this.icon,
    required this.color,
    required this.jp,
    required this.title,
    required this.desc,
    this.action,
    this.open,
  });

  final IconData icon;
  final Color color;
  final String jp;
  final String title;
  final String desc;

  /// Label tombol pintasan (null = tidak ada pintasan).
  final String? action;
  final WidgetBuilder? open;
}

final List<_Tip> _tips = [
  _Tip(
    icon: Icons.qr_code_2_rounded,
    color: const Color(0xFFFFC53D),
    jp: 'チャージ',
    title: 'Pilih metode QRIS sendiri',
    desc: 'Sebelum QR muncul, kamu bisa pilih QRIS KlikQRIS atau BuatQris, '
        'lengkap dengan cara bayarnya. Kalau satu lagi gangguan, tinggal pilih yang lain.',
    action: 'Lihat Premium',
    open: (_) => const PremiumScreen(),
  ),
  _Tip(
    icon: Icons.toll_rounded,
    color: const Color(0xFF7BE0C3),
    jp: 'コイン',
    title: 'Top up ZCoin di app',
    desc: 'Beli ZCoin sekarang langsung di app pakai QRIS otomatis, '
        'nggak perlu buka web lagi. Koin masuk sendiri begitu bayar.',
    action: 'Top up ZCoin',
    open: (_) => const CoinScreen(),
  ),
  const _Tip(
    icon: Icons.bolt_rounded,
    color: Color(0xFFFF5A3D),
    jp: '特撮',
    title: 'Tokusatsu',
    desc: 'Ultraman, Kamen Rider, Super Sentai, dan kawan-kawan sekarang ada di Zenime. '
        'Buka lewat Menu → Tokusatsu.',
  ),
  const _Tip(
    icon: Icons.chat_rounded,
    color: Color(0xFF7BE0C3),
    jp: 'メッセージ',
    title: 'DM ke teman',
    desc: 'Kirim pesan pribadi (DM) langsung ke teman kamu. '
        'Saling DM tiap hari juga bikin api streak kalian tetap menyala 🔥',
  ),
  const _Tip(
    icon: Icons.person_search_rounded,
    color: Color(0xFF8CC3FF),
    jp: '検索',
    title: 'Cari teman pakai nama atau ID',
    desc: 'Di chat teman ada kolom cari baru. Ketik nama atau nomor ID '
        '(misal 123 atau #123) buat nemuin teman lebih cepat.',
  ),
  const _Tip(
    icon: Icons.theaters_rounded,
    color: Color(0xFFFF8A5B),
    jp: '映画館',
    title: 'Nobar Mode Bioskop',
    desc: 'Di room Nobar, ketuk tab Bioskop: video tampil di layar bioskop, '
        'teman duduk di kursi, yang ngomong menyala hijau. Lempar 🍿 ❤️ 😂 ke layar!',
  ),
  const _Tip(
    icon: Icons.groups_rounded,
    color: Color(0xFFB98CFF),
    jp: '同時視聴',
    title: 'Nobar donghua & series',
    desc: 'Tombol Nobar sekarang ada di player donghua, dan Nobar series bisa pilih episode '
        '(lanjut otomatis ke episode berikutnya). Semua yang ikut nobar tetap dapat XP.',
  ),
  _Tip(
    icon: Icons.leaderboard_rounded,
    color: const Color(0xFF5AA9FF),
    jp: 'ランキング',
    title: 'XP Harian & Mingguan',
    desc: 'Leaderboard XP sekarang ada Harian, Mingguan, dan Bulanan. '
        'Harian reset tiap jam 00.00 WIB, Mingguan tiap Senin. Siapa paling rajin minggu ini?',
    action: 'Lihat leaderboard',
    open: (_) => const XpLeaderboardScreen(),
  ),
  _Tip(
    icon: Icons.shield_rounded,
    color: const Color(0xFFF2C14E),
    jp: 'クラン',
    title: 'Halaman Clan baru',
    desc: 'Tampilan Clan diperbarui: podium 3 clan teratas dan daftar Clan Lainnya. '
        'Filter Semua Clan / Clan Saya ada di tombol sebelah kolom cari.',
    action: 'Lihat Clan',
    open: (_) => const ClanBrowseScreen(),
  ),
  const _Tip(
    icon: Icons.notifications_active_rounded,
    color: Color(0xFFFF3D9A),
    jp: '通知',
    title: 'Notif hadiah di atas',
    desc: 'Notifikasi klaim & kirim Premium sekarang muncul di atas layar, '
        'jadi nggak nutupin kolom chat lagi.',
  ),
];

/// Kartu petunjuk melayang di bawah layar, berganti isi tanpa pindah layar.
/// Mengembalikan builder halaman tujuan kalau tombol pintasan diketuk.
class _WhatsNewTip extends StatefulWidget {
  const _WhatsNewTip();

  @override
  State<_WhatsNewTip> createState() => _WhatsNewTipState();
}

class _WhatsNewTipState extends State<_WhatsNewTip> {
  int _i = 0;

  void _go(int d) {
    final n = _i + d;
    if (n < 0 || n >= _tips.length) return;
    setState(() => _i = n);
  }

  @override
  Widget build(BuildContext context) {
    final tip = _tips[_i];
    final last = _i == _tips.length - 1;

    return SafeArea(
      child: Align(
        alignment: Alignment.bottomCenter,
        child: Padding(
          // Di atas bottom bar, tidak menutupi seluruh layar.
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 92),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Material(
              color: Colors.transparent,
              child: GestureDetector(
                // Geser kiri/kanan untuk ganti petunjuk.
                onHorizontalDragEnd: (d) {
                  final v = d.primaryVelocity ?? 0;
                  if (v < -150) _go(1);
                  if (v > 150) _go(-1);
                },
                child: Container(
                  padding: const EdgeInsets.fromLTRB(16, 12, 10, 14),
                  decoration: BoxDecoration(
                    color: const Color(0xF2141821),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: tip.color.withValues(alpha: 0.55)),
                    boxShadow: [
                      BoxShadow(color: tip.color.withValues(alpha: 0.18), blurRadius: 24),
                      const BoxShadow(color: Color(0x66000000), blurRadius: 18, offset: Offset(0, 8)),
                    ],
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const ZChip('BARU · v$kWhatsNewId', tone: ZTone.brand),
                          const SizedBox(width: 8),
                          Text(
                            '${_i + 1}/${_tips.length}',
                            style: const TextStyle(color: AppColors.textMuted, fontSize: 11.5),
                          ),
                          const Spacer(),
                          IconButton(
                            onPressed: () => Navigator.of(context).pop(),
                            visualDensity: VisualDensity.compact,
                            icon: const Icon(Icons.close_rounded, size: 20, color: AppColors.textSecondary),
                            tooltip: 'Tutup',
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 220),
                        transitionBuilder: (c, a) => FadeTransition(
                          opacity: a,
                          child: SlideTransition(
                            position: Tween(begin: const Offset(0.06, 0), end: Offset.zero).animate(a),
                            child: c,
                          ),
                        ),
                        layoutBuilder: (cur, prev) => Stack(
                          alignment: Alignment.topLeft,
                          children: [...prev, if (cur != null) cur],
                        ),
                        child: _TipBody(key: ValueKey(_i), tip: tip),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          for (var k = 0; k < _tips.length; k++)
                            AnimatedContainer(
                              duration: const Duration(milliseconds: 200),
                              margin: const EdgeInsets.only(right: 5),
                              width: k == _i ? 16 : 6,
                              height: 6,
                              decoration: BoxDecoration(
                                color: k == _i ? tip.color : const Color(0x33FFFFFF),
                                borderRadius: BorderRadius.circular(3),
                              ),
                            ),
                          const Spacer(),
                          if (tip.open != null)
                            TextButton(
                              onPressed: () => Navigator.of(context).pop(tip.open),
                              child: Text(tip.action ?? 'Buka',
                                  style: TextStyle(color: tip.color, fontWeight: FontWeight.w800)),
                            ),
                          const SizedBox(width: 4),
                          FilledButton(
                            onPressed: last ? () => Navigator.of(context).pop() : () => _go(1),
                            style: FilledButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                              padding: const EdgeInsets.symmetric(horizontal: 16),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                            child: Text(last ? 'Selesai' : 'Lanjut',
                                style: const TextStyle(fontWeight: FontWeight.w800)),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TipBody extends StatelessWidget {
  const _TipBody({super.key, required this.tip});

  final _Tip tip;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: tip.color.withValues(alpha: 0.16),
            borderRadius: BorderRadius.circular(13),
            border: Border.all(color: tip.color.withValues(alpha: 0.5)),
          ),
          child: Icon(tip.icon, color: tip.color, size: 24),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(right: 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tip.jp,
                  style: TextStyle(color: tip.color.withValues(alpha: 0.85), fontSize: 10.5, letterSpacing: 1),
                ),
                Text(
                  tip.title,
                  style: const TextStyle(color: AppColors.textWhite, fontSize: 16, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 4),
                Text(
                  tip.desc,
                  style: const TextStyle(color: AppColors.textSecondary, fontSize: 12.5, height: 1.35),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
