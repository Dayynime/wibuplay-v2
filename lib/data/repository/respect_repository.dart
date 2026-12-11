import 'package:dio/dio.dart';

import 'authed_function.dart';

/// Kategori respek. Urutan = nomor kategori di server (0-5).
class RespectCategory {
  const RespectCategory(this.id, this.name, this.desc, this.asset, this.color);

  final int id;
  final String name;
  final String desc;
  final String asset;
  final int color;

  static const List<RespectCategory> all = [
    RespectCategory(0, 'Ramah', 'Sopan & bikin nyaman', 'assets/respect/ramah.png', 0xFFFF9EBD),
    RespectCategory(1, 'Lucu', 'Bikin chat ngakak', 'assets/respect/lucu.png', 0xFFFFD96B),
    RespectCategory(2, 'Jago Rekomendasi', 'Rekomendasinya mantap', 'assets/respect/rekom.png', 0xFF8CC3FF),
    RespectCategory(3, 'Penolong', 'Suka bantu user lain', 'assets/respect/tolong.png', 0xFF9BE8BF),
    RespectCategory(4, 'Sepuh', 'Wibu berpengalaman', 'assets/respect/sepuh.png', 0xFFC8ADFF),
    RespectCategory(5, 'Asik Nobar', 'Seru diajak nonton bareng', 'assets/respect/nobar.png', 0xFFFF8F7A),
  ];

  static RespectCategory of(int id) => all[id.clamp(0, all.length - 1)];
}

/// Tier lencana per kategori: -1 belum ada, 0 Perunggu, 1 Perak, 2 Emas, 3 Berlian.
int respectTier(int n) => n >= 1000 ? 3 : n >= 200 ? 2 : n >= 50 ? 1 : n >= 10 ? 0 : -1;

const List<String> kRespectTierNames = ['Perunggu', 'Perak', 'Emas', 'Berlian'];
const List<int> kRespectTierAt = [10, 50, 200, 1000];

class RespectRecent {
  const RespectRecent({required this.uid, required this.username, required this.avatarUrl, required this.category, required this.at});

  final String uid;
  final String username;
  final String? avatarUrl;
  final int category;
  final DateTime at;
}

class RespectSummary {
  const RespectSummary({
    required this.counts,
    required this.total,
    required this.givers,
    required this.recent,
    required this.givenToday,
    required this.leftToday,
  });

  final List<int> counts;
  final int total;
  final int givers;
  final List<RespectRecent> recent;

  /// Kategori yang sudah kuberikan ke orang ini hari ini (null = belum).
  final int? givenToday;
  final int leftToday;

  static RespectSummary fromJson(Map<String, dynamic> j) {
    final c = j['counts'];
    final counts = List<int>.generate(6, (i) => c is List && i < c.length ? (c[i] as num?)?.toInt() ?? 0 : 0);
    final r = j['recent'];
    return RespectSummary(
      counts: counts,
      total: (j['total'] as num?)?.toInt() ?? counts.fold(0, (a, b) => a + b),
      givers: (j['givers'] as num?)?.toInt() ?? 0,
      recent: r is List
          ? r.whereType<Map>().where((m) => m['uid'] is String).map((m) => RespectRecent(
                uid: m['uid'] as String,
                username: (m['username'] as String?) ?? 'Pengguna',
                avatarUrl: m['avatar_url'] as String?,
                category: ((m['category'] as num?)?.toInt() ?? 0).clamp(0, 5),
                at: DateTime.tryParse(m['at']?.toString() ?? '')?.toLocal() ?? DateTime.now(),
              )).toList()
          : const [],
      givenToday: (j['given_today'] as num?)?.toInt(),
      leftToday: ((j['left_today'] as num?)?.toInt() ?? 0).clamp(0, 3),
    );
  }
}

class RespectResult {
  const RespectResult({required this.category, required this.count, required this.tier, required this.leftToday});
  final int category;
  final int count;
  final int tier;
  final int leftToday;
}

class RespectException implements Exception {
  const RespectException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Respek lewat Edge Function `respect`. UID pemberi diambil server dari token.
class RespectRepository {
  RespectRepository(this._dio);

  final Dio _dio;

  Future<Map<String, dynamic>> _call(Map<String, dynamic> body, String fallback) async {
    try {
      final d = await callAuthedFunction(_dio, 'respect', body);
      return d is Map ? Map<String, dynamic>.from(d) : <String, dynamic>{};
    } on DioException catch (_) {
      throw const RespectException('Koneksi bermasalah, coba lagi');
    } catch (e) {
      final m = e.toString().replaceFirst('Exception: ', '').trim();
      throw RespectException(m.isEmpty || m.length > 200 ? fallback : m);
    }
  }

  Future<RespectSummary> summary(String uid) async =>
      RespectSummary.fromJson(await _call({'action': 'summary', 'uid': uid}, 'Gagal memuat respek'));

  Future<RespectResult> give(String uid, int category) async {
    final d = await _call({'action': 'give', 'uid': uid, 'category': category}, 'Gagal memberi respek');
    return RespectResult(
      category: (d['category'] as num?)?.toInt() ?? category,
      count: (d['count'] as num?)?.toInt() ?? 0,
      tier: (d['tier'] as num?)?.toInt() ?? -1,
      leftToday: (d['left_today'] as num?)?.toInt() ?? 0,
    );
  }
}
