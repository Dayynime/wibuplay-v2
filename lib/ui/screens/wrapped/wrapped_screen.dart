import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/lite_mode.dart';
import '../../../data/models/wrapped_models.dart';
import '../../../data/repository/wrapped_repository.dart';
import '../../../providers.dart';
import '../../components/app_toast.dart';
import '../../components/game_badges.dart' show UserAvatar;
import '../../components/net_image.dart';
import '../../components/rank_emblem.dart';

// =============================================================================
// Zenime Wrapped 2026: rekap setahun bergaya story (manga-pop).
// Konten tiap slide digambar di kanvas tetap 380x740 lalu di-skala (FittedBox),
// latar warna/ilustrasi mengisi penuh layar. Ketuk kanan = lanjut, kiri =
// kembali, tahan = jeda.
// =============================================================================

const _red = Color(0xFFFF2D46);
const _yel = Color(0xFFFFE14D);
const _ink = Color(0xFF0A0A0F);
const _pur = Color(0xFF7B3CFF);
const _cya = Color(0xFF18E0D0);
const _pink = Color(0xFFFF5FA8);
const _navy = Color(0xFF0D1030);

const double _cw = 380;
const double _ch = 740;

/// Tampil sampai akhir Januari 2027.
bool get wrappedAvailable => DateTime.now().isBefore(DateTime(2027, 2, 1));

Future<void> openWrapped(BuildContext context) =>
    Navigator.of(context).push<void>(PageRouteBuilder<void>(
      pageBuilder: (_, __, ___) => const WrappedScreen(),
      transitionsBuilder: (_, a, __, c) => FadeTransition(opacity: a, child: c),
      transitionDuration: const Duration(milliseconds: 300),
    ));

TextStyle _anton(double size, {Color color = Colors.white, double height = .9}) =>
    GoogleFonts.getFont('Anton', textStyle: TextStyle(fontSize: size, color: color, height: height, letterSpacing: -.5));

TextStyle _inter(double size, {Color color = Colors.white, FontWeight w = FontWeight.w900, double height = 1.2, double ls = 0}) =>
    TextStyle(fontSize: size, color: color, fontWeight: w, height: height, letterSpacing: ls);

TextStyle _jp(double size, Color color) =>
    GoogleFonts.getFont('Noto Sans JP', textStyle: TextStyle(fontSize: size, color: color, fontWeight: FontWeight.w900, height: 1));

String _fmt(num n) {
  final s = n.round().toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write('.');
    b.write(s[i]);
  }
  return b.toString();
}

String _hoursLabel(double h) => h >= 10 ? _fmt(h) : h.toStringAsFixed(1).replaceAll('.', ',');

const _months = ['', 'Januari', 'Februari', 'Maret', 'April', 'Mei', 'Juni', 'Juli', 'Agustus', 'September', 'Oktober', 'November', 'Desember'];
const _monthsShort = ['', 'J', 'F', 'M', 'A', 'M', 'J', 'J', 'A', 'S', 'O', 'N', 'D'];

// =============================================================================
// Layar utama
// =============================================================================

class WrappedScreen extends ConsumerStatefulWidget {
  const WrappedScreen({super.key});

  @override
  ConsumerState<WrappedScreen> createState() => _WrappedScreenState();
}

class _WrappedScreenState extends ConsumerState<WrappedScreen> with TickerProviderStateMixin {
  static const _slideDur = Duration(milliseconds: 6500);
  late final AnimationController _progress = AnimationController(vsync: this, duration: _slideDur)
    ..addStatusListener((s) {
      if (s == AnimationStatus.completed) _go(1);
    });

  /// Putaran latar (speed line / sinar). Mati di Mode Ringan.
  late final AnimationController _loop = AnimationController(vsync: this, duration: const Duration(seconds: 30));

  int _i = 0;
  int _visit = 0;
  int _count = 0;

  @override
  void dispose() {
    _progress.dispose();
    _loop.dispose();
    super.dispose();
  }

  void _start() {
    _visit++;
    _progress.forward(from: 0);
  }

  void _go(int d) {
    final n = _i + d;
    if (n < 0) {
      _start();
      setState(() {});
      return;
    }
    if (n >= _count) {
      _progress.stop();
      return;
    }
    setState(() => _i = n);
    if (n == _count - 1) {
      _visit++;
      _progress.value = 1; // slide kartu: berhenti di sini
    } else {
      _start();
    }
  }

