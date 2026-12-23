import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../data/models/clan_models.dart';
import '../../../providers.dart';
import '../../app_routes.dart';
import '../../components/clan_tag_badge.dart';
import '../../components/net_image.dart';
import '../../glass/glass.dart';
import '../../redesign/podium_kit.dart' show zGroupInt;
import '../../redesign/z_kit.dart';
import '../auth/login_screen.dart';
import 'clan_screen.dart';
import 'create_clan_screen.dart';

enum ClanBrowseMode { all, leaderboard, mine }

// Warna halaman.
const Color _bgTop = Color(0xFF13202A);
const Color _bgBottom = Color(0xFF0B1016);
const Color _teal = Color(0xFF3FB6C9);
const Color _gold = Color(0xFFF2C14E);
const Color _goldDeep = Color(0xFFB8862A);
const Color _silver = Color(0xFFB9C6D6);
const Color _silverDeep = Color(0xFF5E6E82);
const Color _bronze = Color(0xFFE08A5A);
const Color _bronzeDeep = Color(0xFF9A4A2C);
const Color _card = Color(0xFF161F29);
const Color _cardBorder = Color(0xFF2A3644);
const Color _score = Color(0xFFFF7A45);
const Color _red = Color(0xFFE8344A);

/// Daftar clan: podium 3 teratas + "Clan Lainnya", pencarian, dan filter
/// Leaderboard / Semua Clan / Clan Saya.
class ClanBrowseScreen extends ConsumerStatefulWidget {
  const ClanBrowseScreen({super.key, this.initialMode = ClanBrowseMode.leaderboard});

  final ClanBrowseMode initialMode;

  @override
  ConsumerState<ClanBrowseScreen> createState() => _ClanBrowseScreenState();
}

class _ClanBrowseScreenState extends ConsumerState<ClanBrowseScreen> {
  late ClanBrowseMode _mode = widget.initialMode;
  String _query = '';

