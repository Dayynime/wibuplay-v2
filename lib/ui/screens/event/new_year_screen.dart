import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../data/repository/event_repository.dart';
import '../../../providers.dart';
import '../../components/app_toast.dart';
import '../../components/friend_avatar.dart';
import '../chat/chat_mute.dart' show canChatMuteProvider;
import 'event_widgets.dart';

final eventWishesProvider = FutureProvider.autoDispose<List<EventWish>>(
  (ref) => ref.watch(eventRepositoryProvider).wishes(),
);

String _two(int n) => n.toString().padLeft(2, '0');

/// Hitung mundur ke 2027 + harapan tahun baru. Lewat tengah malam: kembang api.
class NewYearScreen extends ConsumerStatefulWidget {
  const NewYearScreen({super.key});

  @override
  ConsumerState<NewYearScreen> createState() => _NewYearScreenState();
}

class _NewYearScreenState extends ConsumerState<NewYearScreen> {
  Timer? _timer;
  bool _after = EventClock.afterNewYear;
  final ValueNotifier<Offset?> _taps = ValueNotifier(null);

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      final a = EventClock.afterNewYear;
      if (a && !_after) HapticFeedback.heavyImpact();
      setState(() => _after = a);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _taps.dispose();
    super.dispose();
  }

  Future<void> _writeWish(String? current) async {
    final ctl = TextEditingController(text: current ?? '');
    final text = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: AppColors.surfaceDark,
        title: const Text('Harapan tahun baru', style: TextStyle(color: Colors.white)),
        content: TextField(
          controller: ctl,
          autofocus: true,
          maxLength: 120,
          maxLines: 3,
          minLines: 1,
          style: const TextStyle(color: Colors.white),
          decoration: const InputDecoration(
            hintText: 'Semoga tahun depan...',
            hintStyle: TextStyle(color: AppColors.textMuted),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Batal')),
          TextButton(onPressed: () => Navigator.pop(c, ctl.text), child: const Text('Kirim')),
        ],
      ),
    );
    ctl.dispose();
    if (text == null || text.trim().isEmpty || !mounted) return;
    try {
      await ref.read(eventRepositoryProvider).setWish(text);
      ref.invalidate(eventWishesProvider);
      ref.invalidate(eventStatusProvider);
      if (mounted) showAppToast(context, 'Harapanmu tersimpan', kind: ToastKind.success);
    } catch (e) {
      if (mounted) showAppToast(context, e.toString(), kind: ToastKind.error);
    }
  }

  Future<void> _hide(EventWish w, bool mine) async {
    try {
      await ref.read(eventRepositoryProvider).hideWish(w.uid);
      ref.invalidate(eventWishesProvider);
      ref.invalidate(eventStatusProvider);
      if (mounted) showAppToast(context, mine ? 'Harapan dihapus' : 'Harapan disembunyikan', kind: ToastKind.success);
    } catch (e) {
      if (mounted) showAppToast(context, e.toString(), kind: ToastKind.error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final myUid = ref.watch(authRepositoryProvider).currentUser?.uid ?? '';
    final status = ref.watch(eventStatusProvider).valueOrNull;
    final wishes = ref.watch(eventWishesProvider);
    final canMod = ref.watch(canChatMuteProvider).valueOrNull == true;
    final left = EventDates.newYear.difference(EventClock.now());

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: const Color(0xFF06070D),
        body: Listener(
          behavior: HitTestBehavior.translucent,
          onPointerDown: (e) {
            if (_after) _taps.value = e.localPosition;
          },
          child: Stack(
          children: [
            const Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: Alignment(0, -1),
                    radius: 1.3,
                    colors: [Color(0xFF1A1F4A), Color(0xFF06070D)],
                  ),
                ),
              ),
            ),
            if (_after) Positioned.fill(child: FireworksView(taps: _taps)) else const Positioned.fill(child: EventSnowLayer()),
            SafeArea(
              child: CustomScrollView(
                slivers: [
                  SliverToBoxAdapter(
                    child: Row(
                      children: [
                        IconButton(
                          onPressed: () => Navigator.of(context).maybePop(),
                          icon: const Icon(Icons.close_rounded, color: Colors.white),
                        ),
                      ],
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(24, 30, 24, 10),
                      child: _after ? _celebrate() : _countdown(left),
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Harapan ${status == null ? '' : '(${status.wishCount})'}',
                              style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w800),
                            ),
                          ),
                          if (myUid.isNotEmpty)
                            GestureDetector(
                              onTap: () => _writeWish(status?.myWish),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                                decoration: BoxDecoration(
                                  gradient: const LinearGradient(colors: [kEventGold, Color(0xFFFF9A3C)]),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  status?.myWish == null ? 'Tulis harapan' : 'Ganti harapan',
                                  style: const TextStyle(color: Color(0xFF2A1500), fontWeight: FontWeight.w800, fontSize: 12.5),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  wishes.when(
                    loading: () => const SliverToBoxAdapter(
                      child: Padding(
                        padding: EdgeInsets.all(30),
                        child: Center(child: CircularProgressIndicator(color: kEventGold, strokeWidth: 2.5)),
                      ),
                    ),
                    error: (e, _) => SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(e.toString(), textAlign: TextAlign.center, style: const TextStyle(color: AppColors.textSecondary)),
                      ),
                    ),
                    data: (list) => list.isEmpty
                        ? const SliverToBoxAdapter(
                            child: Padding(
                              padding: EdgeInsets.all(24),
                              child: Text('Belum ada harapan. Tulis yang pertama!',
                                  textAlign: TextAlign.center, style: TextStyle(color: AppColors.textSecondary)),
                            ),
                          )
                        : SliverList.builder(
                            itemCount: list.length,
                            itemBuilder: (context, i) {
                              final w = list[i];
                              final mine = w.uid == myUid;
                              return Container(
                                margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                                padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
                                decoration: BoxDecoration(
                                  color: mine ? const Color(0x1FFFC53D) : const Color(0x12FFFFFF),
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(color: mine ? const Color(0x66FFC53D) : const Color(0x14FFFFFF)),
                                ),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    FriendAvatar(url: w.avatarUrl, seed: w.uid, label: w.username, size: 32, framed: false),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(mine ? 'Kamu' : w.username,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w800)),
                                          const SizedBox(height: 2),
                                          Text('"${w.body}"',
                                              style: const TextStyle(color: Color(0xFFDCDCE6), fontSize: 13, height: 1.35, fontStyle: FontStyle.italic)),
                                        ],
                                      ),
                                    ),
                                    if (mine || canMod)
                                      IconButton(
                                        visualDensity: VisualDensity.compact,
                                        onPressed: () => _hide(w, mine),
                                        icon: const Icon(Icons.close_rounded, size: 18, color: AppColors.textMuted),
                                        tooltip: mine ? 'Hapus harapan' : 'Sembunyikan (moderator)',
                                      ),
                                  ],
                                ),
                              );
                            },
                          ),
                  ),
                  const SliverToBoxAdapter(child: SizedBox(height: 30)),
                ],
              ),
            ),
          ],
        ),
        ),
      ),
    );
  }

  Widget _countdown(Duration left) {
    final d = left.inDays, h = left.inHours % 24, m = left.inMinutes % 60, s = left.inSeconds % 60;
    Widget cell(String v, String l) => Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(
              color: const Color(0x55000000),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0x1FFFFFFF)),
            ),
            child: Column(
              children: [
                Text(v,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 30,
                      fontWeight: FontWeight.w900,
                      fontFeatures: [FontFeature.tabularFigures()],
                    )),
                Text(l, style: const TextStyle(color: Color(0xFFCFD3FF), fontSize: 10.5, fontWeight: FontWeight.w700)),
              ],
            ),
          ),
        );
    return Column(
      children: [
        const Text('MENUJU 2027',
            style: TextStyle(color: kEventGold, fontSize: 13, fontWeight: FontWeight.w900, letterSpacing: 3)),
        const SizedBox(height: 14),
        Row(
          children: [
            cell(_two(d), 'HARI'),
            const SizedBox(width: 8),
            cell(_two(h), 'JAM'),
            const SizedBox(width: 8),
            cell(_two(m), 'MENIT'),
            const SizedBox(width: 8),
            cell(_two(s), 'DETIK'),
          ],
        ),
        const SizedBox(height: 14),
        const Text(
          'Tepat jam 00.00 WIB layar ini berubah jadi pesta kembang api.\nTulis harapanmu untuk tahun depan di bawah.',
          textAlign: TextAlign.center,
          style: TextStyle(color: Color(0xFFC9CBE0), fontSize: 12.5, height: 1.45),
        ),
      ],
    );
  }

  Widget _celebrate() {
    return Column(
      children: [
        ShaderMask(
          shaderCallback: (r) => const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Colors.white, Color(0xFFFFD76A), Color(0xFFFF8A3D)],
          ).createShader(r),
          child: const Text('2027',
              style: TextStyle(color: Colors.white, fontSize: 84, fontWeight: FontWeight.w900, height: 1)),
        ),
        const SizedBox(height: 8),
        const Text('Selamat Tahun Baru!', style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        const Text(
          'Makasih sudah nonton bareng Zenime sepanjang 2026.\nKetuk layar untuk kembang api lagi.',
          textAlign: TextAlign.center,
          style: TextStyle(color: Color(0xFFC9CBE0), fontSize: 12.5, height: 1.45),
        ),
        const SizedBox(height: 16),
        SizedBox(
          width: double.infinity,
          height: 48,
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: const LinearGradient(colors: [kEventGold, Color(0xFFFF9A3C)]),
              borderRadius: BorderRadius.circular(14),
            ),
            child: TextButton(
              onPressed: () => openEventGifts(context),
              child: const Text('Buka Kado Tahun Baru',
                  style: TextStyle(color: Color(0xFF2A1500), fontSize: 14.5, fontWeight: FontWeight.w800)),
            ),
          ),
        ),
      ],
    );
  }
}
