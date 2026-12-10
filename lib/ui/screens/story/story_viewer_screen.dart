import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../data/repository/story_repository.dart';
import '../../../providers.dart';
import '../../app_routes.dart';
import '../../components/app_toast.dart';
import '../../components/friend_avatar.dart';
import '../../glass/glass.dart';
import '../chat/chat_mute.dart' show canChatMuteProvider;
import '../detail/detail_screen.dart';
import '../profile/public_profile_screen.dart';
import 'story_widgets.dart';

const Duration _kStoryDuration = Duration(seconds: 6);

/// Penampil story layar penuh. Geser kiri/kanan = ganti orang,
/// ketuk kiri/kanan = story sebelumnya/berikutnya, tahan = jeda.
class StoryViewerScreen extends ConsumerStatefulWidget {
  const StoryViewerScreen({super.key, required this.users, required this.initialIndex});

  final List<StoryUser> users;
  final int initialIndex;

  @override
  ConsumerState<StoryViewerScreen> createState() => _StoryViewerScreenState();
}

class _StoryViewerScreenState extends ConsumerState<StoryViewerScreen> {
  late final PageController _pages = PageController(initialPage: widget.initialIndex);
  late int _page = widget.initialIndex;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _next() {
    if (_page >= widget.users.length - 1) {
      Navigator.of(context).maybePop();
    } else {
      _pages.nextPage(duration: const Duration(milliseconds: 320), curve: Curves.easeOutCubic);
    }
  }

  void _prev() {
    if (_page > 0) _pages.previousPage(duration: const Duration(milliseconds: 320), curve: Curves.easeOutCubic);
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: Colors.black,
        resizeToAvoidBottomInset: true,
        body: PageView.builder(
          controller: _pages,
          itemCount: widget.users.length,
          onPageChanged: (i) => setState(() => _page = i),
          itemBuilder: (context, i) => _UserStories(
            key: ValueKey(widget.users[i].uid),
            user: widget.users[i],
            active: i == _page,
            onNextUser: _next,
            onPrevUser: _prev,
          ),
        ),
      ),
    );
  }
}

class _UserStories extends ConsumerStatefulWidget {
  const _UserStories({
    super.key,
    required this.user,
    required this.active,
    required this.onNextUser,
    required this.onPrevUser,
  });

  final StoryUser user;
  final bool active;
  final VoidCallback onNextUser;
  final VoidCallback onPrevUser;

  @override
  ConsumerState<_UserStories> createState() => _UserStoriesState();
}

class _UserStoriesState extends ConsumerState<_UserStories> with SingleTickerProviderStateMixin {
  late final AnimationController _t = AnimationController(vsync: this, duration: _kStoryDuration)
    ..addStatusListener((s) {
      if (s == AnimationStatus.completed) _go(1);
    });
  final _reply = TextEditingController();
  final _replyFocus = FocusNode();
  List<Story>? _stories;
  String? _error;
  int _i = 0;
  bool _held = false;
  bool _sending = false;
  bool _sheetOpen = false;

  String get _myUid => ref.read(authRepositoryProvider).currentUser?.uid ?? '';
  bool get _mine => widget.user.uid == _myUid;

  @override
  void initState() {
    super.initState();
    _replyFocus.addListener(() {
      if (mounted) setState(() {});
      _sync();
    });
    _load();
  }

  @override
  void didUpdateWidget(_UserStories old) {
    super.didUpdateWidget(old);
    if (old.active != widget.active) _sync();
  }