  @override
  Widget build(BuildContext context) {
    final lite = LiteMode.of(context);
    if (!lite && !_loop.isAnimating) _loop.repeat();
    if (lite && _loop.isAnimating) _loop.stop();

    final async = ref.watch(wrappedProvider);
    return Scaffold(
      backgroundColor: _ink,
      body: async.when(
        loading: () => const _Loading(),
        error: (e, _) => _ErrorView(
          message: e.toString().replaceFirst('Exception: ', ''),
          onRetry: () => ref.invalidate(wrappedProvider),
        ),
        data: (b) {
          final slides = _buildSlides(b, lite);
          if (_count != slides.length) {
            _count = slides.length;
            if (_visit == 0) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) _start();
              });
            }
          }
          final i = _i.clamp(0, slides.length - 1).toInt();
          final s = slides[i];
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: (d) {
              if (i == slides.length - 1 && d.localPosition.dy > MediaQuery.sizeOf(context).height * .78) return;
              _go(d.localPosition.dx < MediaQuery.sizeOf(context).width * .33 ? -1 : 1);
            },
            onLongPressStart: (_) => _progress.stop(),
            onLongPressEnd: (_) {
              if (i < slides.length - 1) _progress.forward();
            },
            child: Stack(
              fit: StackFit.expand,
              children: [
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 260),
                  child: KeyedSubtree(key: ValueKey('bg$i'), child: s.background),
                ),
                SafeArea(
                  child: Column(
                    children: [
                      _TopBar(
                        count: slides.length,
                        index: i,
                        progress: _progress,
                        fg: s.fg,
                        onClose: () => Navigator.of(context).maybePop(),
                      ),
                      Expanded(
                        child: Center(
                          child: FittedBox(
                            child: SizedBox(
                              width: _cw,
                              height: _ch,
                              child: KeyedSubtree(key: ValueKey('c$i-$_visit'), child: s.content),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  List<_Slide> _buildSlides(WrappedBundle b, bool lite) {
    final d = b.data;
    return [
      _introSlide(d, lite),
      if (d.hasWatch) _hoursSlide(d, lite),
      if (d.topAnime.isNotEmpty) _topAnimeSlide(d),
      if (b.genres.isNotEmpty) _genreSlide(b, lite),
      if (d.bestMonth != null) _monthSlide(d, lite),
      if (d.partner != null) _nobarSlide(d, lite),
      _rankSlide(d, lite),
      _Slide(fg: Colors.white, background: const _NightBg(), content: _ShareSlide(bundle: b, lite: lite)),
    ];
  }

  // ---------------------------------------------------------------- slide 1
  _Slide _introSlide(WrappedData d, bool lite) {
    return _Slide(
      fg: _ink,
      background: Stack(fit: StackFit.expand, children: [
        const ColoredBox(color: _red),
        const _Halftone(),
        const Align(alignment: Alignment.bottomCenter, child: _ToriiArt(height: 330)),
        if (!lite) const _Petals(count: 16),
      ]),
      content: Stack(children: [
        Positioned(left: 20, top: 10, child: _Pop(delay: 0, child: _Shadowed('ZENIME\nWRAPPED', size: 30, fill: Colors.white))),
        Positioned(
          right: 18,
          top: 400,
          child: _Pop(delay: 100, child: Column(children: [for (final c in 'ラップド'.split('')) Text(c, style: _jp(36, _ink))])),
        ),
        Positioned(left: 0, right: 0, top: 230, child: _Pop(delay: 450, child: Center(child: _Outline('2026', size: 172, stroke: _ink, width: 3)))),
        Positioned(
          left: 0,
          right: 0,
          top: 80,
          child: _Pop(delay: 250, kind: _PopKind.slam, child: Center(child: _Shadowed('2026', size: 172, fill: _yel, offset: 6))),
        ),
        Positioned(
          left: 24,
          top: 456,
          child: _Pop(delay: 600, kind: _PopKind.slam, child: UserAvatar(username: d.name, url: d.avatarUrl, size: 96, frameUid: d.uid)),
        ),
        Positioned(
          left: 22,
          right: 22,
          top: 580,
          child: _Pop(
            delay: 750,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              _Sticker(d.name.toUpperCase(), bg: _yel),
              const SizedBox(height: 10),
              Text('Setahun nonton anime.\nIni buktinya.',
                  style: _inter(24, color: Colors.white, height: 1.15).copyWith(shadows: const [Shadow(offset: Offset(2, 2), color: _ink)])),
              if (d.joinedAt != null) ...[
                const SizedBox(height: 10),
                _JoinPill(d),
              ],
            ]),
          ),
        ),
      ]),
    );
  }

  // ---------------------------------------------------------------- slide 2
  _Slide _hoursSlide(WrappedData d, bool lite) {
    final days = d.hours / 24;
    return _Slide(
      fg: _ink,
      background: Stack(fit: StackFit.expand, children: [
        const ColoredBox(color: _yel),
        _SpeedLines(spin: lite ? null : _loop, color: const Color(0x17000000)),
        const _Halftone(opacity: .5),
        const Align(alignment: Alignment.bottomCenter, child: _SkylineArt()),
      ]),
      content: Stack(children: [
        Positioned(
          left: 22,
          top: 14,
          width: 250,
          child: _Pop(delay: 0, child: Text('Tahun ini kamu menghabiskan waktu nonton anime selama…', style: _inter(18, color: _ink))),
        ),
        Positioned(left: 0, right: 0, top: 90, height: 380, child: _Pop(delay: 200, kind: _PopKind.slam, child: const _Burst(color: _red))),
        Positioned(
          left: 0,
          right: 0,
          top: 180,
          child: _Pop(
            delay: 400,
            kind: _PopKind.slam,
            child: Center(
              child: _CountUp(
                to: d.hours,
                builder: (v) => _Outline('≈${_hoursLabel(v)}', size: 128, stroke: _ink, fill: _yel, width: 4, shadow: 7),
              ),
            ),
          ),
        ),
        Positioned(left: 0, right: 0, top: 330, child: _Pop(delay: 600, child: Center(child: _Shadowed('JAM!!', size: 40, fill: Colors.white)))),
        Positioned(
          left: 20,
          right: 20,
          bottom: 30,
          child: Wrap(spacing: 10, runSpacing: 10, children: [
            if (days >= 1) _Pop(delay: 800, child: _Sticker('≈ ${_fmt(days)} HARI NONSTOP', bg: Colors.white, rot: -3)),
            _Pop(delay: 950, child: _Sticker('${_fmt(d.episodes)} EPISODE', bg: _cya, rot: 2)),
            _Pop(delay: 1100, child: _Sticker('${_fmt(d.titles)} JUDUL', bg: Colors.white, rot: 1)),
            if (d.topPercent <= 50) _Pop(delay: 1250, child: _Sticker('TOP ${d.topPercent}% USER', bg: _pink, fg: Colors.white, rot: -1)),
          ]),
        ),
      ]),
    );
  }

  // ---------------------------------------------------------------- slide 3
  _Slide _topAnimeSlide(WrappedData d) {
    final t = d.topAnime;
    // posisi poster: [left, top, width, rotasi, delay, kind]
    const spots = [
      (70.0, 105.0, 200.0, -4.0, 250, _PopKind.slam),
      (236.0, 140.0, 120.0, 7.0, 550, _PopKind.right),
      (14.0, 370.0, 110.0, -9.0, 700, _PopKind.left),
      (246.0, 325.0, 104.0, 5.0, 850, _PopKind.right),
    ];
    final first = t.first;
    return _Slide(
      fg: Colors.white,
      background: Stack(fit: StackFit.expand, children: [
        const ColoredBox(color: _ink),
        const Align(alignment: Alignment.bottomCenter, child: _NeonCityArt()),
        Positioned(left: -8, top: 160, child: Text('推し', style: _jp(150, _red.withValues(alpha: .1)))),
      ]),
      content: Stack(children: [
        Positioned(
          left: 22,
          top: 14,
          child: _Pop(
            delay: 0,
            child: Text.rich(
              TextSpan(children: [
                const TextSpan(text: 'TOP '),
                TextSpan(text: 'ANIME', style: _anton(44, color: _red)),
                const TextSpan(text: '\nKAMU'),
              ]),
              style: _anton(44),
            ),
          ),
        ),
        for (var k = math.min(t.length, spots.length) - 1; k >= 0; k--)
          Positioned(
            left: spots[k].$1,
            top: spots[k].$2,
            child: _Pop(
              delay: spots[k].$5,
              kind: spots[k].$6,
              child: Transform.rotate(
                angle: spots[k].$4 * math.pi / 180,
                child: _Poster(anime: t[k], width: spots[k].$3, rank: k + 1),
              ),
            ),
          ),
        Positioned(
          left: 22,
          right: 22,
          bottom: 26,
          child: _Pop(
            delay: 1000,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('#1 ${first.title}', maxLines: 2, overflow: TextOverflow.ellipsis, style: _inter(24, height: 1.1)),
              const SizedBox(height: 4),
              Text('≈ ${_fmt(first.episodes)} episode · ≈ ${_hoursLabel(first.hours)} jam',
                  style: _inter(13, color: const Color(0xFFAAAABB), w: FontWeight.w600)),
            ]),
          ),
        ),
      ]),
    );
  }

  // ---------------------------------------------------------------- slide 4
  _Slide _genreSlide(WrappedBundle b, bool lite) {
    const spots = [
      (30.0, 120.0, 170.0, _red, Colors.white),
      (205.0, 135.0, 130.0, _pink, _ink),
      (175.0, 275.0, 115.0, _yel, _ink),
      (50.0, 305.0, 100.0, _cya, _ink),
      (285.0, 390.0, 78.0, Colors.white, _ink),
    ];
    return _Slide(
      fg: Colors.white,
      background: Stack(fit: StackFit.expand, children: [
        const ColoredBox(color: _pur),
        const _Stars(),
        const _Halftone(opacity: .6),
        const Align(alignment: Alignment.bottomCenter, child: _HillArt()),
      ]),
      content: Stack(children: [
        Positioned(left: 22, top: 14, child: _Pop(delay: 0, child: Text('GENRE\nANDALANMU', style: _anton(46)))),
        Positioned(left: 30, top: 440, child: _Pop(delay: 300, child: const _Moon(size: 70, cut: _pur))),
        for (var k = 0; k < math.min(b.genres.length, spots.length); k++)
          Positioned(
            left: spots[k].$1,
            top: spots[k].$2,
            child: _Pop(
              delay: 200 + k * 150,
              kind: _PopKind.slam,
              child: _Bob(
                enabled: !lite,
                phase: k * .7,
                child: _Bubble(
                  size: spots[k].$3,
                  color: spots[k].$4,
                  fg: spots[k].$5,
                  percent: b.genres[k].percent,
                  label: b.genres[k].name,
                ),
              ),
            ),
          ),
        Positioned(
          left: 20,
          right: 20,
          bottom: 26,
          child: _Pop(
            delay: 1300,
            child: Transform.rotate(
              angle: -2 * math.pi / 180,
              child: _HardCard(
                color: _yel,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('TIPE PENONTON KAMU', style: _inter(10.5, color: _ink, ls: 2)),
                  const SizedBox(height: 4),
                  Text(b.viewerType.toUpperCase(), style: _anton(26, color: _ink, height: 1)),
                ]),
              ),
            ),
          ),
        ),
      ]),
    );
  }

  // ---------------------------------------------------------------- slide 5
  _Slide _monthSlide(WrappedData d, bool lite) {
    final best = d.bestMonth!;
    final maxXp = d.months.fold<int>(1, (m, e) => math.max(m, e.xp));
    return _Slide(
      fg: _ink,
      background: Stack(fit: StackFit.expand, children: [
        const ColoredBox(color: _cya),
        Positioned(right: 6, bottom: 2, child: Text('徹夜', style: _jp(120, const Color(0x14000000)))),
      ]),
      content: Padding(
        padding: const EdgeInsets.fromLTRB(14, 6, 14, 20),
        child: Column(children: [
          Expanded(
            flex: 10,
            child: _Pop(
              delay: 0,
              child: _Panel(color: _ink, child: Center(child: Text('BULAN TERGILA', style: _anton(44, color: _yel)))),
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            flex: 14,
            child: _Pop(
              delay: 300,
              kind: _PopKind.slam,
              child: _Panel(
                color: _red,
                child: Stack(fit: StackFit.expand, children: [
                  _SpeedLines(spin: lite ? null : _loop, color: const Color(0x22000000)),
                  Center(
                    child: FittedBox(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: _Outline(_months[best.month].toUpperCase(), size: 96, stroke: _ink, fill: Colors.white, width: 3, shadow: 6),
                      ),
                    ),
                  ),
                ]),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            flex: 9,
            child: Row(children: [
              Expanded(
                child: _Pop(
                  delay: 600,
                  child: _Panel(
                    color: Colors.white,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(10, 12, 10, 8),
                      child: _MonthBars(months: d.months, best: best.month, maxXp: maxXp),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _Pop(
                  delay: 800,
                  child: _Panel(
                    color: _yel,
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.all(10),
                        child: Column(mainAxisSize: MainAxisSize.min, children: [
                          _CountUp(to: best.xp.toDouble(), builder: (v) => Text(_fmt(v), style: _anton(34, color: _ink))),
                          Text('XP dikumpulkan\ndi bulan ini', textAlign: TextAlign.center, style: _inter(12.5, color: _ink, height: 1.25)),
                        ]),
                      ),
                    ),
                  ),
                ),
              ),
            ]),
          ),
        ]),
      ),
    );
  }

  // ---------------------------------------------------------------- slide 6
  _Slide _nobarSlide(WrappedData d, bool lite) {
    final p = d.partner!;
    return _Slide(
      fg: _ink,
      background: Stack(fit: StackFit.expand, children: [
        const ColoredBox(color: _pink),
        const _Halftone(),
        const Positioned(right: -20, top: 40, child: _SakuraBranch()),
        if (!lite) const _Petals(count: 14),
      ]),
      content: Stack(children: [
        Positioned(left: 22, top: 14, child: _Pop(delay: 0, child: _Shadowed('PARTNER\nNOBAR', size: 42, fill: Colors.white))),
        Positioned(
          left: -10,
          top: 140,
          width: 240,
          height: 260,
          child: _Pop(delay: 250, kind: _PopKind.left, child: const _HalfPanel(color: Color(0xFF2B2F3D), left: true)),
        ),
        Positioned(
          right: -10,
          top: 140,
          width: 240,
          height: 260,
          child: _Pop(delay: 350, kind: _PopKind.right, child: const _HalfPanel(color: Color(0xFFE9ECF5), left: false)),
        ),
        Positioned(
          left: 0,
          right: 0,
          top: 200,
          child: Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
            _Pop(delay: 450, kind: _PopKind.left, child: UserAvatar(username: d.name, url: d.avatarUrl, size: 112, frameUid: d.uid)),
            _Pop(delay: 550, kind: _PopKind.right, child: UserAvatar(username: p.name, url: p.avatarUrl, size: 104, frameUid: p.uid)),
          ]),
        ),
        Positioned(
          left: 0,
          right: 0,
          top: 232,
          child: _Pop(
            delay: 700,
            kind: _PopKind.slam,
            child: Center(
              child: Container(
                width: 70,
                height: 70,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: _yel, shape: BoxShape.circle, border: Border.all(color: _ink, width: 4)),
                child: Text('×', style: _anton(38, color: _ink)),
              ),
            ),
          ),
        ),
        Positioned(
          left: 10,
          right: 10,
          top: 410,
          child: _Pop(
            delay: 800,
            child: Row(children: [
              Expanded(child: Text(d.name, textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis, style: _inter(18, color: _ink))),
              Expanded(child: Text(p.name, textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis, style: _inter(18, color: _ink))),
            ]),
          ),
        ),
        Positioned(
          left: 18,
          right: 18,
          bottom: 30,
          child: Row(children: [
            Expanded(child: _Pop(delay: 1000, child: _StatSticker(value: d.partnerRooms, label: 'NOBAR BARENG', bg: Colors.white, rot: -3))),
            const SizedBox(width: 8),
            Expanded(child: _Pop(delay: 1100, child: _StatSticker(value: d.nobarSessions, label: 'TOTAL SESI', bg: _yel, rot: 2))),
            const SizedBox(width: 8),
            Expanded(child: _Pop(delay: 1200, child: _StatSticker(value: d.nobarMessages, label: 'CHAT', bg: _cya, rot: -1))),
          ]),
        ),
      ]),
    );
  }

