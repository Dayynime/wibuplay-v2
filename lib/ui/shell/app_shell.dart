import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../providers.dart';
import '../app_routes.dart';
import '../components/floating_bottom_bar.dart';
import '../components/zenime_mascot.dart';
import '../screens/menu/menu_screen.dart';
import '../screens/explore/explore_screen.dart';
import '../screens/home/home_screen.dart';
import '../screens/profile/profile_screen.dart';
import '../screens/schedule/schedule_screen.dart';
import '../glass/glass.dart';
import '../../core/lite_mode.dart';
import '../screens/event/event_widgets.dart';

/// Port AppNavigation.kt: 5 tab + bottom bar melayang.
/// Beranda, Jelajah, Jadwal, Menu (Donghua/Komik/Gacha), Profil; Detail dan Player dibuka lewat
/// openDetail/openPlayer (app_routes.dart).
class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key});

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  int _index = 0;

  @override
  void initState() {
    super.initState();
    // Sambung lagi polling progres download yang masih jalan di sistem.
    ref.read(episodeDownloadManagerProvider).reconcileActiveDownloads();
  }

  /// Tab dibuat saat pertama kali dibuka (seperti NavHost), supaya Jelajah,
  /// Jadwal, dan Cuplix tidak memanggil API sebelum dikunjungi.
  final Set<int> _visited = {0};

  /// Arah perpindahan tab (+1 ke kanan, -1 ke kiri) untuk animasi geser.
  int _dir = 1;

  void _goTab(int i) {
    if (i == _index) return;
    setState(() {
      _dir = i > _index ? 1 : -1;
      _index = i;
      _visited.add(i);
    });
  }

  Widget _tab(int i, Widget Function() build) => _AnimatedTab(
        active: _index == i,
        direction: _dir,
        child: _visited.contains(i) ? build() : const SizedBox.shrink(),
      );

  bool _exitDialogOpen = false;

  /// Tombol kembali HP di layar utama (tab):
  /// - di tab selain Beranda: pindah ke Beranda;
  /// - di Beranda: tanya dulu sebelum keluar dari app.
  /// Halaman yang dibuka di atasnya (Detail, Player, Chat, dll.) tetap
  /// kembali ke halaman sebelumnya seperti biasa.
  Future<void> _onBack() async {
    if (_index != 0) {
      _goTab(0);
      return;
    }
    if (_exitDialogOpen) return;
    _exitDialogOpen = true;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surfaceDark,
        surfaceTintColor: Colors.transparent,
        title: const Text('Keluar dari aplikasi?', style: TextStyle(color: AppColors.textWhite)),
        content: const Text(
          'Kamu yakin mau keluar?',
          style: TextStyle(color: AppColors.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal', style: TextStyle(color: AppColors.textSecondary)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Keluar', style: TextStyle(color: AppColors.errorRed)),
          ),
        ],
      ),
    );
    _exitDialogOpen = false;
    if (ok == true) await SystemNavigator.pop();
  }

  void _openDetail(String movieId) => openDetail(context, movieId);

  void _openPlayer(String movieId, String episodeId) =>
      openPlayer(context, movieId, episodeId);

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        _onBack();
      },
      child: GlassScaffold(
      backgroundColor: AppColors.backgroundDark,
      body: Stack(
        children: [
          Stack(
            fit: StackFit.expand,
            children: [
              _tab(0, () => HomeScreen(
                onAnimeClick: _openDetail,
                onWatchEpisode: _openPlayer,
                onSearchClick: () => _goTab(1),
                onSeeAllClick: (_) => _goTab(1),
                onProfileClick: () => _goTab(4),
                onComicSeeAllClick: () => openComic(context),
              )),
              _tab(1, () => ExploreScreen(onAnimeClick: _openDetail)),
              _tab(2, () => ScheduleScreen(onAnimeClick: _openDetail)),
              _tab(3, () => const MenuScreen()),
              _tab(
                4,
                () => ProfileScreen(
                  onAnimeClick: _openDetail,
                  onWatchEpisode: _openPlayer,
                ),
              ),
            ],
          ),
          // Festival Salju (20 Des - 2 Jan): salju turun + layar tahun baru jam 00.00.
          const Positioned.fill(child: EventSnowLayer()),
          const EventMidnightWatcher(),
          Align(
            alignment: Alignment.bottomCenter,
            child: FloatingBottomBar(currentIndex: _index, onTabSelected: _goTab),
          ),
          // Maskot mengintip dari atas navbar (tangan di tepi atas bar).
          Positioned(
            right: 40,
            bottom: MediaQuery.paddingOf(context).bottom + 73,
            // Mode Ringan: maskot tidak ditampilkan sama sekali.
            child: ValueListenableBuilder<bool>(
              valueListenable: LiteMode.notifier,
              builder: (context, lite, _) => lite ? const SizedBox.shrink() : const ZenimeMascot(),
            ),
          ),
        ],
      ),
      ),
    );
  }
}

/// Satu tab di dalam Stack: state tetap terjaga (maintainState) dan perpindahan
/// memakai fade-through. Tab lama memudar cepat, tab baru fade-in sambil
/// bergeser halus sesuai arah perpindahan.
class _AnimatedTab extends StatefulWidget {
  const _AnimatedTab({
    required this.active,
    required this.direction,
    required this.child,
  });

  final bool active;
  final int direction;
  final Widget child;

  @override
  State<_AnimatedTab> createState() => _AnimatedTabState();
}

class _AnimatedTabState extends State<_AnimatedTab>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 280),
    value: widget.active ? 1.0 : 0.0,
  )..addStatusListener((_) {
      if (mounted) setState(() {});
    });

  late final Animation<double> _curve = CurvedAnimation(
    parent: _c,
    // Masuk: tunggu tab lama memudar dulu (35% awal), lalu muncul.
    curve: const Interval(0.35, 1.0, curve: Curves.easeOutCubic),
    // Keluar: memudar cepat di awal.
    reverseCurve: const Interval(0.65, 1.0, curve: Curves.easeInCubic),
  );

  @override
  void didUpdateWidget(_AnimatedTab old) {
    super.didUpdateWidget(old);
    if (old.active != widget.active) {
      widget.active ? _c.forward() : _c.reverse();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hidden = !widget.active && _c.isDismissed;
    return Visibility(
      visible: !hidden,
      maintainState: true,
      child: IgnorePointer(
        ignoring: !widget.active,
        child: RepaintBoundary(
          child: FadeTransition(
            opacity: _curve,
            // Naik pelan 10px sambil muncul (animasi "rise" preview).
            child: AnimatedBuilder(
              animation: _curve,
              child: widget.child,
              builder: (context, child) => Transform.translate(
                offset: Offset(0, 10 * (1 - _curve.value)),
                child: child,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
