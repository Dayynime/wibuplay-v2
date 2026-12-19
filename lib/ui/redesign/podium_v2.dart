import 'dart:math' as math;
import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';

import '../../core/decor_tick.dart';
import '../../core/lite_mode.dart';
import '../../core/theme/app_colors.dart';
import '../components/game_badges.dart';
import '../components/user_name_text.dart';
import 'podium_kit.dart' show ZPodiumItem, zGroupInt;
import 'z_kit.dart';

// =============================================================================
// Papan peringkat versi 2 (Top Giver & Leaderboard XP): latar navy bercahaya
// emas, podium 3 kartu kaca (perak · emas · perunggu) dengan mahkota +
// karangan daun "1st/2nd/3rd", lalu kartu peringkat 4+ berwarna.
// Animasi: kartu naik berurutan, angka menghitung, mahkota mengambang,
// bintang berkelip, kilau berjalan di pil nilai juara 1, cincin avatar
// berdenyut. Semua berhenti saat "kurangi animasi" aktif.
// =============================================================================

class LbMedal {
  const LbMedal(this.hi, this.mid, this.deep, this.text);

  final Color hi;
  final Color mid;
  final Color deep;

  /// Warna teks (nama / angka) di kartu.
  final Color text;

  static const gold = LbMedal(Color(0xFFFFE08A), Color(0xFFF3BE4A), Color(0xFFB07A1C), Color(0xFFFFE7A8));
  static const silver = LbMedal(Color(0xFFF2F5FA), Color(0xFFBFC8D6), Color(0xFF6B7687), Color(0xFFF2F5FA));
  static const bronze = LbMedal(Color(0xFFFFC9A0), Color(0xFFE0915A), Color(0xFF8E4A26), Color(0xFFF7B88C));

  static LbMedal of(int rank) => switch (rank) { 1 => gold, 2 => silver, _ => bronze };
}

String _ordinal(int n) {
  final m = n % 100;
  if (m >= 11 && m <= 13) return 'th';
  return switch (n % 10) { 1 => 'st', 2 => 'nd', 3 => 'rd', _ => 'th' };
}

// ─────────────────────────────────────────────────────────────────────────────
// LATAR + KEPALA HALAMAN
// ─────────────────────────────────────────────────────────────────────────────

/// Latar navy gelap dengan cahaya emas lembut di atas tengah.
class LbBackground extends StatelessWidget {
  const LbBackground({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF151B2B), Color(0xFF0D111B), Color(0xFF0A0D15)],
          stops: [0, 0.45, 1],
        ),
      ),
      child: Stack(
        children: [
          const Positioned(
            top: -120,
            left: 0,
            right: 0,
            height: 460,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    radius: 0.75,
                    colors: [Color(0x33F3BE4A), Color(0x00F3BE4A)],
                  ),
                ),
              ),
            ),
          ),
          Positioned.fill(child: child),
        ],
      ),
    );
  }
}

/// Kepala: tombol kembali kotak, judul emas + subjudul, chip info di kanan.
class LbHeader extends StatelessWidget {
  const LbHeader({
    super.key,
    required this.title,
    required this.subtitle,
    this.chip,
    this.chipIcon = Icons.calendar_month_rounded,
  });

  final String title;
  final String subtitle;

