import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/local/entities.dart' show FavoriteEntity;
import '../core/error_message.dart';
import '../data/models/moviebox_models.dart'
    show isMbEpisodeId, isMbSeriesShowId, kMbMovieIdPrefix, mbRawId;
import '../data/repository/moviebox_repository.dart' show movieBoxRepositoryProvider;
import '../providers.dart' show episodeDownloadManagerProvider, localStoreProvider;
import 'components/poster_holder.dart';
import 'screens/comic/comic_detail_screen.dart';
import 'screens/comic/comic_reader_controller.dart' show ComicReaderArgs;
import 'screens/comic/comic_reader_screen.dart';
import 'screens/comic/comic_screen.dart';
import 'screens/cuplix/cuplix_screen.dart';
import 'screens/detail/detail_screen.dart';
import 'screens/donghua/donghua_detail_screen.dart';
import 'screens/donghua/donghua_player_screen.dart';
import 'screens/donghua/donghua_premium_gate.dart';
import 'screens/donghua/donghua_screen.dart';
import 'screens/moviebox/moviebox_player_screen.dart';
import 'screens/moviebox/moviebox_screen.dart';
import 'screens/toku/toku_player_screen.dart';
import 'screens/toku/toku_screen.dart';
import 'screens/toku/toku_series_screen.dart';
import '../data/repository/toku_repository.dart' show TokuCategory, tokuRepositoryProvider;
import 'screens/player/player_screen.dart';
import 'screens/store/coin_screen.dart';
import 'screens/store/premium_screen.dart';

/// Transisi layar: layar baru fade + geser halus dari kanan (easeOutCubic),
/// saat kembali kebalikannya. Layar di bawahnya ikut bergeser sedikit ke kiri
/// (parallax) supaya terasa menyatu, bukan sekadar ganti layar.
Route<T> fadeRoute<T>(Widget page) {
  return PageRouteBuilder<T>(
    transitionDuration: const Duration(milliseconds: 260),
    reverseTransitionDuration: const Duration(milliseconds: 220),
    pageBuilder: (context, animation, secondary) => page,
    transitionsBuilder: (context, animation, secondary, child) {
      final enter = CurveTween(curve: Curves.easeOutCubic);
      final exit = CurveTween(curve: Curves.easeInCubic);

      // Masuk: geser dari kanan 8% lebar layar + fade.
      final slideIn = Tween<Offset>(
        begin: const Offset(0.08, 0),
        end: Offset.zero,
      ).chain(enter);
      final fadeIn = Tween<double>(begin: 0, end: 1).chain(enter);

      // Layar ini tertimpa layar lain: geser sedikit ke kiri.
      final slideAway = Tween<Offset>(
        begin: Offset.zero,
        end: const Offset(-0.04, 0),
      ).chain(exit);

      return SlideTransition(
        position: secondary.drive(slideAway),
        child: FadeTransition(
          opacity: animation.drive(fadeIn),
          child: SlideTransition(
            position: animation.drive(slideIn),
            child: child,
          ),
        ),
      );
    },
  );
}

/// Kunci Navigator root: dipakai mini player (di luar Navigator) untuk membuka
/// kembali PlayerScreen. Dipasang di MaterialApp (main.dart).
final GlobalKey<NavigatorState> appNavigatorKey = GlobalKey<NavigatorState>();

void _pushDetail(NavigatorState nav, String movieId) {
  final page = DetailScreen(
    movieId: movieId,
    onBackClick: () => nav.maybePop(),
    onWatchEpisode: (mId, epId) => _pushPlayer(nav, mId, epId),
  );
  // Dari kartu poster: poster "terbang" ke Detail, jadi layarnya cukup fade
  // (tanpa geser) dan sedikit lebih lama supaya penerbangannya terlihat.
  nav.push(PosterTransitionHolder.freshHero != null || PosterTransitionHolder.zoomedIn
      ? _heroRoute(page)
      : fadeRoute(page));
}

Route<T> _heroRoute<T>(Widget page) {
  return PageRouteBuilder<T>(
    transitionDuration: const Duration(milliseconds: 420),
    reverseTransitionDuration: const Duration(milliseconds: 340),
    pageBuilder: (context, animation, secondary) => page,
    transitionsBuilder: (context, animation, secondary, child) => FadeTransition(
      opacity: CurvedAnimation(parent: animation, curve: const Interval(0, 0.6, curve: Curves.easeOut)),
      child: child,
    ),
  );
}