  Future<void> _openCreateClan() async {
    var user = ref.read(authUserProvider).valueOrNull;
    if (user == null) {
      final ok = await Navigator.of(context).push<bool>(fadeRoute(const LoginScreen()));
      if (ok != true || !mounted) return;
      user = ref.read(authUserProvider).valueOrNull;
      if (user == null) return;
    }
    // Sudah punya clan -> tidak bisa bikin lagi (server juga menolak).
    final myClanId = ref.read(myClanMembershipProvider).valueOrNull?.clanId;
    if (myClanId != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Kamu sudah punya clan. Keluar dulu untuk bikin clan baru.')),
      );
      return;
    }
    final clanId = await Navigator.of(context).push<String>(
      fadeRoute(CreateClanScreen(firebaseUid: user.uid)),
    );
    if (clanId == null || !mounted) return;
    ref.invalidate(allClansProvider);
    ref.invalidate(myClanMembershipProvider);
    await Navigator.of(context).push<void>(fadeRoute(ClanScreen(clanId: clanId)));
  }

  void _open(Clan c) => Navigator.of(context).push<void>(fadeRoute(ClanScreen(clanId: c.id)));

  Future<void> _pickMode() async {
    const opts = [
      (ClanBrowseMode.leaderboard, 'Leaderboard', Icons.emoji_events_rounded),
      (ClanBrowseMode.all, 'Semua Clan', Icons.groups_rounded),
      (ClanBrowseMode.mine, 'Clan Saya', Icons.shield_rounded),
    ];
    final pick = await showGlassSheet<ClanBrowseMode>(
      context: context,
      backgroundColor: AppColors.surfaceDark,
      builder: (c) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 14, 8, 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Tampilkan', style: ZFont.display(size: 16)),
              const SizedBox(height: 8),
              for (final o in opts)
                ListTile(
                  leading: Icon(o.$3, color: o.$1 == _mode ? _gold : AppColors.textSecondary),
                  title: Text(o.$2,
                      style: TextStyle(
                        color: o.$1 == _mode ? Colors.white : AppColors.textSecondary,
                        fontWeight: o.$1 == _mode ? FontWeight.w700 : FontWeight.w500,
                      )),
                  trailing: o.$1 == _mode ? const Icon(Icons.check_rounded, color: _gold) : null,
                  onTap: () => Navigator.pop(c, o.$1),
                ),
            ],
          ),
        ),
      ),
    );
    if (pick != null && mounted) setState(() => _mode = pick);
  }

  @override
  Widget build(BuildContext context) {
    final clans = ref.watch(allClansProvider);
    final myClanId = ref.watch(myClanMembershipProvider).valueOrNull?.clanId;
    final q = _query.trim().toLowerCase();

    final slivers = <Widget>[];
    clans.when<void>(
      loading: () => slivers.add(const SliverToBoxAdapter(
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: 60),
          child: Center(child: CircularProgressIndicator(color: _gold, strokeWidth: 3)),
        ),
      )),
      error: (e, _) => slivers.add(SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 40),
          child: _RetryView(message: 'Gagal ambil daftar clan', onRetry: () => ref.invalidate(allClansProvider)),
        ),
      )),
      data: (all) {
        final list = all.where((c) {
          if (_mode == ClanBrowseMode.mine && c.id != myClanId) return false;
          // Clan khusus (mis. admin) tidak ikut diperingkat.
          if (_mode == ClanBrowseMode.leaderboard && c.leaderboardHidden) return false;
          return q.isEmpty || c.name.toLowerCase().contains(q) || c.tag.toLowerCase().contains(q);
        }).toList();

        if (list.isEmpty) {
          slivers.add(SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 48),
              child: Center(
                child: Text(
                  _mode == ClanBrowseMode.mine && myClanId == null
                      ? 'Kamu belum gabung clan mana pun.'
                      : 'Clan tidak ditemukan.',
                  style: const TextStyle(color: AppColors.textMuted, fontSize: 13),
                ),
              ),
            ),
          ));
          return;
        }

        final podium = _mode == ClanBrowseMode.leaderboard && q.isEmpty;
        final top = podium ? list.take(3).toList() : const <Clan>[];
        final rest = podium ? list.skip(3).toList() : list;

        if (podium) {
          slivers.add(const SliverToBoxAdapter(child: _OrnamentTitle('Peringkat Teratas')));
          slivers.add(SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
              child: _ClanPodium(clans: top, myClanId: myClanId, onTap: _open),
            ),
          ));
        }
        if (rest.isNotEmpty) {
          final title = podium
              ? 'Clan Lainnya'
              : q.isNotEmpty
                  ? 'Hasil Pencarian'
                  : _mode == ClanBrowseMode.mine
                      ? 'Clan Saya'
                      : 'Semua Clan';
          slivers.add(SliverToBoxAdapter(child: _PlainTitle(title)));
          slivers.add(SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 110),
            sliver: SliverList.separated(
              itemCount: rest.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (_, i) => _ClanRow(clan: rest[i], isMine: rest[i].id == myClanId, onTap: () => _open(rest[i])),
            ),
          ));
        } else {
          slivers.add(const SliverToBoxAdapter(child: SizedBox(height: 110)));
        }
      },
    );

    return GlassScaffold(
      backgroundColor: _bgBottom,
      floatingActionButton: SizedBox(
        width: 64,
        height: 64,
        child: FloatingActionButton(
          onPressed: _openCreateClan,
          backgroundColor: _red,
          foregroundColor: Colors.white,
          elevation: 6,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          tooltip: 'Buat Clan',
          child: const Icon(Icons.add_rounded, size: 32),
        ),
      ),
      body: Stack(
        children: [
          const Positioned.fill(child: _Backdrop()),
          SafeArea(
            bottom: false,
            child: Column(
              children: [
                SizedBox(
                  height: 56,
                  child: Row(
                    children: [
                      IconButton(
                        onPressed: () => Navigator.of(context).maybePop(),
                        icon: const Icon(Icons.arrow_back_rounded, color: Colors.white, size: 26),
                        tooltip: 'Kembali',
                      ),
                      Expanded(child: Center(child: Text('Clan', style: ZFont.display(size: 22)))),
                      const SizedBox(width: 48),
                    ],
                  ),
                ),
                const _HeaderLine(),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          onChanged: (v) => setState(() => _query = v),
                          style: const TextStyle(color: Colors.white, fontSize: 15),
                          cursorColor: _gold,
                          decoration: InputDecoration(
                            hintText: 'Cari clan (nama atau tag)',
                            hintStyle: const TextStyle(color: AppColors.textMuted, fontSize: 15),
                            prefixIcon: const Icon(Icons.search_rounded, color: AppColors.textSecondary),
                            filled: true,
                            fillColor: const Color(0xFF17212B),
                            contentPadding: const EdgeInsets.symmetric(vertical: 15),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(16),
                              borderSide: const BorderSide(color: _cardBorder),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(16),
                              borderSide: const BorderSide(color: _teal),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      _FilterButton(active: _mode != ClanBrowseMode.leaderboard, onTap: _pickMode),
                    ],
                  ),
                ),
                Container(height: 1, color: const Color(0x14FFFFFF)),
                Expanded(
                  child: RefreshIndicator(
                    color: _gold,
                    onRefresh: () async => ref.refresh(allClansProvider.future),
                    child: CustomScrollView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      slivers: slivers,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ================================================================== latar & judul

class _Backdrop extends StatelessWidget {
  const _Backdrop();

  @override
  Widget build(BuildContext context) => const Stack(
        fit: StackFit.expand,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [_bgTop, Color(0xFF0F1820), _bgBottom],
                stops: [0, .35, 1],
              ),
            ),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: Alignment(-1.1, -.2),
                radius: .9,
                colors: [Color(0x332A1218), Color(0x002A1218)],
              ),
            ),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: Alignment(1.1, 1),
                radius: .9,
                colors: [Color(0x2E3A1418), Color(0x003A1418)],
              ),
            ),
          ),
        ],
      );
}

