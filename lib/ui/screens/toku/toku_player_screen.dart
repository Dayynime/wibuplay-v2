import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import 'package:wibuplay/core/wp_video.dart';

import '../../../core/error_message.dart';
import '../../../core/pip_controller.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/watch_xp_gate.dart';
import '../../../data/models/comment_models.dart';
import '../../../data/models/stream_data.dart';
import '../../../data/repository/anime_repository.dart';
import '../../../data/repository/nobar_repository.dart' show NobarException;
import '../../../data/repository/toku_repository.dart';
import '../../../providers.dart';
import '../../components/common_components.dart';
import '../../components/net_image.dart';
import '../../glass/glass.dart';
import '../comments/comments_section.dart';
import '../nobar/nobar_lobby_screen.dart' show openNobarRoom;
import '../player/player_gestures.dart';
import '../player/player_screen.dart';
import '../player/player_settings_sheet.dart';

/// Id episode tokusatsu di riwayat tontonan: `toku:<slug postingan>`.
const String kTokuEpisodePrefix = 'toku:';

/// Id judul tokusatsu di riwayat: `toku_<slug series>` (atau slug postingan
/// untuk movie yang tidak punya series).
const String kTokuMoviePrefix = 'toku_';

/// Player tokusatsu: video MP4 dari proxy tokusatsuindo (stream.php) lewat
/// ExoPlayer (WpVideoController). Desain sama dengan player lain: kontrol
/// gaya Animo, tahan 2x, PiP, grid episode, komentar.
class TokuPlayerScreen extends ConsumerStatefulWidget {
  const TokuPlayerScreen({
    super.key,
    required this.slug,
    required this.onBackClick,
    required this.onEpisodeChange,
    required this.onSeriesClick,
  });

  final String slug;
  final VoidCallback onBackClick;

  /// Ganti episode (mengganti layar player, tidak menumpuk).
  final ValueChanged<String> onEpisodeChange;

  /// Buka halaman series dari kategori [slug].
  final ValueChanged<String> onSeriesClick;

  @override
  ConsumerState<TokuPlayerScreen> createState() => _TokuPlayerScreenState();
}

class _TokuPlayerScreenState extends ConsumerState<TokuPlayerScreen> with WidgetsBindingObserver {
  bool _inForeground = true;

  WpVideoController? _vc;
  String? _loadedUrl;
  int _decoderLevel = WpDecoder.savedLevel;
  int _decoderRetries = 0;
  final ValueNotifier<PlayerPlayback> _pb = ValueNotifier<PlayerPlayback>(const PlayerPlayback());

  bool _showControls = true;
  bool _fullscreen = false;
  bool _playerError = false;
  bool _wasPlaying = false;
  bool _holdBoost = false;
  bool _flashVisible = false;
  bool _flashForward = true;
  bool _synopsisExpanded = false;
  double _speed = 1.0;
  int _detailTab = 0;
  int _tickCount = 0;
  bool _creatingNobar = false;

  /// Episode berikutnya (untuk prefetch link).
  String? _nextSlug;

  /// true saat pindah ke Nobar: jangan memuat video lagi.
  bool _leaving = false;

  Timer? _hideTimer;
  Timer? _tick;
  Timer? _flashTimer;

  final PlayerLevels _levels = PlayerLevels();
  final GlobalKey _tabsKey = GlobalKey();
  final GlobalKey _commentsKey = GlobalKey();
  late final AnimeRepository _repo;

  // Riwayat tontonan (diisi tiap build dari detail episode).
  String? _histMovieId;
  String _histTitle = 'Tokusatsu';
  String _histPoster = '';
  String? _histEpNumber;