  @override
  void dispose() {
    _t.dispose();
    _reply.dispose();
    _replyFocus.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final list = await ref.read(storyRepositoryProvider).ofUser(widget.user.uid);
      if (!mounted) return;
      if (list.isEmpty) {
        setState(() => _error = 'Story ini sudah tidak ada');
        return;
      }
      // Mulai dari story pertama yang belum dilihat.
      final first = list.indexWhere((s) => !s.seen);
      setState(() {
        _stories = list;
        _i = first < 0 ? 0 : first;
      });
      _show();
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  /// Jalan hanya kalau halaman aktif, tidak ditahan, tidak mengetik, tidak ada sheet.
  void _sync() {
    if (!mounted) return;
    final run = widget.active && !_held && !_replyFocus.hasFocus && !_sheetOpen && _stories != null;
    if (run && !_t.isAnimating) {
      _t.forward();
    } else if (!run && _t.isAnimating) {
      _t.stop();
    }
    if (widget.active && _stories != null) _markSeen();
  }

  void _show() {
    _t.value = 0;
    _sync();
  }

  void _markSeen() {
    final s = _stories?[_i];
    if (s == null || s.seen) return;
    s.seen = true;
    if (!_mine) ref.read(storyRepositoryProvider).view(s.id);
  }

  void _go(int d) {
    final list = _stories;
    if (list == null) return;
    final n = _i + d;
    if (n < 0) {
      widget.onPrevUser();
      _show();
      return;
    }
    if (n >= list.length) {
      widget.onNextUser();
      return;
    }
    setState(() => _i = n);
    _show();
  }

  Future<void> _withPause(Future<void> Function() f) async {
    _sheetOpen = true;
    _sync();
    try {
      await f();
    } finally {
      _sheetOpen = false;
      _sync();
    }
  }

  Future<void> _react(Story s, String e) async {
    final prev = s.myReaction;
    setState(() => s.myReaction = e);
    HapticFeedback.lightImpact();
    try {
      await ref.read(storyRepositoryProvider).react(s.id, e);
    } catch (err) {
      if (!mounted) return;
      setState(() => s.myReaction = prev);
      showAppToast(context, err.toString(), kind: ToastKind.error);
    }
  }

  Future<void> _sendReply(Story s) async {
    final text = _reply.text.trim();
    if (text.isEmpty || _sending) return;
    final me = _myUid;
    if (me.isEmpty) {
      showAppToast(context, 'Masuk dulu untuk membalas', kind: ToastKind.warning);
      return;
    }
    setState(() => _sending = true);
    try {
      await ref.read(privateChatRepositoryProvider).send(
            myUid: me,
            otherUid: widget.user.uid,
            text: storyReplyText(s, text),
          );
      if (!mounted) return;
      _reply.clear();
      _replyFocus.unfocus();
      showAppToast(context, 'Balasan terkirim ke chat ${widget.user.username}', kind: ToastKind.success);
    } catch (e) {
      if (!mounted) return;
      final m = e.toString().replaceFirst('Exception: ', '');
      showAppToast(context, m.isEmpty ? 'Gagal mengirim balasan' : m, kind: ToastKind.error);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _delete(Story s) async {
    await _withPause(() async {
      final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          backgroundColor: AppColors.surfaceDark,
          title: const Text('Hapus story?', style: TextStyle(color: Colors.white)),
          content: const Text('Story ini akan hilang untuk semua orang.', style: TextStyle(color: AppColors.textSecondary)),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Batal')),
            TextButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Hapus', style: TextStyle(color: AppColors.errorRed)),
            ),
          ],
        ),
      );
      if (ok != true || !mounted) return;
      try {
        await ref.read(storyRepositoryProvider).delete(s.id);
        if (!mounted) return;
        final list = [..._stories!]..removeAt(_i);
        if (list.isEmpty) {
          widget.onNextUser();
          return;
        }
        setState(() {
          _stories = list;
          _i = _i.clamp(0, list.length - 1);
        });
        _t.value = 0;
      } catch (e) {
        if (mounted) showAppToast(context, e.toString(), kind: ToastKind.error);
      }
    });
  }

  Future<void> _menu(Story s) async {
    final canMod = ref.read(canChatMuteProvider).valueOrNull == true;
    await _withPause(() async {
      final pick = await showGlassSheet<String>(
        context: context,
        backgroundColor: AppColors.surfaceDark,
        builder: (c) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (!_mine)
                ListTile(
                  leading: const Icon(Icons.person_rounded, color: Colors.white),
                  title: const Text('Lihat profil', style: TextStyle(color: Colors.white)),
                  onTap: () => Navigator.pop(c, 'profile'),
                ),
              if (_mine || canMod)
                ListTile(
                  leading: const Icon(Icons.delete_outline_rounded, color: AppColors.errorRed),
                  title: Text(_mine ? 'Hapus story' : 'Hapus story (moderator)',
                      style: const TextStyle(color: AppColors.errorRed)),
                  onTap: () => Navigator.pop(c, 'delete'),
                ),
            ],
          ),
        ),
      );
      if (!mounted) return;
      if (pick == 'profile') await openPublicProfile(context, widget.user.uid);
      if (pick == 'delete') await _delete(s);
    });
  }

  Future<void> _viewers(Story s) async {
    await _withPause(() => showGlassSheet<void>(
          context: context,
          isScrollControlled: true,
          backgroundColor: AppColors.surfaceDark,
          builder: (_) => _ViewersSheet(story: s),
        ));
  }

  void _openAnime(Story s) {
    final id = s.animeId;
    if (id == null || id.isEmpty) return;
    _withPause(() async {
      final nav = Navigator.of(context);
      await nav.push<void>(fadeRoute(DetailScreen(
        movieId: id,
        onBackClick: () => nav.maybePop(),
        onWatchEpisode: (m, e) => openPlayer(context, m, e),
      )));
    });
  }

  @override
  Widget build(BuildContext context) {
    final list = _stories;
    final top = MediaQuery.paddingOf(context).top;
    if (list == null) {
      return Center(
        child: _error != null
            ? Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(_error!, style: const TextStyle(color: Colors.white70)),
                  const SizedBox(height: 12),
                  TextButton(onPressed: widget.onNextUser, child: const Text('Lanjut')),
                ],
              )
            : const CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5),
      );
    }
    final s = list[_i];
    return Stack(
      fit: StackFit.expand,
      children: [
        // Isi + area ketuk.
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: (d) {
            if (_replyFocus.hasFocus) {
              _replyFocus.unfocus();
              return;
            }
            final w = MediaQuery.sizeOf(context).width;
            _go(d.localPosition.dx < w * 0.3 ? -1 : 1);
          },
          onLongPressStart: (_) {
            _held = true;
            _sync();
          },
          onLongPressEnd: (_) {
            _held = false;
            _sync();
          },
          onVerticalDragEnd: (d) {
            if ((d.primaryVelocity ?? 0) > 400) Navigator.of(context).maybePop();
          },
          child: StoryContent(
            key: ValueKey(s.id),
            story: s,
            onOpenAnime: (s.animeId?.isNotEmpty ?? false) ? () => _openAnime(s) : null,
          ),
        ),
        // Bar progres + kepala.
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          child: Container(
            padding: EdgeInsets.fromLTRB(10, top + 8, 6, 14),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0x99000000), Color(0x00000000)],
              ),
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    for (var k = 0; k < list.length; k++) ...[
                      if (k > 0) const SizedBox(width: 3),
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(2),
                          child: SizedBox(
                            height: 2.6,
                            child: k == _i
                                ? AnimatedBuilder(
                                    animation: _t,
                                    builder: (_, __) => LinearProgressIndicator(
                                      value: _t.value,
                                      backgroundColor: const Color(0x55FFFFFF),
                                      valueColor: const AlwaysStoppedAnimation(Colors.white),
                                    ),
                                  )
                                : ColoredBox(color: k < _i ? Colors.white : const Color(0x55FFFFFF)),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    GestureDetector(
                      onTap: () => _withPause(() => openPublicProfile(context, widget.user.uid)),
                      child: Row(
                        children: [
                          FriendAvatar(
                            url: widget.user.avatarUrl,
                            seed: widget.user.uid,
                            label: widget.user.username,
                            size: 34,
                            framed: false,
                          ),
                          const SizedBox(width: 9),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              ConstrainedBox(
                                constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.5),
                                child: Text(
                                  _mine ? 'Story kamu' : widget.user.username,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w800),
                                ),
                              ),
                              Text(storyTimeAgo(s.createdAt),
                                  style: const TextStyle(color: Color(0xCCFFFFFF), fontSize: 11.5)),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      onPressed: () => _menu(s),
                      icon: const Icon(Icons.more_vert_rounded, color: Colors.white),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(context).maybePop(),
                      icon: const Icon(Icons.close_rounded, color: Colors.white),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        // Bawah: reaksi + balas (orang lain) atau jumlah penonton (sendiri).
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: Container(
            padding: EdgeInsets.fromLTRB(12, 20, 12, MediaQuery.paddingOf(context).bottom + 10),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.bottomCenter,
                end: Alignment.topCenter,
                colors: [Color(0xB3000000), Color(0x00000000)],
              ),
            ),
            child: _mine ? _ownBar(s) : _otherBar(s),
          ),
        ),
      ],
    );
  }

  Widget _ownBar(Story s) {
    return Center(
      child: GestureDetector(
        onTap: () => _viewers(s),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: BoxDecoration(
            color: const Color(0x33FFFFFF),
            borderRadius: BorderRadius.circular(999),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.visibility_rounded, color: Colors.white, size: 18),
              const SizedBox(width: 6),
              Text('${s.viewCount ?? 0} dilihat',
                  style: const TextStyle(color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.w700)),
              if ((s.reactCount ?? 0) > 0) ...[
                const SizedBox(width: 10),
                const Icon(Icons.favorite_rounded, color: Color(0xFFFF6B81), size: 16),
                const SizedBox(width: 4),
                Text('${s.reactCount}',
                    style: const TextStyle(color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.w700)),
              ],
              const SizedBox(width: 4),
              const Icon(Icons.keyboard_arrow_up_rounded, color: Colors.white, size: 18),
            ],
          ),
        ),
      ),
    );
  }

  Widget _otherBar(Story s) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (!_replyFocus.hasFocus)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                for (final e in StoryRepository.reactions)
                  GestureDetector(
                    onTap: () => _react(s, e),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      padding: const EdgeInsets.all(7),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: s.myReaction == e ? const Color(0x55FFFFFF) : Colors.transparent,
                      ),
                      child: AnimatedScale(
                        scale: s.myReaction == e ? 1.2 : 1,
                        duration: const Duration(milliseconds: 180),
                        child: Text(e, style: const TextStyle(fontSize: 26)),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _reply,
                focusNode: _replyFocus,
                maxLength: 300,
                minLines: 1,
                maxLines: 3,
                style: const TextStyle(color: Colors.white, fontSize: 14),
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => _sendReply(s),
                decoration: InputDecoration(
                  counterText: '',
                  hintText: 'Balas ke chat ${widget.user.username}...',
                  hintStyle: const TextStyle(color: Color(0xAAFFFFFF), fontSize: 14),
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  filled: true,
                  fillColor: const Color(0x26FFFFFF),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(999),
                    borderSide: const BorderSide(color: Color(0x55FFFFFF)),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(999),
                    borderSide: const BorderSide(color: Color(0x55FFFFFF)),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(999),
                    borderSide: const BorderSide(color: Colors.white),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filled(
              onPressed: _sending ? null : () => _sendReply(s),
              style: IconButton.styleFrom(backgroundColor: AppColors.accentViolet),
              icon: _sending
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.send_rounded, color: Colors.white, size: 20),
            ),
          ],
        ),
      ],
    );
  }
}