  // ---------------------------------------------------------------- slide 7
  _Slide _rankSlide(WrappedData d, bool lite) {
    final idx = rankIndexForLevel(d.level);
    final tier = kRankTiers[idx];
    final topGiver = ref.watch(topGiverRankProvider(d.uid));
    final aff = d.affinityType;
    final other = d.affinityWith;
    return _Slide(
      fg: Colors.white,
      background: Stack(fit: StackFit.expand, children: [
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: RadialGradient(
              center: const Alignment(0, -.25),
              radius: .9,
              colors: [Color.lerp(tier.dk, const Color(0xFF3A1F8A), .4)!, _navy],
            ),
          ),
        ),
        const _Stars(),
        _Rays(spin: lite ? null : _loop, color: tier.hi.withValues(alpha: .16)),
        Positioned(right: -10, bottom: 130, child: Text('頂', style: _jp(190, tier.mid.withValues(alpha: .08)))),
      ]),
      content: Stack(children: [
        Positioned(
          left: 22,
          top: 14,
          child: _Pop(delay: 0, child: Text('Kamu menutup 2026 sebagai…', style: _inter(16, color: tier.hi))),
        ),
        Positioned(
          left: 0,
          right: 0,
          top: 110,
          child: _Pop(delay: 200, kind: _PopKind.slam, child: Center(child: RankEmblem(tier: idx, size: 210, animate: !lite))),
        ),
        Positioned(
          left: 0,
          right: 0,
          top: 330,
          child: _Pop(
            delay: 500,
            child: Center(
              child: ShaderMask(
                shaderCallback: (r) => LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Colors.white, tier.mid],
                ).createShader(r),
                child: Text(tier.name.toUpperCase(), style: _anton(72)),
              ),
            ),
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          top: 405,
          child: _Pop(
            delay: 600,
            child: Center(
              child: Text(
                'LV ${_fmt(d.level)}${topGiver != null ? '  ·  TOP GIVER #$topGiver' : ''}',
                style: _inter(13, color: tier.hi, w: FontWeight.w700, ls: 3),
              ),
            ),
          ),
        ),
        Positioned(
          left: 18,
          right: 18,
          bottom: 30,
          child: _Pop(
            delay: 900,
            child: Transform.rotate(
              angle: -2 * math.pi / 180,
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: aff?.color ?? _red,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: Colors.white, width: 3),
                  boxShadow: const [BoxShadow(color: Color(0x80000000), offset: Offset(6, 6))],
                ),
                child: Row(children: [
                  if (other != null)
                    UserAvatar(username: other.name, url: other.avatarUrl, size: 54, frameUid: other.uid)
                  else
                    Container(
                      width: 54,
                      height: 54,
                      alignment: Alignment.center,
                      decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                      child: Text('絆', style: _jp(26, _red)),
                    ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(aff == null ? 'AFINITAS' : 'AFINITAS TERKUAT', style: _inter(10.5, ls: 2)),
                      const SizedBox(height: 3),
                      Text(
                        aff == null || other == null ? 'BELUM ADA IKATAN' : '${aff.label} · ${other.name}'.toUpperCase(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: _anton(24, height: 1),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        aff == null
                            ? 'Ajak teman ber-afinitas tahun depan!'
                            : 'Lv ${d.affinityLevel} · ${d.affinityDays} hari bersama · ${d.affinityCount} ikatan',
                        style: _inter(12, w: FontWeight.w600),
                      ),
                    ]),
                  ),
                  if (aff != null) Text(aff.kanji, style: _jp(30, Colors.white.withValues(alpha: .85))),
                ]),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}

class _Slide {
  const _Slide({required this.fg, required this.background, required this.content});

