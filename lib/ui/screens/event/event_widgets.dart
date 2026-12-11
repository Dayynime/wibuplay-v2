import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/lite_mode.dart';
import '../../../data/repository/event_repository.dart';
import '../../../providers.dart';
import '../../app_routes.dart';
import 'event_gift_screen.dart';
import 'new_year_screen.dart';

final eventRepositoryProvider = Provider<EventRepository>(
  (ref) => EventRepository(ref.watch(supabaseDioProvider)),
);

final eventStatusProvider = FutureProvider.autoDispose<EventStatus>(
  (ref) => ref.watch(eventRepositoryProvider).status(),
);

const Color kEventGold = Color(0xFFFFC53D);
const Color kEventRed = Color(0xFFE4344A);

void openEventGifts(BuildContext context) =>
    Navigator.of(context).push<void>(fadeRoute(const EventGiftScreen()));

void openNewYear(BuildContext context) =>
    Navigator.of(context).push<void>(fadeRoute(const NewYearScreen()));

// ================================================================== salju

/// Salju turun di atas layar utama selama musim event. Tidak menangkap sentuhan.
/// Mati di Mode Ringan.
class EventSnowLayer extends StatefulWidget {
  const EventSnowLayer({super.key});

  @override
  State<EventSnowLayer> createState() => _EventSnowLayerState();
}

class _Flake {
  _Flake(math.Random rnd)
      : x = rnd.nextDouble(),
        y = rnd.nextDouble(),
        r = 1 + rnd.nextDouble() * 2.2,
        speed = 0.025 + rnd.nextDouble() * 0.05,
        sway = rnd.nextDouble() * math.pi * 2;
  double x, y;
  final double r, speed, sway;
}

class _EventSnowLayerState extends State<EventSnowLayer> with SingleTickerProviderStateMixin {
  final _rnd = math.Random();
  late final List<_Flake> _flakes = List.generate(34, (_) => _Flake(_rnd));
  late final Ticker _ticker = createTicker(_tick);
  final ValueNotifier<double> _t = ValueNotifier(0);
  Duration _last = Duration.zero;

  @override
  void initState() {
    super.initState();
    if (EventClock.decorOn && !LiteMode.enabled) _ticker.start();
  }

  void _tick(Duration e) {
    final dt = ((e - _last).inMicroseconds / 1e6).clamp(0, 0.1).toDouble();
    _last = e;
    for (final f in _flakes) {
      f.y += f.speed * dt;
      if (f.y > 1.05) {
        f.y = -0.05;
        f.x = _rnd.nextDouble();
      }
    }
    _t.value = e.inMicroseconds / 1e6;
  }

  @override
  void dispose() {
    _ticker.dispose();
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!EventClock.decorOn || LiteMode.of(context)) return const SizedBox.shrink();
    return IgnorePointer(
      child: RepaintBoundary(
        child: CustomPaint(size: Size.infinite, painter: _SnowPainter(_flakes, _t)),
      ),
    );
  }
}

class _SnowPainter extends CustomPainter {
  _SnowPainter(this.flakes, this.t) : super(repaint: t);

  final List<_Flake> flakes;
  final ValueNotifier<double> t;
  final Paint _p = Paint()..color = const Color(0xCCFFFFFF);

  @override
  void paint(Canvas canvas, Size size) {
    for (final f in flakes) {
      final dx = math.sin(t.value * 0.8 + f.sway) * 10;
      _p.color = Color.fromRGBO(255, 255, 255, 0.35 + f.r / 6);
      canvas.drawCircle(Offset(f.x * size.width + dx, f.y * size.height), f.r, _p);
    }
  }

  @override
  bool shouldRepaint(_SnowPainter old) => false;
}

// ================================================================== kembang api

class _Burst {
  _Burst(this.c, this.color, this.start, this.n, this.power);
  final Offset c;
  final Color color;
  final double start;
  final int n;
  final double power;
}

