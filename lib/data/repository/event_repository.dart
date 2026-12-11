import 'package:dio/dio.dart';

import 'authed_function.dart';

/// Jadwal Festival Salju Zenime (Natal & Tahun Baru 2027), dalam UTC.
class EventDates {
  EventDates._();

  /// Hiasan salju mulai 20 Des 00.00 WIB sampai 3 Jan 00.00 WIB.
  static final DateTime decorStart = DateTime.utc(2026, 12, 19, 17);
  static final DateTime decorEnd = DateTime.utc(2027, 1, 2, 17);

  /// Kado harian dibuka mulai 24 Des 00.00 WIB.
  static final DateTime giftStart = DateTime.utc(2026, 12, 23, 17);

  /// Tepat 1 Jan 2027 00.00 WIB.
  static final DateTime newYear = DateTime.utc(2026, 12, 31, 17);
}

/// Jam yang disamakan dengan server (HP dengan jam salah tetap pas).
class EventClock {
  EventClock._();

  static Duration _offset = Duration.zero;

  static void sync(DateTime server) {
    final d = server.toUtc().difference(DateTime.now().toUtc());
    // Abaikan selisih kecil (latensi jaringan).
    if (d.abs() > const Duration(seconds: 3)) _offset = d;
  }

  static DateTime now() => DateTime.now().toUtc().add(_offset);

  static bool get decorOn {
    final n = now();
    return !n.isBefore(EventDates.decorStart) && n.isBefore(EventDates.decorEnd);
  }

  static bool get giftOn {
    final n = now();
    return !n.isBefore(EventDates.giftStart) && n.isBefore(EventDates.decorEnd);
  }

  static bool get afterNewYear => !now().isBefore(EventDates.newYear);
}

class EventGiftDay {
  const EventGiftDay({required this.day, required this.zcoin, required this.label, required this.claimed, required this.open});

  final String day; // yyyy-MM-dd (WIB)
  final int zcoin;
  final String label;
  final bool claimed;
  final bool open;

  int get dayOfMonth => int.tryParse(day.split('-').last) ?? 0;
  bool get isNewYear => day.endsWith('-01-01');
}

class EventStatus {
  const EventStatus({
    required this.today,
    required this.days,
    required this.bonusZcoin,
    required this.bonusClaimed,
    required this.myWish,
    required this.wishCount,
  });

  final String today;
  final List<EventGiftDay> days;
  final int bonusZcoin;
  final bool bonusClaimed;
  final String? myWish;
  final int wishCount;

  int get claimed => days.where((d) => d.claimed).length;
  int get waiting => days.where((d) => d.open && !d.claimed).length;
  EventGiftDay? get todayGift => days.where((d) => d.day == today).firstOrNull;

  static EventStatus fromJson(Map<String, dynamic> j) {
    final s = DateTime.tryParse(j['server_now']?.toString() ?? '');
    if (s != null) EventClock.sync(s);
    final d = j['days'];
    return EventStatus(
      today: j['today']?.toString() ?? '',
      days: d is List
          ? d.whereType<Map>().map((m) => EventGiftDay(
                day: m['day']?.toString() ?? '',
                zcoin: (m['zcoin'] as num?)?.toInt() ?? 0,
                label: (m['label'] as String?) ?? '',
                claimed: m['claimed'] == true,
                open: m['open'] == true,
              )).toList()
          : const [],
      bonusZcoin: (j['bonus_zcoin'] as num?)?.toInt() ?? 0,
      bonusClaimed: j['bonus_claimed'] == true,
      myWish: j['my_wish'] as String?,
      wishCount: (j['wish_count'] as num?)?.toInt() ?? 0,
    );
  }
}

class EventWish {
  const EventWish({required this.uid, required this.username, required this.avatarUrl, required this.body});

  final String uid;
  final String username;
  final String? avatarUrl;
  final String body;
}

class EventClaimResult {
  const EventClaimResult({required this.zcoin, required this.bonus, required this.got, required this.total});

  final int zcoin;
  final int bonus;
  final int got;
  final int total;
}

class EventException implements Exception {
  const EventException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Event lewat Edge Function `event`. UID diambil server dari token.
class EventRepository {
  EventRepository(this._dio);

  final Dio _dio;

  Future<Map<String, dynamic>> _call(Map<String, dynamic> body, String fallback) async {
    try {
      final d = await callAuthedFunction(_dio, 'event', body);
      return d is Map ? Map<String, dynamic>.from(d) : <String, dynamic>{};
    } on DioException catch (_) {
      throw const EventException('Koneksi bermasalah, coba lagi');
    } catch (e) {
      final m = e.toString().replaceFirst('Exception: ', '').trim();
      throw EventException(m.isEmpty || m.length > 200 ? fallback : m);
    }
  }

  Future<EventStatus> status() async => EventStatus.fromJson(await _call({'action': 'status'}, 'Gagal memuat event'));

  Future<EventClaimResult> claim(String day) async {
    final d = await _call({'action': 'claim', 'day': day}, 'Gagal membuka kado');
    return EventClaimResult(
      zcoin: (d['zcoin'] as num?)?.toInt() ?? 0,
      bonus: (d['bonus'] as num?)?.toInt() ?? 0,
      got: (d['got'] as num?)?.toInt() ?? 0,
      total: (d['total'] as num?)?.toInt() ?? 0,
    );
  }

  Future<List<EventWish>> wishes() async {
    final d = await _call({'action': 'wishes'}, 'Gagal memuat harapan');
    final l = d['wishes'];
    if (l is! List) return const [];
    return l
        .whereType<Map>()
        .where((m) => m['uid'] is String && m['body'] is String)
        .map((m) => EventWish(
              uid: m['uid'] as String,
              username: (m['username'] as String?) ?? 'Pengguna',
              avatarUrl: m['avatar_url'] as String?,
              body: m['body'] as String,
            ))
        .toList();
  }

  Future<void> setWish(String body) => _call({'action': 'wish', 'body': body}, 'Gagal menyimpan harapan');

  Future<void> hideWish(String uid) => _call({'action': 'wish_hide', 'uid': uid}, 'Gagal menghapus harapan');
}
