import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../gift/top_giver_screen.dart';
import '../../../core/firebase_config.dart';
import '../../../core/remote_config_manager.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../data/models/anime_item.dart';
import '../../../data/models/home_sections.dart';
import '../../../providers.dart';
import '../../app_routes.dart';
import '../support/top_support_screen.dart';
import '../xp/xp_leaderboard_screen.dart';
import '../clan/clan_browse_screen.dart';
import '../download/offline_downloads_view.dart';
import '../library/library_screens.dart' show HistoryScreen;
import '../profile/profile_controller.dart' show profileHistoryProvider;
import '../notifications/notifications_screen.dart';
import '../../components/next_airing_board.dart';
import '../../components/manga_recommend.dart';
import '../../components/poster_tint.dart';
import '../../components/cards.dart';
import '../../components/chat_ticker.dart';
import '../../components/flash_sale.dart';
import '../../components/comic_home_section.dart';
import '../../components/movie_home_section.dart';
import '../../components/common_components.dart';
import '../../components/hero_banner.dart';
import '../../components/home_profile_header.dart';
import '../../components/shimmer.dart';
import '../../components/staggered_section.dart';
import '../../components/watch_history_section.dart';
import '../../components/home_section_cards.dart';
import 'home_controller.dart';
import '../ludo/ludo_webview_screen.dart';
import '../event/event_widgets.dart' show EventHomeBanner;

/// Port HomeScreen.kt.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({
    super.key,
    required this.onAnimeClick,
    required this.onWatchEpisode,
    required this.onSearchClick,
    required this.onSeeAllClick,
    required this.onProfileClick,
    required this.onComicSeeAllClick,
  });

  final ValueChanged<String> onAnimeClick;
  final void Function(String movieId, String episodeId) onWatchEpisode;
  final VoidCallback onSearchClick;
  final ValueChanged<String> onSeeAllClick;

  /// "Lihat semua" di section Komik: buka tab Komik.
  final VoidCallback onComicSeeAllClick;

  /// Ketuk kartu profil / chip Premium / chip ZCoin / tombol Premium: buka tab Profil.
  final VoidCallback onProfileClick;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(homeControllerProvider);

    // Beranda langsung tampil (header, chat, riwayat). Selama data belum ada,
    // tiap section menampilkan skeleton-nya sendiri lalu berganti ke isi
    // dengan crossfade per section (gaya Animuse), bukan satu skeleton besar.
    final Widget body;
    if (state.hasError && !state.hasValue) {
      Future<void> retry() async {
        // Paksa ambil api_base_url terbaru dulu (kalau baru di-Publish).
        await RemoteConfigManager.forceRefresh();
        ref.read(homeControllerProvider.notifier).loadHomeData(forceRefresh: true);
      }

      // Gagal memuat (biasanya offline) tapi ada video yang sudah didownload:
      // tampilkan daftarnya supaya tetap bisa ditonton, seperti Zenime.
      final hasDownloads = ref.watch(localStoreProvider.select((s) => s.downloads.isNotEmpty));
      body = hasDownloads
          ? OfflineDownloadsView(
              key: const ValueKey('offline'),
              message: _cleanError(state.error),
              onRetry: retry,
              onPlay: onWatchEpisode,
            )
          : Center(
              key: const ValueKey('error'),
              child: ErrorState(
                message: _cleanError(state.error),
                onRetry: retry,
              ),
            );
    } else {
      body = _HomeContent(
        key: const ValueKey('content'),
        // null = masih memuat (section menampilkan skeleton).
        sections: state.valueOrNull,
        onAnimeClick: onAnimeClick,
        onWatchEpisode: onWatchEpisode,
        onSearchClick: onSearchClick,
        onSeeAllClick: onSeeAllClick,
        onProfileClick: onProfileClick,
        onComicSeeAllClick: onComicSeeAllClick,
      );
    }

    return ColoredBox(
      color: AppColors.backgroundDark,
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 250),
        child: body,
      ),
    );
  }

  static String _cleanError(Object? e) {
    final s = e?.toString() ?? 'Gagal memuat data beranda';
    return s.startsWith('Exception: ') ? s.substring('Exception: '.length) : s;
  }
}

