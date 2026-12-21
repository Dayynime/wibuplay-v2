import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/repository/safety_repository.dart' show ReportChannel;
import '../../../providers.dart';
import '../safety/safety_actions.dart';
import '../../../core/theme/app_colors.dart';
import '../gift/gift_premium_sheet.dart';
import '../../../data/models/friend_models.dart';
import '../../components/friend_avatar.dart';
import '../../components/swipe_to_reply.dart';
import 'private_chat_controller.dart';
import '../chess/chess_invite.dart';
import '../ludo/ludo_invite.dart';
import '../../../data/models/sticker_models.dart';
import '../sticker/sticker_widgets.dart';
import '../../glass/glass.dart';
import '../../components/game_badges.dart';
import '../../redesign/chat_kit.dart';
import '../../redesign/z_kit.dart';
import '../../components/user_name_text.dart';
import '../story/story_widgets.dart' show isStoryReply, StoryReplyCard;
import '../streak/streak_widgets.dart' show StreakHeaderPill, StreakLevelWatcher, StreakListBadge;

String _two(int n) => n.toString().padLeft(2, '0');

String _dmTime(PrivateMessage m) {
  final t = m.time;
  return t == null ? '' : '${_two(t.hour)}:${_two(t.minute)}';
}

/// Isi tab "Teman": daftar percakapan (kalau belum memilih chat) atau ruang
/// chat 1-lawan-1. Input bar selalu tampil di bawah, nonaktif dengan
/// placeholder "Pilih chat untuk lanjut percakapan" sampai user memilih teman
/// (port PrivateChatPane.kt).
class PrivateChatPane extends ConsumerStatefulWidget {
  const PrivateChatPane({
    super.key,
    required this.myUid,
    required this.onFriendProfileClick,
    this.myUsername = 'Kamu',
    this.myAvatarUrl,
  });

  final String myUid;

  /// Nama & foto sendiri (pesanku tampil lengkap seperti Chat Global).
  final String myUsername;
  final String? myAvatarUrl;
  final ValueChanged<String> onFriendProfileClick;

  @override
  ConsumerState<PrivateChatPane> createState() => _PrivateChatPaneState();
}

class _PrivateChatPaneState extends ConsumerState<PrivateChatPane> {
  final TextEditingController _input = TextEditingController();

  // Pencarian daftar chat (nama / ID). Obrolan yang ada difilter lokal;
  // pengguna lain (belum pernah chat) dicari ke server.
  final TextEditingController _search = TextEditingController();
  String _query = '';
  Timer? _searchDebounce;
  List<FriendSearchItem> _remote = const [];
  bool _remoteLoading = false;
  int _searchGen = 0;