  /// Teks chip kecil di kanan (mis. "Semua Waktu" / "Bulan Ini").
  final String? chip;
  final IconData chipIcon;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: SizedBox(
        height: 56,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: Material(
                color: const Color(0x1FFFFFFF),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: const BorderSide(color: Color(0x24FFFFFF)),
                ),
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => Navigator.of(context).maybePop(),
                  child: const SizedBox(
                    width: 44,
                    height: 44,
                    child: Icon(Icons.arrow_back_rounded, color: Colors.white, size: 22),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 56),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ShaderMask(
                    shaderCallback: (r) => const LinearGradient(
                      colors: [Color(0xFFFFE08A), Color(0xFFF3BE4A), Color(0xFFD9962C)],
                    ).createShader(r),
                    child: Text(
                      title,
                      maxLines: 1,
                      style: ZFont.display(size: 22, color: Colors.white, height: 1.15),
                    ),
                  ),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Color(0xFFAEB6C6),
                      fontSize: 11.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
            if (chip != null)
              Align(
                alignment: Alignment.centerRight,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                  decoration: BoxDecoration(
                    color: const Color(0x1FFFFFFF),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0x24FFFFFF)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(chipIcon, size: 13, color: Colors.white),
                      const SizedBox(width: 5),
                      Text(
                        chip!,
                        style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Judul pemisah "Peringkat Lainnya" dengan garis tipis di kiri-kanan.
class LbSectionTitle extends StatelessWidget {
  const LbSectionTitle({super.key, required this.title, this.subtitle});

  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    Widget line(bool left) => Expanded(
          child: Container(
            height: 1,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: left
                    ? [const Color(0x00FFFFFF), const Color(0x33FFFFFF)]
                    : [const Color(0x33FFFFFF), const Color(0x00FFFFFF)],
              ),
            ),
          ),
        );
    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 6, 0, 14),
      child: Row(
        children: [
          line(true),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Column(
              children: [
                Text(title, style: ZFont.display(size: 15, height: 1.2)),
                if (subtitle != null)
                  Text(subtitle!, style: const TextStyle(color: Color(0xFF9AA3B5), fontSize: 11.5)),
              ],
            ),
          ),
          line(false),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// PODIUM
// ─────────────────────────────────────────────────────────────────────────────

/// Podium 3 kartu kaca: 2 kiri, 1 tengah (lebih tinggi), 3 kanan.
class LbPodium extends StatefulWidget {
  const LbPodium({super.key, required this.items, required this.onTap});

  /// Maks 3 item, urut peringkat 1, 2, 3.
  final List<ZPodiumItem> items;
  final void Function(ZPodiumItem item) onTap;

  @override
  State<LbPodium> createState() => _LbPodiumState();
}

class _LbPodiumState extends State<LbPodium> with TickerProviderStateMixin {
  late final AnimationController _intro =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1700));
  late final AnimationController _loop = AnimationController(vsync: this, duration: const Duration(seconds: 3));
  late final Animation<double> _tick = DecorAnimation(_loop);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _intro.value = 1;
      _loop.stop();
    } else {
      if (_intro.isDismissed) _intro.forward();
      if (!_loop.isAnimating) _loop.liteRepeat();
    }
  }

  @override
  void dispose() {
    _intro.dispose();
    _loop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ZPodiumItem? at(int i) => i < widget.items.length ? widget.items[i] : null;

    Widget slot(int rank) {
      final e = at(rank - 1);
      if (e == null) return const Expanded(flex: 10, child: SizedBox.shrink());
      // Urutan naik: 3 → 2 → 1.
      final start = switch (rank) { 3 => 0.0, 2 => 0.12, _ => 0.26 };
      return Expanded(
        flex: rank == 1 ? 11 : 10,
        child: _LbPodiumCard(
          item: e,
          rank: rank,
          start: start,
          intro: _intro,
          loop: _tick,
          onTap: () => widget.onTap(e),
        ),
      );
    }

    return RepaintBoundary(
      child: Padding(
        padding: const EdgeInsets.only(top: 4, bottom: 20),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            slot(2),
            const SizedBox(width: 10),
            slot(1),
            const SizedBox(width: 10),
            slot(3),
          ],
        ),
      ),
    );
  }
}

class _LbPodiumCard extends StatelessWidget {
  const _LbPodiumCard({
    required this.item,
    required this.rank,
    required this.start,
    required this.intro,
    required this.loop,
    required this.onTap,
  });

  final ZPodiumItem item;
  final int rank;
  final double start;
  final Animation<double> intro;
  final Animation<double> loop;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final m = LbMedal.of(rank);
    final first = rank == 1;
    final wreath = first ? 112.0 : 92.0;
    final avatar = first ? 92.0 : 76.0;
    final overlap = wreath * 0.62;

