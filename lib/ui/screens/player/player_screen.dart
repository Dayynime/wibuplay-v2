import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:wibuplay/core/wp_video.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../../core/constants.dart' show animeVideoHeaders;
import '../../../core/theme/app_colors.dart';
import '../../../core/pip_controller.dart';
import '../../../core/premium_access.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/watch_xp_gate.dart';
import '../../../data/models/comment_models.dart';
import '../../../data/models/episode_item.dart';
import '../../../data/models/stream_data.dart';
import '../../../data/town_stage_link.dart';
import '../../../providers.dart';
import '../../components/cards.dart';
import '../../components/common_components.dart';
import '../../components/mini_player.dart';
import '../../components/net_image.dart';
import '../comments/comments_section.dart';
import '../download/download_actions.dart';
import '../../../data/repository/nobar_repository.dart';
import '../nobar/nobar_lobby_screen.dart' show openNobarRoom;
import 'danmaku.dart';
import 'player_controller.dart';
import 'player_gestures.dart';
import 'player_settings_sheet.dart';
import 'quality_sheet.dart';
import '../../glass/glass.dart';
import '../../redesign/z_kit.dart';
import 'package:wibuplay/core/review_prompter.dart';

/// Link donasi Trakteer (sama dengan Zenime).
const String kTrakteerUrl = 'https://trakteer.id/Dayynimee';

/// Perkiraan intro/outro (API tidak punya timestamp asli), sama dengan Zenime.
const int _kIntroSkipMs = 90000;
const int _kOutroWindowMs = 85000;
// Episode pendek (OVA/klip) tidak di-skip otomatis.
const int _kMinDurationForSkipMs = _kIntroSkipMs * 3;

bool _blank(String? s) => s == null || s.trim().isEmpty;

/// Format waktu mm:ss atau h:mm:ss (port formatTime).
String formatTime(int millis) {
  final totalSeconds = millis < 0 ? 0 : millis ~/ 1000;
  final minutes = totalSeconds ~/ 60;
  final seconds = totalSeconds % 60;
  final hours = minutes ~/ 60;
  String two(int n) => n.toString().padLeft(2, '0');
  if (hours > 0) return '$hours:${two(minutes % 60)}:${two(seconds)}';
  return '${two(minutes)}:${two(seconds)}';
}

/// Snapshot status pemutar (pengganti state `isPlaying/currentPosition/...`).
class PlayerPlayback {
  const PlayerPlayback({
    this.isPlaying = false,
    this.isBuffering = true,
    this.positionMs = 0,
    this.durationMs = 0,
  });

  final bool isPlaying;
  final bool isBuffering;
  final int positionMs;
  final int durationMs;

  PlayerPlayback copyWith({int? positionMs}) => PlayerPlayback(
        isPlaying: isPlaying,
        isBuffering: isBuffering,
        positionMs: positionMs ?? this.positionMs,
        durationMs: durationMs,
      );

  @override
  bool operator ==(Object other) =>
      other is PlayerPlayback &&
      other.isPlaying == isPlaying &&
      other.isBuffering == isBuffering &&
      other.positionMs == positionMs &&
      other.durationMs == durationMs;

  @override
  int get hashCode => Object.hash(isPlaying, isBuffering, positionMs, durationMs);
}

/// Port PlayerScreen.kt. ExoPlayer diganti media_kit (libmpv, fallback software decode).
class PlayerScreen extends ConsumerStatefulWidget {
  const PlayerScreen({
    super.key,
    required this.movieId,
    required this.episodeId,
    required this.onBackClick,
    required this.onAnimeClick,
  });

  final String movieId;
  final String episodeId;
  final VoidCallback onBackClick;
  final ValueChanged<String> onAnimeClick;

