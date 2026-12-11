import 'package:dio/dio.dart';

import 'authed_function.dart';

/// Tingkat api: -1 belum ada, 0 oranye (1+), 1 pink (10+), 2 ungu (30+), 3 biru (100+).
int streakTier(int n) => n >= 100 ? 3 : n >= 30 ? 2 : n >= 10 ? 1 : n >= 1 ? 0 : -1;

const List<int> kStreakTierAt = [1, 10, 30, 100];
const List<String> kStreakTierNames = ['oranye', 'pink', 'ungu', 'biru'];

/// Api streak DM antara user ini dan [otherUid].
class DmStreak {
  const DmStreak({
    required this.otherUid,
    required this.count,
    required this.best,
    required this.meToday,
    required this.otherToday,
    required this.restoreCount,
    required this.restorePrice,
    this.restoreUntil,
  });

  final String otherUid;

  /// 0 = api padam.
  final int count;
  final int best;
  final bool meToday;
  final bool otherToday;

  /// Jumlah hari yang bisa dipulihkan (0 = tidak ada).
  final int restoreCount;
  final int restorePrice;
  final DateTime? restoreUntil;

  bool get alive => count > 0;
  bool get doneToday => meToday && otherToday;
  bool get canRestore => restoreCount > 0;
  int get tier => streakTier(count);

  static DmStreak? fromJson(dynamic j) {
    if (j is! Map) return null;
    final other = j['other_uid'];
    if (other is! String || other.isEmpty) return null;
    int n(dynamic v) => v is num ? v.toInt() : int.tryParse('$v') ?? 0;
    final until = j['restore_until'];
    return DmStreak(
      otherUid: other,
      count: n(j['count']),
      best: n(j['best']),
      meToday: j['me_today'] == true,
      otherToday: j['other_today'] == true,
      restoreCount: n(j['restore_count']),
      restorePrice: n(j['restore_price']),
      restoreUntil: until is String ? DateTime.tryParse(until) : null,
    );
  }
}

class DmStreakException implements Exception {
  const DmStreakException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Lewat Edge Function `dm-streak`. Hitungan streak dikerjakan server.
class DmStreakRepository {
  DmStreakRepository(this._dio);

  final Dio _dio;

  Future<Map<String, dynamic>> _call(Map<String, dynamic> body, String fallback) async {
    try {
      final d = await callAuthedFunction(_dio, 'dm-streak', body);
      return d is Map ? Map<String, dynamic>.from(d) : <String, dynamic>{};
    } on DioException catch (_) {
      throw const DmStreakException('Koneksi bermasalah, coba lagi');
    } catch (e) {
      final m = e.toString().replaceFirst('Exception: ', '').trim();
      throw DmStreakException(m.isEmpty || m.length > 200 ? fallback : m);
    }
  }

  Future<Map<String, DmStreak>> list() async {
    final d = await _call({'action': 'list'}, 'Gagal memuat api streak');
    final l = d['streaks'];
    final out = <String, DmStreak>{};
    if (l is List) {
      for (final s in l.map(DmStreak.fromJson).whereType<DmStreak>()) {
        out[s.otherUid] = s;
      }
    }
    return out;
  }

  /// Mengembalikan jumlah hari setelah dipulihkan.
  Future<int> restore(String otherUid) async {
    final d = await _call({'action': 'restore', 'other_uid': otherUid}, 'Gagal memulihkan api streak');
    final c = d['count'];
    return c is num ? c.toInt() : 0;
  }
}
