import 'dart:async';
import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

import '../../../core/remote_config_manager.dart';
import '../../../data/models/nobar_models.dart';
import '../../../data/repository/authed_function.dart';
import '../../../data/town_stage_link.dart';
import '../../../data/voice/nobar_voice.dart';
import '../../../providers.dart';
import '../nobar/nobar_lobby_screen.dart' show openNobarRoom;
import 'ludo_invite.dart';
import 'town_nobar_pick.dart';

/// Warna latar game web (langit biru), dipakai selama halaman dimuat.
const Color _kSky = Color(0xFFCDEBFB);
const Color _kInk = Color(0xFF2B3A55);

/// Minigame Ludo: web game (ludo.zenime.biz.id) dibuka di WebView, login
/// otomatis pakai akun Firebase yang sedang login lewat bridge `ZenimeBridge`.
///
/// Kontrak bridge (sama dengan web game):
///   web -> app : {"type":"ready"} | {"type":"getToken"} | {"type":"share","code":"ABC234"}
///                | {"type":"haptic","kind":"light"|"heavy"} | {"type":"close"}
///                | {"type":"voice","action":"join","table":"d1","pid"} | {"type":"voice","action":"leave"|"mic"|"muteAll"|"speaker"}
///                | {"type":"nobar","action":"watch"} | {"type":"nobar","action":"start","channel":1}
///   app -> web : window.zenimeReceive({"type":"auth","token","name","avatar"})
///                | window.zenimeReceive({"type":"voice","on","starting","mic","muteAll","speaker","speaking":[pid],"micOn":[pid],"notice"})
///                | window.zenimeReceive({"type":"toast","text"}) | window.zenimeReceive({"type":"resume"})
///
/// Suara meja diskusi Zenime Town dijalankan app (LiveKit, sama dengan Nobar),
/// bukan oleh halaman web; identity LiveKit = pid Town.
class LudoWebViewScreen extends ConsumerStatefulWidget {
  const LudoWebViewScreen({super.key, this.code, this.path = '/'});

  /// Kode room dari kartu undangan: langsung gabung ke room itu.
  final String? code;

  /// Halaman game di situs minigame: '/' (Ludo), '/ular/', '/duel/', '/block/', '/pancing/'.
  final String path;

  @override
  ConsumerState<LudoWebViewScreen> createState() => _LudoWebViewScreenState();
}

class _LudoWebViewScreenState extends ConsumerState<LudoWebViewScreen> {
  static final RegExp _codeRe = RegExp(r'^[A-Z2-9]{6}$');

  late final Uri? _url = _buildUrl();

  Uri? _buildUrl() {
    final root = RemoteConfigManager.ludoWebUrl;
    if (root == null) return null;
    final base = root.replace(path: widget.path);
    final code = widget.code?.toUpperCase();
    if (code == null || !_codeRe.hasMatch(code)) return base;
    return base.replace(queryParameters: {...base.queryParameters, 'code': code});
  }
  WebViewController? _ctrl;
  bool _loading = true;
  bool _failed = false;

  /// Voice meja diskusi Zenime Town (null = tidak sedang di meja).
  NobarVoice? _voice;
  bool _voiceStarting = false;

  /// Zenime Town & Pulau Pancing dimainkan mendatar (landscape); game lain tetap tegak.
  bool _landscape = false;

  /// Sedang membuka Panggung Nobar (cegah tekan ganda).
  bool _nobarBusy = false;
  static final RegExp _tableRe = RegExp(r'^d[1-9]$');

  @override
  void initState() {
    super.initState();
    final url = _url;
    if (url == null) return;
    unawaited(WakelockPlus.enable());
    _applyOrientation(url.path);
    _ctrl = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      // Game tidak bisa di-zoom (pinch / double tap).
      ..enableZoom(false)
      ..setBackgroundColor(_kSky)
      ..addJavaScriptChannel('ZenimeBridge', onMessageReceived: (m) => _onMessage(m.message))
      ..setNavigationDelegate(NavigationDelegate(
        onPageStarted: (pageUrl) {
          // Pindah halaman (mis. dari Town ke Ludo): suara meja ditutup.
          _voiceLeave();
          _applyOrientation(Uri.tryParse(pageUrl)?.path ?? '');
          if (mounted) setState(() => _loading = true);
        },
        onPageFinished: (_) {
          if (mounted) setState(() => _loading = false);
        },
        onWebResourceError: (e) {
          if (e.isForMainFrame == false) return;
          if (mounted) {
            setState(() {
              _failed = true;
              _loading = false;
            });
          }
        },
        onNavigationRequest: (req) {
          final u = Uri.tryParse(req.url);
          if (u == null) return NavigationDecision.prevent;
          // Hanya halaman game sendiri yang boleh dibuka di WebView.
          if (u.scheme == 'https' && u.host == url.host) return NavigationDecision.navigate;
          if (u.scheme == 'https' || u.scheme == 'http') {
            unawaited(launchUrl(u, mode: LaunchMode.externalApplication));
          }
          return NavigationDecision.prevent;
        },
      ))
      ..loadRequest(url);
  }

