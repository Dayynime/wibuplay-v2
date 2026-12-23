import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/error_message.dart';
import '../../../core/achievements.dart';
import '../../../core/premium_access.dart' show latestEpisodeIndex;
import '../../../data/api/anichin_network.dart';
import '../../../data/models/anichin_models.dart';
import '../../../data/models/anime_item.dart';
import '../../../data/models/episode_item.dart';
import '../../../data/models/moviebox_models.dart';
import '../../../data/models/stream_data.dart';
import '../../../data/repository/anichin_repository.dart';
import '../../../data/repository/moviebox_repository.dart';
import '../../../data/repository/toku_repository.dart' show tokuRepositoryProvider, tokuCleanTitle;
import '../../../providers.dart';

/// Port PlayerUiState.
class PlayerUiState {
  const PlayerUiState({
    this.movieId = '',
    this.currentEpisodeId = '',
    this.anime,
    this.episodes = const [],
    this.episodesLoaded = false,
    this.hasMoreEpisodes = false,
    this.isLoadingMoreEpisodes = false,
    this.streamData,
    this.selectedServer,
    this.recommended = const [],
    this.isLoadingStream = false,
    this.streamError,
    this.isFullscreen = false,
    this.autoNextCountdown,
    this.resumePositionMs = 0,
  });

  final String movieId;
  final String currentEpisodeId;
  final AnimeItem? anime;
  final List<EpisodeItem> episodes;

  /// True setelah daftar episode selesai dimuat (sukses ATAU gagal).
  final bool episodesLoaded;

  /// Masih ada halaman episode berikutnya di API (tombol "Muat lebih banyak").
  final bool hasMoreEpisodes;
  final bool isLoadingMoreEpisodes;
  final StreamData? streamData;
  final StreamServer? selectedServer;
  final List<AnimeItem> recommended;
  final bool isLoadingStream;
  final String? streamError;
  final bool isFullscreen;

  /// null kalau tidak sedang menghitung mundur.
  final int? autoNextCountdown;
  final int resumePositionMs;

  /// Field nullable memakai fungsi supaya bisa diisi null secara eksplisit.
  PlayerUiState copyWith({
    String? currentEpisodeId,
    AnimeItem? anime,
    List<EpisodeItem>? episodes,
    bool? episodesLoaded,
    bool? hasMoreEpisodes,
    bool? isLoadingMoreEpisodes,
    StreamData? streamData,
    StreamServer? Function()? selectedServer,
    List<AnimeItem>? recommended,
    bool? isLoadingStream,
    String? Function()? streamError,
    bool? isFullscreen,
    int? Function()? autoNextCountdown,
    int? resumePositionMs,
  }) {
    return PlayerUiState(
      movieId: movieId,
      currentEpisodeId: currentEpisodeId ?? this.currentEpisodeId,
      anime: anime ?? this.anime,
      episodes: episodes ?? this.episodes,
      episodesLoaded: episodesLoaded ?? this.episodesLoaded,
      hasMoreEpisodes: hasMoreEpisodes ?? this.hasMoreEpisodes,
      isLoadingMoreEpisodes: isLoadingMoreEpisodes ?? this.isLoadingMoreEpisodes,
      streamData: streamData ?? this.streamData,
      selectedServer: selectedServer != null ? selectedServer() : this.selectedServer,
      recommended: recommended ?? this.recommended,
      isLoadingStream: isLoadingStream ?? this.isLoadingStream,
      streamError: streamError != null ? streamError() : this.streamError,
      isFullscreen: isFullscreen ?? this.isFullscreen,
      autoNextCountdown:
          autoNextCountdown != null ? autoNextCountdown() : this.autoNextCountdown,
      resumePositionMs: resumePositionMs ?? this.resumePositionMs,
    );
  }
}

/// Prefix id tokusatsu (sama dengan `kTokuMoviePrefix` / `kTokuEpisodePrefix`
/// di toku_player_screen.dart).
const String kTokuMovieIdPrefix = 'toku_';
const String kTokuEpisodeIdPrefix = 'toku:';