  PrivateChatController get _controller => ref.read(privateChatControllerProvider.notifier);

  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      if (mounted) _controller.ensureStarted();
    });
  }

  @override
  void dispose() {
    _input.dispose();
    _search.dispose();
    _searchDebounce?.cancel();
    super.dispose();
  }

  void _onSearch(String v) {
    final q = v.trim();
    setState(() => _query = q);
    _searchDebounce?.cancel();
    if (q.isEmpty) {
      setState(() {
        _remote = const [];
        _remoteLoading = false;
      });
      return;
    }
    _searchDebounce = Timer(const Duration(milliseconds: 400), () => _searchRemote(q));
  }

  Future<void> _searchRemote(String q) async {
    final gen = ++_searchGen;
    setState(() => _remoteLoading = true);
    try {
      final page = await ref.read(friendRepositoryProvider).searchUsers(widget.myUid, q.replaceFirst('#', ''), limit: 20);
      if (!mounted || gen != _searchGen) return;
      setState(() {
        _remote = page.items;
        _remoteLoading = false;
      });
    } catch (_) {
      if (!mounted || gen != _searchGen) return;
      setState(() {
        _remote = const [];
        _remoteLoading = false;
      });
    }
  }

  void _clearSearch() {
    _search.clear();
    _onSearch('');
    FocusScope.of(context).unfocus();
  }

  bool _matches(FriendDisplay f, String q) {
    final lower = q.toLowerCase().replaceFirst('#', '');
    if (f.username.toLowerCase().contains(lower)) return true;
    final n = f.userNumber;
    return n != null && n.toString() == lower;
  }

  Widget _searchField() => Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 2),
        child: SizedBox(
          height: 42,
          child: TextField(
            controller: _search,
            onChanged: _onSearch,
            textInputAction: TextInputAction.search,
            style: const TextStyle(color: AppColors.textWhite, fontSize: 14),
            decoration: InputDecoration(
              hintText: 'Cari nama atau ID',
              hintStyle: const TextStyle(color: AppColors.textMuted, fontSize: 14),
              prefixIcon: const Icon(Icons.search_rounded, color: AppColors.textMuted, size: 20),
              suffixIcon: _query.isEmpty
                  ? null
                  : IconButton(
                      onPressed: _clearSearch,
                      icon: const Icon(Icons.close_rounded, color: AppColors.textMuted, size: 18),
                    ),
              filled: true,
              fillColor: AppColors.surfaceDark,
              contentPadding: EdgeInsets.zero,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide.none,
              ),
            ),
          ),
        ),
      );

  Future<void> _send() async {
    final text = _input.text;
    final ok = await _controller.sendMessage(text);
    if (ok) _input.clear();
  }

  /// Nama di kutipan reply: "Kamu" untuk pesan sendiri.
  String _author(String? senderUid, FriendDisplay friend) =>
      senderUid == widget.myUid ? 'Kamu' : friend.username;

  void _showActions(PrivateMessage m) {
    showGlassSheet<void>(
      context: context,
      backgroundColor: AppColors.surfaceDark,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.reply, color: AppColors.accentViolet),
              title: const Text('Balas', style: TextStyle(color: AppColors.textWhite)),
              onTap: () {
                Navigator.pop(ctx);
                _controller.setReplyTarget(m);
              },
            ),
            ListTile(
              leading: const Icon(Icons.copy, color: AppColors.accentViolet),
              title: const Text('Salin', style: TextStyle(color: AppColors.textWhite)),
              onTap: () {
                Navigator.pop(ctx);
                Clipboard.setData(ClipboardData(text: m.message));
              },
            ),
            if (m.senderUid != widget.myUid)
              ListTile(
                leading: const Icon(Icons.flag_outlined, color: AppColors.errorRed),
                title: const Text('Laporkan pesan', style: TextStyle(color: AppColors.textWhite)),
                onTap: () {
                  Navigator.pop(ctx);
                  final friend = ref.read(privateChatControllerProvider).selected;
                  showReportSheet(
                    context,
                    ref,
                    targetUid: m.senderUid,
                    targetName: friend?.username ?? 'Pengguna',
                    channel: ReportChannel.private,
                    messageId: m.id,
                    messageText: m.message,
                  );
                },
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(privateChatControllerProvider);

    ref.listen<String?>(privateChatControllerProvider.select((x) => x.sendError), (prev, next) {
      if (next == null) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(next)));
      _controller.clearSendError();
    });

    return Column(
      children: [
        Expanded(child: _buildContent(s)),
        if (s.replyTarget != null && s.selected != null)
          _ReplyPreviewBar(
            username: _author(s.replyTarget!.senderUid, s.selected!),
            message: stickerPreviewText(s.replyTarget!.message),
            onCancel: _controller.clearReplyTarget,
          ),
        _DmInputBar(
          controller: _input,
          enabled: s.selected != null &&
              !ref.watch(blockedUsersProvider).contains(s.selected!.firebaseUid),
          isSending: s.isSending,
          onSend: _send,
          onSticker: (t) => _controller.sendMessage(t),
        ),
      ],
    );
  }

  Widget _buildContent(PrivateChatState s) {
    final blocked = ref.watch(blockedUsersProvider);
    final selected = s.selected;
    if (selected != null && !blocked.contains(selected.firebaseUid)) {
      return _buildConversation(s, selected);
    }
    if (s.isLoading) {
      return const Center(
        child: CircularProgressIndicator(color: AppColors.accentViolet, strokeWidth: 3),
      );
    }
    if (s.error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                s.error!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.textSecondary),
              ),
              TextButton(
                onPressed: _controller.loadConversations,
                child: const Text('Coba lagi', style: TextStyle(color: AppColors.accentViolet)),
              ),
            ],
          ),
        ),
      );
    }
    final all = blocked.isEmpty
        ? s.conversations
        : s.conversations.where((c) => !blocked.contains(c.friend.firebaseUid)).toList();
    if (all.isEmpty && _query.isEmpty) {
      return Column(children: [_searchField(), const Expanded(child: _EmptyConversations())]);
    }
    final q = _query;
    final conversations = q.isEmpty ? all : all.where((c) => _matches(c.friend, q)).toList();
    final shown = conversations.map((c) => c.friend.firebaseUid).toSet();
    final others = q.isEmpty
        ? const <FriendSearchItem>[]
        : _remote.where((u) => !shown.contains(u.firebaseUid) && !blocked.contains(u.firebaseUid)).toList();

    return Column(
      children: [
        _searchField(),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            children: [
              for (final item in conversations)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _ConversationRow(
                    key: ValueKey(item.friend.friendshipId),
                    item: item,
                    onTap: () => _controller.openChat(item.friend),
                  ),
                ),
              if (q.isNotEmpty) ...[
                if (others.isNotEmpty || _remoteLoading)
                  const Padding(
                    padding: EdgeInsets.fromLTRB(4, 8, 4, 8),
                    child: Text(
                      'Pengguna lain',
                      style: TextStyle(color: AppColors.textMuted, fontSize: 12.5, fontWeight: FontWeight.w700),
                    ),
                  ),
                for (final u in others)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: _UserResultRow(
                      user: u,
                      onTap: () {
                        _clearSearch();
                        _controller.openPeer(u.firebaseUid);
                      },
                    ),
                  ),
                if (_remoteLoading)
                  const Padding(
                    padding: EdgeInsets.all(16),
                    child: Center(
                      child: SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(color: AppColors.accentViolet, strokeWidth: 2.5),
                      ),
                    ),
                  ),
                if (!_remoteLoading && conversations.isEmpty && others.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(28),
                    child: Text(
                      'Tidak ada yang cocok',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppColors.textSecondary),
                    ),
                  ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildConversation(PrivateChatState s, FriendDisplay friend) {
    final msgs = s.messages;
    return Column(
      children: [
        StreakLevelWatcher(
          key: ValueKey('streak-${friend.firebaseUid}'),
          myUid: widget.myUid,
          otherUid: friend.firebaseUid,
          otherName: friend.username,
          otherAvatar: friend.avatarUrl,
        ),
        Container(
          margin: const EdgeInsets.fromLTRB(12, 0, 12, 4),
          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
          decoration: BoxDecoration(
            color: AppColors.surfaceDark,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0x12FFFFFF)),
          ),
          child: Row(
            children: [
              IconButton(
                tooltip: 'Kembali ke daftar chat',
                onPressed: _controller.closeChat,
                icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
              ),
              Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => widget.onFriendProfileClick(friend.firebaseUid),
                  child: Row(
                    children: [
                      UserAvatar(
                        username: friend.username,
                        url: friend.avatarUrl,
                        size: 36,
                        frameUid: friend.firebaseUid,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            UserNameText(
                              uid: friend.firebaseUid,
                              name: friend.username,
                              style: ZFont.display(size: 15.5),
                              decoScale: .85,
                            ),
                            const Text(
                              'Chat pribadi · ketuk untuk lihat profil',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: AppColors.textMuted, fontSize: 11),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              StreakHeaderPill(
                otherUid: friend.firebaseUid,
                otherName: friend.username,
                otherAvatar: friend.avatarUrl,
              ),
              IconButton(
                tooltip: 'Gift Premium',
                onPressed: () async {
                  final row = await showGiftPremiumSheet(
                    context,
                    recipientUid: friend.firebaseUid,
                    recipientName: friend.username,
                    channel: 'private',
                  );
                  if (row != null && mounted) {
                    _controller.addOwnMessage(PrivateMessage.fromJson(row));
                  }
                },
                icon: const Icon(Icons.card_giftcard, color: Color(0xFFF5B73B)),
              ),
              PopupMenuButton<String>(
                tooltip: 'Lainnya',
                color: AppColors.surfaceDark,
                icon: const Icon(Icons.more_vert, color: Colors.white),
                onSelected: (v) async {
                  if (v == 'report') {
                    showReportSheet(
                      context,
                      ref,
                      targetUid: friend.firebaseUid,
                      targetName: friend.username,
                      channel: ReportChannel.private,
                    );
                  } else if (v == 'block') {
                    final done = await confirmBlockUser(
                      context,
                      ref,
                      uid: friend.firebaseUid,
                      name: friend.username,
                    );
                    if (done && mounted) _controller.closeChat();
                  }
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(
                    value: 'report',
                    child: Text('Laporkan', style: TextStyle(color: AppColors.textWhite)),
                  ),
                  PopupMenuItem(
                    value: 'block',
                    child: Text('Blokir', style: TextStyle(color: AppColors.errorRed)),
                  ),
                ],
              ),
            ],
          ),
        ),
        Expanded(
          child: s.isLoadingMessages
              ? const Center(
                  child: CircularProgressIndicator(
                    color: AppColors.accentViolet,
                    strokeWidth: 3,
                  ),
                )
              : msgs.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 32),
                        child: Text(
                          'Belum ada pesan. Sapa ${friend.username}, yuk!',
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: AppColors.textMuted, fontSize: 13),
                        ),
                      ),
                    )
                  : ListView.builder(
                      // reverse: pesan terbaru menempel di bawah.
                      reverse: true,
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                      itemCount: msgs.length,
                      itemBuilder: (context, i) {
                        final m = msgs[msgs.length - 1 - i];
                        return _DmBubble(
                          key: ValueKey(m.id),
                          message: m,
                          isOwn: m.senderUid == widget.myUid,
                          replyAuthor: (m.replyToMessage == null)
                              ? null
                              : _author(m.replyToSenderUid, friend),
                          onReply: () => _controller.setReplyTarget(m),
                          onLongPress: () => _showActions(m),
                        );
                      },
                    ),
        ),
      ],
    );
  }
}

