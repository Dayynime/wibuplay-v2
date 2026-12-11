import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../data/repository/story_repository.dart' show StoryKind;
import '../../../providers.dart';
import '../../components/app_toast.dart';
import '../../redesign/z_kit.dart';
import '../story/story_widgets.dart' show storyFeedProvider, storyRepositoryProvider;
import 'streak_art.dart';

/// Tema gambar yang dibagikan.
enum StreakShareTheme { sunset, neon, imut, samudra }

extension on StreakShareTheme {
  String get label => switch (this) {
        StreakShareTheme.sunset => 'Sunset',
        StreakShareTheme.neon => 'Neon',
        StreakShareTheme.imut => 'Imut',
        StreakShareTheme.samudra => 'Samudra',
      };

  Gradient get swatch => switch (this) {
        StreakShareTheme.sunset => const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFFFFB01F), Color(0xFFFF2D87), Color(0xFF8A2BE2)]),
        StreakShareTheme.neon => const RadialGradient(
            center: Alignment(0, -.4), colors: [Color(0xFF9146FF), Color(0xFF120626)]),
        StreakShareTheme.imut => const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFFFFD6E8), Color(0xFFFFF1C9)]),
        StreakShareTheme.samudra => const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF7FE8FF), Color(0xFF2F8BFF), Color(0xFF3A2BB8)]),
      };
}

/// Data yang tampil di gambar.
class StreakShareData {
  const StreakShareData({
    required this.count,
    required this.doneToday,
    required this.myName,
    required this.otherName,
    this.myAvatar,
    this.otherAvatar,
  });

  final int count;
  final bool doneToday;
  final String myName;
  final String otherName;
  final String? myAvatar;
  final String? otherAvatar;

  int get tier => count >= 100 ? 3 : count >= 30 ? 2 : count >= 10 ? 1 : 0;
}

Future<void> openStreakShare(
  NavigatorState nav, {
  required int count,
  required bool doneToday,
  required String otherName,
  String? otherAvatar,
}) {
  return nav.push<void>(MaterialPageRoute(
    builder: (_) => StreakShareScreen(
      count: count,
      doneToday: doneToday,
      otherName: otherName,
      otherAvatar: otherAvatar,
    ),
  ));
}

// ================================================================== layar

class StreakShareScreen extends ConsumerStatefulWidget {
  const StreakShareScreen({
    super.key,
    required this.count,
    required this.doneToday,
    required this.otherName,
    this.otherAvatar,
  });

  final int count;
  final bool doneToday;
  final String otherName;
  final String? otherAvatar;

  @override
  ConsumerState<StreakShareScreen> createState() => _StreakShareScreenState();
}

class _StreakShareScreenState extends ConsumerState<StreakShareScreen> {
  final PageController _page = PageController(viewportFraction: .8);
  final List<GlobalKey> _keys = List.generate(StreakShareTheme.values.length, (_) => GlobalKey());
  int _index = 0;
  bool _busy = false;
  final Set<String> _precached = {};

  @override
  void dispose() {
    _page.dispose();
    super.dispose();
  }

  String get _myUid => ref.read(authRepositoryProvider).currentUser?.uid ?? '';

  StreakShareData? _last;

  StreakShareData _data() {
    final me = ref.watch(chatProfileProvider(_myUid)).valueOrNull;
    final name = me?.username.trim() ?? '';
    return StreakShareData(
      count: widget.count,
      doneToday: widget.doneToday,
      myName: name.isEmpty ? 'Aku' : name,
      otherName: widget.otherName,
      myAvatar: me?.avatarUrl,
      otherAvatar: widget.otherAvatar,
    );
  }

  Future<void> _precache(String? url) async {
    if (url == null || url.isEmpty || !_precached.add(url)) return;
    try {
      await precacheImage(CachedNetworkImageProvider(url), context);
    } catch (_) {}
  }

