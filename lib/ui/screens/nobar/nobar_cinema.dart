import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../data/models/nobar_models.dart';
import '../../../data/voice/nobar_voice.dart';
import '../../components/game_badges.dart' show UserAvatar;

/// Emoji yang boleh dilempar ke layar (yang lain dari jaringan diabaikan).
const List<String> kNobarThrowEmojis = ['❤️', '😂', '😮', '🔥', '👏', '🍿'];

/// Lemparan dari anggota lain (diterima lewat realtime broadcast).
class NobarThrow {
  const NobarThrow(this.uid, this.emoji);
  final String uid;
  final String emoji;
}

const Color _ink = Color(0xFF050508);
const Color _gold = Color(0xFFFFC768);
const Color _talk = Color(0xFF4ADE80);
const Color _led = Color(0xFFFF6E8C);

/// Mode Bioskop Nobar: video di layar melengkung, anggota duduk di kursi,
/// bisa lempar emoji / popcorn ke layar. Cuma tampilan; sinkron video,
/// voice, chat tetap diurus NobarScreen.
class NobarCinemaView extends StatefulWidget {
  const NobarCinemaView({
    super.key,
    required this.video,
    required this.room,
    required this.voice,
    required this.myUid,
    required this.title,
    required this.subtitle,
    required this.chat,
    required this.sending,
    required this.incoming,
    required this.onThrow,
    required this.onSend,
    required this.onBack,
    required this.onExit,
    required this.onInvite,
  });

  final Widget video;
  final NobarRoom room;
  final NobarVoice? voice;
  final String myUid;
  final String title;
  final String subtitle;
  final List<NobarChatMessage> chat;
  final bool sending;
  final Stream<NobarThrow> incoming;
  final void Function(String emoji) onThrow;
  final Future<bool> Function(String text) onSend;
  final VoidCallback onBack;
  final VoidCallback onExit;

  /// Undang teman (sheet yang sama dengan tampilan biasa).
  final VoidCallback onInvite;

  @override
  State<NobarCinemaView> createState() => _NobarCinemaViewState();
}

class _Flight {
  _Flight(this.id, this.emoji, this.from, this.to, this.spin);
  final int id;
  final String emoji;
  final Offset from;
  final Offset to;
  final double spin;
  bool landed = false;
}

class _Bubble {
  _Bubble(this.text, this.until);
  final String text;
  final DateTime until;
}

class _NobarCinemaViewState extends State<NobarCinemaView> with SingleTickerProviderStateMixin {
  late final AnimationController _ambient = AnimationController(vsync: this, duration: const Duration(seconds: 10));
  final _rnd = math.Random();
  final _input = TextEditingController();
  StreamSubscription<NobarThrow>? _sub;

  final List<_Flight> _flights = [];
  int _flightId = 0;

  /// Batas lemparan per orang (anti spam): waktu lemparan terakhir.
  final Map<String, List<DateTime>> _recent = {};

  final Map<String, _Bubble> _bubbles = {};
  int _lastChatId = 0;
  Timer? _bubbleTimer;

  // Posisi terakhir (dihitung di build) untuk asal & tujuan lemparan.
  Rect _screenRect = Rect.zero;
  Map<String, Offset> _seatCenters = const {};
  Offset _popOrigin = Offset.zero;