void _pushPlayer(NavigatorState nav, String movieId, String episodeId) {
  nav.push(
    fadeRoute(
      PlayerScreen(
        movieId: movieId,
        episodeId: episodeId,
        onBackClick: () => nav.maybePop(),
        onAnimeClick: (nextMovieId) => _pushDetail(nav, nextMovieId),
      ),
    ),
  );
}

/// Port Screen.Detail: detail/{movieId}.
void openDetail(BuildContext context, String movieId) =>
    _pushDetail(Navigator.of(context), movieId);

/// Port Screen.Player: player/{movieId}/{episodeId}.
///
/// Episode donghua hasil download disimpan dengan id `donghua:<slug>`, jadi
/// kalau dibuka dari daftar download diarahkan ke player donghua (tanpa gate
/// Premium, karena menonton file offline tidak butuh Premium).
void openPlayer(BuildContext context, String movieId, String episodeId) {
  final nav = Navigator.of(context);
  if (episodeId.startsWith(kDonghuaDownloadPrefix)) {
    // Dari riwayat / daftar download. Sudah ada file offline -> tanpa gate
    // Premium; kalau belum -> lewat gate seperti biasa.
    final hasFile = ProviderScope.containerOf(context, listen: false)
            .read(episodeDownloadManagerProvider)
            .localFileFor(episodeId) !=
        null;
    _pushDonghuaPlayer(nav, episodeId.substring(kDonghuaDownloadPrefix.length), offline: hasFile);
    return;
  }
  // Film MovieBox (riwayat / download): `moviebox:<id>`.
  if (episodeId.startsWith(kMovieBoxPrefix)) {
    _pushMovieBoxPlayer(nav, episodeId.substring(kMovieBoxPrefix.length));
    return;
  }
  // Tokusatsu (riwayat): `toku:<slug>`.
  if (episodeId.startsWith(kTokuEpisodePrefix)) {
    _pushTokuPlayer(nav, episodeId.substring(kTokuEpisodePrefix.length));
    return;
  }
  _pushPlayer(nav, movieId, episodeId);
}

/// Dari kartu mini player: buka player penuh untuk episode yang sama.
void openPlayerFromMini(String movieId, String episodeId) {
  final nav = appNavigatorKey.currentState;
  if (nav == null) return;
  // Film: player film mengambil alih video yang sedang jalan di mini player.
  if (episodeId.startsWith(kMovieBoxPrefix)) {
    _pushMovieBoxPlayer(nav, episodeId.substring(kMovieBoxPrefix.length));
    return;
  }
  if (episodeId.startsWith(kTokuEpisodePrefix)) {
    _pushTokuPlayer(nav, episodeId.substring(kTokuEpisodePrefix.length));
    return;
  }
  _pushPlayer(nav, movieId, episodeId);
}

/// Buka favorit sesuai jenisnya: donghua, film, atau anime.
void openFavorite(BuildContext context, FavoriteEntity fav) {
  if (fav.isDonghua) {
    openDonghuaDetail(context, fav.id);
  } else if (fav.isFilm) {
    openMovieBoxPlayer(context, mbRawId(fav.id));
  } else {
    openDetail(context, fav.id);
  }
}

// ---------------------------------------------------------------- Donghua

/// Port Screen.Donghua / DonghuaDetail / DonghuaPlayer (NavGraph.kt).
void _pushDonghua(NavigatorState nav) {
  nav.push(
    fadeRoute(
      DonghuaScreen(
        onBackClick: () => nav.maybePop(),
        onDonghuaClick: (slug) => _pushDonghuaDetail(nav, slug),
      ),
    ),
  );
}

void _pushDonghuaDetail(NavigatorState nav, String slug) {
  nav.push(
    fadeRoute(
      DonghuaDetailScreen(
        slug: slug,
        onBackClick: () => nav.maybePop(),
        onEpisodeClick: (episodeSlug) => _pushDonghuaPlayer(nav, episodeSlug),
      ),
    ),
  );
}