class _EmptyConversations extends StatelessWidget {
  const _EmptyConversations();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 24),
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
        decoration: BoxDecoration(
          color: AppColors.surfaceDark,
          borderRadius: BorderRadius.circular(28),
        ),
        child: const Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Belum Ada Chat',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w700,
                fontSize: 22,
              ),
            ),
            SizedBox(height: 10),
            Text(
              'Tambah teman dari profil user lain, nanti kalian bisa chat private di sini.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.textSecondary, fontSize: 14, height: 1.4),
            ),
          ],
        ),
      ),
    );
  }
}

/// Hasil cari pengguna yang belum pernah diajak chat.
class _UserResultRow extends StatelessWidget {
  const _UserResultRow({required this.user, required this.onTap});

  final FriendSearchItem user;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surfaceDark,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              FriendAvatar(url: user.avatarUrl, seed: user.firebaseUid, label: user.username, size: 40),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      user.username,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: AppColors.textWhite, fontSize: 14.5, fontWeight: FontWeight.w700),
                    ),
                    if (user.userNumber != null)
                      Text('ID #${user.userNumber}', style: const TextStyle(color: AppColors.textMuted, fontSize: 12)),
                  ],
                ),
              ),
              const Icon(Icons.chat_bubble_outline_rounded, color: AppColors.textSecondary, size: 20),
            ],
          ),
        ),
      ),
    );
  }
}