/// Garis bawah judul: teal di kiri-kanan, batang emas di tengah.
class _HeaderLine extends StatelessWidget {
  const _HeaderLine();

  @override
  Widget build(BuildContext context) {
    Widget side(bool left) => Expanded(
          child: Container(
            height: 2,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: left
                    ? [_teal.withValues(alpha: 0), _teal.withValues(alpha: .7)]
                    : [_teal.withValues(alpha: .7), _teal.withValues(alpha: 0)],
              ),
            ),
          ),
        );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Row(
        children: [
          side(true),
          const SizedBox(width: 10),
          Container(
            width: 92,
            height: 4,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(2),
              gradient: const LinearGradient(colors: [_goldDeep, _gold, _goldDeep]),
              boxShadow: [BoxShadow(color: _gold.withValues(alpha: .55), blurRadius: 10)],
            ),
          ),
          const SizedBox(width: 10),
          side(false),
        ],
      ),
    );
  }
}

/// "◇ Peringkat Teratas ◇" dengan hiasan panah teal (kiri) dan emas (kanan).
class _OrnamentTitle extends StatelessWidget {
  const _OrnamentTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    Widget diamond() => Transform.rotate(
          angle: math.pi / 4,
          child: Container(
            width: 9,
            height: 9,
            decoration: BoxDecoration(border: Border.all(color: _gold, width: 1.6)),
          ),
        );
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 22, 12, 6),
      child: Row(
        children: [
          const Expanded(child: SizedBox(height: 22, child: CustomPaint(painter: _ArrowLinePainter(_teal, true)))),
          const SizedBox(width: 8),
          diamond(),
          const SizedBox(width: 10),
          Text(text, style: ZFont.display(size: 16, weight: FontWeight.w700, color: _gold)),
          const SizedBox(width: 10),
          diamond(),
          const SizedBox(width: 8),
          const Expanded(child: SizedBox(height: 22, child: CustomPaint(painter: _ArrowLinePainter(_gold, false)))),
        ],
      ),
    );
  }
}