  @override
  void initState() {
    super.initState();
    _lastChatId = _maxChatId(widget.chat);
    _sub = widget.incoming.listen((t) => _launch(t.uid, t.emoji));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _ambient.stop();
    } else if (!_ambient.isAnimating) {
      _ambient.repeat(reverse: true);
    }
  }

  @override
  void didUpdateWidget(NobarCinemaView old) {
    super.didUpdateWidget(old);
    if (old.incoming != widget.incoming) {
      _sub?.cancel();
      _sub = widget.incoming.listen((t) => _launch(t.uid, t.emoji));
    }
    // Pesan chat baru muncul sebagai gelembung di atas kursi pengirim.
    final until = DateTime.now().add(const Duration(seconds: 5));
    var added = false;
    for (final m in widget.chat) {
      if (m.id <= _lastChatId) continue;
      final text = m.message.trim();
      if (text.isEmpty) continue;
      _bubbles[m.uid] = _Bubble(text.length > 40 ? '${text.substring(0, 40)}…' : text, until);
      added = true;
    }
    _lastChatId = math.max(_lastChatId, _maxChatId(widget.chat));
    if (added) {
      _bubbleTimer?.cancel();
      _bubbleTimer = Timer(const Duration(milliseconds: 5100), () {
        if (!mounted) return;
        final now = DateTime.now();
        setState(() => _bubbles.removeWhere((_, b) => b.until.isBefore(now)));
      });
    }
  }

  static int _maxChatId(List<NobarChatMessage> l) => l.fold(0, (a, m) => math.max(a, m.id));

  @override
  void dispose() {
    _sub?.cancel();
    _bubbleTimer?.cancel();
    _ambient.dispose();
    _input.dispose();
    super.dispose();
  }

  // ================================================================ lempar

  bool _allow(String uid) {
    final now = DateTime.now();
    final l = _recent.putIfAbsent(uid, () => []);
    l.removeWhere((t) => now.difference(t) > const Duration(seconds: 3));
    if (l.length >= 8) return false;
    l.add(now);
    return true;
  }

  void _launch(String uid, String emoji) {
    if (!mounted || !kNobarThrowEmojis.contains(emoji)) return;
    if (_screenRect.isEmpty || _flights.length >= 30 || !_allow(uid)) return;
    final from = _seatCenters[uid] ?? (uid == widget.myUid ? _popOrigin : Offset(_screenRect.center.dx, _popOrigin.dy));
    final r = _screenRect.deflate(_screenRect.shortestSide * .15);
    final to = Offset(r.left + _rnd.nextDouble() * r.width, r.top + _rnd.nextDouble() * r.height);
    setState(() => _flights.add(_Flight(++_flightId, emoji, from, to, (_rnd.nextDouble() - .5) * 2 * math.pi)));
  }

  void _throwMine(String emoji) {
    HapticFeedback.selectionClick();
    final before = _flights.length;
    _launch(widget.myUid, emoji);
    // Cuma dikirim ke yang lain kalau lolos batas (biar sama di semua HP).
    if (_flights.length > before) widget.onThrow(emoji);
  }

  Future<void> _send() async {
    final t = _input.text.trim();
    if (t.isEmpty || widget.sending) return;
    final ok = await widget.onSend(t);
    if (ok && mounted) _input.clear();
  }

  // ================================================================ tata letak kursi

  /// Baris dari belakang (dekat layar) ke depan. Baris terakhir = VIP (hiasan).
  static const _rowSeats = [6, 6, 5, 4];
  static const _rowScale = [.7, .8, .9, 1.04];
  static const _rowY = [0.0, .26, .53, .8];

  /// Urutan kursi yang diisi duluan: tengah baris 3, baris 2, VIP, baris 1.
  static List<(int, int)> _seatOrder() {
    const rowPriority = [1.6, .5, 0.0, 1.0];
    final all = <(int, int, double)>[];
    for (var r = 0; r < _rowSeats.length; r++) {
      final mid = (_rowSeats[r] - 1) / 2;
      for (var i = 0; i < _rowSeats[r]; i++) {
        all.add((r, i, rowPriority[r] + (i - mid).abs() * .45));
      }
    }
    all.sort((a, b) => a.$3.compareTo(b.$3));
    return [for (final s in all) (s.$1, s.$2)];
  }

  static final List<(int, int)> _order = _seatOrder();

  Map<(int, int), NobarMember> _assign() {
    final members = [...widget.room.members];
    // Aku duduk di kursi terbaik, lalu host, lalu sisanya sesuai urutan room.
    members.sort((a, b) {
      int rank(NobarMember m) => m.uid == widget.myUid ? 0 : (m.uid == widget.room.hostUid ? 1 : 2);
      return rank(a).compareTo(rank(b));
    });
    final out = <(int, int), NobarMember>{};
    for (var k = 0; k < members.length && k < _order.length; k++) {
      out[_order[k]] = members[k];
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    return ColoredBox(
      color: _ink,
      child: LayoutBuilder(
        builder: (context, box) {
          final w = box.maxWidth, h = box.maxHeight;
          const headerH = 58.0;
          const dockH = 128.0;
          final screenTop = pad.top + headerH + 10;
          final screenW = w - 24;
          final screenH = screenW * 9 / 16;
          _screenRect = Rect.fromLTWH(12, screenTop, screenW, screenH);
          final seatsTop = _screenRect.bottom + 30;
          final seatsBottom = h - pad.bottom - dockH - 18;
          final seatsH = math.max(120.0, seatsBottom - seatsTop);
          _popOrigin = Offset(w - 46, h - pad.bottom - dockH + 30);

          final seated = _assign();
          final overflow = math.max(0, widget.room.members.length - _order.length);
          final baseW = math.min(w / 7.4, 60.0);

          // Hitung kotak tiap kursi.
          final seats = <({int row, int i, Rect rect, NobarMember? m, bool vip})>[];
          final centers = <String, Offset>{};
          for (var r = 0; r < _rowSeats.length; r++) {
            final n = _rowSeats[r];
            final sw = baseW * _rowScale[r];
            final gap = sw * .3;
            final total = n * sw + (n - 1) * gap;
            final x0 = (w - total) / 2;
            final y = seatsTop + seatsH * _rowY[r];
            final mid = (n - 1) / 2;
            for (var i = 0; i < n; i++) {
              final dy = -(i - mid) * (i - mid) * 3 * _rowScale[r];
              final rect = Rect.fromLTWH(x0 + i * (sw + gap), y + dy, sw, sw * .86);
              final m = seated[(r, i)];
              seats.add((row: r, i: i, rect: rect, m: m, vip: r == _rowSeats.length - 1));
              if (m != null) centers[m.uid] = rect.center;
            }
          }
          _seatCenters = centers;

          return Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(child: _Backdrop(anim: _ambient, screen: _screenRect)),
              // Lampu LED lantai di depan tiap baris.
              for (var r = 0; r < _rowSeats.length; r++)
                Positioned(
                  left: r == _rowSeats.length - 1 ? 26 : 18,
                  right: r == _rowSeats.length - 1 ? 26 : 18,
                  top: seatsTop + seatsH * _rowY[r] + baseW * _rowScale[r] * .86 + 8,
                  height: 2.4,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(2),
                      gradient: LinearGradient(colors: [
                        Colors.transparent,
                        r == _rowSeats.length - 1 ? _gold : _led.withValues(alpha: .7),
                        Colors.transparent,
                      ]),
                      boxShadow: [
                        BoxShadow(
                          color: (r == _rowSeats.length - 1 ? _gold : _led).withValues(alpha: .45),
                          blurRadius: 10,
                        ),
                      ],
                    ),
                  ),
                ),
              Positioned(
                left: 0,
                right: 0,
                top: seatsTop + seatsH * _rowY.last + baseW * _rowScale.last * .86 + 18,
                child: const Center(child: _VipLabel()),
              ),
              // Layar melengkung + pantulan cahaya.
              Positioned.fromRect(
                rect: _screenRect,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    boxShadow: [
                      BoxShadow(color: const Color(0xFF8B5CF6).withValues(alpha: .35), blurRadius: 40, spreadRadius: 2),
                    ],
                  ),
                  child: ClipPath(clipper: const _CurvedScreen(), child: widget.video),
                ),
              ),
              // Kursi + avatar (ring hijau = sedang ngomong).
              _seatsLayer(seats),
              if (overflow > 0)
                Positioned(
                  right: 14,
                  top: seatsTop - 22,
                  child: _GlassPill(
                    child: Text('+$overflow penonton',
                        style: const TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.w700)),
                  ),
                ),
              // Gelembung chat di atas kursi pengirim.
              for (final s in seats)
                if (s.m != null && _bubbles[s.m!.uid] != null)
                  Positioned(
                    left: (s.rect.center.dx - 20).clamp(8.0, w - 168),
                    top: s.rect.top - 30,
                    child: _ChatBubble(name: s.m!.username, text: _bubbles[s.m!.uid]!.text),
                  ),
              // Emoji terbang.
              for (final f in _flights)
                _FlightView(
                  key: ValueKey(f.id),
                  flight: f,
                  onDone: () {
                    if (mounted) setState(() => _flights.remove(f));
                  },
                ),
              Positioned(left: 0, right: 0, top: pad.top, height: headerH, child: _header()),
              Positioned(left: 14, right: 14, bottom: pad.bottom + 14, child: _dock()),
            ],
          );
        },
      ),
    );
  }

  Widget _seatsLayer(List<({int row, int i, Rect rect, NobarMember? m, bool vip})> seats) {
    Widget build() => Stack(
          clipBehavior: Clip.none,
          children: [
            for (final s in seats)
              Positioned.fromRect(
                rect: s.rect,
                child: _Seat(
                  member: s.m,
                  vip: s.vip,
                  isMe: s.m?.uid == widget.myUid,
                  isHost: s.m?.uid == widget.room.hostUid,
                  speaking: s.m != null && _speaking(s.m!.uid),
                ),
              ),
          ],
        );
    final v = widget.voice;
    return Positioned.fill(
      child: IgnorePointer(
        child: v == null ? build() : ListenableBuilder(listenable: v, builder: (_, __) => build()),
      ),
    );
  }

  bool _speaking(String uid) {
    final v = widget.voice;
    if (v == null) return false;
    return uid == widget.myUid ? v.meSpeaking : v.peer(uid).speaking;
  }

  // ================================================================ kepala & dok

  Widget _header() {
    final members = widget.room.members;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        children: [
          _RoundGlass(icon: Icons.arrow_back_ios_new_rounded, label: 'Keluar dari nobar', onTap: widget.onBack),
          const SizedBox(width: 8),
          Expanded(
            child: _GlassPill(
              height: 44,
              child: Row(
                children: [
                  const _LiveDot(),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(widget.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.w800)),
                        Text(widget.subtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Colors.white60, fontSize: 10.5, fontWeight: FontWeight.w600)),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  for (var k = 0; k < math.min(3, members.length); k++)
                    Align(
                      widthFactor: k == 0 ? 1 : .62,
                      child: Container(
                        padding: const EdgeInsets.all(1.5),
                        decoration: const BoxDecoration(color: _ink, shape: BoxShape.circle),
                        child: UserAvatar(username: members[k].username, url: members[k].avatarUrl, size: 22),
                      ),
                    ),
                  const SizedBox(width: 5),
                  Text('${members.length}',
                      style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w800)),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          _RoundGlass(icon: Icons.person_add_alt_1_rounded, label: 'Undang teman', onTap: widget.onInvite),
          const SizedBox(width: 8),
          _RoundGlass(icon: Icons.view_agenda_rounded, label: 'Kembali ke tampilan biasa', onTap: widget.onExit),
        ],
      ),
    );
  }

  Widget _dock() {
    final v = widget.voice;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: _GlassPill(
                height: 52,
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    for (final e in kNobarThrowEmojis.take(5))
                      Semantics(
                        button: true,
                        label: 'Lempar $e ke layar',
                        child: InkResponse(
                          onTap: () => _throwMine(e),
                          radius: 24,
                          child: SizedBox(
                            width: 42,
                            height: 42,
                            child: Center(child: Text(e, style: const TextStyle(fontSize: 22))),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 8),
            Semantics(
              button: true,
              label: 'Lempar popcorn ke layar',
              child: GestureDetector(
                onTap: () => _throwMine('🍿'),
                child: Container(
                  width: 60,
                  height: 60,
                  alignment: Alignment.center,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      center: Alignment(-.3, -.4),
                      colors: [Color(0xFFFFE59A), Color(0xFFFFB547), Color(0xFFFF7A2F)],
                    ),
                    boxShadow: [BoxShadow(color: Color(0x73FF963C), blurRadius: 22, offset: Offset(0, 6))],
                  ),
                  child: const Text('🍿', style: TextStyle(fontSize: 28)),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        _GlassPill(
          height: 54,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: Row(
            children: [
              if (v != null)
                ListenableBuilder(
                  listenable: v,
                  builder: (_, __) => Semantics(
                    button: true,
                    toggled: v.micOn,
                    label: v.micOn ? 'Matikan mikrofon' : 'Nyalakan mikrofon',
                    child: GestureDetector(
                      onTap: v.micBusy ? null : () => v.toggleMic(),
                      child: Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: v.micOn ? const Color(0xFF10B981) : Colors.white.withValues(alpha: .12),
                          boxShadow: v.micOn ? [BoxShadow(color: _talk.withValues(alpha: .5), blurRadius: 14)] : null,
                        ),
                        child: v.micBusy
                            ? const Padding(
                                padding: EdgeInsets.all(12),
                                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                              )
                            : Icon(v.micOn ? Icons.mic_rounded : Icons.mic_off_rounded, color: Colors.white, size: 20),
                      ),
                    ),
                  ),
                ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: _input,
                  maxLength: 300,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => _send(),
                  style: const TextStyle(color: Colors.white, fontSize: 14),
                  cursorColor: _gold,
                  decoration: const InputDecoration(
                    hintText: 'Bilang sesuatu ke penonton…',
                    hintStyle: TextStyle(color: Colors.white38, fontSize: 14),
                    border: InputBorder.none,
                    counterText: '',
                    isDense: true,
                  ),
                ),
              ),
              Semantics(
                button: true,
                label: 'Kirim pesan',
                child: GestureDetector(
                  onTap: _send,
                  child: Container(
                    width: 42,
                    height: 42,
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(colors: [Color(0xFFFF5C72), Color(0xFFE8344A)]),
                    ),
                    child: widget.sending
                        ? const Padding(
                            padding: EdgeInsets.all(12),
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                          )
                        : const Icon(Icons.send_rounded, color: Colors.white, size: 19),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// ================================================================== bagian kecil

class _Backdrop extends StatelessWidget {
  const _Backdrop({required this.anim, required this.screen});

  final Animation<double> anim;
  final Rect screen;

  @override
  Widget build(BuildContext context) => RepaintBoundary(
        child: AnimatedBuilder(
          animation: anim,
          builder: (context, _) {
            final t = anim.value;
            return CustomPaint(painter: _BackdropPainter(t, screen));
          },
        ),
      );
}

class _BackdropPainter extends CustomPainter {
  _BackdropPainter(this.t, this.screen);

  final double t;
  final Rect screen;

  @override
  void paint(Canvas canvas, Size s) {
    void blob(Offset c, double r, Color color) {
      canvas.drawCircle(
        c,
        r,
        Paint()
          ..shader = RadialGradient(colors: [color, color.withValues(alpha: 0)]).createShader(Rect.fromCircle(center: c, radius: r)),
      );
    }

    blob(Offset(s.width * (.12 + .04 * t), screen.center.dy - 10), s.width * .55, const Color(0x66FF8C5A));
    blob(Offset(s.width * (.9 - .05 * t), screen.center.dy + 30), s.width * .6, const Color(0x5C965AFF));
    blob(Offset(s.width * .5, screen.bottom + s.height * .22), s.width * .62, const Color(0x38E84878));
  }

  @override
  bool shouldRepaint(_BackdropPainter o) => o.t != t || o.screen != screen;
}

/// Layar sedikit melengkung (atas & bawah cembung) ala IMAX.
class _CurvedScreen extends CustomClipper<Path> {
  const _CurvedScreen();

  @override
  Path getClip(Size s) {
    final w = s.width, h = s.height;
    return Path()
      ..moveTo(0, h * .04)
      ..quadraticBezierTo(w / 2, -h * .04, w, h * .04)
      ..lineTo(w * .985, h * .96)
      ..quadraticBezierTo(w / 2, h * 1.04, w * .015, h * .96)
      ..close();
  }

  @override
  bool shouldReclip(_CurvedScreen o) => false;
}

class _Seat extends StatelessWidget {
  const _Seat({required this.member, required this.vip, required this.isMe, required this.isHost, required this.speaking});

  final NobarMember? member;
  final bool vip;
  final bool isMe;
  final bool isHost;
  final bool speaking;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, box) {
      final w = box.maxWidth, h = box.maxHeight;
      final av = h * .74;
      final m = member;
      final ring = speaking ? _talk : (isMe ? _gold : (vip ? _gold.withValues(alpha: .6) : Colors.white24));
      return Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.vertical(top: Radius.circular(w * .38), bottom: const Radius.circular(8)),
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: vip
                      ? const [Color(0xFF5A4626), Color(0xFF2E2414), Color(0xFF1E180E)]
                      : const [Color(0xFF3A3446), Color(0xFF221E2C), Color(0xFF16131D)],
                ),
                border: Border(
                  top: BorderSide(color: vip ? _gold.withValues(alpha: .85) : const Color(0x59FF9696), width: 1.5),
                ),
                boxShadow: const [BoxShadow(color: Color(0x99000000), blurRadius: 12, offset: Offset(0, 6))],
              ),
            ),
          ),
          if (m == null)
            Positioned(
              left: w * .2,
              right: w * .2,
              bottom: 4,
              height: 2,
              child: ColoredBox(color: vip ? _gold.withValues(alpha: .45) : Colors.white10),
            )
          else
            Center(
              child: Container(
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: ring,
                  boxShadow: speaking ? [BoxShadow(color: _talk.withValues(alpha: .7), blurRadius: 12)] : null,
                ),
                child: UserAvatar(username: m.username, url: m.avatarUrl, size: av - 4),
              ),
            ),
          if (m != null && isHost)
            Positioned(
              right: w * .04,
              top: -h * .1,
              child: Transform.rotate(angle: .3, child: Text('👑', style: TextStyle(fontSize: h * .34))),
            ),
          if (isMe)
            Positioned(
              left: -10,
              right: -10,
              bottom: -14,
              child: const Text('KAMU',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: _gold, fontSize: 9, fontWeight: FontWeight.w800, letterSpacing: .6)),
            ),
        ],
      );
    });
  }
}