class _ConversationRow extends StatelessWidget {
  const _ConversationRow({super.key, required this.item, required this.onTap});

  final ConversationItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final unread = item.unread;
    return Material(
      color: AppColors.surfaceDark,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              FriendAvatar(
                url: item.friend.avatarUrl,
                seed: item.friend.firebaseUid,
                label: item.friend.username,
                size: 44,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    UserNameText(
                      uid: item.friend.firebaseUid,
                      name: item.friend.username,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                      decoScale: .85,
                    ),
                    Text(
                      item.lastMessage?.message ?? 'Belum ada pesan',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: unread > 0 ? 0.9 : 0.55),
                        fontWeight: unread > 0 ? FontWeight.w600 : FontWeight.w400,
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ),
              ),
              StreakListBadge(otherUid: item.friend.firebaseUid),
              if (unread > 0) ...[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: AppColors.accentViolet,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    unread > 99 ? '99+' : '$unread',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _DmBubble extends StatelessWidget {
  const _DmBubble({
    super.key,
    required this.message,
    required this.isOwn,
    required this.replyAuthor,
    required this.onReply,
    required this.onLongPress,
  });

  final PrivateMessage message;
  final bool isOwn;
  final String? replyAuthor;
  final VoidCallback onReply;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final m = message;
    final quoteAccent = isOwn ? Colors.white : const Color(0xFFFFB3BB);
    final bubble = GestureDetector(
      onLongPress: onLongPress,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 280),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: isOwn ? AppColors.accentViolet : AppColors.surfaceDark,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(16),
            topRight: const Radius.circular(16),
            bottomLeft: Radius.circular(isOwn ? 16 : 4),
            bottomRight: Radius.circular(isOwn ? 4 : 16),
          ),
        ),
        // IntrinsicWidth: lebar bubble mengikuti isi (pendek = sempit), baru
        // mentok di 280, seperti bubble DM di Zenime. Tanpa ini Align jam
        // memenuhi lebar maksimum sehingga semua bubble jadi lebar.
        child: IntrinsicWidth(
          child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (replyAuthor != null) ...[
              // Kutipan reply: bar aksen di kiri + background gelap.
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  color: const Color(0x8C0B0B12),
                  child: IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Container(width: 3, color: quoteAccent),
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  replyAuthor!,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: quoteAccent,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                Text(
                                  stickerPreviewText(m.replyToMessage ?? ''),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Color(0xD9FFFFFF),
                                    fontSize: 11,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 6),
            ],
            if (m.isGift)
              GiftBubbleCard(
                days: m.giftDays!,
                title: isOwn ? 'Kamu memberi Premium' : 'Kamu menerima Premium!',
              )
            else if (chessInviteCode(m.message) != null)
              ChessInviteCard(message: m.message, mine: isOwn)
            else if (ludoInviteCode(m.message) != null)
              LudoInviteCard(message: m.message, mine: isOwn)
            else if (isStoryReply(m.message))
              StoryReplyCard(message: m.message, mine: isOwn)
            else if (stickerCodeOf(m.message) case final code?)
              StickerView(code: code)
            else
              Text(
                m.message,
                style: const TextStyle(color: Colors.white, fontSize: 14, height: 1.3),
              ),
            Align(
              alignment: Alignment.centerRight,
              child: Text(
                _dmTime(m),
                style: const TextStyle(color: Color(0x99FFFFFF), fontSize: 10),
              ),
            ),
          ],
          ),
        ),
      ),
    );

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: SwipeToReply(
        onReply: onReply,
        child: Row(
          mainAxisAlignment: isOwn ? MainAxisAlignment.end : MainAxisAlignment.start,
          children: [Flexible(child: bubble)],
        ),
      ),
    );
  }
}