  /// Render kartu aktif jadi JPG 1080x1920.
  Future<File> _render() async {
    final d = _last;
    if (d == null) throw Exception('Gambar belum siap, coba lagi');
    await Future.wait([_precache(d.myAvatar), _precache(d.otherAvatar)]);
    try {
      await GoogleFonts.pendingFonts();
    } catch (_) {}
    await WidgetsBinding.instance.endOfFrame;
    final boundary = _keys[_index].currentContext?.findRenderObject();
    if (boundary is! RenderRepaintBoundary) throw Exception('Gambar belum siap, coba lagi');
    final image = await boundary.toImage(pixelRatio: 1080 / StreakShareCard.width);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    final w = image.width, h = image.height;
    image.dispose();
    if (bytes == null) throw Exception('Gagal membuat gambar');
    final jpg = await compute(_encodeJpg, _Raw(bytes.buffer.asUint8List(), w, h));
    final dir = await getTemporaryDirectory();
    final f = File('${dir.path}/api_streak_${DateTime.now().millisecondsSinceEpoch}.jpg');
    await f.writeAsBytes(jpg, flush: true);
    return f;
  }

  String get _caption =>
      'Api streak ${widget.count} hari bareng ${widget.otherName} di Zenime! Mana api streak-mu?';

  Future<void> _toStory() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final f = await _render();
      await ref.read(storyRepositoryProvider).create(
            kind: StoryKind.photo,
            body: 'Api streak ${widget.count} hari bareng ${widget.otherName}!',
            imagePath: f.path,
            width: 1080,
            height: 1920,
          );
      ref.invalidate(storyFeedProvider);
      if (!mounted) return;
      showAppToast(context, 'Terposting ke Story Zenime', kind: ToastKind.success);
      Navigator.of(context).pop();
    } catch (e) {
      if (mounted) showAppToast(context, e.toString().replaceFirst('Exception: ', ''), kind: ToastKind.error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _toOtherApps() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final f = await _render();
      await Share.shareXFiles([XFile(f.path, mimeType: 'image/jpeg')], text: _caption);
    } catch (e) {
      if (mounted) showAppToast(context, e.toString().replaceFirst('Exception: ', ''), kind: ToastKind.error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = _last = _data();
    _precache(data.myAvatar);
    _precache(data.otherAvatar);
    const themes = StreakShareTheme.values;

    return Scaffold(
      backgroundColor: const Color(0xFF0B0A12),
      body: SafeArea(
        child: Column(
          children: [
            Row(
              children: [
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded, color: Colors.white),
                ),
                Expanded(
                  child: Text('Pamerin Api Streak', style: ZFont.display(size: 17)),
                ),
                const SizedBox(width: 48),
              ],
            ),
            Expanded(
              child: PageView.builder(
                controller: _page,
                itemCount: themes.length,
                onPageChanged: (i) => setState(() => _index = i),
                itemBuilder: (context, i) => AnimatedScale(
                  scale: i == _index ? 1 : .9,
                  duration: const Duration(milliseconds: 200),
                  child: Center(
                    child: AspectRatio(
                      aspectRatio: 9 / 16,
                      child: Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(18),
                          boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 24, offset: Offset(0, 10))],
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(18),
                          child: FittedBox(
                            child: RepaintBoundary(
                              key: _keys[i],
                              child: StreakShareCard(theme: themes[i], data: data),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < themes.length; i++)
                  GestureDetector(
                    onTap: () => _page.animateToPage(i,
                        duration: const Duration(milliseconds: 280), curve: Curves.easeOutCubic),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: Column(
                        children: [
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 180),
                            width: 38,
                            height: 56,
                            decoration: BoxDecoration(
                              gradient: themes[i].swatch,
                              borderRadius: BorderRadius.circular(9),
                              border: Border.all(
                                color: i == _index ? Colors.white : Colors.white24,
                                width: i == _index ? 2.5 : 1.5,
                              ),
                              boxShadow: i == _index
                                  ? const [BoxShadow(color: Color(0xFFFF3D9A), spreadRadius: 2.5)]
                                  : null,
                            ),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            themes[i].label,
                            style: TextStyle(
                              color: i == _index ? Colors.white : Colors.white54,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
              child: Row(
                children: [
                  Expanded(
                    child: _ShareButton(
                      label: 'Story Zenime',
                      icon: Icons.auto_awesome_rounded,
                      primary: true,
                      busy: _busy,
                      onTap: _toStory,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _ShareButton(
                      label: 'WA / IG / TikTok',
                      icon: Icons.ios_share_rounded,
                      busy: _busy,
                      onTap: _toOtherApps,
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

class _ShareButton extends StatelessWidget {
  const _ShareButton({
    required this.label,
    required this.icon,
    required this.busy,
    required this.onTap,
    this.primary = false,
  });

  final String label;
  final IconData icon;
  final bool busy;
  final bool primary;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: busy ? .6 : 1,
      child: GestureDetector(
        onTap: busy ? null : onTap,
        child: Container(
          height: 52,
          decoration: BoxDecoration(
            gradient: primary ? const LinearGradient(colors: [Color(0xFFFFD25A), Color(0xFFFF9A3C)]) : null,
            color: primary ? null : Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: kStreakInk, width: 3),
            boxShadow: const [BoxShadow(color: Color(0xFF000000), offset: Offset(0, 4))],
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (busy)
                const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2.5, color: kStreakInk),
                )
              else
                Icon(icon, color: kStreakInk, size: 19),
              const SizedBox(width: 7),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: kStreakInk, fontWeight: FontWeight.w900, fontSize: 14),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Raw {
  const _Raw(this.rgba, this.w, this.h);
  final Uint8List rgba;
  final int w;
  final int h;
}

Uint8List _encodeJpg(_Raw r) {
  final im = img.Image.fromBytes(width: r.w, height: r.h, bytes: r.rgba.buffer, numChannels: 4);
  return img.encodeJpg(im, quality: 90);
}

// ================================================================== kartu 9:16

/// Gambar 360x640 (dirender 3x = 1080x1920).
class StreakShareCard extends StatelessWidget {
  const StreakShareCard({super.key, required this.theme, required this.data});

  static const double width = 360;
  static const double height = 640;

  final StreakShareTheme theme;
  final StreakShareData data;

  @override
  Widget build(BuildContext context) {
    final Widget child = switch (theme) {
      StreakShareTheme.sunset => _StickerCard(
          data: data,
          bg: const [Color(0xFFFFB01F), Color(0xFFFF5A3D), Color(0xFFFF2D87), Color(0xFF8A2BE2)],
          accent: const Color(0xFFFFE14D),
          heart: const Color(0xFFFF2D87),
        ),
      StreakShareTheme.samudra => _StickerCard(
          data: data,
          bg: const [Color(0xFF7FE8FF), Color(0xFF2FB5FF), Color(0xFF2F6BFF), Color(0xFF3A2BB8)],
          accent: const Color(0xFFFFE14D),
          heart: const Color(0xFFFF6FAE),
        ),
      StreakShareTheme.neon => _NeonCard(data: data),
      StreakShareTheme.imut => _ImutCard(data: data),
    };
    return MediaQuery(
      data: const MediaQueryData(textScaler: TextScaler.noScaling),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: SizedBox(width: width, height: height, child: child),
      ),
    );
  }
}

/// Foto profil; gagal/kosong -> huruf awal.
class _Avatar extends StatelessWidget {
  const _Avatar({required this.url, required this.label, required this.size, required this.color, this.radius});

  final String? url;
  final String label;
  final double size;
  final Color color;

  /// null = bulat.
  final double? radius;

  @override
  Widget build(BuildContext context) {
    final letter = Container(
      color: color,
      alignment: Alignment.center,
      child: Text(
        label.trim().isEmpty ? '?' : label.trim().characters.first.toUpperCase(),
        style: ZFont.display(size: size * .42, weight: FontWeight.w800),
      ),
    );
    final u = url;
    final pic = (u == null || u.isEmpty)
        ? letter
        : Image(
            image: CachedNetworkImageProvider(u),
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => letter,
            frameBuilder: (_, child, frame, sync) => frame == null && !sync ? letter : child,
          );
    return SizedBox.square(
      dimension: size,
      child: radius == null
          ? ClipOval(child: pic)
          : ClipRRect(borderRadius: BorderRadius.circular(radius!), child: pic),
    );
  }
}

/// Stiker foto: bingkai putih tebal + garis gelap + miring.
class _StickerAvatar extends StatelessWidget {
  const _StickerAvatar({required this.url, required this.label, required this.color, required this.angle, this.size = 92, this.round = false});

  final String? url;
  final String label;
  final Color color;
  final double angle;
  final double size;
  final bool round;

  @override
  Widget build(BuildContext context) {
    final r = round ? size : 22.0;
    return Transform.rotate(
      angle: angle * 3.14159 / 180,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(r),
          border: Border.all(color: kStreakInk, width: 3),
          boxShadow: const [BoxShadow(color: Color(0x33000000), offset: Offset(0, 8))],
        ),
        padding: const EdgeInsets.all(5),
        child: _Avatar(url: url, label: label, size: size - 16, color: color, radius: round ? null : r - 8),
      ),
    );
  }
}

/// Gelembung kata kecil.
class _Bubble extends StatelessWidget {
  const _Bubble(this.text, {required this.angle});

  final String text;
  final double angle;

  @override
  Widget build(BuildContext context) => Transform.rotate(
        angle: angle * 3.14159 / 180,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: kStreakInk, width: 2.5),
            boxShadow: const [BoxShadow(color: kStreakInk, offset: Offset(3, 3))],
          ),
          child: Text(text, style: const TextStyle(color: kStreakInk, fontSize: 11.5, fontWeight: FontWeight.w800)),
        ),
      );
}

/// Deretan 7 hari terakhir (api menyala = hari streak).
class _WeekRow extends StatelessWidget {
  const _WeekRow({required this.data, required this.labelColor});

  final StreakShareData data;
  final Color labelColor;

  static const _days = ['S', 'S', 'R', 'K', 'J', 'S', 'M']; // Senin..Minggu

  @override
  Widget build(BuildContext context) {
    final today = DateTime.now().toUtc().add(const Duration(hours: 7));
    // Hari yang menyala dihitung mundur dari hari ini (atau kemarin kalau hari ini belum).
    final lastLit = data.doneToday ? 6 : 5;
    final lit = data.count.clamp(0, lastLit + 1);
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        for (var i = 0; i < 7; i++)
          Builder(builder: (_) {
            final d = today.subtract(Duration(days: 6 - i));
            final on = i <= lastLit && i > lastLit - lit;
            return SizedBox(
              width: 40,
              child: Column(
                children: [
                  Opacity(opacity: on ? 1 : .35, child: StreakFire(size: 30, tier: data.tier, grey: !on, face: false)),
                  const SizedBox(height: 3),
                  Text(
                    _days[d.weekday - 1],
                    style: TextStyle(color: labelColor, fontSize: 10, fontWeight: FontWeight.w800),
                  ),
                ],
              ),
            );
          }),
      ],
    );
  }
}

/// Kartu ajakan di bawah gambar.
class _Footer extends StatelessWidget {
  const _Footer({this.neon = false});

  final bool neon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        color: neon ? const Color(0x24FFFFFF) : Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: neon ? Colors.white38 : kStreakInk, width: neon ? 2 : 3),
        boxShadow: [
          neon
              ? const BoxShadow(color: Color(0x559146FF), blurRadius: 20)
              : const BoxShadow(color: kStreakInk, offset: Offset(4, 4)),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              gradient: const LinearGradient(colors: [Color(0xFFFF3D6A), Color(0xFFE4344A)]),
              borderRadius: BorderRadius.circular(11),
              border: neon ? null : Border.all(color: kStreakInk, width: 2.5),
            ),
            child: Text('Z', style: ZFont.display(size: 20, weight: FontWeight.w800)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Mana api streak-mu?',
                  style: TextStyle(color: neon ? Colors.white : kStreakInk, fontSize: 13, fontWeight: FontWeight.w900),
                ),
                Text(
                  'Main bareng di Zenime',
                  style: TextStyle(
                    color: neon ? const Color(0xFFC9B8FF) : const Color(0xFF6A5A60),
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            decoration: BoxDecoration(
              color: neon ? Colors.white : kStreakInk,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              'Play Store',
              style: TextStyle(
                color: neon ? const Color(0xFF120626) : Colors.white,
                fontSize: 10.5,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

Widget _logo({Color main = Colors.white, Color accent = const Color(0xFFFFE14D), List<Shadow>? shadows}) => Text.rich(
      TextSpan(children: [
        const TextSpan(text: 'ZEN'),
        TextSpan(text: 'IME', style: TextStyle(color: accent)),
      ]),
      style: ZFont.display(size: 15, weight: FontWeight.w800, color: main, letterSpacing: 1.5)
          .copyWith(shadows: shadows),
    );

/// Tema "Sunset" & "Samudra": stiker tebal di atas gradasi cerah.
class _StickerCard extends StatelessWidget {
  const _StickerCard({required this.data, required this.bg, required this.accent, required this.heart});

  final StreakShareData data;
  final List<Color> bg;
  final Color accent;
  final Color heart;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: const Alignment(-.3, -1),
          end: const Alignment(.3, 1),
          colors: bg,
          stops: const [0, .38, .7, 1],
        ),
      ),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          const Positioned(left: -120, top: -60, width: 600, height: 600, child: StreakRays(color: Colors.white, opacity: .22)),
          Positioned.fill(
            child: StreakConfetti(
              colors: [Colors.white, accent, kStreakInk, const Color(0xFF7FE0FF), const Color(0xFF5DFF9D)],
              count: 80,
              avoid: const [Rect.fromLTRB(.05, .76, .95, 1)],
            ),
          ),
          Positioned(
            left: 18,
            right: 18,
            top: 22,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _logo(accent: accent, shadows: const [Shadow(color: kStreakInk, offset: Offset(2, 2))]),
                const StickerTag('API STREAK', bg: Colors.white, size: 12, angle: 4),
              ],
            ),
          ),
          Positioned(
            left: 22,
            top: 116,
            child: _StickerAvatar(url: data.myAvatar, label: data.myName, color: const Color(0xFFE4344A), angle: -9),
          ),
          Positioned(
            right: 22,
            top: 116,
            child: _StickerAvatar(url: data.otherAvatar, label: data.otherName, color: const Color(0xFF9146FF), angle: 8),
          ),
          const Positioned(left: 14, top: 84, child: _Bubble('spam chat tiap hari', angle: -6)),
          const Positioned(right: 16, top: 222, child: _Bubble('ga pernah bolos', angle: 5)),
          Positioned(
            left: 0,
            right: 0,
            top: 70,
            child: Center(
              child: DecoratedBox(
                decoration: const BoxDecoration(
                  boxShadow: [BoxShadow(color: Color(0x66FFFFFF), blurRadius: 40, spreadRadius: -10)],
                  shape: BoxShape.circle,
                ),
                child: StreakFire(size: 150, tier: data.tier),
              ),
            ),
          ),
          const Positioned(left: 130, top: 70, child: StreakSparkle(size: 24, color: Colors.white)),
          Positioned(left: 236, top: 90, child: StreakSparkle(size: 18, color: accent)),
          const Positioned(left: 40, top: 250, child: StreakSparkle(size: 18, color: Colors.white)),
          Positioned(left: 150, top: 240, child: StreakHeart(size: 24, color: heart, angle: -12)),
          Positioned(left: 196, top: 250, child: StreakHeart(size: 18, color: accent, angle: 14)),
          Positioned(
            left: 0,
            right: 0,
            top: 262,
            child: Center(child: StickerText('${data.count}', size: 140, strokeWidth: 14, shadow: 8)),
          ),
          Positioned(
            left: 0,
            right: 0,
            top: 420,
            child: Column(
              children: [
                StickerTag('HARI NONSTOP CHAT!',
                    bg: kStreakInk, fg: accent, border: Colors.white, shadowColor: Colors.white, size: 19, angle: -2),
                const SizedBox(height: 14),
                _NamesPill(data: data, amp: heart),
              ],
            ),
          ),
          Positioned(left: 22, right: 22, top: 560, child: _WeekRow(data: data, labelColor: Colors.white)),
          const Positioned(left: 20, right: 20, bottom: 22, child: _Footer()),
        ],
      ),
    );
  }
}

class _NamesPill extends StatelessWidget {
  const _NamesPill({required this.data, required this.amp});

  final StreakShareData data;
  final Color amp;

  @override
  Widget build(BuildContext context) => Container(
        constraints: const BoxConstraints(maxWidth: 300),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(99),
          border: Border.all(color: kStreakInk, width: 2.5),
        ),
        child: Text.rich(
          TextSpan(children: [
            TextSpan(text: data.myName),
            TextSpan(text: ' & ', style: TextStyle(color: amp)),
            TextSpan(text: data.otherName),
          ]),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(color: kStreakInk, fontSize: 14, fontWeight: FontWeight.w900),
        ),
      );
}

/// Tema "Neon": malam ungu bercahaya + lantai grid retro.
class _NeonCard extends StatelessWidget {
  const _NeonCard({required this.data});

  final StreakShareData data;

  @override
  Widget build(BuildContext context) {
    const pink = Color(0xFFFF3D9A);
    const cyan = Color(0xFF7FE0FF);
    Widget ring(String? url, String label, Color fill, Color edge) => Container(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: edge, width: 4),
            boxShadow: [BoxShadow(color: edge, blurRadius: 22)],
          ),
          child: _Avatar(url: url, label: label, size: 80, color: fill),
        );
    return Container(
      color: const Color(0xFF120626),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: const Alignment(0, -.45),
                  radius: .8,
                  colors: [const Color(0xFF9146FF).withValues(alpha: .7), const Color(0x00120626)],
                ),
              ),
            ),
          ),
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: const Alignment(-.8, .7),
                  radius: .6,
                  colors: [pink.withValues(alpha: .4), const Color(0x00120626)],
                ),
              ),
            ),
          ),
          const Positioned(left: 0, right: 0, top: 410, height: 230, child: CustomPaint(painter: _GridFloorPainter(pink))),
          const Positioned(left: -120, top: -120, width: 600, height: 600, child: StreakRays(color: Color(0xFFC79BFF), opacity: .25)),
          const Positioned.fill(
            child: StreakConfetti(
              colors: [Colors.white, pink, cyan, Color(0xFFC79BFF), Color(0xFFFFE14D)],
              count: 70,
              seed: 11,
              avoid: [Rect.fromLTRB(0, .6, 1, 1)],
            ),
          ),
          Positioned(
            left: 18,
            right: 18,
            top: 22,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _logo(accent: pink, shadows: const [Shadow(color: pink, blurRadius: 10)]),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(99),
                    border: Border.all(color: cyan, width: 2),
                    boxShadow: const [BoxShadow(color: Color(0x887FE0FF), blurRadius: 12)],
                  ),
                  child: const Text('API STREAK',
                      style: TextStyle(color: cyan, fontSize: 11, fontWeight: FontWeight.w900, letterSpacing: 2)),
                ),
              ],
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            top: 80,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                ring(data.myAvatar, data.myName, const Color(0xFFE4344A), pink),
                Transform.translate(
                  offset: const Offset(0, -8),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      boxShadow: [BoxShadow(color: kTierGlow[data.tier].withValues(alpha: .8), blurRadius: 40)],
                    ),
                    child: StreakFire(size: 124, tier: data.tier),
                  ),
                ),
                ring(data.otherAvatar, data.otherName, const Color(0xFF2FA8FF), cyan),
              ],
            ),
          ),
          const Positioned(left: 40, top: 80, child: StreakSparkle(size: 22, color: cyan)),
          const Positioned(left: 300, top: 74, child: StreakSparkle(size: 18, color: pink)),
          const Positioned(left: 286, top: 230, child: StreakSparkle(size: 22, color: Color(0xFFFFE14D))),
          Positioned(
            left: 0,
            right: 0,
            top: 250,
            child: Center(child: StickerText('${data.count}', size: 140, glow: const Color(0xFF9146FF))),
          ),
          Positioned(
            left: 0,
            right: 0,
            top: 410,
            child: Column(
              children: [
                Text(
                  'HARI NONSTOP CHAT',
                  style: ZFont.display(size: 22, weight: FontWeight.w800, color: const Color(0xFFFFE14D), letterSpacing: 3)
                      .copyWith(shadows: const [Shadow(color: Color(0xFFFFB11F), blurRadius: 14)]),
                ),
                const SizedBox(height: 10),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: Text.rich(
                    TextSpan(children: [
                      TextSpan(text: data.myName),
                      const TextSpan(text: '  x  ', style: TextStyle(color: pink)),
                      TextSpan(text: data.otherName),
                    ]),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Color(0xFFE6DCFF), fontSize: 14, fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
          ),
          Positioned(left: 22, right: 22, top: 500, child: _WeekRow(data: data, labelColor: const Color(0xFFE6DCFF))),
          const Positioned(left: 20, right: 20, bottom: 22, child: _Footer(neon: true)),
        ],
      ),
    );
  }
}

