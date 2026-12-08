import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../providers.dart';
import '../local/entities.dart';
import '../models/wrapped_models.dart';
import 'authed_function.dart';

/// Zenime Wrapped: data rekap lewat Edge Function `wibuplay-wrapped`
/// (uid dari token Firebase, jadi hanya rekap milik sendiri).
class WrappedRepository {
  WrappedRepository(this._dio);

  final Dio _dio;

  Future<WrappedData> get(String uid) async {
    try {
      final d = await callAuthedFunction(_dio, 'wibuplay-wrapped', {'action': 'get'});
      return WrappedData.fromJson(d is Map ? Map<String, dynamic>.from(d) : <String, dynamic>{}, uid: uid);
    } on DioException catch (e) {
      final t = e.type;
      if (t == DioExceptionType.connectionError ||
          t == DioExceptionType.connectionTimeout ||
          t == DioExceptionType.receiveTimeout) {
        throw Exception('Koneksi bermasalah, coba lagi.');
      }
      throw Exception('Gagal memuat Wrapped');
    }
  }
}

final wrappedRepositoryProvider = Provider<WrappedRepository>(
  (ref) => WrappedRepository(ref.watch(supabaseDioProvider)),
);

/// Wrapped + genre favorit. Genre dihitung dari detail (API Animein)
/// anime teratas, dibobot jumlah episodenya. Gagal ambil genre = tanpa genre.
final wrappedProvider = FutureProvider.autoDispose<WrappedBundle>((ref) async {
  final uid = ref.watch(authUserProvider).valueOrNull?.uid ?? '';
  if (uid.isEmpty) throw Exception('Masuk dulu untuk melihat Wrapped');
  final server = await ref.watch(wrappedRepositoryProvider).get(uid);
  final repo = ref.read(repositoryProvider);
  // Server cuma simpan episode terakhir per anime (dan bisa kosong kalau
  // sinkron riwayat mati). Riwayat di HP menyimpan tiap episode: kalau lebih
  // lengkap, pakai itu.
  final data = _withLocalHistory(server, repo.watchHistory);

  final weights = <String, double>{};
  final display = <String, String>{};
  await Future.wait([
    for (final a in data.topAnime)
      repo.getMovieDetail(a.id).then((d) {
        final raw = d.genre ?? '';
        for (final g in raw.split(RegExp(r'[,/|]'))) {
          final name = g.trim();
          if (name.isEmpty) continue;
          final k = name.toLowerCase();
          display.putIfAbsent(k, () => name);
          weights[k] = (weights[k] ?? 0) + a.episodes;
        }
      }).catchError((_) {}),
  ]);

  final total = weights.values.fold<double>(0, (s, v) => s + v);
  final sorted = weights.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
  final genres = total <= 0
      ? <WrappedGenre>[]
      : [
          for (final e in sorted.take(5))
            WrappedGenre(display[e.key]!, (e.value * 100 / total).round().clamp(1, 100).toInt()),
        ];
  return WrappedBundle(data, genres);
});

WrappedData _withLocalHistory(WrappedData server, List<WatchHistoryEntity> history) {
  final from = DateTime(2026).millisecondsSinceEpoch;
  final to = DateTime(2027).millisecondsSinceEpoch;
  final rows = [
    for (final h in history)
      if (h.lastWatchedTime >= from && h.lastWatchedTime < to && h.movieId.isNotEmpty) h,
  ];
  if (rows.length <= server.episodes) return server;

  var ms = 0;
  final perAnime = <String, List<WatchHistoryEntity>>{};
  for (final h in rows) {
    final dur = h.durationMs > 0 ? h.durationMs : 1440000;
    // Episode yang hampir selesai dihitung penuh, sisanya sampai posisi terakhir.
    final pos = h.playbackPositionMs.clamp(0, dur).toInt();
    ms += pos >= dur * .9 ? dur : pos;
    perAnime.putIfAbsent(h.movieId, () => []).add(h);
  }
  final top = perAnime.entries.toList()
    ..sort((a, b) {
      final c = b.value.length.compareTo(a.value.length);
      if (c != 0) return c;
      final la = a.value.map((e) => e.lastWatchedTime).reduce((x, y) => x > y ? x : y);
      final lb = b.value.map((e) => e.lastWatchedTime).reduce((x, y) => x > y ? x : y);
      return lb.compareTo(la);
    });
  return server.withWatch(
    hours: ms / 3600000,
    episodes: rows.length,
    titles: perAnime.length,
    // Persentil dari server tidak berlaku untuk data HP.
    topPercent: server.hasWatch ? server.topPercent : 100,
    topAnime: [
      for (final e in top.take(5))
        WrappedAnime(
          id: e.key,
          title: e.value.first.movieTitle.isEmpty ? 'Anime' : e.value.first.movieTitle,
          poster: e.value.first.moviePoster.isEmpty ? null : e.value.first.moviePoster,
          episodes: e.value.length,
          durationMs: e.value.first.durationMs,
        ),
    ],
  );
}
