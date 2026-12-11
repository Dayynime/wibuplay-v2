import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../providers.dart';
import '../../redesign/z_kit.dart';
import '../bubble_skin/bubble_skin_shop_screen.dart';

// -----------------------------------------------------------------------------
// "Yang baru": petunjuk singkat fitur baru, muncul SEKALI setelah update.
// Tampil sebagai kartu kecil melayang di bawah (bukan satu layar penuh);
// app di belakangnya tetap terlihat. Ketuk luar kartu / ✕ = tutup.
//
// Cara pakai di update berikutnya: ganti [kWhatsNewId] dan isi [_tips].
// 3.2.8: Api Streak, Story 24 jam, Respek, Toko Bubble Chat.
// User yang id tersimpannya beda akan melihatnya sekali; install baru
// langsung ditandai sudah lihat (lewat OnboardingGate).
// -----------------------------------------------------------------------------

const String kWhatsNewId = '3.2.8';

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
  const _Tip(
    icon: Icons.local_fire_department_rounded,
    color: Color(0xFFFF8A2A),
    jp: 'ストリーク',
    title: 'Api Streak',
    desc: 'Saling kirim DM tiap hari bareng teman biar apinya nyala & naik level: '
        'oranye, pink, ungu, sampai biru. Pamerin ke story atau WA / IG / TikTok!',
  ),
  const _Tip(
    icon: Icons.amp_stories_rounded,
    color: Color(0xFFFF3D9A),
    jp: 'ストーリー',
    title: 'Story 24 jam',
    desc: 'Posting foto, kartu anime, atau rating di atas Chat Global. '
        'Lihat siapa yang melihat, kasih reaksi, dan balas lewat DM.',
  ),
  const _Tip(
    icon: Icons.workspace_premium_rounded,
    color: Color(0xFFFFC53D),
    jp: 'リスペクト',
    title: 'Respek',
    desc: 'Kasih respek ke user lain dari profilnya: Ramah, Lucu, Penolong, dan lainnya. '
        'Kumpulkan sampai dapat lencana Perunggu hingga Berlian.',
  ),
  _Tip(
    icon: Icons.chat_bubble_rounded,
    color: const Color(0xFF8CC3FF),
    jp: 'バブル',
    title: 'Toko Bubble Chat',
    desc: 'Ganti tampilan bubble chat kamu di Chat Global & Clan. '
        'Ada yang imut, keren, sampai mewah.',
    action: 'Lihat toko',
    open: (_) => const BubbleSkinShopScreen(),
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
