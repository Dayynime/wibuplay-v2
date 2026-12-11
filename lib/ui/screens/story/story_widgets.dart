import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../data/repository/story_repository.dart';
import '../../../providers.dart';
import '../../app_routes.dart';
import '../../components/friend_avatar.dart';
import '../../components/net_image.dart';
import 'story_composer_screen.dart';
import 'story_viewer_screen.dart';
import '../event/event_widgets.dart' show EventCountdownCircle;

final storyRepositoryProvider = Provider<StoryRepository>(
  (ref) => StoryRepository(ref.watch(supabaseDioProvider)),
);

/// Daftar orang yang punya story aktif (diri sendiri dulu, lalu belum dilihat).
final storyFeedProvider = FutureProvider.autoDispose<List<StoryUser>>(
  (ref) => ref.watch(storyRepositoryProvider).feed(),
);

/// Warna latar story teks (index 0..7, sama dengan kolom `bg` di server).
const List<List<Color>> kStoryBackgrounds = [
  [Color(0xFFE4344A), Color(0xFF7A1030)],
  [Color(0xFF6D28D9), Color(0xFF1E1B4B)],
  [Color(0xFF2563EB), Color(0xFF0B1E4A)],
  [Color(0xFF0EA5A4), Color(0xFF053B3A)],
  [Color(0xFFF59E0B), Color(0xFF7A2E0B)],
  [Color(0xFFEC4899), Color(0xFF4A0D2E)],
  [Color(0xFF334155), Color(0xFF0B0E14)],
  [Color(0xFF16A34A), Color(0xFF06301A)],
];

const List<Color> _ringOn = [Color(0xFFE4344A), Color(0xFFFF8A3D), Color(0xFFFFC53D)];

String storyTimeAgo(DateTime t) {
  final d = DateTime.now().difference(t);
  if (d.inMinutes < 1) return 'baru saja';
  if (d.inMinutes < 60) return '${d.inMinutes} mnt lalu';
  return '${d.inHours} jam lalu';
}

/// Buka penampil story mulai dari [uid].
Future<void> openStoryViewer(BuildContext context, WidgetRef ref, List<StoryUser> users, String uid) async {
  final i = users.indexWhere((u) => u.uid == uid);
  if (i < 0) return;
  await Navigator.of(context).push<void>(fadeRoute(StoryViewerScreen(users: users, initialIndex: i)));
  ref.invalidate(storyFeedProvider);
}

Future<void> openStoryComposer(BuildContext context, WidgetRef ref) async {
  final ok = await Navigator.of(context).push<bool>(fadeRoute(const StoryComposerScreen()));
  if (ok == true) ref.invalidate(storyFeedProvider);
}

// ============================================================== baris story

/// Baris lingkaran story di Chat Global (di bawah tab, di atas pesan sematan).
class StoryBar extends ConsumerStatefulWidget {
  const StoryBar({super.key, required this.myUid, required this.myName, required this.myAvatarUrl});

  final String myUid;
  final String myName;
  final String? myAvatarUrl;

  @override
  ConsumerState<StoryBar> createState() => _StoryBarState();
}

class _StoryBarState extends ConsumerState<StoryBar> {
  Timer? _refresh;

  @override
  void initState() {
    super.initState();
    // Story baru dari orang lain ikut muncul tanpa harus keluar-masuk chat.
    _refresh = Timer.periodic(const Duration(minutes: 2), (_) {
      if (mounted) ref.invalidate(storyFeedProvider);
    });
  }

  @override
  void dispose() {
    _refresh?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.myUid.isEmpty) return const SizedBox.shrink();
    final blocked = ref.watch(blockedUsersProvider);
    final all = ref.watch(storyFeedProvider).valueOrNull ?? const <StoryUser>[];
    final users = all.where((u) => !blocked.contains(u.uid)).toList();
    final mine = users.where((u) => u.uid == widget.myUid).firstOrNull;
    final others = users.where((u) => u.uid != widget.myUid).toList();

    return Container(
      height: 92,
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: Colors.white.withValues(alpha: 0.06))),
      ),
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(10, 8, 10, 6),
        children: [
          // Festival Salju: hitung mundur ke 2027 (hilang sendiri di luar event).
          const EventCountdownCircle(),
          _StoryCircle(
            uid: widget.myUid,
            label: 'Story kamu',
            avatarUrl: widget.myAvatarUrl,
            name: widget.myName,
            ring: mine == null ? null : false,
            plus: true,
            onTap: () => mine == null
                ? openStoryComposer(context, ref)
                : openStoryViewer(context, ref, users, widget.myUid),
            onPlus: () => openStoryComposer(context, ref),
          ),
          for (final u in others)
            _StoryCircle(
              uid: u.uid,
              label: u.username,
              avatarUrl: u.avatarUrl,
              name: u.username,
              ring: u.unseen,
              onTap: () => openStoryViewer(context, ref, users, u.uid),
            ),
        ],
      ),
    );
  }
}