    final card = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.topCenter,
        children: [
          // Kartu kaca bergradien warna medali.
          Container(
            margin: EdgeInsets.only(top: overlap),
            padding: EdgeInsets.fromLTRB(8, wreath - overlap + 10, 8, first ? 16 : 14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  m.mid.withValues(alpha: first ? 0.34 : 0.22),
                  m.deep.withValues(alpha: first ? 0.30 : 0.20),
                  const Color(0xFF10151F).withValues(alpha: 0.9),
                ],
                stops: const [0, 0.55, 1],
              ),
              border: Border.all(color: m.mid.withValues(alpha: first ? 0.75 : 0.45), width: first ? 1.4 : 1),
              boxShadow: [
                if (first)
                  BoxShadow(color: m.mid.withValues(alpha: 0.28), blurRadius: 28, spreadRadius: -6),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _GlowAvatar(item: item, size: avatar, medal: m, loop: loop, first: first),
                SizedBox(height: item.isMe ? 16 : 10),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: UserNameText(
                        uid: item.uid,
                        name: item.username,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: rank == 3 ? m.text : Colors.white,
                          fontSize: first ? 15 : 13.5,
                          fontWeight: FontWeight.w700,
                        ),
                        decoScale: .8,
                      ),
                    ),
                    if (item.isMe)
                      Text(
                        ' (Kamu)',
                        style: TextStyle(color: Colors.white, fontSize: first ? 15 : 13.5, fontWeight: FontWeight.w700),
                      ),
                    if (first) ...[
                      const SizedBox(width: 4),
                      const SizedBox(width: 16, height: 14, child: CustomPaint(painter: _CrownPainter(LbMedal.gold))),
                    ],
                    if (item.nameTrailing != null)
                      Padding(padding: const EdgeInsets.only(left: 3), child: item.nameTrailing),
                  ],
                ),
                if (item.extra != null) ...[
                  const SizedBox(height: 6),
                  FittedBox(fit: BoxFit.scaleDown, child: item.extra),
                ],
                const SizedBox(height: 10),
                _ValuePill(item: item, medal: m, first: first, intro: intro, start: start, loop: loop),
              ],
            ),
          ),
          // Mahkota + karangan daun + "1st" di atas kartu.
          SizedBox(
            width: wreath,
            height: wreath,
            child: _Wreath(rank: rank, medal: m, size: wreath, loop: loop),
          ),
        ],
      ),
    );

    // Masuk: naik + memudar berurutan.
    return AnimatedBuilder(
      animation: intro,
      child: card,
      builder: (context, child) {
        final v = Interval(start, start + 0.5, curve: Curves.easeOutBack).transform(intro.value);
        final o = Interval(start, start + 0.35, curve: Curves.easeOut).transform(intro.value);
        return Opacity(
          opacity: o,
          child: Transform.translate(offset: Offset(0, 48 * (1 - v)), child: child),
        );
      },
    );
  }
}

/// Mahkota mengambang + karangan daun + angka peringkat bergradien.
/// Juara 1 punya bintang kecil yang berkelip.
class _Wreath extends StatelessWidget {
  const _Wreath({required this.rank, required this.medal, required this.size, required this.loop});

  final int rank;
  final LbMedal medal;
  final double size;
  final Animation<double> loop;

  @override
  Widget build(BuildContext context) {
    final first = rank == 1;
    return Stack(
      clipBehavior: Clip.none,
      alignment: Alignment.center,
      children: [
        // Karangan daun (digambar sekali).
        Positioned.fill(
          top: size * 0.18,
          child: RepaintBoundary(child: CustomPaint(painter: _LaurelPainter(medal))),
        ),
        // Angka + akhiran.
        Positioned(
          top: size * 0.36,
          child: ShaderMask(
            shaderCallback: (r) => LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [medal.hi, medal.mid, medal.deep],
            ).createShader(r),
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: '$rank',
                    style: ZFont.display(size: size * 0.40, color: Colors.white, height: 1),
                  ),
                  TextSpan(
                    text: _ordinal(rank),
                    style: ZFont.display(size: size * 0.20, color: Colors.white, height: 1),
                  ),
                ],
              ),
            ),
          ),
        ),
        // Mahkota mengambang.
        Positioned(
          top: -size * 0.02,
          child: AnimatedBuilder(
            animation: loop,
            builder: (context, child) {
              final dy = math.sin(loop.value * 2 * math.pi) * (first ? 3.0 : 2.0);
              return Transform.translate(offset: Offset(0, dy), child: child);
            },
            child: SizedBox(
              width: size * (first ? 0.44 : 0.38),
              height: size * (first ? 0.30 : 0.26),
              child: CustomPaint(painter: _CrownPainter(medal)),
            ),
          ),
        ),
        // Bintang berkelip (juara 1).
        if (first)
          Positioned.fill(
            child: IgnorePointer(
              child: AnimatedBuilder(
                animation: loop,
                builder: (context, _) => CustomPaint(painter: _SparklePainter(loop.value, medal.hi)),
              ),
            ),
          ),
      ],
    );
  }
}