/// Kembang api: meledak otomatis tiap beberapa saat, ketuk untuk menambah.
class FireworksView extends StatefulWidget {
  const FireworksView({super.key, this.auto = true, this.taps});

  final bool auto;

  /// Ketukan dari luar (mis. layar yang menumpuk di atasnya): koordinat lokal.
  final ValueNotifier<Offset?>? taps;

  @override
  State<FireworksView> createState() => _FireworksViewState();
}

class _FireworksViewState extends State<FireworksView> with SingleTickerProviderStateMixin {
  static const _cols = [
    Color(0xFFFFD76A),
    Color(0xFFFF5A7A),
    Color(0xFF8CE8FF),
    Color(0xFFC8ADFF),
    Color(0xFF7EF0B8),
    Color(0xFFFF9A3C),
  ];
  final _rnd = math.Random();
  final List<_Burst> _bursts = [];
  final ValueNotifier<double> _t = ValueNotifier(0);
  late final Ticker _ticker = createTicker((e) {
    final now = e.inMicroseconds / 1e6;
    _bursts.removeWhere((b) => now - b.start > 2.2);
    if (widget.auto && now >= _nextAuto) {
      _spawn(null, now);
      _nextAuto = now + (LiteMode.enabled ? 1.6 : 0.7) + _rnd.nextDouble() * 0.6;
    }
    _t.value = now;
  });
  double _nextAuto = 0;
  Size _size = Size.zero;

  @override
  void initState() {
    super.initState();
    _ticker.start();
    widget.taps?.addListener(_onTap);
  }

  void _onTap() {
    final p = widget.taps?.value;
    if (p != null) _spawn(p, _t.value);
  }

  void _spawn(Offset? at, double now) {
    if (_size.isEmpty) return;
    if (_bursts.length > (LiteMode.enabled ? 3 : 8)) return;
    final c = at ?? Offset(_size.width * (0.15 + _rnd.nextDouble() * 0.7), _size.height * (0.12 + _rnd.nextDouble() * 0.38));
    _bursts.add(_Burst(c, _cols[_rnd.nextInt(_cols.length)], now, LiteMode.enabled ? 14 : 22, 70 + _rnd.nextDouble() * 60));
  }

  @override
  void dispose() {
    widget.taps?.removeListener(_onTap);
    _ticker.dispose();
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, box) {
      _size = box.biggest;
      return GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTapDown: (d) => _spawn(d.localPosition, _t.value),
        child: CustomPaint(size: Size.infinite, painter: _FireworksPainter(_bursts, _t)),
      );
    });
  }
}

class _FireworksPainter extends CustomPainter {
  _FireworksPainter(this.bursts, this.t) : super(repaint: t);

  final List<_Burst> bursts;
  final ValueNotifier<double> t;

  @override
  void paint(Canvas canvas, Size size) {
    final now = t.value;
    final p = Paint()..strokeCap = StrokeCap.round;
    for (final b in bursts) {
      final age = now - b.start;
      if (age < 0) continue;
      final k = (1 - math.exp(-age * 3.2)); // melambat
      final fade = (1 - age / 2.2).clamp(0.0, 1.0);
      for (var i = 0; i < b.n; i++) {
        final a = i / b.n * math.pi * 2;
        final dir = Offset(math.cos(a), math.sin(a));
        final head = b.c + dir * (b.power * k) + Offset(0, 18 * age * age);
        final tail = b.c + dir * (b.power * k * 0.55) + Offset(0, 14 * age * age);
        p
          ..color = b.color.withValues(alpha: fade)
          ..strokeWidth = 2.2;
        canvas.drawLine(tail, head, p);
        canvas.drawCircle(head, 1.8, Paint()..color = Colors.white.withValues(alpha: fade * 0.9));
      }
      if (age < 0.18) {
        canvas.drawCircle(b.c, 16 * (1 - age / 0.18), Paint()..color = Colors.white.withValues(alpha: 0.6));
      }
    }
  }

  @override
  bool shouldRepaint(_FireworksPainter old) => false;
}