  /// Warna bar progres & judul atas (kontras dengan latar).
  final Color fg;
  final Widget background;
  final Widget content;
}

// =============================================================================
// Slide 8: kartu share (trading card holografik) + simpan / bagikan
// =============================================================================

class _ShareSlide extends ConsumerStatefulWidget {
  const _ShareSlide({required this.bundle, required this.lite});

  final WrappedBundle bundle;
  final bool lite;

  @override
  ConsumerState<_ShareSlide> createState() => _ShareSlideState();
}

class _ShareSlideState extends ConsumerState<_ShareSlide> with SingleTickerProviderStateMixin {
  static const MethodChannel _gallery = MethodChannel('wibuplay/gallery');
  final _cardKey = GlobalKey();
  bool _busy = false;
  late final AnimationController _holo = AnimationController(vsync: this, duration: const Duration(seconds: 4));

  @override
  void initState() {
    super.initState();
    if (!widget.lite) _holo.repeat();
  }

  @override
  void dispose() {
    _holo.dispose();
    super.dispose();
  }

  String get _fileName => 'zenime-wrapped-2026-${DateTime.now().millisecondsSinceEpoch}.png';

  Future<Uint8List?> _capture() async {
    final wasAnimating = _holo.isAnimating;
    _holo.stop();
    _holo.value = .5;
    await Future<void>.delayed(const Duration(milliseconds: 60));
    try {
      final boundary = _cardKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) return null;
      final image = await boundary.toImage(pixelRatio: 3);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      return data?.buffer.asUint8List();
    } finally {
      if (wasAnimating && mounted) _holo.repeat();
    }
  }

  Future<void> _shareBytes(Uint8List bytes) async {
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/$_fileName');
    await file.writeAsBytes(bytes, flush: true);
    await Share.shareXFiles(
      [XFile(file.path, mimeType: 'image/png')],
      text: 'Ini Zenime Wrapped 2026 punyaku! Nonton anime bareng di Zenime yuk.',
    );
  }

  Future<void> _share() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final bytes = await _capture();
      if (bytes != null && mounted) await _shareBytes(bytes);
    } catch (_) {
      if (mounted) showAppToast(context, 'Gagal membagikan kartu', kind: ToastKind.error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final bytes = await _capture();
      if (bytes == null || !mounted) return;
      bool ok = false;
      try {
        ok = await _gallery.invokeMethod<bool>('saveImage', {'bytes': bytes, 'name': _fileName}) ?? false;
      } catch (_) {}
      if (!mounted) return;
      if (ok) {
        HapticFeedback.mediumImpact();
        showAppToast(context, 'Kartu tersimpan di Galeri (Pictures/Zenime)', kind: ToastKind.success);
      } else {
        await _shareBytes(bytes);
      }
    } catch (_) {
      if (mounted) showAppToast(context, 'Gagal menyimpan kartu', kind: ToastKind.error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      const SizedBox(height: 4),
      Expanded(
        child: _Pop(
          delay: 100,
          kind: _PopKind.slam,
          child: Center(
            child: AspectRatio(
              aspectRatio: 9 / 16,
              child: RepaintBoundary(
                key: _cardKey,
                child: _WrappedCard(bundle: widget.bundle, holo: _holo, lite: widget.lite),
              ),
            ),
          ),
        ),
      ),
      const SizedBox(height: 14),
      _Pop(
        delay: 500,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Row(children: [
            Expanded(
              flex: 3,
              child: _ActionBtn(
                label: _busy ? 'Menyiapkan…' : 'Bagikan ke WA / IG',
                icon: Icons.share_rounded,
                gradient: const [Color(0xFFF58529), Color(0xFFDD2A7B), Color(0xFF8134AF)],
                onTap: _busy ? null : _share,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              flex: 2,
              child: _ActionBtn(
                label: 'Simpan',
                icon: Icons.download_rounded,
                light: true,
                onTap: _busy ? null : _save,
              ),
            ),
          ]),
        ),
      ),
      const SizedBox(height: 6),
    ]);
  }
}

class _ActionBtn extends StatelessWidget {
  const _ActionBtn({required this.label, required this.icon, this.gradient, this.light = false, this.onTap});

  final String label;
  final IconData icon;
  final List<Color>? gradient;
  final bool light;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 50,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: light ? Colors.white : null,
          gradient: gradient == null ? null : LinearGradient(colors: gradient!),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.white, width: 3),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 18, color: light ? _ink : Colors.white),
          const SizedBox(width: 6),
          Flexible(
            child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: _inter(13.5, color: light ? _ink : Colors.white)),
          ),
        ]),
      ),
    );
  }
}

/// Kartu yang disimpan / dibagikan. Ukuran desain 324x576 (9:16), di-skala.
class _WrappedCard extends ConsumerWidget {
  const _WrappedCard({required this.bundle, required this.holo, required this.lite});

  final WrappedBundle bundle;
  final Animation<double> holo;
  final bool lite;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = bundle.data;
    final idx = rankIndexForLevel(d.level);
    final tier = kRankTiers[idx];
    final top = d.topAnime.take(3).toList();
    final genre = bundle.genres.isEmpty ? '-' : bundle.genres.first.name;