class _StoryCircle extends StatelessWidget {
  const _StoryCircle({
    required this.uid,
    required this.label,
    required this.avatarUrl,
    required this.name,
    required this.ring,
    required this.onTap,
    this.plus = false,
    this.onPlus,
  });

  final String uid;
  final String label;
  final String? avatarUrl;
  final String name;

  /// null = tanpa cincin, true = belum dilihat (berwarna), false = sudah dilihat.
  final bool? ring;
  final bool plus;
  final VoidCallback onTap;
  final VoidCallback? onPlus;

  @override
  Widget build(BuildContext context) {
    const size = 56.0;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: SizedBox(
        width: 68,
        child: Column(
          children: [
            SizedBox(
              width: size,
              height: size,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: ring == true ? const SweepGradient(colors: [..._ringOn, Color(0xFFE4344A)]) : null,
                        color: ring == false ? const Color(0x40FFFFFF) : null,
                      ),
                    ),
                  ),
                  Center(
                    child: Container(
                      width: size - 5,
                      height: size - 5,
                      decoration: const BoxDecoration(shape: BoxShape.circle, color: AppColors.backgroundDark),
                      alignment: Alignment.center,
                      child: FriendAvatar(url: avatarUrl, seed: uid, label: name, size: size - 10, framed: false),
                    ),
                  ),
                  if (plus)
                    Positioned(
                      right: -2,
                      bottom: -2,
                      child: GestureDetector(
                        onTap: onPlus ?? onTap,
                        child: Container(
                          width: 22,
                          height: 22,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: AppColors.accentViolet,
                            border: Border.all(color: AppColors.backgroundDark, width: 2.5),
                          ),
                          child: const Icon(Icons.add_rounded, size: 15, color: Colors.white),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 5),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: ring == true ? Colors.white : AppColors.textSecondary,
                fontSize: 11,
                fontWeight: ring == true ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================== isi story

/// Isi satu story (layar penuh). [onOpenAnime] dipanggil saat kartu anime diketuk.
class StoryContent extends StatelessWidget {
  const StoryContent({super.key, required this.story, this.onOpenAnime});

  final Story story;
  final VoidCallback? onOpenAnime;

  @override
  Widget build(BuildContext context) {
    final s = story;
    if (s.kind == StoryKind.photo) {
      final url = s.imageUrl;
      if (url == null) return StoryTextCard(text: s.body, bg: s.bg);
      return Stack(
        fit: StackFit.expand,
        children: [
          const ColoredBox(color: Colors.black),
          Center(child: NetImage(url, fit: BoxFit.contain)),
          if (s.body.isNotEmpty)
            Positioned(
              left: 0,
              right: 0,
              bottom: 150,
              child: Center(
                child: Container(
                  margin: const EdgeInsets.symmetric(horizontal: 20),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                  decoration: BoxDecoration(color: const Color(0xA6000000), borderRadius: BorderRadius.circular(12)),
                  child: Text(
                    s.body,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w600, height: 1.35),
                  ),
                ),
              ),
            ),
        ],
      );
    }
    return StoryAnimeCard(
      title: s.animeTitle ?? '',
      poster: s.animePoster,
      status: s.animeEp,
      rating: s.kind == StoryKind.rating ? s.rating : null,
      body: s.body,
      bg: s.bg,
      onTap: onOpenAnime,
    );
  }
}

class StoryTextCard extends StatelessWidget {
  const StoryTextCard({super.key, required this.text, required this.bg});

  final String text;
  final int bg;

  @override
  Widget build(BuildContext context) {
    final c = kStoryBackgrounds[bg.clamp(0, kStoryBackgrounds.length - 1)];
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: c),
      ),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 28),
          child: Text(
            text.isEmpty ? ' ' : text,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Colors.white,
              fontSize: text.length > 90 ? 22 : 28,
              fontWeight: FontWeight.w800,
              height: 1.3,
              shadows: const [Shadow(color: Color(0x66000000), blurRadius: 12)],
            ),
          ),
        ),
      ),
    );
  }
}

/// Kartu anime: poster besar di atas latar poster yang diburamkan.
class StoryAnimeCard extends StatelessWidget {
  const StoryAnimeCard({
    super.key,
    required this.title,
    required this.poster,
    required this.status,
    required this.rating,
    required this.body,
    required this.bg,
    this.onTap,
  });