  /// Town & Pulau Pancing = landscape + layar penuh; halaman game lain kembali tegak.
  void _applyOrientation(String path) {
    final want = path.startsWith('/town') || path.startsWith('/pancing');
    if (want == _landscape) return;
    _landscape = want;
    _setLandscape(want);
  }

  void _setLandscape(bool want) {
    if (want) {
      unawaited(SystemChrome.setPreferredOrientations(
          [DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]));
      unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky));
    } else {
      unawaited(SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]));
      unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));
    }
  }

  @override
  void dispose() {
    if (_landscape) {
      unawaited(SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]));
      unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));
    }
    _voiceLeave();
    unawaited(WakelockPlus.disable());
    super.dispose();
  }

  void _onMessage(String raw) {
    Map<String, dynamic>? msg;
    try {
      final d = jsonDecode(raw);
      if (d is Map<String, dynamic>) msg = d;
    } catch (_) {}
    if (msg == null) return;
    switch (msg['type']) {
      case 'ready':
        unawaited(_sendAuth(forceRefresh: false));
      case 'getToken':
        unawaited(_sendAuth(forceRefresh: true));
      case 'share':
        final code = msg['code'];
        final players = msg['players'];
        final game = webGameByKey(msg['game']);
        if (code is String && _codeRe.hasMatch(code) && mounted) {
          unawaited(showLudoShareSheet(
            context,
            code,
            players is int && players >= 2 && players <= 6 ? players : null,
            game: game,
            mode: msg['mode'] is String ? msg['mode'] as String : null,
          ));
        }
      case 'haptic':
        if (msg['kind'] == 'heavy') {
          HapticFeedback.heavyImpact();
        } else {
          HapticFeedback.lightImpact();
        }
      case 'close':
        // pop() langsung (bukan maybePop) supaya tidak tertahan PopScope.
        if (mounted) Navigator.of(context).pop();
      case 'voice':
        _onVoice(msg);
      case 'nobar':
        if (msg['action'] == 'watch') unawaited(_nobarWatch());
        if (msg['action'] == 'start') {
          final ch = msg['channel'];
          if (ch is int && ch >= 1) unawaited(_nobarStart(ch));
        }
    }
  }

  // ================================================================ Panggung Nobar

  void _webToast(String text) {
    final ctrl = _ctrl;
    if (ctrl == null || !mounted) return;
    unawaited(ctrl
        .runJavaScript('window.zenimeReceive && window.zenimeReceive(${jsonEncode({'type': 'toast', 'text': text})});')
        .catchError((Object _) {}));
  }

  String _errText(Object e) {
    final s = e.toString().replaceFirst('Exception: ', '').replaceFirst('NobarException: ', '').trim();
    return s.isEmpty || s.length > 120 ? 'Gagal membuka Nobar, coba lagi' : s;
  }

  /// Buka layar lain dari Town: layar tegak dulu, lalu kembali mendatar dan
  /// Town disinkron ulang setelah kembali.
  Future<void> _outsideTown(Future<void> Function() go) async {
    _voiceLeave();
    final town = _landscape;
    if (town) _setLandscape(false);
    try {
      await go();
    } finally {
      if (mounted && town && _landscape) _setLandscape(true);
      final ctrl = _ctrl;
      if (ctrl != null && mounted) {
        unawaited(ctrl
            .runJavaScript('window.zenimeReceive && window.zenimeReceive({"type":"resume"});')
            .catchError((Object _) {}));
      }
    }
  }

  /// Nonton tayangan di panggung: masuk room Nobar-nya tanpa kode.
  Future<void> _nobarWatch() async {
    if (_nobarBusy) return;
    _nobarBusy = true;
    try {
      final d = await callAuthedFunction(ref.read(supabaseDioProvider), 'town', {'action': 'stage_join'});
      final id = d is Map ? d['room_id'] : null;
      if (id is! String) throw Exception('Tayangan tidak ditemukan');
      final room = await ref.read(nobarRepositoryProvider).get(id);
      if (!mounted) return;
      await _outsideTown(() => openNobarRoom(context, room));
    } catch (e) {
      _webToast(_errText(e));
    } finally {
      _nobarBusy = false;
    }
  }

  /// Panggung kosong: pakai room Nobar yang aku host (kalau ada), atau pilih
  /// anime dulu; room yang dibuat nanti otomatis dipasang ke panggung.
  Future<void> _nobarStart(int channel) async {
    if (_nobarBusy) return;
    _nobarBusy = true;
    try {
      final uid = FirebaseAuth.instance.currentUser?.uid;
      final repo = ref.read(nobarRepositoryProvider);
      NobarRoom? hosted;
      for (final r in await repo.myRooms()) {
        if (r.isHost(uid)) hosted = r;
      }
      if (!mounted) return;
      if (hosted != null) {
        final room = hosted;
        await callAuthedFunction(ref.read(supabaseDioProvider), 'town',
            {'action': 'stage_set', 'room_id': room.id, 'channel': channel});
        if (!mounted) return;
        await _outsideTown(() => openNobarRoom(context, room));
        return;
      }
      TownStageLink.arm(channel);
      await _outsideTown(() => Navigator.of(context).push<void>(
            MaterialPageRoute<void>(builder: (_) => const TownNobarPickScreen()),
          ));
      TownStageLink.disarm();
    } catch (e) {
      _webToast(_errText(e));
    } finally {
      _nobarBusy = false;
    }
  }

  // ================================================================ voice Town

  void _onVoice(Map<String, dynamic> msg) {
    switch (msg['action']) {
      case 'join':
        final table = msg['table'];
        final pid = msg['pid'];
        if (table is! String || !_tableRe.hasMatch(table) || pid is! String || pid.isEmpty) return;
        unawaited(_voiceJoin(table, pid));
      case 'leave':
        _voiceLeave();
      case 'mic':
        unawaited(_voice?.toggleMic());
      case 'muteAll':
        final v = _voice;
        if (v != null) v.setMuteAll(!v.muteAll);
      case 'speaker':
        unawaited(_voice?.toggleSpeaker());
    }
  }

  Future<void> _voiceJoin(String table, String pid) async {
    _voiceLeave();
    final dio = ref.read(supabaseDioProvider);
    final v = NobarVoice(
      myUid: pid,
      fetchToken: () async {
        final d = await callAuthedFunction(dio, 'town-voice-token', {'table': table});
        if (d is Map) return NobarVoiceToken.fromJson(Map<String, dynamic>.from(d));
        throw Exception('Token suara tidak valid');
      },
    );
    _voice = v;
    _voiceStarting = true;
    v.addListener(_pushVoice);
    _pushVoice();
    await v.start();
    if (!identical(_voice, v)) return;
    _voiceStarting = false;
    _pushVoice();
  }

  void _voiceLeave() {
    final v = _voice;
    if (v == null) return;
    _voice = null;
    _voiceStarting = false;
    v.removeListener(_pushVoice);
    v.dispose();
  }

  /// Kirim status suara ke web (siapa yang ngomong / mic nyala).
  void _pushVoice() {
    final v = _voice;
    final ctrl = _ctrl;
    if (v == null || ctrl == null || !mounted) return;
    final ids = v.remoteIds;
    final data = {
      'type': 'voice',
      'on': v.started,
      'starting': _voiceStarting && !v.started,
      'mic': v.micOn,
      'muteAll': v.muteAll,
      'speaker': v.speakerOn,
      'speaking': [if (v.meSpeaking) v.myUid, ...ids.where((id) => v.peer(id).speaking)],
      'micOn': [if (v.micOn) v.myUid, ...ids.where((id) => v.peer(id).micOn)],
      'notice': v.notice,
    };
    unawaited(ctrl
        .runJavaScript('window.zenimeReceive && window.zenimeReceive(${jsonEncode(data)});')
        .catchError((Object _) {}));
  }

  /// Kirim Firebase ID token + nama/avatar ke web. Nama & avatar cuma
  /// tampilan cadangan; server mengambil identitas dari token.
  Future<void> _sendAuth({required bool forceRefresh}) async {
    final user = FirebaseAuth.instance.currentUser;
    final ctrl = _ctrl;
    if (user == null || ctrl == null) return;
    String? token;
    try {
      token = await user.getIdToken(forceRefresh);
    } catch (_) {
      token = null;
    }
    if (token == null || token.isEmpty || !mounted) return;

    String? name;
    String? avatar;
    try {
      final p = await ref.read(chatProfileProvider(user.uid).future);
      if (p != null) {
        if (p.username.trim().isNotEmpty) name = p.username.trim();
        avatar = p.avatarUrl;
      }
    } catch (_) {}
    name ??= (user.displayName?.trim().isNotEmpty ?? false) ? user.displayName!.trim() : 'Pemain';
    if (avatar != null && !avatar.startsWith('https://')) avatar = null;

    final payload = jsonEncode({'type': 'auth', 'token': token, 'name': name, 'avatar': avatar});
    if (!mounted) return;
    try {
      await ctrl.runJavaScript('window.zenimeReceive && window.zenimeReceive($payload);');
    } catch (_) {}
  }

  /// Tombol kembali: kalau game dibuka dari Zenime Town, kembali ke Town dulu.
  Future<void> _onBack() async {
    final ctrl = _ctrl;
    if (ctrl != null) {
      try {
        if (await ctrl.canGoBack()) {
          await ctrl.goBack();
          return;
        }
      } catch (_) {}
    }
    if (mounted) await _confirmExit();
  }

  Future<void> _confirmExit() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Keluar dari game?'),
        content: const Text('Kalau sedang main, kamu bisa kembali lagi ke room yang sama selama game belum selesai.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Batal')),
          FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('Keluar')),
        ],
      ),
    );
    if (ok == true && mounted) Navigator.of(context).pop();
  }

  void _retry() {
    final url = _url;
    final ctrl = _ctrl;
    if (url == null || ctrl == null) return;
    setState(() {
      _failed = false;
      _loading = true;
    });
    unawaited(ctrl.loadRequest(url));
  }

  /// Di Android pakai Hybrid Composition: WebView tampil sebagai view
  /// Android asli, jadi scroll/animasinya selancar di browser. Mode bawaan
  /// (texture layer) menyalin WebView ke tekstur tiap frame dan terasa
  /// patah-patah di banyak HP.
  Widget _webView(WebViewController ctrl) {
    final platform = ctrl.platform;
    if (platform is AndroidWebViewController) {
      return WebViewWidget.fromPlatformCreationParams(
        params: AndroidWebViewWidgetCreationParams(
          controller: platform,
          displayWithHybridComposition: true,
        ),
      );
    }
    return WebViewWidget(controller: ctrl);
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = _ctrl;
    return PopScope(
      canPop: ctrl == null,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        unawaited(_onBack());
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.dark.copyWith(statusBarColor: Colors.transparent),
        child: Scaffold(
          backgroundColor: _kSky,
          // Di Town keyboard menimpa layar (kotak chat ada di atas), bukan
          // mengecilkan WebView; kalau mengecil, peta ikut terangkat.
          resizeToAvoidBottomInset: !_landscape,
          // Town landscape: tanpa SafeArea supaya WebView menutup area kamera
          // (poni) juga; kalau pakai SafeArea, sisi kiri jadi strip biru.
          body: SafeArea(
            left: !_landscape,
            right: !_landscape,
            top: !_landscape,
            bottom: !_landscape,
            child: ctrl == null
                ? _Message(
                    icon: Icons.hourglass_empty_rounded,
                    text: 'Ludo segera hadir.',
                    buttonText: 'Kembali',
                    onPressed: () => Navigator.of(context).maybePop(),
                  )
                : Stack(
                    children: [
                      Positioned.fill(child: _webView(ctrl)),
                      if (_failed)
                        Positioned.fill(
                          child: ColoredBox(
                            color: _kSky,
                            child: _Message(
                              icon: Icons.wifi_off_rounded,
                              text: 'Game tidak bisa dimuat. Cek koneksi internetmu.',
                              buttonText: 'Coba lagi',
                              onPressed: _retry,
                            ),
                          ),
                        )
                      else if (_loading)
                        const Positioned.fill(
                          child: ColoredBox(
                            color: _kSky,
                            child: Center(child: CircularProgressIndicator(color: _kInk)),
                          ),
                        ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.icon, required this.text, required this.buttonText, required this.onPressed});

  final IconData icon;
  final String text;
  final String buttonText;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 48, color: _kInk),
            const SizedBox(height: 14),
            Text(
              text,
              textAlign: TextAlign.center,
              style: const TextStyle(color: _kInk, fontSize: 15, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 18),
            FilledButton(
              onPressed: onPressed,
              style: FilledButton.styleFrom(backgroundColor: _kInk, foregroundColor: Colors.white),
              child: Text(buttonText),
            ),
          ],
        ),
      ),
    );
  }
}