class _FlightView extends StatelessWidget {
  const _FlightView({super.key, required this.flight, required this.onDone});

  final _Flight flight;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: reduce ? 900 : 2200),
      onEnd: onDone,
      builder: (context, v, _) {
        // 0..0.4 terbang, 0.4..1 nempel di layar lalu memudar.
        final fly = reduce ? 1.0 : (v / .4).clamp(0.0, 1.0);
        final f = flight;
        final x = f.from.dx + (f.to.dx - f.from.dx) * fly;
        final y = f.from.dy + (f.to.dy - f.from.dy) * Curves.easeOutCubic.transform(fly);
        final landed = fly >= 1;
        final after = landed ? ((v - .4) / .6).clamp(0.0, 1.0) : 0.0;
        final scale = landed ? (after < .12 ? 1.5 - after * 4 : 1.0) : 1.1 - .5 * fly;
        final opacity = landed ? (1 - Curves.easeIn.transform(after)).clamp(0.0, 1.0) : 1.0;
        return Positioned(
          left: x - 30,
          top: y - 30,
          width: 60,
          height: 60,
          child: IgnorePointer(
            child: Opacity(
              opacity: opacity,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  if (landed && after < .4)
                    Container(
                      width: 20 + 70 * after,
                      height: 20 + 70 * after,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white.withValues(alpha: 1 - after * 2.5), width: 2),
                      ),
                    ),
                  Transform.rotate(
                    angle: landed ? 0 : f.spin * fly,
                    child: Transform.scale(scale: scale, child: Text(f.emoji, style: const TextStyle(fontSize: 28))),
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

class _ChatBubble extends StatelessWidget {
  const _ChatBubble({required this.name, required this.text});

  final String name;
  final String text;

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 160),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
            decoration: BoxDecoration(
              color: const Color(0xC014101E),
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(12),
                topRight: Radius.circular(12),
                bottomRight: Radius.circular(12),
                bottomLeft: Radius.circular(3),
              ),
              border: Border.all(color: Colors.white.withValues(alpha: .14)),
            ),
            child: Text.rich(
              TextSpan(children: [
                TextSpan(text: '$name ', style: const TextStyle(color: Color(0xFFFF9BD2), fontWeight: FontWeight.w800)),
                TextSpan(text: text),
              ]),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w600, height: 1.25),
            ),
          ),
        ),
      );
}