class _ArrowLinePainter extends CustomPainter {
  const _ArrowLinePainter(this.color, this.left);

  final Color color;

  /// true = sisi kiri (ujung hiasan di kanan, dekat judul).
  final bool left;

  @override
  void paint(Canvas canvas, Size s) {
    if (!left) {
      canvas.translate(s.width, 0);
      canvas.scale(-1, 1);
    }
    final cy = s.height / 2;
    final w = s.width;
    canvas.drawLine(
      Offset(0, cy),
      Offset(w - 44, cy),
      Paint()
        ..strokeWidth = 1.2
        ..shader = LinearGradient(colors: [color.withValues(alpha: 0), color.withValues(alpha: .75)])
            .createShader(Rect.fromLTWH(0, 0, w - 44, s.height)),
    );
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.3
      ..strokeJoin = StrokeJoin.round;
    // Panah memanjang (dua garis menyempit) + silang di ujung.
    final arrow = Path()
      ..moveTo(w - 70, cy)
      ..lineTo(w - 60, cy - 5)
      ..lineTo(w - 26, cy - 5)
      ..lineTo(w - 18, cy)
      ..lineTo(w - 26, cy + 5)
      ..lineTo(w - 60, cy + 5)
      ..close();
    canvas.drawPath(arrow, p);
    canvas.drawLine(Offset(w - 56, cy), Offset(w - 24, cy), p..strokeWidth = .9);
    p.strokeWidth = 1.6;
    canvas.drawLine(Offset(w - 16, cy - 8), Offset(w - 2, cy + 8), p);
    canvas.drawLine(Offset(w - 16, cy + 8), Offset(w - 2, cy - 8), p);
    final dot = Paint()..color = color.withValues(alpha: .8);
    canvas.drawCircle(Offset(w - 30, cy - 10), 1.2, dot);
    canvas.drawCircle(Offset(w - 12, cy + 11), 1.2, dot);
    canvas.drawCircle(Offset(w - 64, cy + 9), 1, dot);
  }

  @override
  bool shouldRepaint(_ArrowLinePainter o) => o.color != color || o.left != left;
}

class _PlainTitle extends StatelessWidget {
  const _PlainTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    Widget line() => Expanded(child: Container(height: 1, color: const Color(0x26FFFFFF)));
    return Padding(
      padding: const EdgeInsets.fromLTRB(28, 18, 28, 14),
      child: Row(
        children: [
          line(),
          const SizedBox(width: 14),
          Text(text, style: const TextStyle(color: AppColors.textSecondary, fontSize: 15, fontWeight: FontWeight.w600)),
          const SizedBox(width: 14),
          line(),
        ],
      ),
    );
  }
}