/// Player donghua dibungkus gate Premium. Ganti episode dari dalam player
/// MENGGANTI layar player (bukan menumpuk), seperti popUpTo inclusive di Zenime.
void _pushDonghuaPlayer(
  NavigatorState nav,
  String slug, {
  bool replace = false,
  bool offline = false,
}) {
  void upgrade() => nav.push(fadeRoute(const PremiumScreen()));
  final player = DonghuaPlayerScreen(
    slug: slug,
    onBackClick: () => nav.maybePop(),
    onEpisodeChange: (next) => _pushDonghuaPlayer(nav, next, replace: true),
    onUpgradeClick: upgrade,
  );
  final route = fadeRoute<void>(
    offline
        ? player
        : DonghuaPremiumGate(
            onBackClick: () => nav.maybePop(),
            onUpgradeClick: upgrade,
            child: player,
          ),
  );
  if (replace) {
    nav.pushReplacement(route);
  } else {
    nav.push(route);
  }
}

/// Halaman daftar Donghua (dari section Donghua di Beranda).
void openDonghua(BuildContext context) => _pushDonghua(Navigator.of(context));

/// Detail donghua. [slug] boleh slug anime maupun slug episode.
void openDonghuaDetail(BuildContext context, String slug) =>
    _pushDonghuaDetail(Navigator.of(context), slug);

// ---------------------------------------------------------------- Film (MovieBox)

/// Player film. Ganti versi dub dari dalam player MENGGANTI layar (bukan
/// menumpuk), sama seperti ganti episode donghua. Tanpa gate Premium (sama
/// dengan player anime): yang dikunci hanya kualitas > 480p & download.
void _pushMovieBoxPlayer(NavigatorState nav, String movieId, {bool replace = false}) {
  // Judul serial (`tv_<slug>`): petakan dulu ke episode (terakhir ditonton / pertama).
  if (isMbSeriesShowId(movieId)) {
    unawaited(_openSeries(nav, movieId, replace: replace));
    return;
  }
  final route = fadeRoute<void>(
    MovieBoxPlayerScreen(
      movieId: movieId,
      onBackClick: () => nav.maybePop(),
      onMovieChange: (next) => _pushMovieBoxPlayer(nav, next, replace: true),
      onUpgradeClick: () => nav.push(fadeRoute(const PremiumScreen())),
    ),
  );
  if (replace) {
    nav.pushReplacement(route);
  } else {
    nav.push(route);
  }
}

/// Buka judul serial: lanjut episode terakhir di riwayat, kalau belum pernah
/// ditonton -> episode pertama (daftar episode diambil dari situs).
Future<void> _openSeries(NavigatorState nav, String showId, {bool replace = false}) async {
  final container = ProviderScope.containerOf(nav.context, listen: false);
  final last = container.read(localStoreProvider).latestHistoryForMovie('$kMbMovieIdPrefix$showId');
  if (last != null && isMbEpisodeId(last.episodeId)) {
    _pushMovieBoxPlayer(nav, mbRawId(last.episodeId), replace: replace);
    return;
  }
  var dialogOpen = true;
  unawaited(showDialog<void>(
    context: nav.context,
    barrierDismissible: false,
    builder: (_) => const Center(child: CircularProgressIndicator()),
  ).whenComplete(() => dialogOpen = false));
  String? epId;
  String? error;
  try {
    final eps = await container.read(movieBoxRepositoryProvider).getSeriesEpisodes(showId);
    epId = eps.first.id;
  } catch (e) {
    error = errorMessage(e, 'Gagal memuat episode series.');
  }
  if (dialogOpen && nav.mounted) nav.pop();
  if (!nav.mounted) return;
  if (epId != null) {
    _pushMovieBoxPlayer(nav, epId, replace: replace);
  } else {
    ScaffoldMessenger.maybeOf(nav.context)?.showSnackBar(SnackBar(content: Text(error ?? 'Gagal memuat series')));
  }
}

/// Langsung ke player film (mis. dari section Film di Beranda).
void openMovieBoxPlayer(BuildContext context, String movieId) =>
    _pushMovieBoxPlayer(Navigator.of(context), movieId);

/// Halaman daftar Film (dari tab Menu).
void openMovieBox(BuildContext context) {
  final nav = Navigator.of(context);
  nav.push(
    fadeRoute(
      MovieBoxScreen(
        onBackClick: () => nav.maybePop(),
        onMovieClick: (id) => _pushMovieBoxPlayer(nav, id),
      ),
    ),
  );
}

// ---------------------------------------------------------------- Tokusatsu

/// Halaman daftar Tokusatsu (dari tab Menu).
void openToku(BuildContext context) {
  final nav = Navigator.of(context);
  nav.push(
    fadeRoute(
      TokuScreen(
        onBackClick: () => nav.maybePop(),
        onPostClick: (slug) => _pushTokuPlayer(nav, slug),
        onSeriesClick: (cat) => _pushTokuSeries(nav, cat),
      ),
    ),
  );
}