    return FittedBox(
      child: SizedBox(
        width: 324,
        height: 576,
        child: AnimatedBuilder(
          animation: holo,
          builder: (context, child) => Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(24),
              gradient: SweepGradient(
                transform: GradientRotation(holo.value * 2 * math.pi),
                colors: const [_red, _yel, _cya, _pur, _pink, _red],
              ),
            ),
            child: Stack(children: [
              child!,
              Positioned.fill(
                child: IgnorePointer(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(20),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment(-1.6 + holo.value * 3.2, -1),
                          end: Alignment(-0.6 + holo.value * 3.2, 1),
                          colors: const [Color(0x00FFFFFF), Color(0x40FFFFFF), Color(0x2678DCFF), Color(0x00FFFFFF)],
                          stops: const [0, .45, .55, 1],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ]),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: Stack(fit: StackFit.expand, children: [
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: Alignment(0, -1),
                    radius: 1.4,
                    colors: [_red, Color(0xFFA0124A), Color(0xFF2A0B3D), Color(0xFF140820)],
                    stops: [0, .4, .78, 1],
                  ),
                ),
              ),
              const _Halftone(opacity: .35),
              const Align(alignment: Alignment.bottomCenter, child: _ToriiArt(height: 300, dark: true)),
              if (!lite) const _Petals(count: 8),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Row(children: [
                    Text('ZENIME WRAPPED', style: _inter(10, ls: 2)),
                    const Spacer(),
                    Text('2026', style: _inter(10, color: _yel, ls: 2)),
                  ]),
                  SizedBox(
                    height: 142,
                    child: Stack(alignment: Alignment.center, children: [
                      UserAvatar(username: d.name, url: d.avatarUrl, size: 112, frameUid: d.uid),
                      Positioned(
                        left: 324 / 2 + 22,
                        bottom: -2,
                        child: RankEmblem(tier: idx, size: 66, animate: false),
                      ),
                    ]),
                  ),
                  Center(
                    child: FittedBox(
                      child: _Outline(d.name.toUpperCase(), size: 42, stroke: _ink, fill: _yel, width: 2, shadow: 4),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Wrap(alignment: WrapAlignment.center, spacing: 5, runSpacing: 5, children: [
                    _CardChip(tier.name.toUpperCase(), bg: tier.hi, fg: tier.dk),
                    _CardChip('LV ${_fmt(d.level)}'),
                    if (d.joinedAt != null) _CardChip('MEMBER ${d.memberFor.toUpperCase()}'),
                  ]),
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 104,
                    child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Expanded(
                        flex: 23,
                        child: Transform.rotate(
                          angle: -3 * math.pi / 180,
                          child: _HardCard(
                            color: _yel,
                            radius: 16,
                            padding: const EdgeInsets.all(6),
                            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                              FittedBox(child: Text('≈${_hoursLabel(d.hours)}', style: _anton(54, color: _ink))),
                              Text('JAM NONTON', style: _inter(9.5, color: _ink, ls: 1.5)),
                            ]),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        flex: 20,
                        child: Column(children: [
                          Expanded(child: _MiniStat(value: _fmt(d.episodes), label: 'EPISODE', bg: Colors.white)),
                          const SizedBox(height: 6),
                          Expanded(
                            child: Transform.rotate(
                              angle: 2 * math.pi / 180,
                              child: _MiniStat(value: _fmt(d.titles), label: 'JUDUL ANIME', bg: _cya),
                            ),
                          ),
                        ]),
                      ),
                    ]),
                  ),
                  const SizedBox(height: 12),
                  if (top.isNotEmpty) ...[
                    Text('TOP ANIME', style: _inter(9.5, color: Colors.white.withValues(alpha: .85), ls: 2)),
                    const SizedBox(height: 6),
                    SizedBox(
                      height: 72,
                      child: Row(children: [
                        for (var k = 0; k < top.length; k++)
                          Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: Transform.rotate(
                              angle: [-6, 3, -2][k] * math.pi / 180,
                              child: _Poster(anime: top[k], width: 50, rank: k + 1, small: true),
                            ),
                          ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(top.first.title.toUpperCase(), maxLines: 2, overflow: TextOverflow.ellipsis, style: _anton(18, height: 1)),
                            const SizedBox(height: 3),
                            Text('anime #1', style: _inter(10, color: Colors.white70, w: FontWeight.w700)),
                          ]),
                        ),
                      ]),
                    ),
                  ],
                  const Spacer(),
                  Row(children: [
                    Expanded(child: _CardPill(label: 'GENRE', value: genre.toUpperCase())),
                    const SizedBox(width: 6),
                    Expanded(
                      flex: 13,
                      child: d.partner != null
                          ? _CardPill(
                              label: 'PARTNER NOBAR',
                              value: d.partner!.name.toUpperCase(),
                              leading: UserAvatar(username: d.partner!.name, url: d.partner!.avatarUrl, size: 26, frameUid: d.partner!.uid),
                            )
                          : _CardPill(
                              label: 'AFINITAS',
                              value: d.affinityType == null ? '-' : d.affinityType!.label.toUpperCase(),
                            ),
                    ),
                  ]),
                  const SizedBox(height: 8),
                  Text(
                    '"${bundle.viewerType}"',
                    textAlign: TextAlign.center,
                    style: _inter(11.5, color: _yel, w: FontWeight.w800).copyWith(fontStyle: FontStyle.italic),
                  ),
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

class _CardChip extends StatelessWidget {
  const _CardChip(this.text, {this.bg, this.fg = Colors.white});

  final String text;
  final Color? bg;
  final Color fg;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        decoration: BoxDecoration(
          color: bg ?? const Color(0x73000000),
          borderRadius: BorderRadius.circular(99),
          border: Border.all(color: bg == null ? const Color(0x59FFFFFF) : Colors.white, width: 1.5),
        ),
        child: Text(text, style: _inter(9.5, color: fg, ls: .5, height: 1)),
      );
}

class _MiniStat extends StatelessWidget {
  const _MiniStat({required this.value, required this.label, required this.bg});

  final String value;
  final String label;
  final Color bg;

  @override
  Widget build(BuildContext context) => _HardCard(
        color: bg,
        radius: 12,
        shadow: 3,
        padding: const EdgeInsets.fromLTRB(9, 4, 9, 4),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
          FittedBox(child: Text(value, style: _anton(24, color: _ink, height: 1))),
          Text(label, style: _inter(8.5, color: _ink, ls: 1)),
        ]),
      );
}

class _CardPill extends StatelessWidget {
  const _CardPill({required this.label, required this.value, this.leading});

  final String label;
  final String value;
  final Widget? leading;

  @override
  Widget build(BuildContext context) => Container(
        height: 50,
        padding: const EdgeInsets.symmetric(horizontal: 9),
        decoration: BoxDecoration(
          color: const Color(0x80000000),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0x4DFFFFFF), width: 1.5),
        ),
        child: Row(children: [
          if (leading != null) ...[leading!, const SizedBox(width: 8)],
          Expanded(
            child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label, style: _inter(8, color: Colors.white70, ls: 1.2)),
              const SizedBox(height: 2),
              Text(value, maxLines: 1, overflow: TextOverflow.ellipsis, style: _anton(18, height: 1)),
            ]),
          ),
        ]),
      );
}

// =============================================================================
// Bagian umum
// =============================================================================

class _TopBar extends StatelessWidget {
  const _TopBar({required this.count, required this.index, required this.progress, required this.fg, required this.onClose});

  final int count;
  final int index;
  final Animation<double> progress;
  final Color fg;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 6, 0),
      child: Column(children: [
        AnimatedBuilder(
          animation: progress,
          builder: (_, __) => Row(children: [
            for (var k = 0; k < count; k++) ...[
              if (k > 0) const SizedBox(width: 4),
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(3),
                  child: LinearProgressIndicator(
                    minHeight: 3,
                    value: k < index ? 1 : (k == index ? progress.value : 0),
                    backgroundColor: fg.withValues(alpha: .25),
                    valueColor: AlwaysStoppedAnimation(fg),
                  ),
                ),
              ),
            ],
          ]),
        ),
        Row(children: [
          const SizedBox(width: 4),
          Text('ZENIME WRAPPED', style: _inter(11, color: fg, ls: 2)),
          const Spacer(),
          IconButton(onPressed: onClose, icon: Icon(Icons.close_rounded, color: fg)),
        ]),
      ]),
    );
  }
}

class _Loading extends StatelessWidget {
  const _Loading();

  @override
  Widget build(BuildContext context) {
    return Stack(fit: StackFit.expand, children: [
      const ColoredBox(color: _red),
      const _Halftone(),
      Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          _Shadowed('2026', size: 90, fill: _yel),
          const SizedBox(height: 14),
          const SizedBox(width: 26, height: 26, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 3)),
          const SizedBox(height: 14),
          Text('Menyiapkan rekap tahunmu…', style: _inter(15)),
        ]),
      ),
    ]);
  }
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Stack(children: [
        Center(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(message, textAlign: TextAlign.center, style: _inter(15, w: FontWeight.w700)),
              const SizedBox(height: 16),
              FilledButton(onPressed: onRetry, child: const Text('Coba lagi')),
            ]),
          ),
        ),
        Positioned(
          right: 4,
          top: 4,
          child: IconButton(
            onPressed: () => Navigator.of(context).maybePop(),
            icon: const Icon(Icons.close_rounded, color: Colors.white),
          ),
        ),
      ]),
    );
  }
}

class _JoinPill extends StatelessWidget {
  const _JoinPill(this.d);

  final WrappedData d;