class _FilterButton extends StatelessWidget {
  const _FilterButton({required this.active, required this.onTap});

  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: 'Filter clan',
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            width: 54,
            height: 54,
            decoration: BoxDecoration(
              color: const Color(0xFF17212B),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: active ? _gold : _cardBorder),
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                Icon(Icons.tune_rounded, color: active ? _gold : AppColors.textSecondary, size: 26),
                if (active)
                  Positioned(
                    top: 10,
                    right: 10,
                    child: Container(
                      width: 8,
                      height: 8,
                      decoration: const BoxDecoration(color: _red, shape: BoxShape.circle),
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
}

// ================================================================== podium

class _Medal {
  const _Medal(this.light, this.deep, this.cardTop, this.cardBottom, this.icon, this.valueColor);

  final Color light;
  final Color deep;
  final Color cardTop;
  final Color cardBottom;
  final IconData icon;
  final Color valueColor;
}

const _gMedal = _Medal(_gold, _goldDeep, Color(0xFF3A2E14), Color(0xFF1C1810), Icons.emoji_events_rounded, _gold);
const _sMedal = _Medal(_silver, _silverDeep, Color(0xFF2A3644), Color(0xFF18212B), Icons.local_fire_department_rounded, Colors.white);
const _bMedal = _Medal(_bronze, _bronzeDeep, Color(0xFF3A241C), Color(0xFF1D1513), Icons.local_fire_department_rounded, _bronze);

class _ClanPodium extends StatefulWidget {
  const _ClanPodium({required this.clans, required this.myClanId, required this.onTap});

  /// Maks 3, urut peringkat 1, 2, 3.
  final List<Clan> clans;
  final String? myClanId;
  final void Function(Clan c) onTap;

  @override
  State<_ClanPodium> createState() => _ClanPodiumState();
}

class _ClanPodiumState extends State<_ClanPodium> with TickerProviderStateMixin {
  // Masuk sekali: kartu naik berurutan, angka menghitung naik.
  late final AnimationController _intro = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400));

  // Kilau bintang di juara 1.
  late final AnimationController _loop = AnimationController(vsync: this, duration: const Duration(milliseconds: 2400));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _intro.value = 1;
      _loop.stop();
    } else {
      if (_intro.isDismissed) _intro.forward();
      if (!_loop.isAnimating) _loop.repeat();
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
    Widget slot(int rank) {
      final c = rank <= widget.clans.length ? widget.clans[rank - 1] : null;
      if (c == null) return Expanded(flex: rank == 1 ? 11 : 10, child: const SizedBox.shrink());
      final medal = switch (rank) { 1 => _gMedal, 2 => _sMedal, _ => _bMedal };
      final start = switch (rank) { 1 => .3, 2 => .15, _ => 0.0 };
      return Expanded(
        flex: rank == 1 ? 11 : 10,
        child: AnimatedBuilder(
          animation: _intro,
          builder: (context, child) {
            final v = Interval(start, start + .5, curve: Curves.easeOutCubic).transform(_intro.value);
            return Opacity(opacity: v, child: Transform.translate(offset: Offset(0, 28 * (1 - v)), child: child));
          },
          child: _PodiumCard(
            clan: c,
            rank: rank,
            medal: medal,
            isMine: c.id == widget.myClanId,
            intro: _intro,
            countStart: start + .2,
            loop: _loop,
            onTap: () => widget.onTap(c),
          ),
        ),
      );
    }

    return RepaintBoundary(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [slot(2), const SizedBox(width: 10), slot(1), const SizedBox(width: 10), slot(3)],
      ),
    );
  }
}

class _PodiumCard extends StatelessWidget {
  const _PodiumCard({
    required this.clan,
    required this.rank,
    required this.medal,
    required this.isMine,
    required this.intro,
    required this.countStart,
    required this.loop,
    required this.onTap,
  });

  final Clan clan;
  final int rank;
  final _Medal medal;
  final bool isMine;
  final Animation<double> intro;
  final double countStart;
  final Animation<double> loop;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final first = rank == 1;
    final frame = first ? 118.0 : 100.0;
    final overlap = frame * .52;
    final crown = first ? 34.0 : 0.0;