void _pushTokuSeries(NavigatorState nav, TokuCategory cat) {
  nav.push(
    fadeRoute(
      TokuSeriesScreen(
        category: cat,
        onBackClick: () => nav.maybePop(),
        onPostClick: (slug) => _pushTokuPlayer(nav, slug),
      ),
    ),
  );
}

/// Buka series dari slug kategori (mis. dari kartu di player).
Future<void> _openTokuSeriesBySlug(NavigatorState nav, String slug) async {
  final container = ProviderScope.containerOf(nav.context, listen: false);
  final cat = await container.read(tokuRepositoryProvider).categoryBySlug(slug);
  if (cat != null && nav.mounted) _pushTokuSeries(nav, cat);
}

/// Player tokusatsu. Ganti episode MENGGANTI layar (tidak menumpuk).
void _pushTokuPlayer(NavigatorState nav, String slug, {bool replace = false}) {
  final route = fadeRoute<void>(
    TokuPlayerScreen(
      slug: slug,
      onBackClick: () => nav.maybePop(),
      onEpisodeChange: (next) => _pushTokuPlayer(nav, next, replace: true),
      onSeriesClick: (s) => unawaited(_openTokuSeriesBySlug(nav, s)),
    ),
  );
  if (replace) {
    nav.pushReplacement(route);
  } else {
    nav.push(route);
  }
}

/// Halaman beli Premium.
void openPremium(BuildContext context) {
  Navigator.of(context).push(fadeRoute(const PremiumScreen()));
}

/// Halaman top up ZCoin.
void openCoin(BuildContext context) {
  Navigator.of(context).push(fadeRoute(const CoinScreen()));
}


/// Halaman daftar Komik (dari tab Menu / "Lihat semua" di Beranda).
void openComic(BuildContext context) {
  final nav = Navigator.of(context);
  nav.push(
    fadeRoute(
      ComicScreen(
        onBackClick: () => nav.maybePop(),
        onComicClick: (key) => _pushComicDetail(nav, key),
      ),
    ),
  );
}

/// Detail komik. [comicKey] = kunci komik (ComicKey); dari Beranda/tab Komik
/// /Profil cukup oper slug apa adanya dari ComicRepository.
void openComicDetail(BuildContext context, String comicKey) =>
    _pushComicDetail(Navigator.of(context), comicKey);

void _pushComicDetail(NavigatorState nav, String comicKey) {
  nav.push(
    fadeRoute(
      ComicDetailScreen(
        comicKey: comicKey,
        onBackClick: () => nav.maybePop(),
        onChapterClick: (chapterSlug, title, cover) => nav.push(
          fadeRoute(
            ComicReaderScreen(
              args: ComicReaderArgs(
                chapterSlug: chapterSlug,
                comicKey: comicKey,
                title: title,
                cover: cover,
              ),
              onBackClick: () => nav.maybePop(),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Buka reader langsung di chapter tertentu (mis. "Lanjutkan Baca" dari Profil).
void openComicReader(
  BuildContext context, {
  required String comicKey,
  required String chapterSlug,
  String? title,
  String? cover,
}) {
  final nav = Navigator.of(context);
  nav.push(
    fadeRoute(
      ComicReaderScreen(
        args: ComicReaderArgs(
          chapterSlug: chapterSlug,
          comicKey: comicKey,
          title: title,
          cover: cover,
        ),
        onBackClick: () => nav.maybePop(),
      ),
    ),
  );
}

/// Cuplix tidak lagi punya tab sendiri; kartu Cuplix di tab Menu membukanya
/// sebagai halaman biasa (tombol back di kiri atas).
void openCuplix(BuildContext context) {
  final nav = Navigator.of(context);
  nav.push(
    fadeRoute(
      Scaffold(
        backgroundColor: Colors.black,
        body: Stack(
          children: [
            CuplixScreen(
              isTabActive: true,
              onWatchAnime: (movieId, episodeId) =>
                  _pushPlayer(nav, movieId, episodeId),
            ),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Material(
                  color: Colors.black.withValues(alpha: 0.45),
                  shape: const CircleBorder(),
                  child: IconButton(
                    onPressed: () => nav.maybePop(),
                    icon: const Icon(Icons.arrow_back, color: Colors.white),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