  @override
  Widget build(BuildContext context) {
    final j = d.joinedAt!;
    const m = ['', 'Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun', 'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des'];
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: _ink,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white, width: 2),
        boxShadow: const [BoxShadow(color: Color(0x59000000), offset: Offset(3, 3))],
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        const Icon(Icons.calendar_month_rounded, size: 16, color: Colors.white),
        const SizedBox(width: 6),
        Text('Bergabung ', style: _inter(12.5, w: FontWeight.w800)),
        Text('${j.day} ${m[j.month]} ${j.year}', style: _inter(12.5, color: _yel)),
        Text('  ·  ${_fmt(d.joinedDays)} hari', style: _inter(12.5, w: FontWeight.w800)),
      ]),
    );
  }
}

class _Sticker extends StatelessWidget {
  const _Sticker(this.text, {required this.bg, this.fg = _ink, this.rot = 0});

  final String text;
  final Color bg;
  final Color fg;
  final double rot;

  @override
  Widget build(BuildContext context) => Transform.rotate(
        angle: rot * math.pi / 180,
        child: _HardCard(
          color: bg,
          radius: 12,
          shadow: 4,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          child: Text(text, style: _inter(13, color: fg)),
        ),
      );
}

class _StatSticker extends StatelessWidget {
  const _StatSticker({required this.value, required this.label, required this.bg, this.rot = 0});

  final int value;
  final String label;
  final Color bg;
  final double rot;

  @override
  Widget build(BuildContext context) => Transform.rotate(
        angle: rot * math.pi / 180,
        child: _HardCard(
          color: bg,
          radius: 12,
          shadow: 4,
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 9),
          child: Column(children: [
            _CountUp(to: value.toDouble(), builder: (v) => Text(_fmt(v), style: _anton(30, color: _ink, height: 1))),
            const SizedBox(height: 2),
            FittedBox(child: Text(label, style: _inter(11, color: _ink))),
          ]),
        ),
      );
}

/// Kotak gaya komik: border hitam tebal + bayangan keras.
class _HardCard extends StatelessWidget {
  const _HardCard({required this.color, required this.child, this.radius = 16, this.shadow = 6, this.padding});

  final Color color;
  final Widget child;
  final double radius;
  final double shadow;
  final EdgeInsets? padding;

  @override
  Widget build(BuildContext context) => Container(
        padding: padding ?? const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(radius),
          border: Border.all(color: _ink, width: 3),
          boxShadow: [BoxShadow(color: _ink, offset: Offset(shadow, shadow))],
        ),
        child: child,
      );
}

class _Panel extends StatelessWidget {
  const _Panel({required this.color, required this.child});

  final Color color;
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: _ink, width: 4),
        ),
        child: child,
      );
}

class _HalfPanel extends StatelessWidget {
  const _HalfPanel({required this.color, required this.left});

  final Color color;
  final bool left;

  @override
  Widget build(BuildContext context) => ClipPath(
        clipper: _SlantClipper(left: left),
        child: DecoratedBox(
          decoration: BoxDecoration(color: color, border: Border.all(color: _ink, width: 4)),
        ),
      );
}

class _SlantClipper extends CustomClipper<Path> {
  const _SlantClipper({required this.left});

  final bool left;

  @override
  Path getClip(Size s) => left
      ? (Path()
        ..moveTo(0, 0)
        ..lineTo(s.width, 0)
        ..lineTo(s.width * .78, s.height)
        ..lineTo(0, s.height)
        ..close())
      : (Path()
        ..moveTo(s.width * .22, 0)
        ..lineTo(s.width, 0)
        ..lineTo(s.width, s.height)
        ..lineTo(0, s.height)
        ..close());

  @override
  bool shouldReclip(covariant _SlantClipper old) => old.left != left;
}

class _Poster extends StatelessWidget {
  const _Poster({required this.anime, required this.width, required this.rank, this.small = false});

  final WrappedAnime anime;
  final double width;
  final int rank;
  final bool small;

  @override
  Widget build(BuildContext context) {
    final url = anime.posterUrl;
    return Container(
      width: width,
      height: width * 1.4,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(small ? 7 : 10),
        border: Border.all(color: Colors.white, width: small ? 2.5 : 4),
        boxShadow: [BoxShadow(color: small ? const Color(0x73000000) : _red.withValues(alpha: .9), offset: Offset(small ? 3 : 8, small ? 3 : 8))],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(small ? 5 : 7),
        child: Stack(fit: StackFit.expand, children: [
          if (url != null && url.isNotEmpty)
            NetImage(url)
          else
            const DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(colors: [_red, Color(0xFF5A0A14)]))),
          Positioned(
            left: small ? 3 : 8,
            bottom: small ? -4 : -8,
            child: _Outline('$rank', size: small ? 26 : (width > 150 ? 72 : 52), stroke: _ink, fill: Colors.white, width: small ? 1.5 : 2, shadow: small ? 0 : 3),
          ),
        ]),
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.size, required this.color, required this.fg, required this.percent, required this.label});

  final double size;
  final Color color;
  final Color fg;
  final int percent;
  final String label;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        padding: EdgeInsets.all(size * .1),
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          border: Border.all(color: _ink, width: 3),
          boxShadow: const [BoxShadow(color: _ink, offset: Offset(5, 5))],
        ),
        child: FittedBox(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('$percent%', style: _anton(size * .2, color: fg, height: 1)),
            Text(label.toUpperCase(), style: _inter(size * .085, color: fg, height: 1.1)),
          ]),
        ),
      );
}

class _MonthBars extends StatelessWidget {
  const _MonthBars({required this.months, required this.best, required this.maxXp});

  final List<WrappedMonth> months;
  final int best;
  final int maxXp;

  @override
  Widget build(BuildContext context) {
    final byMonth = {for (final m in months) m.month: m.xp};
    // Tampilkan dari bulan pertama yang ada datanya sampai Desember.
    final first = months.isEmpty ? 9 : months.map((m) => m.month).reduce(math.min);
    final range = [for (var m = math.min(first, 9); m <= 12; m++) m];
    return Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
      for (final m in range)
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
              Expanded(
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: (byMonth[m] ?? 0) / maxXp),
                    duration: const Duration(milliseconds: 1100),
                    curve: Curves.easeOutCubic,
                    builder: (_, v, __) => FractionallySizedBox(
                      heightFactor: math.max(.04, v),
                      child: Container(
                        decoration: BoxDecoration(
                          color: m == best ? _red : const Color(0xFF2B2F3D),
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Text(_monthsShort[m], style: _inter(10, color: _ink)),
            ]),
          ),
        ),
    ]);
  }
}

// ---------------------------------------------------------------- teks

/// Teks Anton dengan bayangan keras.
class _Shadowed extends StatelessWidget {
  const _Shadowed(this.text, {required this.size, required this.fill, this.offset = 3});

  final String text;
  final double size;
  final Color fill;
  final double offset;

  @override
  Widget build(BuildContext context) => Text(
        text,
        style: _anton(size, color: fill).copyWith(shadows: [Shadow(color: _ink, offset: Offset(offset, offset))]),
      );
}

/// Teks Anton bergaris tepi (dengan isi opsional & bayangan keras).
class _Outline extends StatelessWidget {
  const _Outline(this.text, {required this.size, required this.stroke, this.fill, this.width = 2, this.shadow = 0});

  final String text;
  final double size;
  final Color stroke;
  final Color? fill;
  final double width;
  final double shadow;

  @override
  Widget build(BuildContext context) {
    final base = _anton(size);
    return Stack(children: [
      if (shadow > 0)
        Transform.translate(
          offset: Offset(shadow, shadow),
          child: Text(text, style: base.copyWith(color: _ink)),
        ),
      Text(
        text,
        style: base.copyWith(
          foreground: Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = width * 2
            ..strokeJoin = StrokeJoin.round
            ..color = stroke,
        ),
      ),
      if (fill != null) Text(text, style: base.copyWith(color: fill)),
    ]);
  }
}

class _CountUp extends StatelessWidget {
  const _CountUp({required this.to, required this.builder});

  final double to;
  final Widget Function(double v) builder;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: to),
        duration: const Duration(milliseconds: 1400),
        curve: Curves.easeOutCubic,
        builder: (_, v, __) => builder(v),
      );
}