    final body = Container(
      margin: EdgeInsets.only(top: crown + frame - overlap),
      padding: EdgeInsets.fromLTRB(8, overlap + 10, 8, 14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: medal.light.withValues(alpha: first ? .95 : .7), width: first ? 2 : 1.6),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [medal.cardTop, medal.cardBottom],
        ),
        boxShadow: [
          BoxShadow(color: medal.light.withValues(alpha: first ? .32 : .16), blurRadius: first ? 26 : 16),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 160),
                  child: Text(
                    clan.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: Colors.white, fontSize: first ? 17 : 16, fontWeight: FontWeight.w800),
                  ),
                ),
                if (isMine) ...[const SizedBox(width: 6), const _YouChip()],
              ],
            ),
          ),
          const SizedBox(height: 6),
          AnimatedBuilder(
            animation: intro,
            builder: (context, _) {
              final k = Interval(math.min(countStart, .9), 1, curve: Curves.easeOutCubic).transform(intro.value);
              return FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(medal.icon, color: first ? _gold : medal.light, size: first ? 26 : 22),
                    const SizedBox(width: 4),
                    Text(
                      zGroupInt((clan.totalXp * k).round()),
                      style: ZFont.display(size: first ? 25 : 21, color: medal.valueColor, height: 1.1),
                    ),
                  ],
                ),
              );
            },
          ),
          const SizedBox(height: 8),
          ClanTagBadge.known(text: clan.tag, styleId: clan.badgeStyle),
          const SizedBox(height: 8),
          Text(
            'Lv ${clan.level} · ${clan.memberCount}/${clan.memberLimit}${first ? ' members' : ''}',
            textAlign: TextAlign.center,
            maxLines: 2,
            style: const TextStyle(color: AppColors.textSecondary, fontSize: 12.5, height: 1.35),
          ),
        ],
      ),
    );

    return Semantics(
      button: true,
      label: 'Peringkat $rank, ${clan.name}',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.topCenter,
          children: [
            body,
            // Pantulan cahaya di bawah kartu 2 & 3.
            if (!first)
              Positioned(
                bottom: -6,
                child: Container(
                  width: 70,
                  height: 10,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(10),
                    boxShadow: [BoxShadow(color: medal.light.withValues(alpha: .45), blurRadius: 14)],
                  ),
                ),
              ),
            Positioned(
              top: crown,
              child: _HexFrame(size: frame, medal: medal, url: clan.photoUrl, tag: clan.tag),
            ),
            if (first) ...[
              const Positioned(top: 0, child: _Crown(width: 58)),
              Positioned.fill(child: IgnorePointer(child: _Sparkles(loop: loop))),
            ],
          ],
        ),
      ),
    );
  }
}

class _YouChip extends StatelessWidget {
  const _YouChip();

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(color: _red, borderRadius: BorderRadius.circular(99)),
        child: const Text('KAMU', style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800)),
      );
}

// ================================================================== bingkai segi enam

Path _hexPath(Rect r) {
  final c = r.center;
  final rx = r.width / 2, ry = r.height / 2;
  final p = Path();
  for (var i = 0; i < 6; i++) {
    final a = (-90 + 60 * i) * math.pi / 180;
    final o = Offset(c.dx + rx * math.cos(a), c.dy + ry * math.sin(a));
    i == 0 ? p.moveTo(o.dx, o.dy) : p.lineTo(o.dx, o.dy);
  }
  return p..close();
}

class _HexClipper extends CustomClipper<Path> {
  const _HexClipper();

  @override
  Path getClip(Size s) => _hexPath(Offset.zero & s);

  @override
  bool shouldReclip(_HexClipper o) => false;
}

/// Bingkai segi enam metalik + sirip kecil di kiri-kanan, foto clan di dalam.
class _HexFrame extends StatelessWidget {
  const _HexFrame({required this.size, required this.medal, required this.url, required this.tag});

  final double size;
  final _Medal medal;
  final String? url;
  final String tag;