// ================================================================== banner beranda

/// Kartu "Kado hari ini" di Beranda selama 24 Des - 2 Jan.
class EventHomeBanner extends ConsumerWidget {
  const EventHomeBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!EventClock.giftOn) return const SizedBox.shrink();
    final uid = ref.watch(authRepositoryProvider).currentUser?.uid ?? '';
    if (uid.isEmpty) return const SizedBox.shrink();
    final s = ref.watch(eventStatusProvider).valueOrNull;
    if (s == null || s.days.isEmpty) return const SizedBox.shrink();

    final today = s.todayGift;
    final String title;
    final String sub;
    if (today != null && today.open && !today.claimed) {
      title = 'Kado hari ini siap dibuka!';
      sub = '${today.label.isNotEmpty ? '${today.label} · ' : ''}${today.zcoin} ZCoin';
    } else if (s.waiting > 0) {
      title = '${s.waiting} kado belum kamu buka';
      sub = 'Buka sebelum event selesai 2 Januari';
    } else if (s.claimed >= s.days.length) {
      title = 'Semua kado sudah dibuka';
      sub = 'Selamat tahun baru dari Zenime!';
    } else {
      title = 'Festival Salju Zenime';
      sub = 'Kado baru besok, jangan lupa mampir';
    }
    final ready = today != null && today.open && !today.claimed || s.waiting > 0;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: GestureDetector(
        onTap: () => openEventGifts(context),
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            gradient: const LinearGradient(colors: [Color(0xFFB3122B), kEventRed, Color(0xFFFF7A59)]),
            boxShadow: const [BoxShadow(color: Color(0x40E4344A), blurRadius: 16, offset: Offset(0, 6))],
          ),
          child: Row(
            children: [
              const GiftIcon(size: 42, box: Colors.white, ribbon: kEventRed),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w800)),
                    Text(sub,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Color(0xE6FFFFFF), fontSize: 11.5)),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                decoration: BoxDecoration(
                  color: ready ? kEventGold : const Color(0x33FFFFFF),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  ready ? 'Buka' : 'Lihat',
                  style: TextStyle(
                    color: ready ? const Color(0xFF2A1500) : Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 12,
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

/// Gambar kado (kotak + pita) vektor.
class GiftIcon extends StatelessWidget {
  const GiftIcon({super.key, this.size = 40, this.box = kEventRed, this.ribbon = kEventGold});

  final double size;
  final Color box;
  final Color ribbon;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(size), painter: _GiftPainter(box, ribbon));
}

class _GiftPainter extends CustomPainter {
  const _GiftPainter(this.box, this.ribbon);

  final Color box;
  final Color ribbon;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 48;
    canvas.scale(s);
    const ink = Color(0xFF2A0A12);
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = ink;
    final body = RRect.fromRectAndRadius(const Rect.fromLTWH(7, 20, 34, 22), const Radius.circular(4));
    final lid = RRect.fromRectAndRadius(const Rect.fromLTWH(5, 14, 38, 9), const Radius.circular(3));
    canvas.drawRRect(body, Paint()..color = box);
    canvas.drawRRect(body, stroke);
    canvas.drawRRect(lid, Paint()..color = box);
    canvas.drawRRect(lid, stroke);
    canvas.drawRect(const Rect.fromLTWH(21, 14, 6, 28), Paint()..color = ribbon);
    final bow = Path()
      ..moveTo(24, 14)
      ..cubicTo(21, 7, 12, 6, 13, 12)
      ..cubicTo(14, 15, 21, 14, 24, 14)
      ..moveTo(24, 14)
      ..cubicTo(27, 7, 36, 6, 35, 12)
      ..cubicTo(34, 15, 27, 14, 24, 14);
    canvas.drawPath(bow, Paint()..color = ribbon);
    canvas.drawPath(bow, stroke..strokeWidth = 1.8);
  }

  @override
  bool shouldRepaint(_GiftPainter old) => old.box != box || old.ribbon != ribbon;
}