class _HomeContent extends ConsumerStatefulWidget {
  const _HomeContent({
    super.key,
    required this.sections,
    required this.onAnimeClick,
    required this.onWatchEpisode,
    required this.onSearchClick,
    required this.onSeeAllClick,
    required this.onProfileClick,
    required this.onComicSeeAllClick,
  });

  /// null = data Beranda masih dimuat.
  final HomeSectionData? sections;
  final ValueChanged<String> onAnimeClick;
  final void Function(String movieId, String episodeId) onWatchEpisode;
  final VoidCallback onSearchClick;
  final ValueChanged<String> onSeeAllClick;
  final VoidCallback onProfileClick;

  /// "Lihat semua" di section Komik: buka tab Komik.
  final VoidCallback onComicSeeAllClick;

  @override
  ConsumerState<_HomeContent> createState() => _HomeContentState();
}

class _HomeContentState extends ConsumerState<_HomeContent> {
  final ScrollController _scroll = ScrollController();
  bool _isScrolled = false;

  /// Gambar banner anime yang sedang tampil (latar ikut warna poster).
  final ValueNotifier<String?> _tintUrl = ValueNotifier(null);

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
  }

  void _onScroll() {
    final scrolled = _scroll.hasClients && _scroll.offset > 40;
    if (scrolled != _isScrolled) setState(() => _isScrolled = scrolled);
  }

  @override
  void dispose() {
    _tintUrl.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Widget _posterRow(
    List<AnimeItem> list, {
    Map<String, String> episodeLabels = const {},
    bool showNewBadge = false,
  }) {
    final cell = _posterCellWidth(context);
    return SizedBox(
      // tinggi sama seperti sel grid Jelajah: poster 2:3 + judul + subteks
      height: cell * 1.5 + 62,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        itemCount: list.length,
        separatorBuilder: (_, _) => const SizedBox(width: 10),
        itemBuilder: (context, i) {
          final anime = list[i];
          return Align(
            alignment: Alignment.topCenter,
            child: AnimePosterCard(
              anime: anime,
              width: cell,
              episodeLabel: episodeLabels[anime.id],
              showNewBadge: showNewBadge,
              onTap: () {
                final id = anime.id;
                if (id != null) widget.onAnimeClick(id);
              },
            ),
          );
        },
      ),
    );
  }

  HomeSectionData? _picksFor;
  List<AnimeItem> _picks = const [];

  /// Pilihan mingguan dihitung sekali per data Beranda (bukan tiap build).
  List<AnimeItem> _weeklyPicks(HomeSectionData data) {
    if (!identical(data, _picksFor)) {
      _picksFor = data;
      // Banner & Episode Baru sudah tampil di atas: jangan diulang di sini.
      final shown = {
        ...data.slider.map((e) => e.id),
        ...data.update.take(6).map((e) => e.id),
      };
      List<AnimeItem> notShown(List<AnimeItem> l) => l.where((e) => !shown.contains(e.id)).toList();
      _picks = pickWeeklyRecommendations([
        notShown(data.popular),
        notShown(data.newRelease),
        notShown(data.random),
      ]);
    }
    return _picks;
  }

  /// Lebar poster disamakan dengan sel grid di Jelajah
  /// (minimal 105dp, jarak 10dp, padding 16dp).
  double _posterCellWidth(BuildContext context) {
    const minCell = 105.0, gap = 10.0;
    final avail = MediaQuery.of(context).size.width - 32;
    final count = ((avail + gap) / (minCell + gap)).floor().clamp(1, 100);
    return (avail - gap * (count - 1)) / count;
  }

  // ---- Skeleton & crossfade per section ----

  static const Duration _swapDuration = Duration(milliseconds: 150);

  /// Satu slot Beranda: skeleton saat memuat, isi saat ada, kosong kalau
  /// datanya kosong. Pergantiannya crossfade + tinggi menyesuaikan halus.
  Widget _slot(
    String id, {
    required bool loading,
    required bool hasData,
    required Widget Function() content,
    required Widget Function() skeleton,
  }) {
    final Widget child;
    if (loading) {
      child = KeyedSubtree(key: ValueKey('$id-skeleton'), child: skeleton());
    } else if (hasData) {
      child = KeyedSubtree(key: ValueKey(id), child: content());
    } else {
      child = SizedBox(key: ValueKey('$id-empty'), width: double.infinity);
    }
    return AnimatedSize(
      duration: _swapDuration,
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: AnimatedSwitcher(
        duration: _swapDuration,
        switchInCurve: Curves.easeOut,
        switchOutCurve: Curves.easeIn,
        layoutBuilder: (current, previous) => Stack(
          alignment: Alignment.topCenter,
          children: [...previous, if (current != null) current],
        ),
        child: child,
      ),
    );
  }

  /// Baris kartu shimmer seukuran baris aslinya.
  Widget _rowSkeleton({required double itemWidth, required double imageHeight}) {
    return SizedBox(
      height: imageHeight + 30,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 20),
        itemCount: 4,
        separatorBuilder: (_, _) => const SizedBox(width: 10),
        itemBuilder: (_, _) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ShimmerBox(width: itemWidth, height: imageHeight, borderRadius: AppShapes.card),
            const SizedBox(height: 8),
            ShimmerBox(
              width: itemWidth * 0.75,
              height: 12,
              borderRadius: BorderRadius.circular(4),
            ),
          ],
        ),
      ),
    );
  }

  Widget _posterRowSkeleton() {
    final cell = _posterCellWidth(context);
    return _rowSkeleton(itemWidth: cell, imageHeight: cell * 1.5);
  }

  Widget _coverRowSkeleton() {
    final w = MediaQuery.of(context).size.width * 0.62;
    return _rowSkeleton(itemWidth: w, imageHeight: w * 9 / 16);
  }

  @override
  Widget build(BuildContext context) {
    final sections = widget.sections;
    final loading = sections == null;
    final watchHistory = ref.watch(profileHistoryProvider);
    final user = ref.watch(authUserProvider).valueOrNull;
    final showProfileHeader = user != null && FirebaseConfig.ready;

    Widget section({
      required int delayMs,
      required String title,
      required Widget child,
      String? actionText,
      VoidCallback? onAction,
      bool gapAfterHeader = true,
    }) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 22),
          SectionHeader(title: title, actionText: actionText, onActionClick: onAction),
          if (gapAfterHeader) const SizedBox(height: 10),
          child,
        ],
      );
    }

    return PageEntrance(
      child: Stack(
      children: [
      // Cahaya warna poster banner di belakang header & banner; memudar saat
      // halaman di-scroll ke bawah.
      Positioned(
        top: 0,
        left: 0,
        right: 0,
        child: AnimatedBuilder(
          animation: Listenable.merge([_scroll, _tintUrl]),
          builder: (context, _) {
            final off = _scroll.hasClients ? _scroll.offset : 0.0;
            final s = (1 - off / 420).clamp(0.0, 1.0);
            return Transform.translate(
              offset: Offset(0, -off.clamp(0.0, 600.0) * 0.5),
              child: PosterGlow(url: _tintUrl.value, height: 560, strength: s),
            );
          },
        ),
      ),
      ListView(
      controller: _scroll,
      padding: const EdgeInsets.only(bottom: 135),
      children: [
        // Header: nama app + tombol cari
        SafeArea(
          bottom: false,
          child: Opacity(
            opacity: _isScrolled ? 0.94 : 1.0,
            // Sudah login: kartu profil ala Zenime. Belum login: header lama
            // (logo + tombol cari).
            child: showProfileHeader
                ? HomeProfileHeader(
                    user: user!,
                    onSearchClick: widget.onSearchClick,
                    onNotificationClick: () => Navigator.of(context)
                        .push<void>(fadeRoute(const NotificationsScreen()))
                        .then((_) {
                      ref.invalidate(unreadNotificationsProvider);
                      ref.invalidate(incomingFriendRequestsProvider);
                    }),
                    onProfileClick: widget.onProfileClick,
                    onPremiumClick: () => openPremium(context),
                    onCoinClick: () => openCoin(context),
                    onShieldClick: () => Navigator.of(context).push<void>(fadeRoute(
                        const ClanBrowseScreen(
                            initialMode: ClanBrowseMode.leaderboard))),
                  )
                : Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            'Zen',
                            style: TextStyle(
                              color: AppColors.textWhite,
                              fontSize: 24,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.5,
                            ),
                          ),
                          Text(
                            'ime',
                            style: TextStyle(
                              color: AppColors.accentViolet,
                              fontSize: 24,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.5,
                            ),
                          ),
                        ],
                      ),
                      Text(
                        'Streaming Anime Tanpa Batas',
                        style: TextStyle(color: AppColors.textMuted, fontSize: 11),
                      ),
                    ],
                  ),
                  GestureDetector(
                    onTap: widget.onSearchClick,
                    child: Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: AppColors.surfaceDark,
                        borderRadius: AppShapes.card,
                      ),
                      child: const Icon(Icons.search, color: AppColors.textWhite, size: 20),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),

        // 1. Hero carousel
        _slot(
          'hero',
          loading: loading,
          hasData: sections?.slider.isNotEmpty ?? false,
          skeleton: () => const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: HeroBannerSkeleton(),
          ),
          content: () => Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: HeroBanner(
                sliderItems: sections!.slider,
                topXp: ref.watch(heroTopXpProvider).valueOrNull ?? const [],
                topClans: ref.watch(heroTopClansProvider).valueOrNull ?? const [],
                topSupport: ref.watch(topSupportersProvider).valueOrNull ?? const [],
                onLeaderboardClick: () => Navigator.of(context)
                    .push<void>(fadeRoute(const XpLeaderboardScreen())),
                onClanLeaderboardClick: () => Navigator.of(context)
                    .push<void>(fadeRoute(const ClanBrowseScreen())),
                onSupportClick: () => Navigator.of(context)
                    .push<void>(fadeRoute(const TopSupportScreen())),
                topGivers: ref.watch(topGiversProvider).valueOrNull?.givers ?? const [],
                giverClanTags: ref.watch(topGiversProvider).valueOrNull?.clanTags ?? const {},
                onGiverClick: () => Navigator.of(context)
                    .push<void>(fadeRoute(const TopGiverScreen())),
                onTokuClick: () => openToku(context),
                onTownClick: () => Navigator.of(context)
                    .push<void>(fadeRoute(const LudoWebViewScreen(path: '/town/'))),
                onTintChanged: (url) => _tintUrl.value = url,
                onItemClick: (item) {
                  final id = item.id;
                  if (id != null) widget.onAnimeClick(id);
                },
              ),
            ),
        ),

        // Chat global terbaru (bergeser otomatis), di bawah hero
        const Padding(
            padding: EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: ChatTicker(),
          ),

        // Festival Salju: kado harian (24 Des - 2 Jan).
        const EventHomeBanner(),

        // Flash Sale Premium: tampil hanya saat sedang live.
        const FlashSaleHomeCard(),

        // Urutan section mengikuti Beranda Zenime.

        // 2. Riwayat Tontonan (Cuplix dipindah ke tab Menu)
        if (watchHistory.isNotEmpty)
          WatchHistorySection(
            history: watchHistory,
            onResume: (h) => widget.onWatchEpisode(h.movieId, h.episodeId),
            onSeeAll: () => Navigator.of(context)
                .push<void>(fadeRoute(const HistoryScreen())),
          ),

        // 3. Episode Baru (data/home/list -> update) + label nomor episode
        _slot(
          'episode-baru',
          loading: loading,
          hasData: sections?.update.isNotEmpty ?? false,
          skeleton: () => section(
            delayMs: 0,
            title: 'Episode Baru',
            child: _posterRowSkeleton(),
          ),
          content: () {
            final data = sections!;
            return section(
              delayMs: 180,
              title: 'Episode Baru',
              child: _posterRow(data.update, episodeLabels: data.updateLabels),
            );
          },
        ),

        // 4. Sedang Hangat (hot) - kartu cover 16:9
        _slot(
          'sedang-hangat',
          loading: loading,
          hasData: sections?.hot.isNotEmpty ?? false,
          skeleton: () => section(
            delayMs: 0,
            title: 'Sedang Hangat',
            child: _coverRowSkeleton(),
          ),
          content: () {
            final data = sections!;
            return section(
              delayMs: 220,
              title: 'Sedang Hangat',
              actionText: 'Lihat semua',
              onAction: () => widget.onSeeAllClick('hot'),
              child: AnimeCoverBannerRow(
                items: data.hot,
                onAnimeClick: widget.onAnimeClick,
                showRank: true,
              ),
            );
          },
        ),

        // Rekomendasi minggu ini: halaman manga. Ditaruh setelah dua baris
        // geser (Episode Baru, Sedang Hangat) supaya jadi jeda visual besar
        // di layar kedua, jauh dari banner di atas.
        if (!loading) MangaRecommendSection(
          items: _weeklyPicks(sections!),
          onAnimeClick: widget.onAnimeClick,
        ),

        // 5. Jadwal Hari Ini
        _slot(
          'jadwal-hari-ini',
          loading: loading,
          hasData: sections?.today.isNotEmpty ?? false,
          skeleton: () => section(
            delayMs: 0,
            title: 'Jadwal Hari Ini',
            child: _posterRowSkeleton(),
          ),
          content: () {
            final data = sections!;
            return section(
              delayMs: 260,
              title: 'Jadwal Hari Ini',
              child: Column(
                children: [
                  NextAiringBoard(items: data.today, onAnimeClick: widget.onAnimeClick),
                  _posterRow(data.today),
                ],
              ),
            );
          },
        ),

        // 6. Judul Baru (new) + badge "New"
        _slot(
          'judul-baru',
          loading: loading,
          hasData: sections?.newRelease.isNotEmpty ?? false,
          skeleton: () => section(
            delayMs: 0,
            title: 'Judul Baru',
            child: _posterRowSkeleton(),
          ),
          content: () {
            final data = sections!;
            return section(
              delayMs: 300,
              title: 'Judul Baru',
              child: _posterRow(data.newRelease, showNewBadge: true),
            );
          },
        ),

        // Komik terbaru (API Sanka / Bacakomik): gagal/kosong = section tidak tampil.
        ComicHomeSection(
            onComicClick: (key) => openComicDetail(context, key),
            onSeeAllClick: widget.onComicSeeAllClick,
          ),

        // Film (MovieBox): sorotan + Rekomendasi. Gagal = section tidak tampil.
        MovieHomeSection(
            onMovieClick: (id) => openMovieBoxPlayer(context, id),
            onSeeAllClick: () => openMovieBox(context),
          ),

        // 7. Terpopuler - kartu berperingkat
        _slot(
          'terpopuler',
          loading: loading,
          hasData: sections?.popular.isNotEmpty ?? false,
          skeleton: () => section(
            delayMs: 0,
            title: 'Terpopuler',
            child: _posterRowSkeleton(),
          ),
          content: () {
            final data = sections!;
            return section(
              delayMs: 340,
              title: 'Terpopuler',
              child: AnimeRankedRow(
                items: data.popular,
                onAnimeClick: widget.onAnimeClick,
              ),
            );
          },
        ),

        // 8. Jas Por Yu (random) - kartu cover 16:9
        _slot(
          'jas-por-yu',
          loading: loading,
          hasData: sections?.random.isNotEmpty ?? false,
          skeleton: () => section(
            delayMs: 0,
            title: 'Jas Por Yu',
            child: _coverRowSkeleton(),
          ),
          content: () {
            final data = sections!;
            return section(
              delayMs: 380,
              title: 'Jas Por Yu',
              child: AnimeCoverBannerRow(
                items: data.random,
                onAnimeClick: widget.onAnimeClick,
              ),
            );
          },
        ),

        // 9. Paling Dinanti (waiting)
        _slot(
          'paling-dinanti',
          loading: loading,
          hasData: sections?.waiting.isNotEmpty ?? false,
          skeleton: () => section(
            delayMs: 0,
            title: 'Paling Dinanti',
            child: _posterRowSkeleton(),
          ),
          content: () {
            final data = sections!;
            return section(
              delayMs: 420,
              title: 'Paling Dinanti',
              child: _posterRow(data.waiting),
            );
          },
        ),
      ],
    ),
      ],
      ),
    );
  }
}