  @override
  Widget build(BuildContext context) {
    final inner = size * .72;
    final has = url != null && url!.isNotEmpty;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned.fill(child: CustomPaint(painter: _HexFramePainter(medal))),
          ClipPath(
            clipper: const _HexClipper(),
            child: Container(
              width: inner,
              height: inner,
              color: const Color(0xFFF4F1EC),
              alignment: Alignment.center,
              child: has
                  ? SizedBox.expand(child: NetImage(url!))
                  : Text(
                      tag.isEmpty ? '?' : tag.substring(0, math.min(2, tag.length)).toUpperCase(),
                      style: ZFont.display(size: inner * .3, color: medal.deep, height: 1),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class _HexFramePainter extends CustomPainter {
  const _HexFramePainter(this.m);

  final _Medal m;

  @override
  void paint(Canvas canvas, Size s) {
    final w = s.width;
    final full = Offset.zero & s;

    // Sirip miring di kiri-kanan (di belakang bingkai).
    final fin = Paint()
      ..shader = LinearGradient(colors: [m.light, m.deep], begin: Alignment.topCenter, end: Alignment.bottomCenter)
          .createShader(full);
    for (final left in [true, false]) {
      final x0 = left ? w * .1 : w * .9;
      final dir = left ? -1.0 : 1.0;
      final p = Path()
        ..moveTo(x0, s.height * .42)
        ..lineTo(x0 + dir * w * .1, s.height * .5)
        ..lineTo(x0 + dir * w * .06, s.height * .74)
        ..lineTo(x0, s.height * .66)
        ..close();
      canvas.drawPath(p, fin);
    }

    // Cahaya di belakang.
    canvas.drawPath(
      _hexPath(full.deflate(w * .04)),
      Paint()
        ..color = m.light.withValues(alpha: .45)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10),
    );
    // Bingkai luar metalik.
    canvas.drawPath(
      _hexPath(full.deflate(w * .06)),
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color.lerp(m.light, Colors.white, .45)!, m.light, m.deep, m.light],
          stops: const [0, .3, .65, 1],
        ).createShader(full),
    );
    // Alur gelap tipis.
    canvas.drawPath(
      _hexPath(full.deflate(w * .115)),
      Paint()
        ..color = const Color(0x66000000)
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * .02,
    );
    // Garis terang bagian dalam.
    canvas.drawPath(
      _hexPath(full.deflate(w * .135)),
      Paint()
        ..color = Color.lerp(m.light, Colors.white, .6)!
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * .015,
    );
  }

  @override
  bool shouldRepaint(_HexFramePainter o) => o.m != m;
}

// ================================================================== mahkota & kilau

class _Crown extends StatelessWidget {
  const _Crown({required this.width});

  final double width;

  @override
  Widget build(BuildContext context) =>
      SizedBox(width: width, height: width * .62, child: const CustomPaint(painter: _CrownPainter()));
}

class _CrownPainter extends CustomPainter {
  const _CrownPainter();

  @override
  void paint(Canvas canvas, Size s) {
    final w = s.width, h = s.height;
    final body = Path()
      ..moveTo(w * .08, h * .95)
      ..lineTo(w * .02, h * .3)
      ..lineTo(w * .3, h * .55)
      ..lineTo(w * .5, h * .08)
      ..lineTo(w * .7, h * .55)
      ..lineTo(w * .98, h * .3)
      ..lineTo(w * .92, h * .95)
      ..close();
    canvas.drawPath(
      body,
      Paint()
        ..color = _gold.withValues(alpha: .6)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
    );
    canvas.drawPath(
      body,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFFFE9A8), _gold, _goldDeep],
        ).createShader(Offset.zero & s),
    );
    canvas.drawPath(
      body,
      Paint()
        ..color = const Color(0xFF7A5414)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..strokeJoin = StrokeJoin.round,
    );
    final tip = Paint()..color = const Color(0xFFFFF1C4);
    canvas.drawCircle(Offset(w * .02, h * .28), w * .05, tip);
    canvas.drawCircle(Offset(w * .5, h * .07), w * .055, tip);
    canvas.drawCircle(Offset(w * .98, h * .28), w * .05, tip);
    // Permata merah di tengah.
    final gem = Path()
      ..moveTo(w * .5, h * .5)
      ..lineTo(w * .58, h * .66)
      ..lineTo(w * .5, h * .82)
      ..lineTo(w * .42, h * .66)
      ..close();
    canvas.drawPath(gem, Paint()..color = const Color(0xFFE8344A));
    canvas.drawPath(gem, Paint()..color = const Color(0x66FFFFFF)..style = PaintingStyle.stroke..strokeWidth = .8);
  }

  @override
  bool shouldRepaint(_CrownPainter o) => false;
}