// ---------------------------------------------------------------- animasi masuk

enum _PopKind { up, slam, left, right }

class _Pop extends StatelessWidget {
  const _Pop({required this.delay, required this.child, this.kind = _PopKind.up});

  final int delay;
  final Widget child;
  final _PopKind kind;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.of(context).disableAnimations) return child;
    final total = delay + 700;
    final start = delay / total;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: total),
      builder: (_, t, c) {
        final raw = ((t - start) / (1 - start)).clamp(0.0, 1.0).toDouble();
        final v = Curves.easeOutBack.transform(raw);
        final o = raw.clamp(0.0, 1.0).toDouble();
        final Widget moved = switch (kind) {
          _PopKind.up => Transform.translate(offset: Offset(0, 40 * (1 - v)), child: c),
          _PopKind.slam => Transform.scale(scale: 2.2 - 1.2 * v, child: c),
          _PopKind.left => Transform.translate(offset: Offset(-260 * (1 - v), 0), child: c),
          _PopKind.right => Transform.translate(offset: Offset(260 * (1 - v), 0), child: c),
        };
        return Opacity(opacity: o, child: moved);
      },
      child: child,
    );
  }
}

/// Naik-turun pelan berulang.
class _Bob extends StatefulWidget {
  const _Bob({required this.child, required this.enabled, this.phase = 0});

  final Widget child;
  final bool enabled;
  final double phase;

  @override
  State<_Bob> createState() => _BobState();
}

class _BobState extends State<_Bob> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(seconds: 3));

  @override
  void initState() {
    super.initState();
    if (widget.enabled) _c.repeat();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        builder: (_, c) => Transform.translate(
          offset: Offset(0, -6 * math.sin((_c.value + widget.phase) * 2 * math.pi)),
          child: c,
        ),
        child: widget.child,
      );
}

// =============================================================================
// Latar & ilustrasi (orisinal: torii, kota, sakura, bulan, bintang)
// =============================================================================

class _Halftone extends StatelessWidget {
  const _Halftone({this.opacity = 1});

  final double opacity;

  @override
  Widget build(BuildContext context) => IgnorePointer(child: CustomPaint(painter: _HalftonePainter(opacity)));
}

class _HalftonePainter extends CustomPainter {
  _HalftonePainter(this.opacity);

  final double opacity;

  @override
  void paint(Canvas canvas, Size s) {
    final p = Paint()..color = Colors.black.withValues(alpha: .2 * opacity);
    for (double y = 5; y < s.height; y += 10) {
      for (double x = 5; x < s.width; x += 10) {
        canvas.drawCircle(Offset(x, y), 1.6, p);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _HalftonePainter o) => o.opacity != opacity;
}

class _SpeedLines extends StatelessWidget {
  const _SpeedLines({required this.spin, required this.color});

  final Animation<double>? spin;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final paint = CustomPaint(painter: _RaysPainter(color, 40, .33), size: Size.infinite);
    if (spin == null) return IgnorePointer(child: paint);
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: spin!,
        builder: (_, c) => Transform.scale(scale: 1.8, child: Transform.rotate(angle: spin!.value * 2 * math.pi, child: c)),
        child: paint,
      ),
    );
  }
}

class _Rays extends StatelessWidget {
  const _Rays({required this.spin, required this.color});

  final Animation<double>? spin;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final paint = CustomPaint(painter: _RaysPainter(color, 20, .33, fade: true), size: Size.infinite);
    return IgnorePointer(
      child: Align(
        alignment: const Alignment(0, -.25),
        child: SizedBox(
          width: 700,
          height: 700,
          child: spin == null
              ? paint
              : AnimatedBuilder(
                  animation: spin!,
                  builder: (_, c) => Transform.rotate(angle: spin!.value * 4 * math.pi, child: c),
                  child: paint,
                ),
        ),
      ),
    );
  }
}

class _RaysPainter extends CustomPainter {
  _RaysPainter(this.color, this.count, this.fill, {this.fade = false});

  final Color color;
  final int count;
  final double fill;
  final bool fade;

  @override
  void paint(Canvas canvas, Size s) {
    final c = Offset(s.width / 2, s.height / 2);
    final r = math.max(s.width, s.height);
    final p = Paint()..color = color;
    if (fade) {
      p.shader = RadialGradient(colors: [color, color.withValues(alpha: 0)], stops: const [.2, .6])
          .createShader(Rect.fromCircle(center: c, radius: r / 2));
    }
    final step = 2 * math.pi / count;
    for (var i = 0; i < count; i++) {
      final a = i * step;
      final path = Path()
        ..moveTo(c.dx, c.dy)
        ..lineTo(c.dx + r * math.cos(a), c.dy + r * math.sin(a))
        ..lineTo(c.dx + r * math.cos(a + step * fill), c.dy + r * math.sin(a + step * fill))
        ..close();
      canvas.drawPath(path, p);
    }
  }

  @override
  bool shouldRepaint(covariant _RaysPainter o) => o.color != color;
}

class _Burst extends StatelessWidget {
  const _Burst({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) => Center(
        child: AspectRatio(
          aspectRatio: 1,
          child: ClipPath(clipper: _BurstClipper(), child: ColoredBox(color: color)),
        ),
      );
}

class _BurstClipper extends CustomClipper<Path> {
  @override
  Path getClip(Size s) {
    final c = Offset(s.width / 2, s.height / 2);
    final path = Path();
    const n = 12;
    for (var i = 0; i < n * 2; i++) {
      final r = (i.isEven ? .5 : .33) * s.width;
      final a = -math.pi / 2 + i * math.pi / n;
      final pt = Offset(c.dx + r * math.cos(a), c.dy + r * math.sin(a));
      i == 0 ? path.moveTo(pt.dx, pt.dy) : path.lineTo(pt.dx, pt.dy);
    }
    return path..close();
  }

  @override
  bool shouldReclip(covariant CustomClipper<Path> oldClipper) => false;
}

class _ToriiArt extends StatelessWidget {
  const _ToriiArt({required this.height, this.dark = false});

  final double height;
  final bool dark;

  @override
  Widget build(BuildContext context) =>
      IgnorePointer(child: SizedBox(height: height, width: double.infinity, child: CustomPaint(painter: _ToriiPainter(dark))));
}

class _ToriiPainter extends CustomPainter {
  _ToriiPainter(this.dark);

  final bool dark;

  @override
  void paint(Canvas canvas, Size s) {
    final k = s.width / 380;
    final sun = Paint()..color = _yel.withValues(alpha: dark ? .35 : .55);
    canvas.drawCircle(Offset(270 * k, s.height - 210 * k), 86 * k, sun);
    final p = Paint()..color = (dark ? _ink : const Color(0xFF7A0D1C)).withValues(alpha: dark ? .35 : .55);
    double y(double v) => s.height - (330 - v) * k;
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(190 * k, y(150), 160 * k, 14 * k), Radius.circular(4 * k)), p);
    canvas.drawRect(Rect.fromLTWH(200 * k, y(176), 140 * k, 10 * k), p);
    canvas.drawRect(Rect.fromLTWH(214 * k, y(160), 12 * k, 170 * k), p);
    canvas.drawRect(Rect.fromLTWH(314 * k, y(160), 12 * k, 170 * k), p);
    final m = Path()
      ..moveTo(0, s.height)
      ..lineTo(0, y(250))
      ..lineTo(40 * k, y(230))
      ..lineTo(60 * k, y(250))
      ..lineTo(90 * k, y(215))
      ..lineTo(120 * k, y(245))
      ..lineTo(150 * k, y(225))
      ..lineTo(190 * k, y(260))
      ..lineTo(190 * k, s.height)
      ..close();
    canvas.drawPath(m, p);
  }

  @override
  bool shouldRepaint(covariant _ToriiPainter o) => o.dark != dark;
}

class _SkylineArt extends StatelessWidget {
  const _SkylineArt();