class _GridFloorPainter extends CustomPainter {
  const _GridFloorPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size s) {
    final p = Paint()
      ..strokeWidth = 1.5
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [color.withValues(alpha: .55), color.withValues(alpha: .08)],
      ).createShader(Offset.zero & s);
    // Garis mendatar makin rapat ke atas (perspektif).
    for (var i = 0; i < 12; i++) {
      final t = i / 11;
      final y = s.height * t * t;
      canvas.drawLine(Offset(0, y), Offset(s.width, y), p);
    }
    // Garis tegak menyebar dari titik hilang.
    final vx = s.width / 2;
    for (var i = -8; i <= 8; i++) {
      canvas.drawLine(Offset(vx + i * 14, 0), Offset(vx + i * 90, s.height), p);
    }
  }

  @override
  bool shouldRepaint(_GridFloorPainter o) => false;
}

/// Tema "Imut": pastel, awan, hati.
class _ImutCard extends StatelessWidget {
  const _ImutCard({required this.data});

  final StreakShareData data;

  @override
  Widget build(BuildContext context) {
    const pink = Color(0xFFFF3D9A);
    const soft = Color(0xFFFF8CC6);
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFFFE0EF), Color(0xFFFFD6E8), Color(0xFFFFF1C9)],
          stops: [0, .45, 1],
        ),
      ),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          const Positioned.fill(child: CustomPaint(painter: _DotsPainter())),
          const Positioned(left: -120, top: -130, width: 600, height: 600, child: StreakRays(color: Colors.white, opacity: .6)),
          const Positioned.fill(
            child: StreakConfetti(
              colors: [soft, Color(0xFFFFD25A), Color(0xFF7FE0FF), Color(0xFFB28CFF), Color(0xFF5DD39E)],
              count: 60,
              seed: 5,
              avoid: [Rect.fromLTRB(.05, .78, .95, 1)],
            ),
          ),
          const Positioned(left: -20, top: 170, child: StreakCloud(width: 110)),
          const Positioned(right: -14, top: 60, child: StreakCloud(width: 90)),
          const Positioned(right: -20, top: 470, child: StreakCloud(width: 100)),
          Positioned(
            left: 18,
            right: 18,
            top: 22,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _logo(main: kStreakInk, accent: pink),
                const StickerTag('API STREAK', bg: soft, fg: Colors.white, size: 12, angle: -4),
              ],
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            top: 70,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                _StickerAvatar(
                    url: data.myAvatar, label: data.myName, color: const Color(0xFFE4344A), angle: -8, size: 78, round: true),
                const SizedBox(width: 4),
                StreakFire(size: 124, tier: data.tier),
                const SizedBox(width: 4),
                _StickerAvatar(
                    url: data.otherAvatar, label: data.otherName, color: const Color(0xFF9146FF), angle: 8, size: 78, round: true),
              ],
            ),
          ),
          const Positioned(left: 36, top: 70, child: StreakHeart(size: 28, color: pink, angle: -14)),
          const Positioned(left: 300, top: 170, child: StreakHeart(size: 24, color: Color(0xFFFFD25A), angle: 12)),
          const Positioned(left: 160, top: 52, child: StreakHeart(size: 18, color: soft, angle: 8)),
          const Positioned(left: 70, top: 232, child: StreakSparkle(size: 20, color: Color(0xFFFFD25A))),
          const Positioned(left: 276, top: 246, child: StreakSparkle(size: 18, color: soft)),
          Positioned(
            left: 0,
            right: 0,
            top: 222,
            child: Center(child: StickerText('${data.count}', size: 124, fill: pink, strokeWidth: 12, shadow: 7)),
          ),
          Positioned(
            left: 0,
            right: 0,
            top: 362,
            child: Column(
              children: [
                const StickerTag('hari nempel terus!', bg: Colors.white, size: 16, angle: 2),
                const SizedBox(height: 12),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: Text(
                    '${data.myName} & ${data.otherName}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Color(0xFF7A3A5A), fontSize: 14, fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ),
          ),
          Positioned(left: 22, right: 22, top: 470, child: _WeekRow(data: data, labelColor: const Color(0xFF7A3A5A))),
          const Positioned(left: 20, right: 20, bottom: 22, child: _Footer()),
        ],
      ),
    );
  }
}

class _DotsPainter extends CustomPainter {
  const _DotsPainter();

  @override
  void paint(Canvas canvas, Size s) {
    final p = Paint()..color = const Color(0x33FF8CC6);
    for (double y = 11; y < s.height; y += 22) {
      for (double x = 11; x < s.width; x += 22) {
        canvas.drawCircle(Offset(x, y), 2.6, p);
      }
    }
  }

  @override
  bool shouldRepaint(_DotsPainter o) => false;
}