class _Sparkles extends StatelessWidget {
  const _Sparkles({required this.loop});

  final Animation<double> loop;

  // (x pecahan lebar, y px, ukuran, jeda fase)
  static const _pts = [(.12, 30.0, 14.0, 0.0), (.86, 44.0, 18.0, .35), (.06, 100.0, 12.0, .6), (.9, 132.0, 11.0, .8)];

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, box) => AnimatedBuilder(
          animation: loop,
          builder: (context, _) => Stack(
            clipBehavior: Clip.none,
            children: [
              for (final p in _pts)
                Positioned(
                  left: box.maxWidth * p.$1 - p.$3 / 2,
                  top: p.$2,
                  child: Builder(builder: (_) {
                    final t = (loop.value + p.$4) % 1;
                    final k = .55 + .45 * math.sin(t * 2 * math.pi).abs();
                    return Opacity(
                      opacity: k,
                      child: Transform.scale(
                        scale: k,
                        child: SizedBox.square(dimension: p.$3, child: const CustomPaint(painter: _StarPainter())),
                      ),
                    );
                  }),
                ),
            ],
          ),
        ),
      );
}

class _StarPainter extends CustomPainter {
  const _StarPainter();

  @override
  void paint(Canvas canvas, Size s) {
    final w = s.width, h = s.height;
    final p = Path()
      ..moveTo(w / 2, 0)
      ..cubicTo(w * .55, h * .35, w * .65, h * .45, w, h / 2)
      ..cubicTo(w * .65, h * .55, w * .55, h * .65, w / 2, h)
      ..cubicTo(w * .45, h * .65, w * .35, h * .55, 0, h / 2)
      ..cubicTo(w * .35, h * .45, w * .45, h * .35, w / 2, 0)
      ..close();
    canvas.drawPath(p, Paint()..color = const Color(0xFFFFE08A));
  }

  @override
  bool shouldRepaint(_StarPainter o) => false;
}

// ================================================================== baris daftar

class _ClanRow extends StatelessWidget {
  const _ClanRow({required this.clan, required this.isMine, required this.onTap});

  final Clan clan;
  final bool isMine;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final has = clan.photoUrl != null && clan.photoUrl!.isNotEmpty;
    return Material(
      color: _card,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: isMine ? _gold.withValues(alpha: .7) : _cardBorder, width: isMine ? 1.6 : 1),
          ),
          child: Row(
            children: [
              Container(
                width: 60,
                height: 60,
                decoration: BoxDecoration(
                  color: const Color(0xFF1E2935),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0x1FFFFFFF)),
                ),
                clipBehavior: Clip.antiAlias,
                child: has
                    ? NetImage(clan.photoUrl!)
                    : const Icon(Icons.image_outlined, color: Color(0xFF7D8896), size: 28),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            clan.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w800),
                          ),
                        ),
                        if (isMine) ...[const SizedBox(width: 6), const _YouChip()],
                      ],
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 10,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.shield_rounded, color: _score, size: 18),
                            const SizedBox(width: 5),
                            Text(
                              zGroupInt(clan.totalXp),
                              style: ZFont.display(size: 17, color: _score, height: 1.1),
                            ),
                          ],
                        ),
                        ClanTagBadge.known(text: clan.tag, styleId: clan.badgeStyle),
                        Text(
                          'Lv ${clan.level} · ${clan.memberCount}/${clan.memberLimit}',
                          style: const TextStyle(color: AppColors.textSecondary, fontSize: 13),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RetryView extends StatelessWidget {
  const _RetryView({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(message, style: const TextStyle(color: AppColors.textSecondary)),
          const SizedBox(height: 8),
          TextButton(onPressed: onRetry, child: const Text('Coba lagi')),
        ],
      ),
    );
  }
}