  final String title;
  final String? poster;
  final String? status;
  final int? rating;
  final String body;
  final int bg;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = kStoryBackgrounds[bg.clamp(0, kStoryBackgrounds.length - 1)];
    final hasPoster = poster != null && poster!.isNotEmpty;
    final w = MediaQuery.sizeOf(context).width;
    return Stack(
      fit: StackFit.expand,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: c)),
        ),
        if (hasPoster)
          Opacity(
            opacity: 0.45,
            child: ImageFiltered(
              imageFilter: ui.ImageFilter.blur(sigmaX: 24, sigmaY: 24),
              child: NetImage(poster!),
            ),
          ),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0x55000000), Color(0x22000000), Color(0xAA000000)],
            ),
          ),
        ),
        SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(28, 70, 28, 150),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (status != null && status!.isNotEmpty && rating == null)
                    _pill(status!, const Color(0xFFE4344A)),
                  if (rating != null) _pill('Rating', const Color(0xFFF5B82E)),
                  const SizedBox(height: 14),
                  GestureDetector(
                    onTap: onTap,
                    child: Container(
                      width: w * 0.5,
                      height: w * 0.5 * 1.42,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        color: AppColors.surfaceVariantDark,
                        boxShadow: const [BoxShadow(color: Color(0x99000000), blurRadius: 30, offset: Offset(0, 14))],
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: hasPoster
                          ? NetImage(poster!)
                          : const Icon(Icons.movie_rounded, color: AppColors.textMuted, size: 48),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    title,
                    textAlign: TextAlign.center,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800, height: 1.25),
                  ),
                  if (rating != null) ...[
                    const SizedBox(height: 10),
                    StoryStars(value: rating!, size: 34),
                  ] else if (status != null && status!.contains('·')) ...[
                    const SizedBox(height: 4),
                    Text(status!.split('·').last.trim(), style: const TextStyle(color: Color(0xCCFFFFFF), fontSize: 13)),
                  ],
                  if (body.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    Text(
                      body,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w600, height: 1.35),
                    ),
                  ],
                  if (onTap != null) ...[
                    const SizedBox(height: 14),
                    GestureDetector(
                      onTap: onTap,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                        decoration: BoxDecoration(
                          color: const Color(0x33FFFFFF),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: const Color(0x55FFFFFF)),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.play_arrow_rounded, color: Colors.white, size: 18),
                            SizedBox(width: 4),
                            Text('Lihat anime', style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w700)),
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _pill(String text, Color c) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(999)),
        child: Text(
          text.split('·').first.trim().toUpperCase(),
          style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w900, letterSpacing: 1),
        ),
      );
}

class StoryStars extends StatelessWidget {
  const StoryStars({super.key, required this.value, this.size = 30, this.onChanged});

  final int value;
  final double size;
  final ValueChanged<int>? onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 1; i <= 5; i++)
          GestureDetector(
            onTap: onChanged == null ? null : () => onChanged!(i),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: Icon(
                i <= value ? Icons.star_rounded : Icons.star_outline_rounded,
                size: size,
                color: i <= value ? const Color(0xFFFFC53D) : const Color(0x88FFFFFF),
              ),
            ),
          ),
      ],
    );
  }
}

// ============================================================== balasan di DM

const String _replyTag = '↩️ Balas story';
final RegExp _replyRe = RegExp(r'^↩️ Balas story(?: “([^”\n]{0,80})”)?\n([\s\S]+)$');

String _snippetOf(Story s) {
  final t = switch (s.kind) {
    StoryKind.photo => s.body.isNotEmpty ? s.body : 'Foto',
    StoryKind.anime => s.animeTitle ?? 'Anime',
    StoryKind.rating => '${s.rating ?? 0}★ ${s.animeTitle ?? ''}',
  };
  final one = t.replaceAll(RegExp(r'\s+'), ' ').replaceAll('”', '"').trim();
  return one.length > 60 ? '${one.substring(0, 60)}…' : one;
}

/// Teks pesan DM untuk balasan story.
String storyReplyText(Story s, String text) => '$_replyTag “${_snippetOf(s)}”\n${text.trim()}';

bool isStoryReply(String message) => _replyRe.hasMatch(message);

/// Gelembung balasan story di chat teman.
class StoryReplyCard extends StatelessWidget {
  const StoryReplyCard({super.key, required this.message, required this.mine});

  final String message;
  final bool mine;

  @override
  Widget build(BuildContext context) {
    final m = _replyRe.firstMatch(message);
    if (m == null) return Text(message, style: const TextStyle(color: Colors.white, fontSize: 14));
    final quote = m.group(1);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(9, 6, 10, 6),
          decoration: BoxDecoration(
            color: const Color(0x26FFFFFF),
            borderRadius: BorderRadius.circular(8),
            border: const Border(left: BorderSide(color: Color(0xFFFF8A3D), width: 3)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                mine ? 'Kamu membalas story-nya' : 'Membalas story kamu',
                style: const TextStyle(color: Color(0xFFFFB27A), fontSize: 11, fontWeight: FontWeight.w800),
              ),
              if (quote != null && quote.isNotEmpty)
                Text(
                  quote,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Color(0xCCFFFFFF), fontSize: 12),
                ),
            ],
          ),
        ),
        const SizedBox(height: 5),
        Text(m.group(2)!, style: const TextStyle(color: Colors.white, fontSize: 14, height: 1.3)),
      ],
    );
  }
}