// ================================================================== lingkaran hitung mundur

String _two(int n) => n.toString().padLeft(2, '0');

/// Lingkaran pertama di baris story Chat Global: hitung mundur ke 2027.
class EventCountdownCircle extends StatefulWidget {
  const EventCountdownCircle({super.key});

  @override
  State<EventCountdownCircle> createState() => _EventCountdownCircleState();
}

class _EventCountdownCircleState extends State<EventCountdownCircle> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    if (!EventClock.giftOn) return;
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!EventClock.giftOn) return const SizedBox.shrink();
    final now = EventClock.now();
    final left = EventDates.newYear.difference(now);
    final after = left.isNegative;
    final String big;
    if (after) {
      big = '2027';
    } else if (left.inDays >= 1) {
      big = '${left.inDays}h';
    } else if (left.inHours >= 1) {
      big = '${_two(left.inHours)}:${_two(left.inMinutes % 60)}';
    } else {
      big = '${_two(left.inMinutes)}:${_two(left.inSeconds % 60)}';
    }
    // Cincin terisi penuh saat tengah malam (dihitung dari 24 Des).
    final total = EventDates.newYear.difference(EventDates.giftStart).inSeconds;
    final frac = after ? 1.0 : (1 - left.inSeconds / total).clamp(0.0, 1.0);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => openNewYear(context),
      child: SizedBox(
        width: 68,
        child: Column(
          children: [
            SizedBox(
              width: 56,
              height: 56,
              child: CustomPaint(
                painter: _RingPainter(frac),
                child: Center(
                  child: Container(
                    width: 48,
                    height: 48,
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(colors: [Color(0xFF22306A), Color(0xFF0F1530)]),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      big,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: big.length > 4 ? 11.5 : 13,
                        fontWeight: FontWeight.w900,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 5),
            Text(
              after ? 'Tahun Baru' : '2027',
              style: const TextStyle(color: kEventGold, fontSize: 11, fontWeight: FontWeight.w800),
            ),
          ],
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  const _RingPainter(this.frac);

  final double frac;

  @override
  void paint(Canvas canvas, Size size) {
    final r = Rect.fromLTWH(1.5, 1.5, size.width - 3, size.height - 3);
    canvas.drawArc(r, 0, math.pi * 2, false, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..color = const Color(0x33FFFFFF));
    canvas.drawArc(r, -math.pi / 2, math.pi * 2 * frac, false, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round
      ..color = kEventGold);
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.frac != frac;
}

// ================================================================== tengah malam

/// Dipasang di layar utama: tepat 1 Jan 00.00 (atau saat pertama buka app di
/// tanggal 1 Jan) layar Tahun Baru + kembang api muncul sekali.
class EventMidnightWatcher extends StatefulWidget {
  const EventMidnightWatcher({super.key});

  @override
  State<EventMidnightWatcher> createState() => _EventMidnightWatcherState();
}

class _EventMidnightWatcherState extends State<EventMidnightWatcher> {
  static const _prefKey = 'event_ny2027_shown';
  Timer? _timer;
  bool _done = false;

  @override
  void initState() {
    super.initState();
    if (!EventClock.decorOn) return;
    _check();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _check());
  }

  Future<void> _check() async {
    if (_done || !mounted) return;
    final now = EventClock.now();
    final ny = EventDates.newYear;
    if (now.isBefore(ny)) return;
    if (now.isAfter(ny.add(const Duration(days: 1)))) {
      _done = true;
      _timer?.cancel();
      return;
    }
    // Tunggu sampai layar utama tampil (tidak sedang nonton, dsb).
    if (ModalRoute.of(context)?.isCurrent == false) return;
    _done = true;
    _timer?.cancel();
    try {
      final p = await SharedPreferences.getInstance();
      if (p.getBool(_prefKey) == true) return;
      await p.setBool(_prefKey, true);
    } catch (_) {}
    if (mounted) openNewYear(context);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}