  @override
  ConsumerState<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends ConsumerState<PlayerScreen>
    with WidgetsBindingObserver {
  /// false saat app di background: detik itu tidak dihitung untuk XP.
  bool _inForeground = true;

  /// Danmaku (komentar melayang) episode yang sedang diputar.
  late final DanmakuController _dm = DanmakuController(ref.read(supabaseDioProvider));

  WpVideoController? _vc;
  String? _loadedLink;
  int _decoderRetries = 0;
  // Level decoder yang sedang dipakai (lihat WpDecoder). Naik otomatis kalau
  // terdeteksi layar hitam / error decoder.
  int _decoderLevel = WpDecoder.savedLevel;
  // Detik video jalan tanpa satu frame pun tergambar (gejala layar hitam).
  int _noFrameSecs = 0;
  // Posisi lanjut sekali pakai saat memuat ulang dengan decoder lain.
  int? _resumeOverrideMs;
  final ValueNotifier<PlayerPlayback> _pb = ValueNotifier<PlayerPlayback>(const PlayerPlayback());

  bool _showControls = true;
  Timer? _hideTimer;

  // Kunci layar (fullscreen): semua sentuhan & tombol back diabaikan sampai
  // dibuka lewat ikon gembok.
  bool _screenLocked = false;
  bool _lockButtonVisible = false;
  Timer? _lockHideTimer;
  Timer? _tick;
  int _tickCount = 0;
  bool _endedHandled = false;
  bool _playerError = false;
  // Detail teknis error pemutaran (ditampilkan di overlay untuk diagnosa).
  String? _playerErrorDetail;
  String? _currentLink;
  bool _wasPlaying = false;
  String? _gestureText;

  // Fitur pemutar ala Zenime: kecepatan, gesture kecerahan/volume, skip
  // intro/outro, flash seek, daftar episode di fullscreen.
  final PlayerLevels _levels = PlayerLevels();
  double _speed = 1.0;

  /// Tahan video = putar 2x (gaya YouTube). Kecepatan asli [_speed] dipulihkan
  /// saat jari diangkat.
  bool _holdBoost = false;
  bool _outroSkipped = false;
  // media_kit melaporkan durasi belakangan (bisa setelah video dianggap siap)
  // dan bisa sempat 0 saat video selesai. Durasi terakhir yang valid disimpan
  // di sini, dan skip intro dicek begitu durasi pertama kali diketahui.
  int _lastDurMs = 0;
  bool _introChecked = true;
  bool _showEpisodeList = false;
  bool _flashVisible = false;
  bool _flashForward = true;
  Timer? _flashTimer;

  /// Link dari mini player yang diambil alih (supaya tidak reload / ganti kualitas).
  String? _adoptedLink;
  bool _synopsisExpanded = false;
  final GlobalKey _commentsKey = GlobalKey();

  final GlobalKey _commentsHeaderKey = GlobalKey();

  /// Tab di bawah info: 0 = Episode, 1 = Komentar.
  int _detailTab = 0;

  (String, String) get _args => (widget.movieId, widget.episodeId);
  PlayerController get _notifier => ref.read(playerControllerProvider(_args).notifier);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    _tick = Timer.periodic(const Duration(seconds: 1), _onTick);
    _levels.init();
    PipController.isInPip.addListener(_onPip);

    // Dibuka dari mini player untuk episode yang sama: ambil alih controller
    // yang sedang jalan (tanpa reload). Episode lain: mini player ditutup.
    final mini = MiniPlayerManager.instance.consumeForExpand(widget.movieId, widget.episodeId);
    if (mini != null) {
      final vc = mini.controller;
      _vc = vc;
      _loadedLink = mini.info.link;
      _adoptedLink = mini.info.link;
      _speed = mini.info.speed;
      _introChecked = true;
      _lastDurMs = vc.value.duration.inMilliseconds;
      vc.addListener(_onVideo);
      _onVideo();
      final sz = vc.value.size;
      if (sz.width > 0 && sz.height > 0) {
        PipController.setAspectRatio(sz.width.round(), sz.height.round());
      }
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _applyPlayback();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _inForeground = state == AppLifecycleState.resumed;
  }

  @override
  void dispose() {
    ReviewPrompter.onPlayerClosed();
    _dm.dispose();
    WidgetsBinding.instance.removeObserver(this);
    WatchXpGate.release(this);
    _hideTimer?.cancel();
    _lockHideTimer?.cancel();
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

  /// Index episode yang sedang dibuka. Diambil dari daftar episode (cocok id),
  /// fallback ke data stream cuma kalau id-nya sama. Null = belum diketahui.
  String? _currentIndex(PlayerUiState ui) {
    for (final e in ui.episodes) {
      if (e.id == ui.currentEpisodeId) return e.index;
    }
    final se = ui.streamData?.episode;
    if (se != null && se.id == ui.currentEpisodeId) return se.index;
    return null;
  }

  /// Episode yang sedang diputar untuk tombol Download (butuh id, index,
  /// judul, dan thumbnail).
  EpisodeItem _downloadEpisode(PlayerUiState ui) {
    for (final e in ui.episodes) {
      if (e.id == ui.currentEpisodeId) return e;
    }
    final se = ui.streamData?.episode;
    return EpisodeItem(
      id: ui.currentEpisodeId,
      index: se?.index ?? _currentIndex(ui),
      title: se?.title,
      image: se?.image,
    );
  }

  /// ready = sudah cukup data buat memutuskan (status premium + daftar episode).
  /// Sebelum itu video tidak diputar, supaya suara episode terkunci tidak bocor.
  ({bool ready, bool locked}) _gate(PlayerUiState ui, AsyncValue<bool> premium) {
    // File hasil download diputar tanpa cek Premium/kunci episode (dan tanpa
    // menunggu status Premium, yang tidak bisa dicek saat offline).
    if (ui.selectedServer?.link?.startsWith('file://') == true) {
      return (ready: true, locked: false);
    }
    final isPremium = premium.valueOrNull ?? false;
    final decided = premium.hasValue || premium.hasError;
    if (isPremium) return (ready: true, locked: false);
    if (!decided || !ui.episodesLoaded) return (ready: false, locked: false);
    final total = latestEpisodeIndex(ui.episodes.map((e) => e.index));
    return (ready: true, locked: isEpisodeLocked(_currentIndex(ui), total, false));
  }

  /// Satu pintu buat nyalain/matiin pemutar sesuai status kunci.
  void _applyPlayback() {
    if (!mounted) return;
    final ui = ref.read(playerControllerProvider(_args));
    final gate = _gate(ui, ref.read(myPremiumProvider));
    if (gate.locked) {
      _stopPlayer();
      return;
    }
    if (!gate.ready) return;

    // Non-premium dibatasi kualitas maksimal (sama seperti Zenime). Kalau
    // server default ternyata di atas batas, turunkan ke yang tertinggi
    // yang masih boleh; selectServer memicu _applyPlayback lagi.
    final isPremium = ref.read(myPremiumProvider).valueOrNull ?? false;
    final sel = ui.selectedServer;
    if (!isPremium && sel != null && isQualityLocked(sel.quality, false)) {
      final fallback = _bestUnlockedServer(ui.streamData?.server ?? const []);
      if (fallback != null) {
        _notifier.selectServer(fallback);
        return;
      }
    }
    _loadLink(sel?.link);
  }

  StreamServer? _bestUnlockedServer(List<StreamServer> servers) {
    StreamServer? best;
    var bestValue = -1;
    for (final s in servers) {
      final link = s.link;
      if (link == null || link.trim().isEmpty) continue;
      if (isQualityLocked(s.quality, false)) continue;
      final v = qualityValueP(s.quality) ?? 0;
      if (v > bestValue) {
        best = s;
        bestValue = v;
      }
    }
    return best;
  }

  bool _creatingNobar = false;

  /// Bikin room Nobar dari episode yang sedang diputar, lalu pindah ke layar
  /// nobar (player ini ditutup supaya cuma satu video yang jalan).
  Future<void> _startNobar(PlayerUiState ui, bool locked) async {
    if (_creatingNobar) return;
    final messenger = ScaffoldMessenger.of(context);
    void say(String text) => messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
    final epId = ui.currentEpisodeId;
    if (epId.trim().isEmpty) {
      say('Tunggu episodenya termuat dulu');
      return;
    }
    if (locked) {
      say('Episode ini khusus Premium');
      return;
    }
    _creatingNobar = true;
    say('Membuat room nobar…');
    try {
      final vc = _vc;
      final pos = vc != null && vc.value.isInitialized ? vc.value.position.inMilliseconds : 0;
      final room = await ref.read(nobarRepositoryProvider).create(
            movieId: ui.movieId,
            episodeId: epId,
            movieTitle: ui.anime?.title,
            posterUrl: ui.anime?.posterUrl,
            positionMs: pos,
          );
      if (!mounted) return;
      messenger.hideCurrentSnackBar();
      _stopPlayer();
      // Dibuka dari "Mulai Nobar" di Zenime Town: pasang ke panggung Plaza.
      final townCh = TownStageLink.consume();
      if (townCh != null && mounted) unawaited(TownStageLink.register(ref.read(supabaseDioProvider), room.id, townCh));
      await openNobarRoom(context, room, replace: true);
    } on NobarException catch (e) {
      say(e.message);
    } finally {
      _creatingNobar = false;
    }
  }

  void _stopPlayer() {
    final vc = _vc;
    _loadedLink = null;
    if (vc == null) return;
    _vc = null;
    vc.removeListener(_onVideo);
    vc.pause();
    vc.dispose();
    _pb.value = const PlayerPlayback(isBuffering: false);
    _wasPlaying = false;
    _playerError = false;
    _playerErrorDetail = null;
    WakelockPlus.disable();
    if (mounted) setState(() {});
  }

  /// Error decoder hardware (MediaCodecVideoRenderer) sering sementara:
  /// decoder masih dipakai / belum dilepas. Retry otomatis max 2x.
  bool _retryDecoder(String? desc) {
    final d = desc ?? '';
    final isDecoder = d.contains('MediaCodec') ||
        d.contains('Decoder') ||
        d.contains('decoder') ||
        d.contains('hwdec');
    if (!isDecoder || _decoderRetries >= WpDecoder.maxLevel || _currentLink == null) {
      return false;
    }
    _decoderRetries++;
    if (_decoderLevel < WpDecoder.maxLevel) _decoderLevel++;
    final link = _currentLink;
    final vc = _vc;
    _vc = null;
    vc?.removeListener(_onVideo);
    _loadedLink = null;
    Future<void>(() async {
      try {
        await vc?.dispose();
      } catch (_) {}
      // beri waktu codec dilepas sebelum init ulang
      await Future<void>.delayed(Duration(milliseconds: 600 * _decoderRetries));
      if (mounted) await _loadLink(link);
    });
    return true;
  }

  Future<void> _loadLink(String? link) async {
    if (link == null || link.trim().isEmpty) return;
    final adopted = _adoptedLink;
    if (adopted != null) {
      _adoptedLink = null;
      if (link == adopted) return; // _loadedLink sudah sama
      // Server default beda dengan yang sedang diputar mini player: pilih server
      // yang cocok supaya video yang berjalan tidak diganti.
      final ui = ref.read(playerControllerProvider(_args));
      StreamServer? match;
      for (final sv in ui.streamData?.server ?? const <StreamServer>[]) {
        if (sv.link == adopted) {
          match = sv;
          break;
        }
      }
      if (match != null) {
        _notifier.selectServer(match);
        return;
      }
    }
    if (link == _loadedLink) return;
    if (link != _currentLink) _decoderRetries = 0;
    _loadedLink = link;
    _currentLink = link;

    final old = _vc;
    old?.removeListener(_onVideo);
    final override = _resumeOverrideMs;
    _resumeOverrideMs = null;
    final resumeMs =
        override ?? ref.read(playerControllerProvider(_args)).resumePositionMs;
    final startAt = resumeMs > 0 ? Duration(milliseconds: resumeMs) : null;

    final WpVideoController vc;
    try {
      vc = link.startsWith('file://')
          ? WpVideoController.file(
              File.fromUri(Uri.parse(link)),
              startAt: startAt,
              decoderLevel: _decoderLevel,
            )
          : WpVideoController.networkUrl(
              Uri.parse(link),
              httpHeaders: animeVideoHeaders(link),
              startAt: startAt,
              decoderLevel: _decoderLevel,
            );
    } catch (e) {
      if (mounted) {
        setState(() {
          _playerError = true;
          _playerErrorDetail = 'Link tidak valid: $e';
        });
      }
      return;
    }
    _vc = vc;
    _noFrameSecs = 0;
    _endedHandled = false;
    _outroSkipped = false;
    _lastDurMs = 0;
    // Episode dilanjutkan dari posisi tersimpan: intro tidak di-skip.
    _introChecked = resumeMs > 0;
    _wasPlaying = false;
    _playerError = false;
    _playerErrorDetail = null;
    _pb.value = const PlayerPlayback();
    if (mounted) setState(() {});
    await old?.dispose();

    try {
      // Lanjut tontonan sudah ditangani di initialize() lewat startAt
      // (opsi start mpv + seek yang dijaga), jadi tidak ketimpa ke 00:00.
      await vc.initialize();
      // Skip intro tidak dilakukan di sini: durasi dari media_kit sering
      // belum ada. Dicek di _onVideo begitu durasi pertama kali diketahui.
      if (!mounted || _vc != vc) return;
      final sz = vc.value.size;
      if (sz.width > 0 && sz.height > 0) {
        PipController.setAspectRatio(sz.width.round(), sz.height.round());
      }
      vc.addListener(_onVideo);
      await vc.play();
      if (!mounted || _vc != vc) return;
      if (_speed != 1.0) await vc.setPlaybackSpeed(_speed);
      if (!mounted || _vc != vc) return;
      _onVideo();
      setState(() {});
    } catch (e) {
      if (mounted && _vc == vc) {
        _pb.value = const PlayerPlayback(isBuffering: false);
        final desc = vc.value.errorDescription;
        if (_retryDecoder(desc ?? '$e')) return;
        setState(() {
          _playerError = true;
          _playerErrorDetail = (desc != null && desc.isNotEmpty) ? desc : '$e';
        });
      }
    }
  }

  void _onVideo() {
    final vc = _vc;
    if (vc == null || !mounted) return;
    final v = vc.value;
    if (v.hasError && !_playerError) {
      if (_retryDecoder(v.errorDescription)) return;
      setState(() {
        _playerError = true;
        _playerErrorDetail = v.errorDescription;
      });
    }

    final durNow = v.duration.inMilliseconds;
    if (durNow > 0) _lastDurMs = durNow;

    // Skip intro: sekali per episode, begitu durasi diketahui.
    if (!_introChecked && _lastDurMs > 0 && v.isInitialized) {
      _introChecked = true;
      if (ref.read(localStoreProvider).autoSkipIntro &&
          _lastDurMs > _kMinDurationForSkipMs &&
          v.position.inMilliseconds < _kIntroSkipMs - 5000) {
        unawaited(vc.seekTo(const Duration(milliseconds: _kIntroSkipMs)));
      }
    }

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
      // Auto-PiP saat pindah app hanya selama video memutar.
      PipController.setCanEnter(snap.isPlaying);
      _scheduleHide();
    }

    if (!_endedHandled &&
        v.isInitialized &&
        _lastDurMs > 0 &&
        (v.isCompleted || v.position.inMilliseconds >= _lastDurMs - 300)) {
      _endedHandled = true;
      unawaited(ReviewPrompter.onEpisodeFinished());
      _notifier.startAutoNextCountdown();
    }
  }

  void _onTick(Timer t) {
    if (!mounted) return;
    final vc = _vc;
    if (vc == null || !vc.value.isPlaying) return;
    _tickCount++;
    final durNow = vc.value.duration.inMilliseconds;
    final dur = durNow > 0 ? durNow : _lastDurMs;

    // Auto-lanjut saat masuk zona outro (mepet habis), kalau ada episode
    // berikutnya dan episodenya cukup panjang.
    if (!_outroSkipped &&
        dur > _kMinDurationForSkipMs &&
        dur - vc.value.position.inMilliseconds <= _kOutroWindowMs &&
        ref.read(localStoreProvider).autoSkipOutro &&
        _notifier.nextEpisodeId != null) {
      _outroSkipped = true;
      _notifier.playNext();
      return;
    }

    // Layar hitam: video jalan (posisi maju) tapi tidak ada frame yang
    // tergambar. Setelah 5 detik, muat ulang dengan decoder yang lebih aman
    // dari posisi sekarang. Hanya dicek saat video benar-benar tampil.
    if (!vc.firstFrameRendered &&
        !vc.value.isBuffering &&
        _inForeground &&
        !_inPip &&
        _decoderLevel < WpDecoder.maxLevel) {
      _noFrameSecs++;
      if (_noFrameSecs >= 5) {
        _escalateDecoder();
        return;
      }
    } else {
      _noFrameSecs = 0;
    }

    // Jangan simpan riwayat selama seek (lanjut tontonan / skip intro) belum
    // sampai, supaya posisi terakhir tidak tertimpa 00:0x.
    if (_tickCount % 5 == 0 && dur > 0 && !vc.isSeekPending) {
      _notifier.saveProgress(vc.value.position.inMilliseconds, dur);
    }

    // XP nonton: hanya detik aktif (playing, tidak buffering, app di depan
    // ATAU sedang diputar di jendela PiP di atas app lain).
    if ((_inForeground || _inPip) && !vc.value.isBuffering && WatchXpGate.onActiveSecond(this)) {
      unawaited(
        ref.read(xpRepositoryProvider).sendHeartbeat(minutes: 1).then((ok) {
          // Segarkan kartu XP di Profil begitu server menerima heartbeat.
          if (ok && mounted) ref.invalidate(myXpProvider);
        }),
      );
    }
  }

  /// Muat ulang link yang sama dengan level decoder berikutnya, lanjut dari
  /// posisi sekarang (dipakai saat layar hitam terdeteksi).
  void _escalateDecoder() {
    final vc = _vc;
    final link = _currentLink;
    if (vc == null || link == null || _decoderLevel >= WpDecoder.maxLevel) return;
    _decoderLevel++;
    _noFrameSecs = 0;
    final pos = vc.value.position.inMilliseconds;
    _resumeOverrideMs = pos > 0 ? pos : null;
    _introChecked = true;
    _vc = null;
    vc.removeListener(_onVideo);
    _loadedLink = null;
    unawaited(() async {
      try {
        await vc.dispose();
      } catch (_) {}
      await Future<void>.delayed(const Duration(milliseconds: 400));
      if (mounted) await _loadLink(link);
    }());
  }

  void _seekMs(int ms) {
    final vc = _vc;
    if (vc == null) return;
    final dur = _pb.value.durationMs;
    final target = ms.clamp(0, dur < 0 ? 0 : dur).toInt();
    vc.seekTo(Duration(milliseconds: target));
    _pb.value = _pb.value.copyWith(positionMs: target);
  }

  void _togglePlay() {
    final vc = _vc;
    if (vc == null) return;
    if (vc.value.isPlaying) {
      vc.pause();
    } else {
      vc.play();
    }
    _scheduleHide();
  }

  // ---------------------------------------------------------------- kontrol

  // ------------------------------------------------- PiP & mini player

  bool get _inPip => PipController.isInPip.value;

  void _onPip() {
    if (!mounted) return;
    setState(() {});
    if (!_inPip) {
      // Jendela PiP ditutup (X): activity berhenti, jadi hentikan suaranya.
      // Kalau user justru membuka kembali (expand), app sudah di depan.
      Future<void>.delayed(const Duration(milliseconds: 300), () {
        if (mounted && !_inForeground) _vc?.pause();
      });
    }
  }

  Future<void> _enterPip() async {
    final ok = await PipController.enter();
    if (!ok && mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('Picture-in-Picture tidak tersedia di perangkat ini')),
        );
    }
  }

  /// Share sheet / browser memicu onUserLeaveHint; matikan auto-PiP sementara.
  Future<void> _withoutPip(Future<void> Function() action) async {
    await PipController.setCanEnter(false);
    try {
      await action();
    } finally {
      PipController.setCanEnter(_pb.value.isPlaying);
    }
  }

  /// Back dari layar player: video dititipkan ke mini player (tetap jalan) alih-alih
  /// dihentikan. Kalau belum siap / error / terkunci / sudah selesai, pop biasa.
  void _minimizeAndPop(PlayerUiState ui) {
    final vc = _vc;
    final link = _loadedLink;
    final gate = _gate(ui, ref.read(myPremiumProvider));
    if (vc != null &&
        link != null &&
        vc.value.isInitialized &&
        !_playerError &&
        !gate.locked &&
        !_endedHandled) {
      final dur = vc.value.duration.inMilliseconds;
      if (dur > 0 && !vc.isSeekPending) {
        _notifier.saveProgress(vc.value.position.inMilliseconds, dur);
      }
      vc.removeListener(_onVideo);
      _vc = null; // kepemilikan pindah ke mini player, jangan di-dispose di sini
      _loadedLink = null;
      final anime = ui.anime;
      final ep = ui.streamData?.episode ?? _findEpisode(ui);
      final poster = anime == null
          ? ''
          : (anime.posterUrl.isNotEmpty ? anime.posterUrl : anime.coverUrl);
      MiniPlayerManager.instance.activate(
        vc,
        MiniPlayerInfo(
          movieId: ui.movieId,
          episodeId: ui.currentEpisodeId,
          title: anime?.title ?? 'Anime',
          episodeLabel: 'Ep ${ep?.index ?? ''}',
          posterUrl: poster,
          link: link,
          speed: _speed,
          nextEpisodeId: _notifier.nextEpisodeId,
        ),
      );
      WakelockPlus.disable();
    }
    Navigator.of(context).pop();
  }

  void _seekBy(int deltaMs) {
    _seekMs(_pb.value.positionMs + deltaMs);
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

  void _openDanmaku() {
    _hideTimer?.cancel();
    showDanmakuSheet(
      context,
      controller: _dm,
      positionMs: _vc?.value.position.inMilliseconds ?? 0,
    ).whenComplete(() {
      if (mounted) _scheduleHide();
    });
  }

  void _openSettingsSheet() {
    final store = ref.read(localStoreProvider);
    showPlayerSettingsSheet(
      context,
      speed: _speed,
      autoSkipIntro: store.autoSkipIntro,
      autoSkipOutro: store.autoSkipOutro,
      onSpeed: _setSpeed,
      onAutoSkipIntro: store.setAutoSkipIntro,
      onAutoSkipOutro: store.setAutoSkipOutro,
    );
  }

  /// Flash "10 detik" di sisi layar yang di-double-tap.
  Widget _seekFlash() {
    return IgnorePointer(
      child: AnimatedOpacity(
        opacity: _flashVisible ? 1 : 0,
        duration: const Duration(milliseconds: 150),
        child: Align(
          alignment: _flashForward ? Alignment.centerRight : Alignment.centerLeft,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 36),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: const Color(0x990B0E14),
                borderRadius: AppShapes.pill,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    _flashForward ? Icons.forward_10 : Icons.replay_10,
                    color: AppColors.textWhite,
                    size: 24,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    _flashForward ? '+10 dtk' : '-10 dtk',
                    style: const TextStyle(
                      color: AppColors.textWhite,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Panel daftar episode di fullscreen (port EpisodeListSidebar Zenime).
  Widget _episodeSidebar(PlayerUiState ui) {
    final isPremium = ref.watch(myPremiumProvider).valueOrNull ?? true;
    final total = latestEpisodeIndex(ui.episodes.map((e) => e.index));
    return Align(
      alignment: Alignment.centerRight,
      child: Container(
        width: 280,
        color: const Color(0xF20B0E14),
        child: SafeArea(
          left: false,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 4, 4),
                child: Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Daftar Episode',
                        style: TextStyle(
                          color: AppColors.textWhite,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: () => setState(() => _showEpisodeList = false),
                      icon: const Icon(Icons.close, color: AppColors.textWhite, size: 20),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView.builder(
                  itemCount: ui.episodes.length,
                  itemBuilder: (context, i) {
                    final ep = ui.episodes[i];
                    final isCurrent = ep.id == ui.currentEpisodeId;
                    final locked = isEpisodeLocked(ep.index, total, isPremium);
                    return InkWell(
                      onTap: () {
                        final id = ep.id;
                        setState(() => _showEpisodeList = false);
                        if (id != null && !isCurrent) _notifier.loadEpisodeStream(id);
                      },
                      child: Container(
                        color: isCurrent
                            ? AppColors.accentViolet.withValues(alpha: 0.18)
                            : Colors.transparent,
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        child: Row(
                          children: [
                            if (locked) ...[
                              const Icon(Icons.lock, size: 14, color: AppColors.accentViolet),
                              const SizedBox(width: 6),
                            ],
                            Text(
                              'Ep ${ep.index ?? ''}',
                              style: TextStyle(
                                color: isCurrent
                                    ? AppColors.accentVioletLight
                                    : AppColors.textWhite,
                                fontSize: 13,
                                fontWeight: isCurrent ? FontWeight.w700 : FontWeight.w500,
                              ),
                            ),
                            if (!_blank(ep.title)) ...[
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  ep.title!,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: AppColors.textSecondary,
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                            ],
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
      ),
    );
  }

  void _scheduleHide() {
    _hideTimer?.cancel();
    if (_showControls && _pb.value.isPlaying) {
      _hideTimer = Timer(const Duration(milliseconds: 3500), () {
        if (mounted) setState(() => _showControls = false);
      });
    }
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

  void _toggleOverlay() {
    setState(() => _showControls = !_showControls);
    _scheduleHide();
  }

  // ------------------------------------------------------------ kunci layar

  void _lockScreen() {
    _hideTimer?.cancel();
    setState(() {
      _screenLocked = true;
      _showControls = false;
      _showEpisodeList = false;
      _lockButtonVisible = true;
    });
    _scheduleHideLockButton();
  }

  void _unlockScreen() {
    _lockHideTimer?.cancel();
    setState(() {
      _screenLocked = false;
      _lockButtonVisible = false;
      _showControls = true;
    });
    _scheduleHide();
  }

  void _scheduleHideLockButton() {
    _lockHideTimer?.cancel();
    _lockHideTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _lockButtonVisible = false);
    });
  }

  /// Layar terkunci: ketuk di mana saja cuma memunculkan ikon gembok sebentar.
  void _onLockedTap() {
    setState(() => _lockButtonVisible = true);
    _scheduleHideLockButton();
  }

  void _showLockedHint() {
    _onLockedTap();
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text('Layar terkunci. Ketuk ikon gembok untuk membuka.'),
          duration: Duration(seconds: 2),
        ),
      );
  }

  Widget _lockedLayout() {
    return ColoredBox(
      color: Colors.black,
      child: Stack(
        fit: StackFit.expand,
        children: [
          _videoSurface(),
          // Penyerap semua sentuhan (tanpa seek/volume/kecerahan/double tap).
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _onLockedTap,
            onHorizontalDragStart: (_) {},
            onVerticalDragStart: (_) {},
            onDoubleTap: () {},
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: Padding(
              padding: const EdgeInsets.only(left: 24),
              child: AnimatedOpacity(
                opacity: _lockButtonVisible ? 1 : 0,
                duration: const Duration(milliseconds: 200),
                child: IgnorePointer(
                  ignoring: !_lockButtonVisible,
                  child: GestureDetector(
                    onTap: _unlockScreen,
                    child: Container(
                      width: 48,
                      height: 48,
                      decoration: const BoxDecoration(
                        color: Color(0x99000000),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.lock, color: AppColors.textWhite, size: 24),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _applyFullscreen(bool fullscreen) {
    _showEpisodeList = false;
    if (!fullscreen) {
      _screenLocked = false;
      _lockButtonVisible = false;
      _lockHideTimer?.cancel();
    }
    if (fullscreen) {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
      SystemChrome.setPreferredOrientations(
        [DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight],
      );
    } else {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
      SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    }
  }

  void _showPremiumHint() {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text(
            'Kualitas di atas 480p khusus Premium. Aktifkan Premium lewat menu Profil.',
          ),
        ),
      );
  }

  void _openServerSheet() {
    final ui = ref.read(playerControllerProvider(_args));
    showQualityPickerSheet(
      context,
      servers: ui.streamData?.server ?? const <StreamServer>[],
      selected: ui.selectedServer,
      isPremium: ref.read(myPremiumProvider).valueOrNull ?? false,
      onSelect: _notifier.selectServer,
      onLocked: _showPremiumHint,
    );
  }

  Future<void> _openTrakteer() async {
    var ok = false;
    await _withoutPip(() async {
      ok = await launchUrl(
        Uri.parse(kTrakteerUrl),
        mode: LaunchMode.externalApplication,
      );
    });
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Tidak ada browser untuk membuka Trakteer')),
      );
    }
  }

  /// Pindah ke tab Komentar lalu gulir ke baris tab.
  void _scrollToComments() {
    if (_detailTab != 1) setState(() => _detailTab = 1);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _commentsKey.currentContext;
      if (!mounted || ctx == null) return;
      Scrollable.ensureVisible(
        ctx,
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeOut,
        alignment: 0.0,
      );
    });
  }

  // ------------------------------------------------------------------ build

  @override
  Widget build(BuildContext context) {
    final ui = ref.watch(playerControllerProvider(_args));
    if (ui.currentEpisodeId.trim().isNotEmpty) _dm.setKey('a:${ui.currentEpisodeId.trim()}');
    final isFavorite = ref.watch(localStoreProvider.select((s) => s.isFavorite(ui.movieId)));

    final premium = ref.watch(myPremiumProvider);
    final gate = _gate(ui, premium);
    ref.listen<(String?, String, bool, int)>(
      playerControllerProvider(_args).select(
        (s) => (s.selectedServer?.link, s.currentEpisodeId, s.episodesLoaded, s.episodes.length),
      ),
      (prev, next) => _applyPlayback(),
    );
    ref.listen<AsyncValue<bool>>(myPremiumProvider, (prev, next) => _applyPlayback());
    ref.listen<bool>(
      playerControllerProvider(_args).select((s) => s.isFullscreen),
      (prev, next) => _applyFullscreen(next),
    );

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        if (_screenLocked) {
          _showLockedHint();
          return;
        }
        if (ui.isFullscreen) {
          if (_showEpisodeList) {
            setState(() => _showEpisodeList = false);
          } else {
            _notifier.setFullscreen(false);
          }
          return;
        }
        _minimizeAndPop(ui);
      },
      child: GlassScaffold(
        backgroundColor: AppColors.backgroundDark,
        body: _inPip
            ? SizedBox.expand(child: _videoSurface())
            : (ui.isFullscreen
                ? _fullscreenLayout(ui, gate)
                : _portraitLayout(ui, isFavorite, gate)),
      ),
    );
  }

  Widget _videoSurface() {
    final vc = _vc;
    if (vc == null || !vc.value.isInitialized) {
      return const ColoredBox(color: Colors.black);
    }
    final ratio = vc.value.aspectRatio;
    return ColoredBox(
      color: Colors.black,
      child: Center(
        child: AspectRatio(
          aspectRatio: ratio > 0 ? ratio : 16 / 9,
          child: Stack(
            fit: StackFit.expand,
            children: [
              WpVideoView(vc),
              if (!_inPip) DanmakuLayer(controller: _dm, video: vc, speed: _holdBoost && _speed < 2.0 ? 2.0 : _speed),
            ],
          ),
        ),
      ),
    );
  }

  String _overlayTitle(PlayerUiState ui) {
    return '${ui.anime?.title ?? 'Anime'} - Ep ${ui.streamData?.episode?.index ?? ''}';
  }

  Widget _controls(PlayerUiState ui, {required bool fullscreen}) {
    final prevId = _notifier.previousEpisodeId;
    final nextId = _notifier.nextEpisodeId;
    return ValueListenableBuilder<PlayerPlayback>(
      valueListenable: _pb,
      builder: (context, pb, _) {
        return Stack(
          fit: StackFit.expand,
          children: [
            PlayerControlsOverlay(
              pb: pb,
              showControls: _showControls,
              isFullscreen: fullscreen,
              title: _overlayTitle(ui),
              selectedServer: ui.selectedServer,
              speed: _speed,
              showSkipIntro:
                  pb.positionMs < _kIntroSkipMs && pb.durationMs > _kMinDurationForSkipMs,
              onTogglePlay: _togglePlay,
              onSeek: (ms) {
                _seekMs(ms);
                _scheduleHide();
              },
              onToggleFullscreen: () => _notifier.setFullscreen(!fullscreen),
              onOpenServers: _openServerSheet,
              onOpenSettings: _openSettingsSheet,
              onEnterPip: _enterPip,
              onDanmaku: _openDanmaku,
              onLock: fullscreen ? _lockScreen : null,
              onOpenEpisodes: fullscreen
                  ? () => setState(() {
                        _showEpisodeList = true;
                        _showControls = false;
                      })
                  : null,
              onRewind: () => _seekBy(-10000),
              onForward: () => _seekBy(10000),
              onPrev: prevId == null ? null : _notifier.playPrevious,
              onNext: nextId == null ? null : _notifier.playNext,
              onSkipIntro: () {
                _seekMs(_kIntroSkipMs);
                _scheduleHide();
              },
              onDoubleTapLeft: () => _doubleTapSeek(forward: false),
              onDoubleTapRight: () => _doubleTapSeek(forward: true),
              onHoldStart: _startHoldBoost,
              onHoldEnd: _endHoldBoost,
              onToggleOverlay: _toggleOverlay,
              onBack: fullscreen ? () => _notifier.setFullscreen(false) : widget.onBackClick,
            ),
            // Indikator "2x" selama video ditahan.
            if (_holdBoost)
              const IgnorePointer(
                child: Align(
                  alignment: Alignment.topCenter,
                  child: Padding(
                    padding: EdgeInsets.only(top: 14),
                    child: _HoldSpeedPill(),
                  ),
                ),
              ),
            // Spinner buffering tetap tampil walau kontrol disembunyikan.
            if (pb.isBuffering && !_showControls)
              const IgnorePointer(
                child: Center(
                  child: SizedBox(
                    width: 32,
                    height: 32,
                    child: CircularProgressIndicator(
                      color: AppColors.accentViolet,
                      strokeWidth: 3,
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  // ------------------------------------------------------------- fullscreen

  Widget _fullscreenLayout(PlayerUiState ui, ({bool ready, bool locked}) gate) {
    if (_screenLocked) {
      // Episode terkunci Premium: buka kunci layar otomatis supaya tombol
      // back / overlay terkunci tetap bisa dipakai.
      if (gate.locked) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _screenLocked) _unlockScreen();
        });
      } else {
        return _lockedLayout();
      }
    }
    return ColoredBox(
      color: Colors.black,
      child: GestureDetector(
        onHorizontalDragUpdate: (d) {
          if (_vc == null) return;
          final dpr = MediaQuery.devicePixelRatioOf(context);
          final deltaMs = (d.delta.dx * dpr * 250).round();
          final dur = _pb.value.durationMs;
          final target = (_pb.value.positionMs + deltaMs).clamp(0, dur < 0 ? 0 : dur).toInt();
          _seekMs(target);
          setState(() => _gestureText = '${formatTime(target)} / ${formatTime(dur)}');
        },
        onHorizontalDragEnd: (_) => setState(() => _gestureText = null),
        onHorizontalDragCancel: () => setState(() => _gestureText = null),
        child: PlayerGestureLayer(
          levels: _levels,
          child: Stack(
          fit: StackFit.expand,
          children: [
            _videoSurface(),
            if (_gestureText != null)
              Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                  decoration: BoxDecoration(
                    color: const Color(0x990B0E14),
                    borderRadius: AppShapes.pill,
                  ),
                  child: Text(
                    _gestureText!,
                    style: const TextStyle(
                      color: AppColors.textWhite,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            _controls(ui, fullscreen: true),
            _seekFlash(),
            if (_showEpisodeList)
              GestureDetector(
                // Serap swipe horizontal supaya tidak ikut menggeser video.
                onHorizontalDragUpdate: (_) {},
                child: _episodeSidebar(ui),
              ),
            if (gate.locked) _lockedOverlay(fullscreen: true),
          ],
        ),
        ),
      ),
    );
  }

  // --------------------------------------------------------------- portrait

  Widget _portraitLayout(PlayerUiState ui, bool isFavorite, ({bool ready, bool locked}) gate) {
    final currentEp = ui.streamData?.episode ?? _findEpisode(ui);
    final anime = ui.anime;
    final nextEp = ui.streamData?.episodeNext;
    final hasNext = nextEp != null || ui.streamData?.hasNextEpisode == true;
    final syn = anime?.synopsis;
    // Loading dianggap premium biar ikon gembok tidak berkedip.
    final chipPremium = ref.watch(myPremiumProvider).valueOrNull ?? true;
    final totalEps = latestEpisodeIndex(ui.episodes.map((e) => e.index));
    final download = ref.watch(
      localStoreProvider.select((s) => s.downloadFor(ui.currentEpisodeId)),
    );
    // Layar edge-to-edge: tanpa ini konten paling bawah tertutup tombol
    // navigasi HP.
    final bottomInset = MediaQuery.viewPaddingOf(context).bottom;

    final posterUrl = anime == null
        ? ''
        : (anime.posterUrl.isNotEmpty ? anime.posterUrl : anime.coverUrl);
    final epTitle = currentEp?.title;
    final viewsLabel = formatViewCount(anime?.views);
    final aired = !_blank(anime?.airedStart) ? anime!.airedStart! : anime?.year;
    final showComments = ui.currentEpisodeId.trim().isNotEmpty;

    return SafeArea(
      bottom: false,
      child: Column(
        children: [
          AspectRatio(
            aspectRatio: 16 / 9,
            child: ColoredBox(
              color: Colors.black,
              child: PlayerGestureLayer(
                levels: _levels,
                child: Stack(
                fit: StackFit.expand,
                children: [
                  _videoSurface(),
                  _controls(ui, fullscreen: false),
                  _seekFlash(),
                  if (!gate.locked && (ui.streamError != null || _playerError)) _errorOverlay(),
                  if (!gate.locked && ui.autoNextCountdown != null)
                    _countdownOverlay(ui.autoNextCountdown!),
                  if (gate.locked) _lockedOverlay(fullscreen: false),
                ],
              ),
              ),
            ),
          ),
          Expanded(
            child: CustomScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              slivers: [
                // 1. Judul + baris info (gaya Animo)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          anime?.title ?? 'Memuat...',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppColors.textWhite,
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            height: 1.3,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          [
                            'Episode ${currentEp?.index ?? '-'}',
                            if (viewsLabel != null) '$viewsLabel ditonton',
                            if (!_blank(ui.selectedServer?.quality)) ui.selectedServer!.quality!,
                            if (!_blank(aired)) aired!,
                          ].join(' \u2022 '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: AppColors.textSecondary, fontSize: 12.5),
                        ),
                        if (!_blank(epTitle)) ...[
                          const SizedBox(height: 2),
                          Text(
                            epTitle!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: AppColors.textSecondary, fontSize: 12.5),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),

                // 2. Tombol aksi berbentuk pil (bisa digeser)
                SliverToBoxAdapter(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
                    child: Row(
                      children: [
                        _ActionPill(
                          icon: Icons.high_quality_rounded,
                          label: 'Kualitas',
                          onTap: _openServerSheet,
                        ),
                        _ActionPill(
                          icon: downloadStateIcon(download),
                          label: downloadStateLabel(download),
                          active: downloadStateHighlight(download),
                          onTap: () => gate.locked
                              ? showDownloadPremiumDialog(context)
                              : onEpisodeDownloadTap(
                                  context,
                                  ref,
                                  movieId: ui.movieId,
                                  anime: anime,
                                  episode: _downloadEpisode(ui),
                                ),
                        ),
                        _ActionPill(
                          icon: isFavorite ? Icons.bookmark : Icons.bookmark_border,
                          label: isFavorite ? 'Tersimpan' : 'Favorit',
                          active: isFavorite,
                          onTap: () => _notifier.toggleFavorite(),
                        ),
                        _ActionPill(
                          icon: Icons.groups_rounded,
                          label: 'Nobar',
                          onTap: () => _startNobar(ui, gate.locked),
                        ),
                        _ActionPill(
                          icon: Icons.chat_bubble_outline_rounded,
                          label: 'Komentar',
                          onTap: _scrollToComments,
                        ),
                        _ActionPill(
                          icon: Icons.share_outlined,
                          label: 'Bagikan',
                          onTap: () {
                            final title = anime?.title ?? 'anime ini';
                            final idx = currentEp?.index;
                            final text = _blank(idx)
                                ? 'Nonton "$title" di Zenime!'
                                : 'Nonton "$title" Episode $idx di Zenime!';
                            _withoutPip(() => Share.share(text, subject: title));
                          },
                        ),
                        _ActionPill(
                          icon: Icons.flag_outlined,
                          label: 'Laporkan',
                          last: true,
                          onTap: () {
                            ScaffoldMessenger.of(context)
                              ..hideCurrentSnackBar()
                              ..showSnackBar(
                                const SnackBar(content: Text('Fitur laporkan segera hadir')),
                              );
                          },
                        ),
                      ],
                    ),
                  ),
                ),

                // 3. Kartu anime -> halaman detail, plus sinopsis ringkas
                if (anime != null)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                      child: Material(
                        color: AppColors.surfaceDark,
                        borderRadius: BorderRadius.circular(12),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: () {
                            final id = anime.id;
                            if (id != null) widget.onAnimeClick(id);
                          },
                          child: Padding(
                            padding: const EdgeInsets.all(10),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(6),
                                      child: SizedBox(
                                        width: 40,
                                        height: 56,
                                        child: ColoredBox(
                                          color: AppColors.surfaceVariantDark,
                                          child: NetImage(posterUrl),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            anime.title ?? '',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              color: AppColors.textWhite,
                                              fontSize: 14,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          const Text(
                                            'Lihat detail anime',
                                            style: TextStyle(
                                              color: AppColors.textSecondary,
                                              fontSize: 12,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const Icon(
                                      Icons.chevron_right_rounded,
                                      color: AppColors.textSecondary,
                                    ),
                                  ],
                                ),
                                if (!_blank(syn)) ...[
                                  const SizedBox(height: 10),
                                  AnimatedSize(
                                    duration: const Duration(milliseconds: 250),
                                    curve: Curves.easeOut,
                                    alignment: Alignment.topCenter,
                                    child: Text(
                                      syn!,
                                      maxLines: _synopsisExpanded ? null : 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: AppColors.textSecondary,
                                        fontSize: 12.5,
                                        height: 1.5,
                                      ),
                                    ),
                                  ),
                                  GestureDetector(
                                    behavior: HitTestBehavior.opaque,
                                    onTap: () =>
                                        setState(() => _synopsisExpanded = !_synopsisExpanded),
                                    child: Padding(
                                      padding: const EdgeInsets.only(top: 4),
                                      child: Text(
                                        _synopsisExpanded ? 'Sembunyikan' : 'Selengkapnya',
                                        style: const TextStyle(
                                          color: AppColors.accentViolet,
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),

                // 4. Episode berikutnya (hitung mundur + sakelar lanjut otomatis)
                if (hasNext)
                  SliverToBoxAdapter(
                    child: _NextEpisodeCard(
                        thumbUrl: !_blank(nextEp?.image) ? nextEp!.image! : posterUrl,
                        title: [
                          if (!_blank(nextEp?.index)) 'EP ${nextEp!.index}',
                          if (!_blank(nextEp?.title)) nextEp!.title!,
                        ].join(' · '),
                        countdown: ui.autoNextCountdown,
                        autoNext: ref.watch(localStoreProvider.select((s) => s.autoSkipOutro)),
                        onAutoNext: (v) => ref.read(localStoreProvider).setAutoSkipOutro(v),
                        onTap: () {
                          final id = nextEp?.id;
                          if (id != null) _notifier.loadEpisodeStream(id);
                        },
                      ),
                  ),

                // 5. Tombol donasi Trakteer
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                    child: PlayerTrakteerButton(onTap: _openTrakteer),
                  ),
                ),

                // 6. Tab Episode | Komentar
                SliverToBoxAdapter(
                  child: Padding(
                    key: _commentsKey,
                    padding: const EdgeInsets.fromLTRB(16, 22, 16, 6),
                    child: Row(
                      children: [
                        _DetailTab(
                          label: totalEps > 0
                              ? 'Episode $totalEps'
                              : (ui.episodes.isNotEmpty ? 'Episode ${ui.episodes.length}' : 'Episode'),
                          selected: _detailTab == 0,
                          onTap: () => setState(() => _detailTab = 0),
                        ),
                        const SizedBox(width: 8),
                        if (showComments)
                          _DetailTab(
                            label: 'Komentar',
                            selected: _detailTab == 1,
                            onTap: () => setState(() => _detailTab = 1),
                          ),
                      ],
                    ),
                  ),
                ),

                // 7a. Daftar episode ringkas (tanpa thumbnail) + muat lebih banyak
                if (_detailTab == 0 || !showComments) ...[
                  if (!ui.episodesLoaded && ui.episodes.isEmpty)
                    const SliverToBoxAdapter(
                      child: Padding(
                        padding: EdgeInsets.all(24),
                        child: Center(
                          child: SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        ),
                      ),
                    ),
                  SliverList.builder(
                    itemCount: ui.episodes.length,
                    itemBuilder: (context, i) {
                      final ep = ui.episodes[i];
                      final isCurrent = ep.id == ui.currentEpisodeId;
                      final watched = !isCurrent &&
                          ep.id != null &&
                          ref.read(repositoryProvider).historyForEpisode(ep.id!) != null;
                      return _EpisodeRow(
                        episode: ep,
                        isCurrent: isCurrent,
                        watched: watched,
                        locked: isEpisodeLocked(ep.index, totalEps, chipPremium),
                        onTap: () {
                          final id = ep.id;
                          if (id != null && !isCurrent) _notifier.loadEpisodeStream(id);
                        },
                      );
                    },
                  ),
                  if (ui.hasMoreEpisodes)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                        child: SizedBox(
                          height: 44,
                          child: TextButton(
                            onPressed: ui.isLoadingMoreEpisodes ? null : _notifier.loadMoreEpisodes,
                            style: TextButton.styleFrom(
                              backgroundColor: AppColors.surfaceDark,
                              foregroundColor: AppColors.textWhite,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(22),
                              ),
                            ),
                            child: ui.isLoadingMoreEpisodes
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(strokeWidth: 2),
                                  )
                                : const Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(Icons.expand_more_rounded, size: 20),
                                      SizedBox(width: 4),
                                      Text(
                                        'Muat lebih banyak episode',
                                        style: TextStyle(fontWeight: FontWeight.w600),
                                      ),
                                    ],
                                  ),
                          ),
                        ),
                      ),
                    ),
                ],

                // 7b. Komentar episode
                if (_detailTab == 1 && showComments)
                  CommentsSliver(
                    key: ValueKey('comments-${ui.currentEpisodeId}'),
                    args: (ui.currentEpisodeId, ui.movieId),
                    meta: CommentMeta(
                      animeTitle: anime?.title,
                      animePosterUrl: posterUrl.isEmpty ? null : posterUrl,
                      episodeIndex: currentEp?.index,
                    ),
                    headerKey: _commentsHeaderKey,
                    onUpgradeClick: () => ScaffoldMessenger.of(context)
                      ..hideCurrentSnackBar()
                      ..showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Sorotan komentar khusus Premium. Aktifkan Premium lewat menu Profil.',
                          ),
                        ),
                      ),
                  ),

                // 8. Mungkin Kamu Suka
                if (ui.recommended.isNotEmpty)
                  SliverToBoxAdapter(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(height: 24),
                        const SectionHeader(title: 'Mungkin Kamu Suka'),
                        const SizedBox(height: 8),
                        SizedBox(
                          height: 290,
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            itemCount: ui.recommended.length,
                            separatorBuilder: (_, _) => const SizedBox(width: 12),
                            itemBuilder: (context, i) {
                              final rec = ui.recommended[i];
                              return Align(
                                alignment: Alignment.topCenter,
                                child: AnimePosterCard(
                                  anime: rec,
                                  onTap: () {
                                    final id = rec.id;
                                    if (id != null) widget.onAnimeClick(id);
                                  },
                                ),
                              );
                            },
                          ),
                        ),
                      ],
                    ),
                  ),

                SliverToBoxAdapter(child: SizedBox(height: bottomInset + 28)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  EpisodeItem? _findEpisode(PlayerUiState ui) {
    for (final e in ui.episodes) {
      if (e.id == ui.currentEpisodeId) return e;
    }
    return null;
  }

  /// Menutup area video (termasuk kontrol) kalau episode ini khusus Premium.
  Widget _lockedOverlay({required bool fullscreen}) {
    return Positioned.fill(
      child: ColoredBox(
        color: AppColors.backgroundDark,
        child: SafeArea(
          child: Stack(
            children: [
              Align(
                alignment: Alignment.topLeft,
                child: IconButton(
                  onPressed: fullscreen
                      ? () => _notifier.setFullscreen(false)
                      : widget.onBackClick,
                  icon: const Icon(Icons.arrow_back, color: AppColors.textWhite),
                ),
              ),
              Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.lock, size: 30, color: AppColors.accentViolet),
                      const SizedBox(height: 8),
                      const Text(
                        'Episode terbaru khusus Premium',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: AppColors.textWhite,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '$kLockedLatestEpisodesCount episode terbaru bisa ditonton dengan Premium. '
                        'Episode sebelumnya tetap gratis.',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: AppColors.textSecondary,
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
    );
  }

  /// Detail lengkap error untuk debug: server, link & pesan error asli
  /// dari pemutar / API. Ditampilkan ringkas di overlay dan bisa disalin.
  String _errorDebugText() {
    final ui = ref.read(playerControllerProvider(_args));
    final sv = ui.selectedServer;
    final link = _currentLink ?? sv?.link;
    String host = '-';
    if (link != null) {
      try {
        host = Uri.parse(link).host;
      } catch (_) {}
    }
    final b = StringBuffer()
      ..writeln('Anime: ${widget.movieId} · Episode: ${widget.episodeId}')
      ..writeln('Server: ${sv?.name ?? '-'} · ${sv?.quality ?? '-'} · ${sv?.type ?? '-'}')
      ..writeln('Host: $host')
      ..writeln('Link: ${link ?? '-'}')
      ..writeln('Decoder: level $_decoderLevel, retry $_decoderRetries')
      ..writeln('Error API: ${ui.streamError ?? '-'}')
      ..write('Error player: ${_playerErrorDetail ?? '-'}');
    return b.toString();
  }

  String? _lastLoggedError;

  Widget _errorOverlay() {
    final ui = ref.read(playerControllerProvider(_args));
    final sv = ui.selectedServer;
    final detail = ui.streamError ?? _playerErrorDetail ?? 'Tidak ada pesan error dari pemutar';
    final debug = _errorDebugText();
    // Catat sekali per error ke logcat (filter: ZenimePlayer).
    if (_lastLoggedError != debug) {
      _lastLoggedError = debug;
      debugPrint('[ZenimePlayer] Gagal memutar\n$debug');
    }
    String host = '';
    try {
      host = Uri.parse(_currentLink ?? sv?.link ?? '').host;
    } catch (_) {}
    return ColoredBox(
      color: const Color(0xDD0B0E14),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Gagal memutar video di server ini',
                style: TextStyle(
                  color: AppColors.textWhite,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),
              // Detail error (debug): server, host & pesan asli.
              Text(
                [
                  if (sv?.name != null || sv?.quality != null)
                    'Server: ${[sv?.name, sv?.quality].whereType<String>().join(' · ')}',
                  if (host.isNotEmpty) 'Host: $host',
                  detail,
                ].join('\n'),
                textAlign: TextAlign.center,
                maxLines: 4,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: AppColors.textMuted, fontSize: 10.5, height: 1.3),
              ),
              const SizedBox(height: 8),
              FilledButton(
                onPressed: _openServerSheet,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.accentViolet,
                  shape: const StadiumBorder(),
                ),
                child: const Text(
                  'Coba Server Lain',
                  style: TextStyle(color: AppColors.textWhite, fontSize: 12),
                ),
              ),
              TextButton(
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: debug));
                  if (!mounted) return;
                  ScaffoldMessenger.of(context)
                    ..hideCurrentSnackBar()
                    ..showSnackBar(const SnackBar(content: Text('Detail error disalin')));
                },
                style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                child: const Text(
                  'Salin detail error',
                  style: TextStyle(color: AppColors.textSecondary, fontSize: 11),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _countdownOverlay(int countdown) {
    return ColoredBox(
      color: const Color(0xBB0B0E14),
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(
            color: AppColors.surfaceDark,
            borderRadius: AppShapes.pill,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Episode berikutnya dalam ${countdown}d...',
                style: const TextStyle(
                  color: AppColors.textWhite,
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(width: 10),
              GestureDetector(
                onTap: () => _notifier.cancelAutoNext(),
                child: const Padding(
                  padding: EdgeInsets.all(4),
                  child: Text(
                    'Batal',
                    style: TextStyle(
                      color: AppColors.accentViolet,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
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
}

// ---------------------------------------------------------------- komponen

/// Kartu "Selanjutnya" di bawah tombol aksi (preview).
class _NextEpisodeCard extends StatelessWidget {
  const _NextEpisodeCard({
    required this.thumbUrl,
    required this.title,
    required this.countdown,
    required this.autoNext,
    required this.onAutoNext,
    required this.onTap,
  });

  final String thumbUrl;
  final String title;
  final int? countdown;
  final bool autoNext;
  final ValueChanged<bool> onAutoNext;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = countdown;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
      child: ZPress(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: AppColors.surfaceDark,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0x12FFFFFF)),
          ),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: SizedBox(
                  width: 112,
                  height: 63,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (thumbUrl.isNotEmpty)
                        NetImage(thumbUrl)
                      else
                        const ColoredBox(color: AppColors.surfaceVariantDark),
                      const ColoredBox(color: Color(0x590B0E14)),
                      Center(
                        child: SizedBox(
                          width: 34,
                          height: 34,
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              if (c != null)
                                TweenAnimationBuilder<double>(
                                  tween: Tween<double>(end: c / 5),
                                  duration: const Duration(milliseconds: 900),
                                  builder: (_, v, __) => CircularProgressIndicator(
                                    value: v,
                                    strokeWidth: 2.5,
                                    color: Colors.white,
                                    backgroundColor: const Color(0x40FFFFFF),
                                  ),
                                ),
                              Icon(
                                c != null ? Icons.skip_next_rounded : Icons.play_arrow_rounded,
                                color: Colors.white,
                                size: 20,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            c != null ? 'Selanjutnya · $c dtk' : 'Selanjutnya',
                            style: const TextStyle(
                              color: AppColors.accentVioletLight,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        SizedBox(
                          height: 24,
                          child: FittedBox(
                            child: Switch(
                              value: autoNext,
                              onChanged: onAutoNext,
                              activeColor: Colors.white,
                              activeTrackColor: AppColors.accentViolet,
                              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                          ),
                        ),
                      ],
                    ),
                    Text(
                      title.isEmpty ? 'Episode berikutnya' : title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.textWhite,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      autoNext ? 'Lanjut otomatis menyala' : 'Lanjut otomatis mati',
                      style: const TextStyle(color: AppColors.textMuted, fontSize: 11.5),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Port PlayerControlsOverlay.
class PlayerControlsOverlay extends StatefulWidget {
  const PlayerControlsOverlay({
    required this.pb,
    required this.showControls,
    required this.isFullscreen,
    required this.title,
    required this.selectedServer,
    required this.speed,
    required this.showSkipIntro,
    required this.onTogglePlay,
    required this.onSeek,
    required this.onToggleFullscreen,
    required this.onOpenServers,
    required this.onOpenSettings,
    required this.onEnterPip,
    this.onLock,
    required this.onOpenEpisodes,
    required this.onRewind,
    required this.onForward,
    required this.onPrev,
    required this.onNext,
    required this.onSkipIntro,
    required this.onDoubleTapLeft,
    required this.onDoubleTapRight,
    this.onHoldStart,
    this.onHoldEnd,
    required this.onToggleOverlay,
    required this.onBack,
    this.onDanmaku,
  });

  final PlayerPlayback pb;
  final bool showControls;
  final bool isFullscreen;
  final String title;
  final StreamServer? selectedServer;
  final double speed;
  final bool showSkipIntro;
  final VoidCallback onTogglePlay;
  final ValueChanged<int> onSeek;
  final VoidCallback onToggleFullscreen;
  final VoidCallback onOpenServers;
  final VoidCallback onOpenSettings;
  final VoidCallback onEnterPip;

  /// Hanya diisi di fullscreen (kunci layar).
  final VoidCallback? onLock;

  /// Hanya diisi di fullscreen (panel daftar episode).
  final VoidCallback? onOpenEpisodes;
  final VoidCallback onRewind;
  final VoidCallback onForward;

  /// null = tidak ada episode sebelumnya/berikutnya.
  final VoidCallback? onPrev;
  final VoidCallback? onNext;
  final VoidCallback onSkipIntro;
  final VoidCallback onDoubleTapLeft;
  final VoidCallback onDoubleTapRight;

  /// Tekan-tahan video = 2x, lepas = kembali normal.
  final VoidCallback? onHoldStart;
  final VoidCallback? onHoldEnd;
  final VoidCallback onToggleOverlay;
  final VoidCallback onBack;

  /// Buka lembar danmaku (null = tombol DM disembunyikan).
  final VoidCallback? onDanmaku;

  @override
  State<PlayerControlsOverlay> createState() => PlayerControlsOverlayState();
}

class PlayerControlsOverlayState extends State<PlayerControlsOverlay> {
  double _downX = 0;

  @override
  Widget build(BuildContext context) {
    final pb = widget.pb;
    final dur = pb.durationMs;
    final sliderMax = (dur < 1 ? 1 : dur).toDouble();
    final sliderValue = dur > 0 ? pb.positionMs.clamp(0, dur).toDouble() : 0.0;

    return LayoutBuilder(
      builder: (context, c) {
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onToggleOverlay,
          onLongPressStart: widget.onHoldStart == null ? null : (_) => widget.onHoldStart!(),
          onLongPressEnd: widget.onHoldEnd == null ? null : (_) => widget.onHoldEnd!(),
          onLongPressCancel: widget.onHoldEnd,
          onDoubleTapDown: (d) => _downX = d.localPosition.dx,
          onDoubleTap: () {
            if (_downX < c.maxWidth / 2) {
              widget.onDoubleTapLeft();
            } else {
              widget.onDoubleTapRight();
            }
          },
          child: AnimatedOpacity(
            opacity: widget.showControls ? 1 : 0,
            duration: const Duration(milliseconds: 200),
            child: IgnorePointer(
              ignoring: !widget.showControls,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        stops: [0, 0.35, 0.65, 1],
                        colors: [Color(0xA6000000), Color(0x4D000000), Color(0x4D000000), Color(0xB3000000)],
                      ),
                    ),
                  ),
                  // Bar atas: back, judul, chip kualitas
                  Align(
                    alignment: Alignment.topCenter,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Row(
                              children: [
                                IconButton(
                                  onPressed: widget.onBack,
                                  icon: const Icon(Icons.arrow_back, color: AppColors.textWhite),
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    widget.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: AppColors.textWhite,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (widget.onOpenEpisodes != null) ...[
                                GestureDetector(
                                  onTap: widget.onOpenEpisodes,
                                  child: const Icon(
                                    Icons.playlist_play,
                                    color: AppColors.textWhite,
                                    size: 24,
                                  ),
                                ),
                                const SizedBox(width: 10),
                              ],
                              if (widget.onLock != null) ...[
                                GestureDetector(
                                  onTap: widget.onLock,
                                  child: const Icon(
                                    Icons.lock_open_outlined,
                                    color: AppColors.textWhite,
                                    size: 22,
                                  ),
                                ),
                                const SizedBox(width: 10),
                              ],
                              if (widget.onDanmaku != null) ...[
                                DanmakuToggleIcon(onTap: widget.onDanmaku!),
                                const SizedBox(width: 12),
                              ],
                              GestureDetector(
                                onTap: widget.onEnterPip,
                                child: const Icon(
                                  Icons.picture_in_picture_alt,
                                  color: AppColors.textWhite,
                                  size: 22,
                                ),
                              ),
                              const SizedBox(width: 10),
                              GestureDetector(
                                onTap: widget.onOpenSettings,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0x66FFFFFF),
                                    borderRadius: AppShapes.pill,
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(
                                        Icons.speed,
                                        size: 13,
                                        color: AppColors.textWhite,
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        speedLabel(widget.speed),
                                        style: const TextStyle(
                                          color: AppColors.textWhite,
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                          GestureDetector(
                            onTap: widget.onOpenServers,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: const Color(0x66FFFFFF),
                                borderRadius: AppShapes.pill,
                              ),
                              child: Text(
                                widget.selectedServer?.quality ?? 'Kualitas',
                                style: const TextStyle(
                                  color: AppColors.textWhite,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  // Tengah: prev / -10 / play-pause / +10 / next
                  Center(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (widget.onPrev != null) ...[
                          _RoundControl(icon: Icons.skip_previous, onTap: widget.onPrev!),
                          const SizedBox(width: 14),
                        ],
                        _RoundControl(icon: Icons.replay_10, onTap: widget.onRewind),
                        const SizedBox(width: 14),
                        GestureDetector(
                      onTap: widget.onTogglePlay,
                      child: Container(
                        width: 58,
                        height: 58,
                        decoration: const BoxDecoration(
                          color: Color(0x29FFFFFF),
                          shape: BoxShape.circle,
                        ),
                        child: Center(
                          child: pb.isBuffering
                              ? const SizedBox(
                                  width: 32,
                                  height: 32,
                                  child: CircularProgressIndicator(
                                    color: AppColors.accentViolet,
                                    strokeWidth: 3,
                                  ),
                                )
                              : Icon(
                                  pb.isPlaying ? Icons.pause : Icons.play_arrow,
                                  color: AppColors.textWhite,
                                  size: 36,
                                ),
                        ),
                      ),
                    ),
                        const SizedBox(width: 14),
                        _RoundControl(icon: Icons.forward_10, onTap: widget.onForward),
                        if (widget.onNext != null) ...[
                          const SizedBox(width: 14),
                          _RoundControl(icon: Icons.skip_next, onTap: widget.onNext!),
                        ],
                      ],
                    ),
                  ),
                  // Bawah (gaya preview): Lewati Intro mengambang di kanan,
                  // timeline dengan penanda Opening, lalu waktu + fullscreen.
                  Align(
                    alignment: Alignment.bottomCenter,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          if (widget.showSkipIntro) ...[
                            _SkipIntroPill(onTap: widget.onSkipIntro),
                            const SizedBox(height: 6),
                          ],
                          SizedBox(
                            height: 20,
                            child: Stack(
                              children: [
                                // Penanda Opening: perkiraan intro yang sama
                                // dengan tombol Lewati Intro (0..90 dtk).
                                if (dur > _kMinDurationForSkipMs)
                                  Positioned.fill(
                                    child: LayoutBuilder(
                                      builder: (context, tc) {
                                        // Track Slider menjorok 6px (radius thumb).
                                        final w = tc.maxWidth - 12;
                                        return Align(
                                          alignment: Alignment.centerLeft,
                                          child: Padding(
                                            padding: const EdgeInsets.only(left: 6),
                                            child: Container(
                                              width: w * (_kIntroSkipMs / dur).clamp(0.0, 1.0),
                                              height: 4,
                                              decoration: BoxDecoration(
                                                color: const Color(0x99F6BE4F),
                                                borderRadius: BorderRadius.circular(4),
                                              ),
                                            ),
                                          ),
                                        );
                                      },
                                    ),
                                  ),
                                SliderTheme(
                                  data: SliderTheme.of(context).copyWith(
                                    trackHeight: 4,
                                    thumbColor: Colors.white,
                                    activeTrackColor: AppColors.accentViolet,
                                    inactiveTrackColor: const Color(0x38FFFFFF),
                                    thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                                    overlayShape: SliderComponentShape.noOverlay,
                                  ),
                                  child: Slider(
                                    value: sliderValue,
                                    min: 0,
                                    max: sliderMax,
                                    onChanged: (v) => widget.onSeek(v.toInt()),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Row(
                            children: [
                              Text(
                                formatTime(pb.positionMs),
                                style: const TextStyle(
                                  color: AppColors.textWhite,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  fontFeatures: [FontFeature.tabularFigures()],
                                ),
                              ),
                              const Spacer(),
                              Text(
                                formatTime(pb.durationMs),
                                style: const TextStyle(
                                  color: Color(0xCCFFFFFF),
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  fontFeatures: [FontFeature.tabularFigures()],
                                ),
                              ),
                              const SizedBox(width: 6),
                              SizedBox(
                                width: 32,
                                height: 32,
                                child: IconButton(
                                  padding: EdgeInsets.zero,
                                  onPressed: widget.onToggleFullscreen,
                                  icon: Icon(
                                    widget.isFullscreen
                                        ? Icons.fullscreen_exit
                                        : Icons.fullscreen,
                                    color: AppColors.textWhite,
                                    size: 22,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Tombol bulat transparan kecil di tengah pemutar (prev / -10 / +10 / next),
/// dengan gaya yang sama seperti lingkaran play Wibuplay.
class _RoundControl extends StatelessWidget {
  const _RoundControl({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 40,
        height: 40,
        decoration: const BoxDecoration(
          color: Color(0x66000000),
          shape: BoxShape.circle,
        ),
        child: Icon(icon, color: AppColors.textWhite, size: 24),
      ),
    );
  }
}

/// Pill "Lewati Intro" (muncul 90 detik pertama).
class _SkipIntroPill extends StatelessWidget {
  const _SkipIntroPill({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    // Muncul naik + memudar (animasi "rise" preview).
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: const Duration(milliseconds: 420),
      curve: Curves.easeOutQuint,
      builder: (context, v, child) => Opacity(
        opacity: v,
        child: Transform.translate(offset: Offset(0, 8 * (1 - v)), child: child),
      ),
      child: _pill(),
    );
  }

  Widget _pill() {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: const Color(0xF2FFFFFF),
          borderRadius: BorderRadius.circular(10),
          boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 10, offset: Offset(0, 3))],
        ),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.fast_forward_rounded, size: 15, color: AppColors.backgroundDark),
            SizedBox(width: 5),
            Text(
              'Lewati Intro',
              style: TextStyle(
                color: AppColors.backgroundDark,
                fontSize: 12,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Ubin aksi di bawah video (redesain Samudra): ikon di atas label.
/// Pil kecil "2x ▶▶" di atas video selama ditahan.
class _HoldSpeedPill extends StatelessWidget {
  const _HoldSpeedPill();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0x99000000),
        borderRadius: BorderRadius.circular(16),
      ),
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '2x',
            style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w700),
          ),
          SizedBox(width: 4),
          Icon(Icons.fast_forward_rounded, color: Colors.white, size: 18),
        ],
      ),
    );
  }
}

/// Tombol aksi berbentuk pil (gaya Animo): ikon + label sebaris.
class _ActionPill extends StatelessWidget {
  const _ActionPill({
    required this.icon,
    required this.label,
    required this.onTap,
    this.active = false,
    this.last = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool active;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final fg = active ? AppColors.accentViolet : AppColors.textWhite;
    return Padding(
      padding: EdgeInsets.only(right: last ? 0 : 8),
      child: Material(
        color: AppColors.surfaceDark,
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 18, color: fg),
                const SizedBox(width: 6),
                Text(
                  label,
                  style: TextStyle(color: fg, fontSize: 13, fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Tab pil "Episode" / "Komentar" (gaya Animo): putih kalau aktif.
class _DetailTab extends StatelessWidget {
  const _DetailTab({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? Colors.white : AppColors.surfaceDark,
      borderRadius: BorderRadius.circular(10),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Text(
            label,
            style: TextStyle(
              color: selected ? Colors.black : AppColors.textWhite,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}

/// Baris episode ringkas tanpa thumbnail: kotak nomor + judul + status.
class _EpisodeRow extends StatelessWidget {
  const _EpisodeRow({
    required this.episode,
    required this.isCurrent,
    required this.watched,
    required this.locked,
    required this.onTap,
  });

  final EpisodeItem episode;
  final bool isCurrent;
  final bool watched;
  final bool locked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final idx = episode.index ?? '';
    final title = episode.title?.trim() ?? '';
    final showTitle = title.isNotEmpty &&
        title.toLowerCase() != 'episode $idx'.toLowerCase() &&
        title != idx;
    final String? sub = isCurrent
        ? 'Sedang diputar'
        : (showTitle ? title : (watched ? 'Sudah ditonton' : null));

    return Material(
      color: isCurrent ? AppColors.accentViolet.withValues(alpha: 0.10) : Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 8, 12, 8),
          decoration: BoxDecoration(
            border: Border(
              left: BorderSide(
                color: isCurrent ? AppColors.accentViolet : Colors.transparent,
                width: 3,
              ),
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 40,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: isCurrent ? AppColors.accentViolet : AppColors.surfaceDark,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: isCurrent
                    ? const Icon(Icons.graphic_eq_rounded, color: Colors.white, size: 20)
                    : Text(
                        idx,
                        maxLines: 1,
                        style: TextStyle(
                          color: watched ? AppColors.textSecondary : AppColors.textWhite,
                          fontSize: idx.length > 3 ? 12 : 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Episode $idx',
                      style: TextStyle(
                        color: isCurrent || !watched ? AppColors.textWhite : AppColors.textSecondary,
                        fontSize: 14,
                        fontWeight: isCurrent ? FontWeight.w700 : FontWeight.w500,
                      ),
                    ),
                    if (sub != null)
                      Text(
                        sub,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: isCurrent ? AppColors.accentViolet : AppColors.textSecondary,
                          fontSize: 12,
                          fontWeight: isCurrent ? FontWeight.w600 : FontWeight.w400,
                        ),
                      ),
                  ],
                ),
              ),
              if (locked)
                const Padding(
                  padding: EdgeInsets.only(left: 8),
                  child: Icon(Icons.lock_rounded, size: 16, color: AppColors.accentViolet),
                )
              else if (watched)
                const Padding(
                  padding: EdgeInsets.only(left: 8),
                  child: Icon(Icons.check_circle_rounded, size: 16, color: AppColors.textSecondary),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Tombol "Bantu Admin Seikhlasnya" (Trakteer), sama dengan Zenime.
class PlayerTrakteerButton extends StatelessWidget {
  const PlayerTrakteerButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    const blue = Color(0xFF29ABE2);
    return Material(
      color: blue.withValues(alpha: 0.14),
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: const BoxDecoration(color: blue, shape: BoxShape.circle),
                child: const Icon(Icons.favorite, size: 20, color: Colors.white),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Bantu Admin Seikhlasnya',
                      style: TextStyle(
                        color: AppColors.textWhite,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Traktir admin lewat Trakteer, ya!',
                      style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Angka mentah jadi label ringkas "24.5K"; null kalau kosong/tidak valid.
String? formatViewCount(String? raw) {
  final v = int.tryParse((raw ?? '').trim());
  if (v == null) return null;
  if (v >= 1000000) return '${(v / 1000000).toStringAsFixed(1)}M';
  if (v >= 1000) return '${(v / 1000).toStringAsFixed(1)}K';
  return v.toString();
}