  String get _histEpisodeId => '$kTokuEpisodePrefix${widget.slug}';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    _repo = ref.read(repositoryProvider);
    _tick = Timer.periodic(const Duration(seconds: 1), _onTick);
    _levels.init();
    PipController.isInPip.addListener(_onPip);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _inForeground = state == AppLifecycleState.resumed;
  }

  @override
  void dispose() {
    _saveHistory();
    WidgetsBinding.instance.removeObserver(this);
    WatchXpGate.release(this);
    _hideTimer?.cancel();
    _tick?.cancel();
    _flashTimer?.cancel();
    _levels.dispose();
    PipController.isInPip.removeListener(_onPip);
    PipController.setCanEnter(false);
    final vc = _vc;
    _vc = null;
    vc?.removeListener(_onVideo);
    vc?.dispose();
    _pb.dispose();
    WakelockPlus.disable();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    super.dispose();
  }

  // ---------------------------------------------------------------- pemutar

  Future<void> _loadUrl(String url) async {
    if (!mounted || url == _loadedUrl) return;
    _loadedUrl = url;
    final old = _vc;
    final resumeMs =
        old?.value.position.inMilliseconds ?? (_repo.historyForEpisode(_histEpisodeId)?.playbackPositionMs ?? 0);
    old?.removeListener(_onVideo);

    final WpVideoController vc;
    try {
      vc = WpVideoController.networkUrl(
        Uri.parse(url),
        httpHeaders: TokuNetwork.streamHeaders,
        decoderLevel: _decoderLevel,
      );
    } catch (_) {
      if (mounted) setState(() => _playerError = true);
      return;
    }
    _vc = vc;
    _wasPlaying = false;
    _playerError = false;
    _pb.value = const PlayerPlayback();
    if (mounted) setState(() {});
    await old?.dispose();

    try {
      await vc.initialize();
      if (!mounted || _vc != vc) return;
      final total = vc.value.duration.inMilliseconds;
      if (resumeMs > 0 && (total <= 0 || resumeMs < total - 15000)) {
        await vc.seekTo(Duration(milliseconds: resumeMs));
      }
      if (!mounted || _vc != vc) return;
      final sz = vc.value.size;
      if (sz.width > 0 && sz.height > 0) {
        PipController.setAspectRatio(sz.width.round(), sz.height.round());
      }
      vc.addListener(_onVideo);
      await vc.play();
      if (!mounted || _vc != vc) return;
      if (_speed != 1.0) await vc.setPlaybackSpeed(_speed);
      _onVideo();
      setState(() {});
      // Siapkan link episode berikutnya supaya pindah episode langsung jalan.
      final next = _nextSlug;
      if (next != null) ref.read(tokuRepositoryProvider).prefetch(next);
    } catch (e) {
      if (!mounted || _vc != vc) return;
      final desc = vc.value.errorDescription ?? '$e';
      if (desc.toLowerCase().contains('decoder') &&
          _decoderRetries < WpDecoder.maxLevel &&
          _decoderLevel < WpDecoder.maxLevel) {
        _decoderRetries++;
        _decoderLevel++;
        _vc = null;
        _loadedUrl = null;
        vc.removeListener(_onVideo);
        try {
          await vc.dispose();
        } catch (_) {}
        await Future<void>.delayed(const Duration(milliseconds: 500));
        if (mounted) await _loadUrl(url);
        return;
      }
      _pb.value = const PlayerPlayback(isBuffering: false);
      setState(() => _playerError = true);
    }
  }

  /// Ambil ulang link video (token player cuma ~2 jam).
  void _reload() {
    _saveHistory();
    _loadedUrl = null;
    _decoderRetries = 0;
    setState(() => _playerError = false);
    ref.read(tokuRepositoryProvider).forgetStream(widget.slug);
    ref.invalidate(tokuEpisodeInfoProvider(widget.slug));
    ref.invalidate(tokuEpisodeProvider(widget.slug));
  }

  void _onVideo() {
    final vc = _vc;
    if (vc == null || !mounted) return;
    final v = vc.value;
    if (v.hasError && !_playerError) setState(() => _playerError = true);
    final snap = PlayerPlayback(
      isPlaying: v.isPlaying,
      isBuffering: v.hasError ? false : (v.isBuffering || !v.isInitialized),
      positionMs: v.position.inMilliseconds,
      durationMs: v.duration.inMilliseconds < 0 ? 0 : v.duration.inMilliseconds,
    );
    _pb.value = snap;
    if (snap.isPlaying != _wasPlaying) {
      _wasPlaying = snap.isPlaying;
      WakelockPlus.toggle(enable: snap.isPlaying);
      PipController.setCanEnter(snap.isPlaying);
      _scheduleHide();
    }
  }

  void _onTick(Timer t) {
    if (!mounted) return;
    final vc = _vc;
    if (vc == null || !vc.value.isPlaying) return;
    _tickCount++;
    if (_tickCount % 5 == 0) _saveHistory();
    if ((_inForeground || _inPip) && !vc.value.isBuffering && WatchXpGate.onActiveSecond(this)) {
      unawaited(
        ref.read(xpRepositoryProvider).sendHeartbeat(minutes: 1).then((ok) {
          if (ok && mounted) ref.invalidate(myXpProvider);
        }),
      );
    }
  }

  void _saveHistory() {
    final vc = _vc;
    final movieId = _histMovieId;
    if (vc == null || movieId == null || !vc.value.isInitialized || _playerError) return;
    final dur = vc.value.duration.inMilliseconds;
    if (dur <= 0) return;
    final ep = _histEpNumber;
    unawaited(_repo.saveWatchProgress(
      movieId: movieId,
      movieTitle: _histTitle,
      moviePoster: _histPoster,
      episodeId: _histEpisodeId,
      episodeIndex: ep ?? '1',
      episodeTitle: ep == null ? 'Movie' : 'Episode $ep',
      playbackPositionMs: vc.value.position.inMilliseconds,
      durationMs: dur,
    ));
  }

  void _seekMs(int ms) {
    final vc = _vc;
    if (vc == null) return;
    final dur = _pb.value.durationMs;
    final target = ms.clamp(0, dur < 0 ? 0 : dur).toInt();
    vc.seekTo(Duration(milliseconds: target));
    _pb.value = _pb.value.copyWith(positionMs: target);
  }

  void _seekBy(int deltaMs) {
    _seekMs(_pb.value.positionMs + deltaMs);
    _scheduleHide();
  }

  void _togglePlay() {
    final vc = _vc;
    if (vc == null) return;
    vc.value.isPlaying ? vc.pause() : vc.play();
    _scheduleHide();
  }

  void _doubleTapSeek({required bool forward}) {
    _seekMs(_pb.value.positionMs + (forward ? 10000 : -10000));
    _flashTimer?.cancel();
    setState(() {
      _flashForward = forward;
      _flashVisible = true;
    });
    _flashTimer = Timer(const Duration(milliseconds: 600), () {
      if (mounted) setState(() => _flashVisible = false);
    });
  }

  void _setSpeed(double v) {
    _speed = v;
    _vc?.setPlaybackSpeed(v);
    if (mounted) setState(() {});
  }

  // ---------------------------------------------------------------- kontrol

  bool get _inPip => PipController.isInPip.value;

  void _onPip() {
    if (!mounted) return;
    setState(() {
      if (_inPip) _showControls = false;
    });
    if (!_inPip) {
      Future<void>.delayed(const Duration(milliseconds: 300), () {
        if (mounted && !_inForeground) _vc?.pause();
      });
    }
  }

  Future<void> _enterPip() async {
    final ok = await PipController.enter();
    if (!ok && mounted) _toast('Picture-in-Picture tidak tersedia di perangkat ini');
  }

  void _scheduleHide() {
    _hideTimer?.cancel();
    if (_showControls && _pb.value.isPlaying) {
      _hideTimer = Timer(const Duration(milliseconds: 3500), () {
        if (mounted) setState(() => _showControls = false);
      });
    }
  }

  void _toggleOverlay() {
    setState(() => _showControls = !_showControls);
    _scheduleHide();
  }

  void _startHoldBoost() {
    final vc = _vc;
    if (vc == null || !vc.value.isInitialized || !vc.value.isPlaying || _holdBoost) return;
    HapticFeedback.selectionClick();
    _hideTimer?.cancel();
    vc.setPlaybackSpeed(_speed >= 2.0 ? _speed : 2.0);
    setState(() {
      _holdBoost = true;
      _showControls = false;
    });
  }

  void _endHoldBoost() {
    if (!_holdBoost) return;
    _vc?.setPlaybackSpeed(_speed);
    if (mounted) setState(() => _holdBoost = false);
  }

  void _setFullscreen(bool fullscreen) {
    setState(() => _fullscreen = fullscreen);
    if (fullscreen) {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
      SystemChrome.setPreferredOrientations([DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]);
    } else {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
      SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    }
  }

  void _toast(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  void _openSpeedSheet() {
    showGlassSheet<void>(
      context: context,
      backgroundColor: AppColors.surfaceDark,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (sheet) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Kecepatan Putar',
                style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final s in kPlaybackSpeeds)
                    ChoiceChip(
                      label: Text(s == 1.0 ? 'Normal' : speedLabel(s)),
                      selected: s == _speed,
                      onSelected: (_) {
                        _setSpeed(s);
                        Navigator.of(sheet).pop();
                      },
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Pilih server: Server Utama (ExoPlayer) atau cadangan Google Drive (browser).
  void _openServerSheet(TokuEpisodeDetail? d) {
    final backups = d?.backupUrls ?? const <String>[];
    showGlassSheet<void>(
      context: context,
      backgroundColor: AppColors.surfaceDark,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (sheet) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 16, 12, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(8, 0, 8, 6),
                child: Text(
                  'Pilih Server',
                  style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w700),
                ),
              ),
              ListTile(
                leading: const Icon(Icons.play_circle_fill_rounded, color: AppColors.accentViolet),
                title: const Text('Server Utama (SD)', style: TextStyle(color: Colors.white)),
                subtitle: const Text('Diputar langsung di app', style: TextStyle(color: AppColors.textMuted)),
                trailing: const Icon(Icons.check_rounded, color: AppColors.accentViolet),
                onTap: () {
                  Navigator.of(sheet).pop();
                  if (_playerError) _reload();
                },
              ),
              for (var i = 0; i < backups.length; i++)
                ListTile(
                  leading: const Icon(Icons.open_in_new_rounded, color: AppColors.textSecondary),
                  title: Text('Cadangan ${i + 1} (Google Drive)', style: const TextStyle(color: Colors.white)),
                  subtitle: const Text('Dibuka di browser', style: TextStyle(color: AppColors.textMuted)),
                  onTap: () {
                    Navigator.of(sheet).pop();
                    _vc?.pause();
                    unawaited(launchUrl(Uri.parse(backups[i]), mode: LaunchMode.externalApplication));
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// Bikin room Nobar dari episode ini, lalu pindah ke layar Nobar
  /// (player ini ditutup supaya cuma satu video yang jalan).
  Future<void> _startNobar(TokuEpisodeDetail? d) async {
    final movieId = _histMovieId;
    if (d == null || movieId == null || d.streamUrl == null) {
      _toast('Tunggu video termuat dulu');
      return;
    }
    if (_creatingNobar) return;
    _creatingNobar = true;
    _toast('Membuat room nobar…');
    try {
      final vc = _vc;
      final pos = vc != null && vc.value.isInitialized ? vc.value.position.inMilliseconds : 0;
      final ep = d.episodeLabel;
      final room = await ref.read(nobarRepositoryProvider).create(
            movieId: movieId,
            episodeId: _histEpisodeId,
            movieTitle: ep == null ? _histTitle : '$_histTitle • Episode $ep',
            posterUrl: d.poster.isEmpty ? null : d.poster,
            positionMs: pos,
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      _saveHistory();
      final old = _vc;
      _vc = null;
      _leaving = true;
      old?.removeListener(_onVideo);
      await old?.pause();
      await old?.dispose();
      WakelockPlus.disable();
      if (mounted) setState(() {});
      if (mounted) await openNobarRoom(context, room, replace: true);
    } on NobarException catch (e) {
      if (mounted) _toast(e.message);
    } catch (_) {
      if (mounted) _toast('Gagal membuat room nobar');
    } finally {
      _creatingNobar = false;
    }
  }

  void _scrollToComments() {
    if (_detailTab != 1) setState(() => _detailTab = 1);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _tabsKey.currentContext;
      if (!mounted || ctx == null) return;
      Scrollable.ensureVisible(ctx, duration: const Duration(milliseconds: 350), curve: Curves.easeOutCubic);
    });
  }

  Future<void> _share(String title) async {
    await PipController.setCanEnter(false);
    try {
      await Share.share('Nonton "$title" di Zenime!');
    } finally {
      PipController.setCanEnter(_pb.value.isPlaying);
    }
  }

  // ---------------------------------------------------------------- build

  @override
  Widget build(BuildContext context) {
    // Info halaman (1 request) tampil duluan; link video menyusul.
    final info = ref.watch(tokuEpisodeInfoProvider(widget.slug)).valueOrNull;
    final async = ref.watch(tokuEpisodeProvider(widget.slug));
    final d = async.valueOrNull ?? info;
    final seriesAsync = d?.seriesSlug == null ? null : ref.watch(tokuEpisodesBySlugProvider(d!.seriesSlug!));
    final episodes = (seriesAsync?.valueOrNull ?? const <TokuPost>[]).where((p) => p.episodeNum != null).toList();

    // Mulai putar begitu link siap.
    final url = async.valueOrNull?.streamUrl;
    if (url != null && url != _loadedUrl && !_leaving) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _loadUrl(url));
    }

    if (d != null) {
      _histMovieId = '$kTokuMoviePrefix${d.seriesSlug ?? d.slug}';
      _histTitle = tokuCleanTitle(d.seriesName ?? d.title);
      _histPoster = d.poster;
      _histEpNumber = d.episodeLabel;
    }

    final idx = episodes.indexWhere((e) => e.slug == widget.slug);
    final prev = idx > 0 ? episodes[idx - 1].slug : null;
    final next = (idx >= 0 && idx + 1 < episodes.length) ? episodes[idx + 1].slug : null;
    _nextSlug = next;

    final videoArea = _videoArea(async, d, prev, next);

    return PopScope(
      canPop: !_fullscreen,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _fullscreen) _setFullscreen(false);
      },
      child: GlassScaffold(
        backgroundColor: AppColors.backgroundDark,
        body: ValueListenableBuilder<bool>(
          valueListenable: PipController.isInPip,
          builder: (context, inPip, _) {
            if (_fullscreen || inPip) return ColoredBox(color: Colors.black, child: videoArea);
            return SafeArea(
              bottom: false,
              child: Column(
                children: [
                  AspectRatio(aspectRatio: 16 / 9, child: videoArea),
                  Expanded(child: _details(d, async, episodes, seriesAsync?.isLoading ?? false, next)),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _videoArea(AsyncValue<TokuEpisodeDetail> async, TokuEpisodeDetail? d, String? prev, String? next) {
    Widget body;
    if (async.hasError && !async.isLoading) {
      body = ErrorState(
        message: errorMessage(async.error!, 'Gagal mengambil video.'),
        onRetry: _reload,
      );
    } else if (async.hasValue && async.value!.streamUrl == null) {
      body = Center(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Server utama belum tersedia untuk video ini.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white),
              ),
              if (async.value!.backupUrls.isNotEmpty) ...[
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: () => _openServerSheet(async.value),
                  child: const Text('Pakai server cadangan'),
                ),
              ],
            ],
          ),
        ),
      );
    } else if (_vc == null) {
      body = const Center(child: CircularProgressIndicator(color: AppColors.accentViolet));
    } else {
      body = _player(d, prev, next);
    }
    final ready = _vc != null && async.valueOrNull?.streamUrl != null;
    return ColoredBox(
      color: Colors.black,
      child: Stack(
        fit: StackFit.expand,
        children: [
          body,
          if (!ready)
            Positioned(
              top: 6,
              left: 6,
              child: IconButton(
                onPressed: _fullscreen ? () => _setFullscreen(false) : widget.onBackClick,
                style: IconButton.styleFrom(backgroundColor: Colors.black.withValues(alpha: 0.45)),
                icon: const Icon(Icons.arrow_back, color: Colors.white),
              ),
            ),
        ],
      ),
    );
  }

  Widget _videoSurface() {
    final vc = _vc;
    if (vc == null || !vc.value.isInitialized) return const ColoredBox(color: Colors.black);
    final ratio = vc.value.aspectRatio;
    return ColoredBox(
      color: Colors.black,
      child: Center(
        child: AspectRatio(aspectRatio: ratio > 0 ? ratio : 16 / 9, child: WpVideoView(vc)),
      ),
    );
  }

  Widget _player(TokuEpisodeDetail? d, String? prev, String? next) {
    final title = d == null ? 'Tokusatsu' : tokuCleanTitle(d.title);
    return PlayerGestureLayer(
      levels: _levels,
      child: Stack(
        fit: StackFit.expand,
        children: [
          _videoSurface(),
          ValueListenableBuilder<PlayerPlayback>(
            valueListenable: _pb,
            builder: (context, pb, _) => Stack(
              fit: StackFit.expand,
              children: [
                if (!_inPip)
                  PlayerControlsOverlay(
                    pb: pb,
                    showControls: _showControls,
                    isFullscreen: _fullscreen,
                    title: title,
                    selectedServer: const StreamServer(quality: 'SD', name: 'Server Utama'),
                    speed: _speed,
                    showSkipIntro: false,
                    onTogglePlay: _togglePlay,
                    onSeek: (ms) {
                      _seekMs(ms);
                      _scheduleHide();
                    },
                    onToggleFullscreen: () => _setFullscreen(!_fullscreen),
                    onOpenServers: () => _openServerSheet(d),
                    onOpenSettings: _openSpeedSheet,
                    onEnterPip: _enterPip,
                    onOpenEpisodes: null,
                    onRewind: () => _seekBy(-10000),
                    onForward: () => _seekBy(10000),
                    onPrev: prev == null ? null : () => widget.onEpisodeChange(prev),
                    onNext: next == null ? null : () => widget.onEpisodeChange(next),
                    onSkipIntro: () {},
                    onDoubleTapLeft: () => _doubleTapSeek(forward: false),
                    onDoubleTapRight: () => _doubleTapSeek(forward: true),
                    onHoldStart: _startHoldBoost,
                    onHoldEnd: _endHoldBoost,
                    onToggleOverlay: _toggleOverlay,
                    onBack: _fullscreen ? () => _setFullscreen(false) : widget.onBackClick,
                  ),
                if (!_inPip && !_showControls && !_fullscreen && pb.durationMs > 0)
                  PlayerMiniProgress(positionMs: pb.positionMs, durationMs: pb.durationMs),
                if (_holdBoost && !_inPip)
                  const IgnorePointer(
                    child: Align(
                      alignment: Alignment.topCenter,
                      child: Padding(padding: EdgeInsets.only(top: 14), child: HoldSpeedPill()),
                    ),
                  ),
                if (pb.isBuffering && !_showControls && !_inPip)
                  const IgnorePointer(
                    child: Center(
                      child: SizedBox(
                        width: 32,
                        height: 32,
                        child: CircularProgressIndicator(color: AppColors.accentViolet, strokeWidth: 3),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (!_inPip)
            IgnorePointer(
              child: AnimatedOpacity(
                opacity: _flashVisible ? 1 : 0,
                duration: const Duration(milliseconds: 150),
                child: Align(
                  alignment: _flashForward ? Alignment.centerRight : Alignment.centerLeft,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 36),
                    child: Icon(
                      _flashForward ? Icons.forward_10_rounded : Icons.replay_10_rounded,
                      color: Colors.white,
                      size: 40,
                    ),
                  ),
                ),
              ),
            ),
          if (_playerError)
            Container(
              color: Colors.black.withValues(alpha: 0.75),
              alignment: Alignment.center,
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'Video gagal diputar.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white, fontSize: 14),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    children: [
                      FilledButton(onPressed: _reload, child: const Text('Muat ulang')),
                      if ((d?.backupUrls ?? const []).isNotEmpty)
                        OutlinedButton(
                          onPressed: () => _openServerSheet(d),
                          child: const Text('Server cadangan'),
                        ),
                    ],
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _details(
    TokuEpisodeDetail? d,
    AsyncValue<TokuEpisodeDetail> async,
    List<TokuPost> episodes,
    bool episodesLoading,
    String? next,
  ) {
    final title = d == null ? (async.isLoading ? 'Memuat...' : 'Tokusatsu') : tokuCleanTitle(d.title);
    final ep = d?.episodeLabel;
    final hasEpisodes = episodes.isNotEmpty;
    final showComments = !hasEpisodes || _detailTab == 1;

    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: PlayerTitleBlock(
            title: title,
            meta: [
              if (ep != null) 'Episode $ep' else if (d != null) 'Movie / Special',
              if (d?.rating != null) '★ ${d!.rating}',
              if (d?.year != null) d!.year!,
              'SD',
            ],
            extra: d?.source,
          ),
        ),
        SliverToBoxAdapter(
          child: PlayerActionRow(
            children: [
              PlayerActionPill(icon: Icons.groups_rounded, label: 'Nobar', onTap: () => _startNobar(d)),
              PlayerActionPill(icon: Icons.dns_rounded, label: 'Server', onTap: () => _openServerSheet(d)),
              PlayerActionPill(
                icon: Icons.chat_bubble_outline_rounded,
                label: 'Komentar',
                onTap: _scrollToComments,
              ),
              PlayerActionPill(icon: Icons.share_outlined, label: 'Bagikan', onTap: () => _share(title)),
              PlayerActionPill(icon: Icons.refresh_rounded, label: 'Muat ulang', onTap: _reload),
            ],
          ),
        ),
        if (d != null)
          SliverToBoxAdapter(
            child: PlayerInfoCard(
              poster: d.poster.isEmpty ? null : NetImage(d.poster),
              title: tokuCleanTitle(d.seriesName ?? d.title),
              subtitle: d.seriesSlug != null ? 'Lihat series' : (d.genres.isEmpty ? 'Tokusatsu' : d.genres.join(', ')),
              onTap: d.seriesSlug == null ? null : () => widget.onSeriesClick(d.seriesSlug!),
              synopsis: d.genres.isEmpty ? null : 'Kategori: ${d.genres.join(', ')}',
              expanded: _synopsisExpanded,
              onToggleSynopsis: () => setState(() => _synopsisExpanded = !_synopsisExpanded),
            ),
          ),
        if (next != null)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: SizedBox(
                height: 44,
                child: FilledButton.icon(
                  onPressed: () => widget.onEpisodeChange(next),
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: Colors.black,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
                  ),
                  icon: const Icon(Icons.skip_next_rounded),
                  label: Text(
                    'Putar Episode ${episodes.firstWhere((e) => e.slug == next).episodeLabel ?? ''}',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ),
          ),
        if (hasEpisodes) ...[
          SliverToBoxAdapter(
            child: KeyedSubtree(
              key: _tabsKey,
              child: PlayerDetailTabs(
                labels: ['Episode ${episodes.length}', 'Komentar'],
                selected: _detailTab,
                onSelect: (i) => setState(() => _detailTab = i),
              ),
            ),
          ),
          if (_detailTab == 0)
            playerEpisodeGrid(
              count: episodes.length,
              itemBuilder: (_, i) {
                final e = episodes[i];
                final current = e.slug == widget.slug;
                final watched = !current && _repo.historyForEpisode('$kTokuEpisodePrefix${e.slug}') != null;
                return EpisodeGridTile(
                  label: e.episodeLabel ?? '-',
                  isCurrent: current,
                  watched: watched,
                  onTap: () => widget.onEpisodeChange(e.slug),
                );
              },
            ),
        ] else if (episodesLoading)
          const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.all(20),
              child: Center(child: CircularProgressIndicator(color: AppColors.accentViolet, strokeWidth: 2.5)),
            ),
          )
        else
          SliverToBoxAdapter(child: KeyedSubtree(key: _tabsKey, child: const SizedBox(height: 16))),

        // Rekomendasi (dari subkategori yang sama) untuk movie tanpa series.
        if (!hasEpisodes && (d?.related.isNotEmpty ?? false))
          SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 16),
                const SectionHeader(title: 'Dari Kategori yang Sama'),
                const SizedBox(height: 8),
                SizedBox(
                  height: 200,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    itemCount: d!.related.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 10),
                    itemBuilder: (_, i) {
                      final r = d.related[i];
                      return GestureDetector(
                        onTap: () => widget.onEpisodeChange(r.slug),
                        child: SizedBox(
                          width: 104,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(10),
                                child: SizedBox(
                                  width: 104,
                                  height: 150,
                                  child: ColoredBox(
                                    color: AppColors.surfaceVariantDark,
                                    child: r.poster.isEmpty ? const SizedBox.expand() : NetImage(r.poster),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                r.shortTitle,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(color: AppColors.textWhite, fontSize: 12),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),

        if (d != null && showComments)
          CommentsSliver(
            key: ValueKey('comments-tk-${widget.slug}'),
            args: ('tk:${widget.slug}', 'tk:${d.seriesSlug ?? widget.slug}'),
            meta: CommentMeta(
              animeTitle: tokuCleanTitle(d.seriesName ?? d.title),
              animePosterUrl: d.poster.isEmpty ? null : d.poster,
              episodeIndex: ep,
            ),
            headerKey: _commentsKey,
            onUpgradeClick: () => _toast('Sorotan komentar khusus Premium. Aktifkan Premium lewat menu Profil.'),
          ),
        SliverToBoxAdapter(child: SizedBox(height: 28 + MediaQuery.paddingOf(context).bottom)),
      ],
    );
  }
}