/// Avatar dengan cincin logam bergradien + denyut cahaya; tag "Kamu".
class _GlowAvatar extends StatelessWidget {
  const _GlowAvatar({
    required this.item,
    required this.size,
    required this.medal,
    required this.loop,
    required this.first,
  });

  final ZPodiumItem item;
  final double size;
  final LbMedal medal;
  final Animation<double> loop;
  final bool first;

  @override
  Widget build(BuildContext context) {
    final ring = first ? 4.0 : 3.0;
    return Stack(
      clipBehavior: Clip.none,
      alignment: Alignment.center,
      children: [
        // Denyut cahaya di belakang cincin.
        AnimatedBuilder(
          animation: loop,
          builder: (context, _) {
            final p = 0.5 + 0.5 * math.sin(loop.value * 2 * math.pi);
            return Container(
              width: size + ring * 2 + 10,
              height: size + ring * 2 + 10,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: medal.mid.withValues(alpha: (first ? 0.25 : 0.14) + 0.18 * p),
                    blurRadius: 18 + 8 * p,
                  ),
                ],
              ),
            );
          },
        ),
        Container(
          padding: EdgeInsets.all(ring),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: SweepGradient(colors: [medal.hi, medal.mid, medal.deep, medal.mid, medal.hi]),
          ),
          child: Container(
            padding: const EdgeInsets.all(2),
            decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0xFF0D111B)),
            child: RepaintBoundary(
              child: UserAvatar(
                username: item.username,
                url: item.avatarUrl,
                size: size - 4,
                frameUid: item.uid,
              ),
            ),
          ),
        ),
        if (item.isMe)
          Positioned(
            bottom: -10,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                gradient: LinearGradient(colors: [medal.hi, medal.mid]),
              ),
              child: const Text(
                'Kamu',
                style: TextStyle(color: Color(0xFF2A1C05), fontSize: 11, fontWeight: FontWeight.w800),
              ),
            ),
          ),
      ],
    );
  }
}

/// Pil nilai (hitung naik saat masuk). Juara 1: emas dengan kilau berjalan.
class _ValuePill extends StatelessWidget {
  const _ValuePill({
    required this.item,
    required this.medal,
    required this.first,
    required this.intro,
    required this.start,
    required this.loop,
  });

  final ZPodiumItem item;
  final LbMedal medal;
  final bool first;
  final Animation<double> intro;
  final double start;
  final Animation<double> loop;