/// Prefix id donghua untuk Nobar & mini player: `donghua_<slug seri>` (sama
/// dengan movieId riwayat donghua) dan `donghua:<slug episode>`.
const String kDonghuaMovieIdPrefix = 'donghua_';
const String kDonghuaEpisodeIdPrefix = 'donghua:';

bool isDonghuaMovieId(String id) => id.startsWith(kDonghuaMovieIdPrefix);

/// Port PlayerViewModel. Argumen: (movieId, episodeId).
class PlayerController
    extends AutoDisposeFamilyNotifier<PlayerUiState, (String, String)> {
  bool _alive = true;
  int _countdownToken = 0;

  /// Halaman episode berikutnya yang akan diambil (halaman 0 dimuat di awal).
  int _episodeNextPage = 1;
  bool _fetchingMoreEpisodes = false;

  @override
  PlayerUiState build((String, String) arg) {
    _alive = true;
    ref.onDispose(() {
      _alive = false;
      _countdownToken++;
    });
    final movieId = arg.$1;
    final episodeId = arg.$2;
    // Film MovieBox (`moviebox_<id>`): dipakai Nobar & mini player supaya
    // film bisa diputar lewat jalur yang sama dengan anime.
    if (isMbMovieId(movieId)) {
      // Series: movieId = judul serial, episodeId = episode yang diputar.
      final epId = isMbEpisodeId(episodeId) ? episodeId : '$kMbEpisodePrefix${mbRawId(movieId)}';
      Future.microtask(() {
        _loadFilmInfo();
        loadEpisodeStream(epId);
      });
      return PlayerUiState(
        movieId: movieId,
        currentEpisodeId: epId,
        episodes: [EpisodeItem(id: epId, index: '1', title: 'Film')],
        episodesLoaded: true,
      );
    }
    // Tokusatsu (`toku_<series>` / `toku:<slug>`): dipakai Nobar & mini player.
    if (movieId.startsWith(kTokuMovieIdPrefix)) {
      Future.microtask(() {
        if (episodeId.startsWith(kTokuEpisodeIdPrefix)) loadEpisodeStream(episodeId);
      });
      return PlayerUiState(movieId: movieId, currentEpisodeId: episodeId);
    }
    // Donghua (`donghua_<seri>` / `donghua:<slug>`): dipakai Nobar.
    if (isDonghuaMovieId(movieId)) {
      Future.microtask(() {
        if (episodeId.startsWith(kDonghuaEpisodeIdPrefix)) loadEpisodeStream(episodeId);
      });
      return PlayerUiState(movieId: movieId, currentEpisodeId: episodeId);
    }
    Future.microtask(() {
      _loadAnimeInfo();
      _loadEpisodes();
      _loadRecommendations();
      if (episodeId.trim().isNotEmpty) loadEpisodeStream(episodeId);
    });
    return PlayerUiState(movieId: movieId, currentEpisodeId: episodeId);
  }

  void _update(PlayerUiState Function(PlayerUiState s) f) {
    if (_alive) state = f(state);
  }

  Future<void> _loadAnimeInfo() async {
    try {
      final anime = await ref.read(repositoryProvider).getMovieDetail(state.movieId);
      _update((s) => s.copyWith(anime: anime));
    } catch (_) {}
  }

  Future<void> _loadFilmInfo() async {
    try {
      final d = await ref.read(movieBoxRepositoryProvider).getDetail(mbRawId(state.movieId));
      _update((s) => s.copyWith(
            anime: AnimeItem(
              id: state.movieId,
              title: d.title,
              synopsis: d.description,
              genre: d.genre,
              year: d.year,
              type: 'Film',
              imagePoster: d.cover,
              imageCover: d.cover,
            ),
          ));
    } catch (_) {}
  }

  /// Link film: semua kualitas MP4 jadi "server". Default otomatis maksimal
  /// 1080p (2160p HEVC bikin patah-patah); kunci Premium diurus layar.
  Future<void> _loadFilmStream(String episodeId) async {
    final repo = ref.read(repositoryProvider);
    final resumeMs = repo.historyForEpisode(episodeId)?.playbackPositionMs ?? 0;
    final localServer = await _localServer(episodeId);
    final ep = EpisodeItem(id: episodeId, index: '1', title: 'Film');
    try {
      final streams = await ref.read(movieBoxRepositoryProvider).getStreams(mbRawId(episodeId));
      final servers = [
        for (final st in streams)
          StreamServer(link: st.url, quality: st.quality, type: 'moviebox', name: st.isHevc ? 'HEVC' : 'H.264'),
      ];
      StreamServer? def;
      for (var i = 0; i < streams.length && def == null; i++) {
        if (streams[i].qualityValue <= 1080) def = servers[i];
      }
      def ??= servers.isEmpty ? null : servers.last;
      if (servers.isEmpty && localServer == null) {
        _update((s) => s.copyWith(isLoadingStream: false, streamError: () => 'Video film ini belum tersedia'));
        return;
      }
      _update((s) => s.copyWith(
            streamData: StreamData(episode: ep, server: [if (localServer != null) localServer, ...servers]),
            selectedServer: () => localServer ?? def,
            isLoadingStream: false,
            resumePositionMs: resumeMs,
          ));
    } catch (e) {
      if (localServer != null) {
        _update((s) => s.copyWith(
              streamData: StreamData(episode: ep, server: [localServer]),
              selectedServer: () => localServer,
              isLoadingStream: false,
              resumePositionMs: resumeMs,
            ));
        return;
      }
      final msg = errorMessage(e, 'Gagal memuat video film');
      _update((s) => s.copyWith(isLoadingStream: false, streamError: () => msg));
    }
  }

  /// Link tokusatsu (stream.php MP4) + info judul + daftar episode series.
  Future<void> _loadTokuStream(String episodeId) async {
    final slug = episodeId.substring(kTokuEpisodeIdPrefix.length);
    final repo = ref.read(repositoryProvider);
    final resumeMs = repo.historyForEpisode(episodeId)?.playbackPositionMs ?? 0;
    final toku = ref.read(tokuRepositoryProvider);
    try {
      final d = await toku.episode(slug);
      final ep = EpisodeItem(id: episodeId, index: d.episodeLabel ?? '1', title: tokuCleanTitle(d.title));
      final url = d.streamUrl;
      if (url == null) {
        _update((s) => s.copyWith(isLoadingStream: false, streamError: () => 'Server utama belum tersedia untuk video ini'));
        return;
      }
      final server = StreamServer(link: url, quality: 'SD', type: 'toku', name: 'Server Utama');
      _update((s) => s.copyWith(
            anime: AnimeItem(
              id: s.movieId,
              title: tokuCleanTitle(d.seriesName ?? d.title),
              synopsis: d.source,
              type: 'Tokusatsu',
              imagePoster: d.poster,
              imageCover: d.poster,
            ),
            streamData: StreamData(episode: ep, server: [server]),
            selectedServer: () => server,
            isLoadingStream: false,
            resumePositionMs: resumeMs,
          ));
      // Daftar episode series (sekali saja).
      if (!state.episodesLoaded) {
        var eps = <EpisodeItem>[ep];
        final seriesSlug = d.seriesSlug;
        if (seriesSlug != null) {
          try {
            final cat = await toku.categoryBySlug(seriesSlug);
            if (cat != null) {
              final posts = await toku.seriesPosts(cat.id);
              final list = [
                for (final p in posts)
                  if (p.episodeNum != null)
                    EpisodeItem(id: '$kTokuEpisodeIdPrefix${p.slug}', index: p.episodeLabel, title: p.shortTitle),
              ];
              if (list.isNotEmpty) eps = list;
            }
          } catch (_) {}
        }
        _update((s) => s.copyWith(episodes: eps, episodesLoaded: true, hasMoreEpisodes: false));
      }
    } catch (e) {
      final msg = errorMessage(e, 'Gagal memuat video tokusatsu');
      _update((s) => s.copyWith(isLoadingStream: false, streamError: () => msg));
    }
  }

  /// Link donghua (mp4 dari /video-source) + info judul + daftar episode.
  /// Server tetap memutuskan akses (token Premium); non-Premium maks 480p.
  Future<void> _loadDonghuaStream(String episodeId) async {
    final slug = episodeId.substring(kDonghuaEpisodeIdPrefix.length);
    final repo = ref.read(repositoryProvider);
    final resumeMs = repo.historyForEpisode(episodeId)?.playbackPositionMs ?? 0;
    final anichin = ref.read(anichinRepositoryProvider);
    AnichinEpisodeDetail? detail;
    try {
      detail = await anichin.getEpisode(slug);
    } catch (_) {}
    if (!_alive) return;

    String? epLabel;
    for (final e in detail?.episodes ?? const <AnichinEpisodeRef>[]) {
      if (e.slug == slug) epLabel = e.episode;
    }
    final fullName = detail?.name ?? '';
    final title = fullName.replaceFirst(RegExp(r'\s+(episode|eps?)\s+[\d.]+.*$', caseSensitive: false), '').trim();
    epLabel ??= RegExp(r'(?:episode|eps?)\s+([\d.]+)', caseSensitive: false).firstMatch(fullName)?.group(1);
    final ep = EpisodeItem(id: episodeId, index: epLabel ?? '1', title: fullName.isEmpty ? 'Episode' : fullName);
    final d = detail;
    if (d != null) {
      final poster = AnichinNetwork.imageUrl(d.thumbnail);
      _update((s) => s.copyWith(
            anime: AnimeItem(
              id: s.movieId,
              title: title.isEmpty ? fullName : title,
              synopsis: d.sinopsis,
              genre: d.genres.join(', '),
              type: 'Donghua',
              imagePoster: poster,
              imageCover: poster,
            ),
          ));
      if (!state.episodesLoaded && d.episodes.isNotEmpty) {
        final eps = [
          for (final e in d.episodes)
            EpisodeItem(
              id: '$kDonghuaEpisodeIdPrefix${e.slug}',
              index: e.episode ?? '',
              title: e.name ?? 'Episode ${e.episode ?? ''}',
            ),
        ];
        _update((s) => s.copyWith(episodes: eps, episodesLoaded: true, hasMoreEpisodes: false));
      }
    }

    try {
      final video = await anichin.getVideoSource(slug);
      final medias = video.medias
          .where((m) => (m.url ?? '').trim().isNotEmpty && AnichinRepository.qualityRank(m.quality) >= 0)
          .toList()
        ..sort((a, b) => AnichinRepository.qualityRank(a.quality).compareTo(AnichinRepository.qualityRank(b.quality)));
      final premium = ref.read(myPremiumProvider).valueOrNull == true;
      final allowed = premium
          ? medias
          : [
              for (final m in medias)
                if (AnichinRepository.qualityRank(m.quality) <=
                    AnichinRepository.qualityRank(AnichinRepository.nonPremiumMaxQuality))
                  m,
            ];
      if (allowed.isEmpty) {
        _update((s) => s.copyWith(isLoadingStream: false, streamError: () => 'Video donghua ini belum tersedia'));
        return;
      }
      final servers = [
        for (final m in allowed)
          StreamServer(link: m.url, quality: AnichinRepository.qualityLabel(m.quality), type: 'donghua', name: 'Donghua'),
      ];
      final best = AnichinRepository.pickMedia(allowed, maxQuality: premium ? 'ultra' : AnichinRepository.nonPremiumMaxQuality);
      final def = best == null ? servers.last : servers[allowed.indexOf(best)];
      _update((s) => s.copyWith(
            streamData: StreamData(episode: ep, server: servers),
            selectedServer: () => def,
            isLoadingStream: false,
            resumePositionMs: resumeMs,
          ));
    } catch (e) {
      final msg = errorMessage(e, 'Gagal memuat video donghua');
      _update((s) => s.copyWith(isLoadingStream: false, streamError: () => msg));
    }
  }

  Future<void> _loadEpisodes() async {
    try {
      final eps = await ref.read(repositoryProvider).getMovieEpisodes(state.movieId, page: 0);
      _episodeNextPage = 1;
      _update((s) => s.copyWith(
            episodes: eps,
            episodesLoaded: true,
            hasMoreEpisodes: _maybeMore(eps),
          ));
      // Kalau episode awal kosong, putar episode pertama
      if (_alive && state.currentEpisodeId.trim().isEmpty && eps.isNotEmpty) {
        final id = eps.first.id;
        if (id != null) loadEpisodeStream(id);
      }
    } catch (_) {
      _update((s) => s.copyWith(episodesLoaded: true));
    }
  }

  /// Masih ada episode yang belum dimuat? (nomor episode terbesar > jumlah
  /// yang sudah ada di daftar).
  bool _maybeMore(List<EpisodeItem> eps) =>
      eps.isNotEmpty && latestEpisodeIndex(eps.map((e) => e.index)) > eps.length;

  /// Ambil halaman episode berikutnya (tombol "Muat lebih banyak").
  /// Halaman kosong / isinya duplikat semua = sudah habis.
  Future<void> loadMoreEpisodes() async {
    if (_fetchingMoreEpisodes || !state.hasMoreEpisodes || state.episodes.isEmpty) return;
    if (isMbMovieId(state.movieId) || state.movieId.startsWith(kTokuMovieIdPrefix) || isDonghuaMovieId(state.movieId)) return;
    final page = _episodeNextPage;
    _fetchingMoreEpisodes = true;
    _update((s) => s.copyWith(isLoadingMoreEpisodes: true));
    try {
      final list = await ref.read(repositoryProvider).getMovieEpisodes(state.movieId, page: page);
      final existing = state.episodes.map((e) => e.id).toSet();
      final fresh = list.where((e) => e.id == null || !existing.contains(e.id)).toList();
      _episodeNextPage = page + 1;
      final merged = [...state.episodes, ...fresh];
      _update((s) => s.copyWith(
            episodes: merged,
            hasMoreEpisodes: fresh.isNotEmpty && _maybeMore(merged),
          ));
    } catch (_) {
      // Gagal jaringan: biarkan hasMore, user bisa ketuk lagi.
    } finally {
      _fetchingMoreEpisodes = false;
      _update((s) => s.copyWith(isLoadingMoreEpisodes: false));
    }
  }

  Future<void> _loadRecommendations() async {
    try {
      final list = await ref.read(repositoryProvider).getHomeCategory('random', 0);
      _update((s) => s.copyWith(recommended: list.take(8).toList()));
    } catch (_) {}
  }

  Future<void> loadEpisodeStream(String episodeId) async {
    cancelAutoNext();
    _update((s) => s.copyWith(
          currentEpisodeId: episodeId,
          isLoadingStream: true,
          // Buang link episode sebelumnya supaya tidak ikut diputar kalau
          // episode baru ini ternyata terkunci / gagal dimuat.
          selectedServer: () => null,
          streamError: () => null,
        ));

    if (isMbEpisodeId(episodeId)) {
      await _loadFilmStream(episodeId);
      return;
    }
    if (episodeId.startsWith(kTokuEpisodeIdPrefix)) {
      await _loadTokuStream(episodeId);
      return;
    }
    if (episodeId.startsWith(kDonghuaEpisodeIdPrefix)) {
      await _loadDonghuaStream(episodeId);
      return;
    }

    final repo = ref.read(repositoryProvider);
    // Posisi tersimpan untuk melanjutkan tontonan
    final resumeMs = repo.historyForEpisode(episodeId)?.playbackPositionMs ?? 0;

    // Episode yang sudah didownload (khusus Premium) diputar dari file lokal.
    final localServer = await _localServer(episodeId);

    try {
      final data = await repo.getEpisodeStream(episodeId);
      // Server dengan kualitas sesuai pengaturan (Pengaturan > Kualitas Video
      // Default); kalau tidak ada yang cocok, pakai server valid pertama.
      final prefQuality = ref.read(localStoreProvider).defaultQuality;
      StreamServer? defaultServer;
      StreamServer? firstValid;
      for (final s in data.server) {
        final link = s.link;
        if (link == null || link.trim().isEmpty) continue;
        firstValid ??= s;
        if (defaultServer == null && (s.quality ?? '').contains(prefQuality)) {
          defaultServer = s;
        }
      }
      defaultServer ??= firstValid;
      // File offline jadi pilihan pertama (hemat kuota, tetap bisa ganti server).
      final merged = localServer == null
          ? data
          : StreamData(
              episode: data.episode,
              episodeNext: data.episodeNext,
              hasNextEpisode: data.hasNextEpisode,
              server: [localServer, ...data.server],
            );
      _update((s) => s.copyWith(
            streamData: merged,
            selectedServer: () => localServer ?? defaultServer,
            isLoadingStream: false,
            resumePositionMs: resumeMs,
          ));
    } catch (e) {
      if (localServer != null) {
        // Gagal ambil stream (kemungkinan offline) tapi file lokal ada:
        // putar dari file; next episode / ganti server disembunyikan.
        final dl = ref.read(localStoreProvider).downloadFor(episodeId);
        _update((s) => s.copyWith(
              streamData: StreamData(
                episode: EpisodeItem(
                  id: episodeId,
                  title: dl?.episodeTitle,
                  index: dl?.episodeIndex,
                ),
                server: [localServer],
              ),
              selectedServer: () => localServer,
              isLoadingStream: false,
              resumePositionMs: resumeMs,
            ));
        return;
      }
      final msg = errorMessage(e, 'Gagal memuat server video');
      _update((s) => s.copyWith(isLoadingStream: false, streamError: () => msg));
    }
  }

  /// Server "Offline" dari file hasil download, atau null kalau episode ini
  /// belum didownload / filenya sudah tidak ada di disk. Memutar file offline
  /// TIDAK butuh Premium (hanya memulai download yang khusus Premium).
  Future<StreamServer?> _localServer(String episodeId) async {
    try {
      final file = ref.read(episodeDownloadManagerProvider).localFileFor(episodeId);
      if (file == null) return null;
      return StreamServer(
        link: Uri.file(file.path).toString(),
        quality: 'Offline',
        type: 'offline',
        name: 'Offline',
      );
    } catch (_) {
      return null;
    }
  }

  void selectServer(StreamServer server) {
    _update((s) => s.copyWith(selectedServer: () => server, streamError: () => null));
  }

  void setFullscreen(bool fullscreen) {
    _update((s) => s.copyWith(isFullscreen: fullscreen));
  }

  Future<void> toggleFavorite() async {
    final anime = state.anime;
    if (anime == null) return;
    await ref.read(repositoryProvider).toggleFavorite(anime);
  }

  Future<void> saveProgress(int positionMs, int durationMs) async {
    final s = state;
    // Riwayat donghua dicatat player donghua sendiri (id-nya beda format).
    if (isDonghuaMovieId(s.movieId)) return;
    EpisodeItem? ep;
    for (final e in s.episodes) {
      if (e.id == s.currentEpisodeId) {
        ep = e;
        break;
      }
    }
    ep ??= s.streamData?.episode;
    final anime = s.anime;
    final dl = ref.read(localStoreProvider).downloadFor(s.currentEpisodeId);
    // Achievement "Tamat": episode ini episode terakhir dari anime yang sudah
    // selesai tayang (status bukan ongoing, tidak ada episode berikutnya).
    final status = (anime?.status ?? '').toLowerCase();
    final sd = s.streamData;
    if (!isMbMovieId(s.movieId) &&
        !s.movieId.startsWith(kTokuMovieIdPrefix) &&
        status.isNotEmpty &&
        !status.contains('ongoing') &&
        sd != null &&
        sd.episode != null &&
        !sd.hasNextEpisode &&
        sd.episodeNext == null) {
      AchievementTracker.instance?.reportFinalEpisode(s.movieId, s.currentEpisodeId);
    }
    if (s.currentEpisodeId.trim().isNotEmpty && (anime != null || dl != null)) {
      await ref.read(repositoryProvider).saveWatchProgress(
            movieId: s.movieId,
            movieTitle: anime?.title ?? dl?.animeTitle ?? 'Anime',
            moviePoster: anime?.posterUrl ?? dl?.posterUrl ?? '',
            episodeId: s.currentEpisodeId,
            episodeIndex: ep?.index ?? '1',
            episodeTitle: ep?.title ?? 'Episode',
            playbackPositionMs: positionMs,
            durationMs: durationMs,
          );
    }
  }

  /// Hitung mundur 5 detik lalu putar episode berikutnya.
  Future<void> startAutoNextCountdown() async {
    final nextEp = state.streamData?.episodeNext;
    final hasNext = state.streamData?.hasNextEpisode == true || nextEp != null;
    if (!hasNext) return;

    final token = ++_countdownToken;
    for (var i = 5; i >= 1; i--) {
      if (!_alive || token != _countdownToken) return;
      _update((s) => s.copyWith(autoNextCountdown: () => i));
      await Future<void>.delayed(const Duration(seconds: 1));
    }
    if (!_alive || token != _countdownToken) return;
    _update((s) => s.copyWith(autoNextCountdown: () => null));

    final nextEpId = nextEp?.id ?? _findNextEpisodeIdInList();
    if (nextEpId != null && nextEpId.trim().isNotEmpty) {
      loadEpisodeStream(nextEpId);
    }
  }

  void cancelAutoNext() {
    _countdownToken++;
    if (_alive && state.autoNextCountdown != null) {
      state = state.copyWith(autoNextCountdown: () => null);
    }
  }

  /// Id episode berikutnya (dari data stream, fallback ke urutan daftar episode).
  String? get nextEpisodeId {
    // episode_next cuma valid kalau streamData milik episode yang sedang aktif;
    // saat episode baru masih loading, streamData masih punya episode lama.
    final sd = state.streamData;
    final sdEpId = sd?.episode?.id;
    final sdIsCurrent = sdEpId == null || sdEpId == state.currentEpisodeId;
    final id = sdIsCurrent ? sd?.episodeNext?.id : null;
    if (id != null && id.trim().isNotEmpty) return id;
    return _findNextEpisodeIdInList();
  }

  /// Id episode sebelumnya, dicari lewat NOMOR episode (bukan posisi di list),
  /// karena urutan list dari API bisa terbalik / tidak konsisten.
  String? get previousEpisodeId => _neighborEpisodeId(next: false);

  void playNext() {
    final id = nextEpisodeId;
    if (id != null && id.trim().isNotEmpty) loadEpisodeStream(id);
  }

  void playPrevious() {
    final id = previousEpisodeId;
    if (id != null && id.trim().isNotEmpty) loadEpisodeStream(id);
  }

  String? _findNextEpisodeIdInList() => _neighborEpisodeId(next: true);

  /// Nomor episode yang sedang diputar (desimal ikut, misal "12.5").
  double? _currentEpisodeNumber() {
    for (final e in state.episodes) {
      if (e.id == state.currentEpisodeId) return _episodeNumber(e.index);
    }
    final se = state.streamData?.episode;
    if (se != null && se.id == state.currentEpisodeId) {
      return _episodeNumber(se.index);
    }
    return null;
  }

  static double? _episodeNumber(String? raw) {
    if (raw == null) return null;
    final m = RegExp(r'\d+(?:\.\d+)?').firstMatch(raw);
    return m == null ? null : double.tryParse(m.group(0)!);
  }

  /// Episode tetangga berdasarkan nomor: next = nomor terkecil yang LEBIH
  /// BESAR dari episode sekarang, prev = nomor terbesar yang LEBIH KECIL.
  /// Tidak bergantung pada urutan list (asc/desc).
  String? _neighborEpisodeId({required bool next}) {
    final cur = _currentEpisodeNumber();
    if (cur == null) return null;
    String? bestId;
    double? bestNum;
    for (final e in state.episodes) {
      final id = e.id;
      if (id == null || id.trim().isEmpty || id == state.currentEpisodeId) continue;
      final n = _episodeNumber(e.index);
      if (n == null) continue;
      if (next) {
        if (n > cur && (bestNum == null || n < bestNum)) {
          bestNum = n;
          bestId = id;
        }
      } else {
        if (n < cur && (bestNum == null || n > bestNum)) {
          bestNum = n;
          bestId = id;
        }
      }
    }
    return bestId;
  }
}

final playerControllerProvider = NotifierProvider.autoDispose
    .family<PlayerController, PlayerUiState, (String, String)>(PlayerController.new);