class _ReplyPreviewBar extends StatelessWidget {
  const _ReplyPreviewBar({
    required this.username,
    required this.message,
    required this.onCancel,
  });

  final String username;
  final String message;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) =>
      ZChatReplyBar(name: username, text: message, onClose: onCancel);
}

class _DmInputBar extends StatelessWidget {
  const _DmInputBar({
    required this.controller,
    required this.enabled,
    required this.isSending,
    required this.onSend,
    required this.onSticker,
  });

  final TextEditingController controller;
  final bool enabled;
  final bool isSending;
  final VoidCallback onSend;
  final ValueChanged<String> onSticker;

  @override
  Widget build(BuildContext context) {
    return ZChatComposer(
      children: [
        StickerButton(enabled: enabled && !isSending, onPicked: onSticker),
        Expanded(
          child: TextField(
            controller: controller,
            enabled: enabled,
            maxLines: 4,
            minLines: 1,
            maxLength: 1000,
            textCapitalization: TextCapitalization.sentences,
            style: const TextStyle(color: AppColors.textWhite, fontSize: 14),
            cursorColor: AppColors.accentViolet,
            decoration: zChatInputDecoration(enabled ? 'Tulis pesan...' : 'Pilih chat untuk lanjut percakapan'),
          ),
        ),
        ValueListenableBuilder<TextEditingValue>(
          valueListenable: controller,
          builder: (context, value, _) {
            final canSend = enabled && value.text.trim().isNotEmpty && !isSending;
            return ZChatRoundButton(
              onPressed: canSend ? onSend : null,
              child: isSending
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.textWhite),
                    )
                  : const Icon(Icons.send_rounded, size: 20, color: Colors.white),
            );
          },
        ),
      ],
    );
  }
}