  @override
  Widget build(BuildContext context) {
    final fg = first ? const Color(0xFF3A2606) : Colors.white;
    final text = AnimatedBuilder(
      animation: intro,
      builder: (context, _) {
        final c = Interval(start + 0.2, 1, curve: Curves.easeOutCubic).transform(intro.value);
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(item.icon, size: first ? 18 : 15, color: first ? fg : medal.mid),
            const SizedBox(width: 6),
            Text(
              item.valueText((item.value * c).round()),
              maxLines: 1,
              style: ZFont.display(size: first ? 16 : 14, color: fg, height: 1.1).copyWith(
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        );
      },
    );

    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: 10, vertical: first ? 9 : 7),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          gradient: first
              ? LinearGradient(colors: [medal.hi, medal.mid, medal.deep.withValues(alpha: 0.95)])
              : null,
          color: first ? null : const Color(0x33000000),
          border: Border.all(color: medal.mid.withValues(alpha: first ? 0.9 : 0.4)),
        ),
        child: Stack(
          children: [
            FittedBox(fit: BoxFit.scaleDown, child: text),
            if (first)
              Positioned.fill(
                child: IgnorePointer(
                  child: AnimatedBuilder(
                    animation: loop,
                    builder: (context, _) {
                      final v = loop.value;
                      return DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment(-3 + 6 * v, -1),
                            end: Alignment(-2 + 6 * v, 1),
                            colors: const [Color(0x00FFFFFF), Color(0x66FFFFFF), Color(0x00FFFFFF)],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// KARTU PERINGKAT 4+
// ─────────────────────────────────────────────────────────────────────────────

/// Warna aksen kartu per peringkat (4 oranye, 5 tosca, 6 ungu, 7 biru,
/// selebihnya netral).
Color? _rankTint(int rank) => switch (rank) {
      4 => const Color(0xFFF0A045),
      5 => const Color(0xFF3FC6E0),
      6 => const Color(0xFFB07CFF),
      7 => const Color(0xFF6E8BFF),
      _ => null,
    };

class LbRankCard extends StatelessWidget {
  const LbRankCard({
    super.key,
    required this.rank,
    required this.uid,
    required this.username,
    required this.valueText,
    required this.valueIcon,
    required this.onTap,
    this.avatarUrl,
    this.isMe = false,
    this.nameTrailing,
    this.badges = const [],
    this.trailing,
  });

  final int rank;
  final String uid;
  final String username;
  final String? avatarUrl;
  final bool isMe;
  final Widget? nameTrailing;
  final List<Widget> badges;
  final String valueText;
  final IconData valueIcon;

  /// Pengganti nilai di kanan (mis. lambang rank XP). Nilai pindah ke bawah nama.
  final Widget? trailing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tint = isMe ? LbMedal.gold.mid : _rankTint(rank);
    final accent = tint ?? const Color(0xFF9AA3B5);
    final rankLabel = rank.toString().padLeft(2, '0');

    final value = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(valueIcon, size: 18, color: accent),
        const SizedBox(width: 6),
        Text(
          valueText,
          maxLines: 1,
          style: ZFont.display(size: 15, color: Colors.white, height: 1.1).copyWith(
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Ink(
            padding: const EdgeInsets.fromLTRB(12, 12, 14, 12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              gradient: LinearGradient(
                colors: [
                  (tint ?? const Color(0xFF1A2030)).withValues(alpha: tint == null ? 1 : 0.16),
                  const Color(0xFF141A26),
                ],
              ),
              border: Border.all(
                color: tint == null ? const Color(0x1FFFFFFF) : tint.withValues(alpha: 0.45),
              ),
            ),
            child: Row(
              children: [
                // Nomor peringkat dalam kotak berbingkai.
                Container(
                  width: 38,
                  height: 38,
                  alignment: Alignment.center,
                  decoration: tint == null
                      ? null
                      : BoxDecoration(
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: tint, width: 1.5),
                          color: tint.withValues(alpha: 0.12),
                        ),
                  child: Text(
                    rankLabel,
                    style: ZFont.display(size: 15, color: tint ?? const Color(0xFF9AA3B5), height: 1),
                  ),
                ),
                const SizedBox(width: 10),
                RepaintBoundary(
                  child: UserAvatar(username: username, url: avatarUrl, size: 48, frameUid: uid),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: UserNameText(
                              uid: uid,
                              name: username,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                              ),
                              decoScale: .85,
                            ),
                          ),
                          if (isMe)
                            const Text(
                              ' (Kamu)',
                              style: TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w700),
                            ),
                          if (nameTrailing != null)
                            Padding(padding: const EdgeInsets.only(left: 4), child: nameTrailing),
                        ],
                      ),
                      if (badges.isNotEmpty) ...[
                        const SizedBox(height: 5),
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          physics: const NeverScrollableScrollPhysics(),
                          child: Row(
                            children: [
                              for (var i = 0; i < badges.length; i++) ...[
                                if (i > 0) const SizedBox(width: 5),
                                badges[i],
                              ],
                            ],
                          ),
                        ),
                      ],
                      if (trailing != null) ...[
                        const SizedBox(height: 5),
                        FittedBox(fit: BoxFit.scaleDown, child: value),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                trailing ?? FittedBox(fit: BoxFit.scaleDown, child: value),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Format angka bertitik (dipakai ulang oleh layar).
String lbGroup(int n) => zGroupInt(n);

// ─────────────────────────────────────────────────────────────────────────────
// PELUKIS
// ─────────────────────────────────────────────────────────────────────────────

class _CrownPainter extends CustomPainter {
  const _CrownPainter(this.medal);

  final LbMedal medal;

  @override
  void paint(Canvas canvas, Size s) {
    final w = s.width, h = s.height;
    final path = Path()
      ..moveTo(w * 0.06, h * 0.30)
      ..lineTo(w * 0.28, h * 0.58)
      ..lineTo(w * 0.50, h * 0.12)
      ..lineTo(w * 0.72, h * 0.58)
      ..lineTo(w * 0.94, h * 0.30)
      ..lineTo(w * 0.84, h * 0.86)
      ..lineTo(w * 0.16, h * 0.86)
      ..close();
    final rect = Offset.zero & s;
    canvas.drawPath(
      path,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [medal.hi, medal.mid, medal.deep],
        ).createShader(rect),
    );
    // Pita bawah + permata kecil di ujung.
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTRB(w * 0.16, h * 0.80, w * 0.84, h), Radius.circular(h * 0.06)),
      Paint()..color = medal.deep,
    );
    final gem = Paint()..color = medal.hi;
    for (final p in [Offset(w * 0.06, h * 0.26), Offset(w * 0.5, h * 0.08), Offset(w * 0.94, h * 0.26)]) {
      canvas.drawCircle(p, h * 0.08, gem);
    }
  }

  @override
  bool shouldRepaint(_CrownPainter o) => o.medal != medal;
}

class _LaurelPainter extends CustomPainter {
  const _LaurelPainter(this.medal);

  final LbMedal medal;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final c = Offset(w / 2, size.height * 0.46);
    final r = w * 0.40;
    final leaf = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [medal.hi, medal.mid, medal.deep],
      ).createShader(Offset.zero & size);
    final stem = Paint()
      ..color = medal.mid
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1.2, w * 0.022)
      ..strokeCap = StrokeCap.round;

    const start = 0.62 * math.pi;
    const end = 1.30 * math.pi;
    canvas.drawArc(Rect.fromCircle(center: c, radius: r), start, end - start, false, stem);
    canvas.drawArc(Rect.fromCircle(center: c, radius: r), math.pi - end, end - start, false, stem);

    const n = 6;
    final lw = w * 0.17, lh = w * 0.07;
    for (var side = 0; side < 2; side++) {
      for (var i = 0; i < n; i++) {
        final t = i / (n - 1);
        var a = start + (end - start) * t;
        if (side == 1) a = math.pi - a;
        final p = c + Offset(math.cos(a), math.sin(a)) * r;
        final scale = 1.0 - 0.32 * t;
        final tangent = side == 0 ? a + math.pi / 2 : a - math.pi / 2;
        for (final dir in const [0.62, -0.62]) {
          canvas.save();
          canvas.translate(p.dx, p.dy);
          canvas.rotate(tangent + dir);
          canvas.drawOval(
            Rect.fromCenter(center: Offset(lw * 0.5 * scale, 0), width: lw * scale, height: lh * scale),
            leaf,
          );
          canvas.restore();
        }
      }
    }
    // Pita silang kecil di bawah.
    final ribbon = Paint()
      ..color = medal.mid
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1.2, w * 0.025)
      ..strokeCap = StrokeCap.round;
    final b = c + Offset(0, r * 0.98);
    canvas.drawLine(b + Offset(-w * 0.07, -w * 0.03), b + Offset(w * 0.07, w * 0.04), ribbon);
    canvas.drawLine(b + Offset(w * 0.07, -w * 0.03), b + Offset(-w * 0.07, w * 0.04), ribbon);
  }

  @override
  bool shouldRepaint(_LaurelPainter o) => o.medal != medal;
}

/// Bintang 4 sudut kecil yang berkelip bergantian di sekitar karangan juara 1.
class _SparklePainter extends CustomPainter {
  _SparklePainter(this.t, this.color);

  final double t;
  final Color color;

  static const _spots = [
    (0.06, 0.40, 0.0, 6.0),
    (0.94, 0.22, 0.33, 7.0),
    (0.86, 0.70, 0.6, 5.0),
    (0.12, 0.78, 0.8, 4.5),
    (0.72, 0.02, 0.15, 4.0),
    (0.24, 0.06, 0.5, 4.0),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    for (final (x, y, phase, r) in _spots) {
      final a = (math.sin((t + phase) * 2 * math.pi) + 1) / 2;
      if (a < 0.08) continue;
      final p = Offset(size.width * x, size.height * y);
      final paint = Paint()..color = color.withValues(alpha: a);
      final s = r * (0.6 + 0.4 * a);
      final path = Path()
        ..moveTo(p.dx, p.dy - s)
        ..quadraticBezierTo(p.dx, p.dy, p.dx + s, p.dy)
        ..quadraticBezierTo(p.dx, p.dy, p.dx, p.dy + s)
        ..quadraticBezierTo(p.dx, p.dy, p.dx - s, p.dy)
        ..quadraticBezierTo(p.dx, p.dy, p.dx, p.dy - s)
        ..close();
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(_SparklePainter o) => o.t != t;
}
