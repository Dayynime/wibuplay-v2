import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/achievements.dart';
import '../../core/firebase_config.dart';
import '../../providers.dart' show supabaseDioProvider;
import '../supabase/supabase_client.dart';
import 'authed_function.dart';

/// Tier achievement di server (tabel `user_achievements`, lihat
/// server/achievement). Baca publik lewat REST; tulis lewat Edge Function
/// `achievement-sync` (UID dari Firebase token, tier tidak pernah turun).
class AchievementRepository {
  AchievementRepository(this._dio);

  final Dio _dio;

  /// Tier milik [uid]: {achId: 1..4}. Kosong kalau belum ada / gagal dibaca.
  Future<Map<String, int>> tiersOf(String uid) async {
    final res = await _dio.get<dynamic>(
      'rest/v1/user_achievements',
      queryParameters: {'firebase_uid': 'eq.$uid', 'select': 'ach_id,tier'},
    );
    final data = res.data;
    final out = <String, int>{};
    if (data is List) {
      for (final r in data) {
        if (r is! Map) continue;
        final id = '${r['ach_id'] ?? ''}';
        final t = r['tier'];
        if (id.isNotEmpty && t is num) out[id] = t.toInt().clamp(0, kAchMaxTier);
      }
    }
    return out;
  }

  Future<void> sync(Map<String, int> tiers) async {
    await callAuthedFunction(_dio, 'achievement-sync', {'tiers': tiers});
  }
}

final achievementRepositoryProvider = Provider<AchievementRepository>(
  (ref) => AchievementRepository(ref.watch(supabaseDioProvider)),
);

/// Tier achievement user lain (profil publik).
final userAchievementsProvider = FutureProvider.autoDispose.family<Map<String, int>, String>(
  (ref, uid) => ref.watch(achievementRepositoryProvider).tiersOf(uid),
);

/// Kirim tier lokal ke server (dan ambil tier dari server dulu, supaya HP baru
/// ikut dapat tier dari HP lama). Dipanggil saat tier baru terbuka, saat app
/// dibuka, dan saat halaman Achievement dibuka. Gagal = diam, dicoba lagi lain kali.
class AchievementSync {
  AchievementSync._();

  static final AchievementRepository _repo = AchievementRepository(createSupabaseDio());
  static Timer? _timer;
  static bool _busy = false;
  static String? _mergedUid;

  static void schedule([Duration delay = const Duration(seconds: 3)]) {
    _timer?.cancel();
    _timer = Timer(delay, () => unawaited(_run()));
  }

  static Future<void> _run() async {
    final tr = AchievementTracker.instance;
    if (tr == null || _busy || !FirebaseConfig.ready) return;
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null || uid.isEmpty) return;
    _busy = true;
    try {
      if (_mergedUid != uid) {
        tr.mergeRemote(await _repo.tiersOf(uid));
        _mergedUid = uid;
      }
      final tiers = tr.tiersForSync();
      if (tiers.isEmpty) return;
      final sig = '$uid|${jsonEncode(tiers)}';
      if (tr.lastSyncSig == sig) return;
      await _repo.sync(tiers);
      await tr.setLastSyncSig(sig);
    } catch (_) {
      // Server belum siap / offline: coba lagi di kesempatan berikutnya.
    } finally {
      _busy = false;
    }
  }
}