class _ViewersSheet extends ConsumerStatefulWidget {
  const _ViewersSheet({required this.story});

  final Story story;

  @override
  ConsumerState<_ViewersSheet> createState() => _ViewersSheetState();
}

class _ViewersSheetState extends ConsumerState<_ViewersSheet> {
  late final Future<List<StoryViewer>> _f = ref.read(storyRepositoryProvider).viewers(widget.story.id);

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.7),
        child: FutureBuilder<List<StoryViewer>>(
          future: _f,
          builder: (context, snap) {
            final list = snap.data;
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 18, 20, 10),
                  child: Text(
                    list == null ? 'Yang melihat' : 'Dilihat ${list.length} orang',
                    style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w800),
                  ),
                ),
                if (snap.hasError)
                  Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(snap.error.toString(),
                        textAlign: TextAlign.center, style: const TextStyle(color: AppColors.textSecondary)),
                  )
                else if (list == null)
                  const Padding(
                    padding: EdgeInsets.all(28),
                    child: Center(child: CircularProgressIndicator(color: AppColors.accentViolet, strokeWidth: 2.5)),
                  )
                else if (list.isEmpty)
                  const Padding(
                    padding: EdgeInsets.fromLTRB(24, 12, 24, 32),
                    child: Text('Belum ada yang melihat story ini.',
                        textAlign: TextAlign.center, style: TextStyle(color: AppColors.textSecondary)),
                  )
                else
                  Flexible(
                    child: ListView.builder(
                      shrinkWrap: true,
                      itemCount: list.length,
                      itemBuilder: (context, i) {
                        final v = list[i];
                        return ListTile(
                          onTap: () => openPublicProfile(context, v.uid),
                          leading: FriendAvatar(url: v.avatarUrl, seed: v.uid, label: v.username, size: 38),
                          title: Text(v.username,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                          subtitle: Text(storyTimeAgo(v.at), style: const TextStyle(color: AppColors.textMuted, fontSize: 12)),
                          trailing: v.emoji == null ? null : Text(v.emoji!, style: const TextStyle(fontSize: 22)),
                        );
                      },
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}