class _GlassPill extends StatelessWidget {
  const _GlassPill({required this.child, this.height, this.padding = const EdgeInsets.symmetric(horizontal: 12, vertical: 5)});

  final Widget child;
  final double? height;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => Container(
        height: height,
        padding: padding,
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: .08),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: Colors.white.withValues(alpha: .13)),
        ),
        child: child,
      );
}

class _RoundGlass extends StatelessWidget {
  const _RoundGlass({required this.icon, required this.label, required this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: label,
        child: Tooltip(
          message: label,
          child: GestureDetector(
            onTap: onTap,
            child: Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: .08),
                border: Border.all(color: Colors.white.withValues(alpha: .13)),
              ),
              child: Icon(icon, color: Colors.white, size: 19),
            ),
          ),
        ),
      );
}

class _LiveDot extends StatefulWidget {
  const _LiveDot();

  @override
  State<_LiveDot> createState() => _LiveDotState();
}

class _LiveDotState extends State<_LiveDot> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1500));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        builder: (_, __) => Container(
          width: 9,
          height: 9,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: const Color(0xFFFF4D63),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFFFF4D63).withValues(alpha: .7 * (1 - _c.value)),
                spreadRadius: 6 * _c.value,
              ),
            ],
          ),
        ),
      );
}

class _VipLabel extends StatelessWidget {
  const _VipLabel();

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(99),
          gradient: LinearGradient(colors: [_gold.withValues(alpha: .16), _gold.withValues(alpha: .05)]),
          border: Border.all(color: _gold.withValues(alpha: .35)),
        ),
        child: const Text('✦ VIP LOUNGE',
            style: TextStyle(color: Color(0xFFFFD99A), fontSize: 10.5, fontWeight: FontWeight.w800, letterSpacing: 1.2)),
      );
}