  @override
  Widget build(BuildContext context) =>
      IgnorePointer(child: SizedBox(height: 220, width: double.infinity, child: CustomPaint(painter: _SkylinePainter())));
}

class _SkylinePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    final k = s.width / 380;
    final p = Paint()..color = const Color(0x29000000);
    double y(double v) => s.height - (220 - v) * k;
    for (final r in const [
      [0, 120, 40], [44, 90, 30], [78, 140, 34], [186, 110, 44], [234, 70, 28], [266, 130, 40], [310, 100, 34], [348, 150, 32],
    ]) {
      canvas.drawRect(Rect.fromLTWH(r[0] * k, y(r[1].toDouble()), r[2] * k, s.height), p);
    }
    canvas.drawPath(
      Path()
        ..moveTo(150 * k, s.height)
        ..lineTo(150 * k, y(70))
        ..lineTo(160 * k, y(70))
        ..lineTo(165 * k, y(20))
        ..lineTo(170 * k, y(70))
        ..lineTo(180 * k, y(70))
        ..lineTo(180 * k, s.height)
        ..close(),
      p,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _NeonCityArt extends StatelessWidget {
  const _NeonCityArt();

  @override
  Widget build(BuildContext context) =>
      IgnorePointer(child: SizedBox(height: 260, width: double.infinity, child: CustomPaint(painter: _NeonPainter())));
}

class _NeonPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    final k = s.width / 380;
    double y(double v) => s.height - (260 - v) * k;
    final body = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFF2A1030), _ink],
      ).createShader(Offset.zero & s);
    for (final r in const [
      [0, 120, 50], [54, 80, 40], [98, 140, 36], [138, 60, 46], [188, 110, 40], [232, 40, 38], [274, 130, 50], [328, 90, 52],
    ]) {
      canvas.drawRect(Rect.fromLTWH(r[0] * k, y(r[1].toDouble()), r[2] * k, s.height), body);
    }
    final red = Paint()..color = _red.withValues(alpha: .8);
    final cyan = Paint()..color = _cya.withValues(alpha: .7);
    for (final w in const [[62, 96], [74, 112], [146, 80], [160, 100], [240, 60], [252, 90], [336, 110]]) {
      canvas.drawRect(Rect.fromLTWH(w[0] * k, y(w[1].toDouble()), 6 * k, 4 * k), red);
    }
    for (final w in const [[104, 160], [196, 130], [284, 150], [350, 140]]) {
      canvas.drawRect(Rect.fromLTWH(w[0] * k, y(w[1].toDouble()), 6 * k, 4 * k), cyan);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _HillArt extends StatelessWidget {
  const _HillArt();

  @override
  Widget build(BuildContext context) =>
      IgnorePointer(child: SizedBox(height: 120, width: double.infinity, child: CustomPaint(painter: _HillPainter())));
}

class _HillPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    final w = s.width, h = s.height;
    final path = Path()
      ..moveTo(0, h)
      ..lineTo(0, h * .58)
      ..quadraticBezierTo(w * .16, h * .25, w * .32, h * .58)
      ..quadraticBezierTo(w * .48, h * .9, w * .63, h * .5)
      ..quadraticBezierTo(w * .8, h * .2, w, h * .42)
      ..lineTo(w, h)
      ..close();
    canvas.drawPath(path, Paint()..color = const Color(0xB34A1FB0));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _Moon extends StatelessWidget {
  const _Moon({required this.size, required this.cut});

  final double size;
  final Color cut;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: size,
        height: size,
        child: Stack(children: [
          Positioned.fill(child: Container(decoration: const BoxDecoration(color: Color(0xFFFFF6E6), shape: BoxShape.circle))),
          Positioned(
            left: size * .28,
            top: -size * .12,
            width: size * .9,
            height: size * .9,
            child: Container(decoration: BoxDecoration(color: cut, shape: BoxShape.circle)),
          ),
        ]),
      );
}

class _Stars extends StatelessWidget {
  const _Stars();

  @override
  Widget build(BuildContext context) => IgnorePointer(child: CustomPaint(painter: _StarsPainter(), size: Size.infinite));
}

class _StarsPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    final rnd = math.Random(7);
    final p = Paint()..color = Colors.white;
    for (var i = 0; i < 70; i++) {
      p.color = Colors.white.withValues(alpha: .35 + rnd.nextDouble() * .6);
      canvas.drawCircle(Offset(rnd.nextDouble() * s.width, rnd.nextDouble() * s.height), .6 + rnd.nextDouble() * 1.1, p);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _NightBg extends StatelessWidget {
  const _NightBg();

  @override
  Widget build(BuildContext context) => const Stack(fit: StackFit.expand, children: [ColoredBox(color: _ink), _Stars()]);
}

class _SakuraBranch extends StatelessWidget {
  const _SakuraBranch();

  @override
  Widget build(BuildContext context) =>
      IgnorePointer(child: SizedBox(width: 260, height: 200, child: CustomPaint(painter: _BranchPainter())));
}

class _BranchPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    final wood = Paint()
      ..color = const Color(0xFF5A2A3A)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(
      Path()
        ..moveTo(260, 20)
        ..quadraticBezierTo(180, 40, 130, 90)
        ..quadraticBezierTo(100, 120, 40, 130),
      wood..strokeWidth = 8,
    );
    canvas.drawPath(
      Path()
        ..moveTo(170, 55)
        ..quadraticBezierTo(150, 20, 120, 18),
      wood..strokeWidth = 5,
    );
    final white = Paint()..color = Colors.white;
    final pink = Paint()..color = const Color(0xFFFFC2D9);
    for (final c in const [[120, 18, 9], [135, 95, 10], [60, 126, 9], [200, 40, 8], [95, 112, 7]]) {
      canvas.drawCircle(Offset(c[0].toDouble(), c[1].toDouble()), c[2].toDouble(), white);
    }
    for (final c in const [[112, 24, 8], [145, 88, 9], [48, 130, 8], [210, 34, 7], [160, 70, 8]]) {
      canvas.drawCircle(Offset(c[0].toDouble(), c[1].toDouble()), c[2].toDouble(), pink);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Kelopak sakura berjatuhan.
class _Petals extends StatefulWidget {
  const _Petals({required this.count});

  final int count;

  @override
  State<_Petals> createState() => _PetalsState();
}

class _PetalsState extends State<_Petals> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(seconds: 9))..repeat();
  late final List<List<double>> _p = () {
    final r = math.Random(widget.count);
    return [
      for (var i = 0; i < widget.count; i++)
        [r.nextDouble(), r.nextDouble(), .6 + r.nextDouble() * .7, 40 + r.nextDouble() * 90, .7 + r.nextDouble() * .6, r.nextDouble() < .35 ? 1.0 : 0.0],
    ];
  }();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: RepaintBoundary(
          child: CustomPaint(painter: _PetalPainter(_c, _p), size: Size.infinite),
        ),
      );
}

class _PetalPainter extends CustomPainter {
  _PetalPainter(this.t, this.petals) : super(repaint: t);

  final Animation<double> t;

  /// [x, fase, skala, geser, kecepatan, putih?]
  final List<List<double>> petals;

  @override
  void paint(Canvas canvas, Size s) {
    final pink = Paint()..color = const Color(0xE6FFC2D9);
    final white = Paint()..color = const Color(0xE6FFFFFF);
    for (final p in petals) {
      final v = (t.value * p[4] + p[1]) % 1.0;
      final x = p[0] * s.width * 1.1 - p[3] * v;
      final y = -20 + v * (s.height + 40);
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(v * 9);
      canvas.scale(p[2]);
      canvas.drawRRect(
        RRect.fromRectAndCorners(
          const Rect.fromLTWH(-6, -4.5, 12, 9),
          topLeft: const Radius.circular(9),
          bottomRight: const Radius.circular(9),
        ),
        p[5] > 0 ? white : pink,
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _PetalPainter o) => false;
}
