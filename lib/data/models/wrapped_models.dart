/// Zenime Wrapped 2026: data rekap setahun (dari Edge Function `wibuplay-wrapped`).
///
/// Catatan data: server hanya menyimpan episode TERAKHIR per anime, jadi
/// jumlah episode & jam nonton adalah perkiraan (episode terakhir x durasi).
library;

import '../../core/constants.dart' show buildFullUrl;
import 'affinity_models.dart';

int _int(Object? v, [int d = 0]) => v is num ? v.toInt() : int.tryParse('${v ?? ''}') ?? d;
double _dbl(Object? v) => v is num ? v.toDouble() : double.tryParse('${v ?? ''}') ?? 0;
String? _str(Object? v) {
  final s = v?.toString().trim();
  return s == null || s.isEmpty ? null : s;
}

DateTime? _date(Object? v) => DateTime.tryParse('${v ?? ''}')?.toLocal();

/// Orang lain di rekap (partner nobar / afinitas).
class WrappedPerson {
  const WrappedPerson({required this.uid, this.username, this.avatarUrl});

  final String uid;
  final String? username;
  final String? avatarUrl;

  String get name => username ?? 'Teman';

  static WrappedPerson? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final uid = _str(raw['uid']);
    if (uid == null) return null;
    return WrappedPerson(uid: uid, username: _str(raw['username']), avatarUrl: _str(raw['avatar_url']));
  }
}

class WrappedAnime {
  const WrappedAnime({required this.id, required this.title, this.poster, this.episodes = 1, this.durationMs = 0});

  final String id;
  final String title;
  final String? poster;
  final int episodes;
  final int durationMs;

  /// Perkiraan jam nonton anime ini.
  double get hours => episodes * (durationMs > 0 ? durationMs : 1440000) / 3600000;

  String? get posterUrl => poster == null ? null : buildFullUrl(poster);

  static WrappedAnime? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = _str(raw['anime_id']);
    if (id == null) return null;
    return WrappedAnime(
      id: id,
      title: _str(raw['anime_title']) ?? 'Anime',
      poster: _str(raw['poster_url']),
      episodes: _int(raw['eps'], 1),
      durationMs: _int(raw['dur_ms']),
    );
  }
}

class WrappedMonth {
  const WrappedMonth(this.month, this.xp);

  /// 1..12 (0 = format periode tidak dikenali).
  final int month;
  final int xp;

  static WrappedMonth? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final p = '${raw['period'] ?? ''}';
    // Format periode: "2026-11" / "202611" / "2026-11-01".
    final m = RegExp(r'^2026\D?(\d{1,2})').firstMatch(p);
    final month = m == null ? 0 : int.parse(m.group(1)!);
    if (month < 1 || month > 12) return null;
    return WrappedMonth(month, _int(raw['xp']));
  }
}

class WrappedData {
  const WrappedData({
    required this.uid,
    this.username,
    this.avatarUrl,
    this.joinedAt,
    this.hours = 0,
    this.episodes = 0,
    this.titles = 0,
    this.topPercent = 100,
    this.topAnime = const [],
    this.months = const [],
    this.level = 1,
    this.nobarSessions = 0,
    this.nobarMessages = 0,
    this.nobarTopMovie,
    this.partner,
    this.partnerRooms = 0,
    this.affinityCount = 0,
    this.affinityType,
    this.affinityLevel = 0,
    this.affinitySince,
    this.affinityWith,
  });

  final String uid;
  final String? username;
  final String? avatarUrl;
  final DateTime? joinedAt;

  final double hours;
  final int episodes;
  final int titles;
  final int topPercent;
  final List<WrappedAnime> topAnime;
  final List<WrappedMonth> months;
  final int level;

  final int nobarSessions;
  final int nobarMessages;
  final String? nobarTopMovie;
  final WrappedPerson? partner;
  final int partnerRooms;

  final int affinityCount;
  final AffinityType? affinityType;
  final int affinityLevel;
  final DateTime? affinitySince;
  final WrappedPerson? affinityWith;

  String get name => username ?? 'Kamu';

  /// Hari sejak bergabung (sampai hari ini).
  int get joinedDays => joinedAt == null ? 0 : DateTime.now().difference(joinedAt!).inDays.clamp(0, 99999).toInt();

  /// "3 bulan" / "12 hari", sama gayanya dengan stat bulan di profil.
  String get memberFor {
    final d = joinedDays;
    if (d >= 30) return '${d ~/ 30} bulan';
    return '$d hari';
  }

  int get affinityDays => affinitySince == null ? 0 : DateTime.now().difference(affinitySince!).inDays;

  WrappedMonth? get bestMonth {
    WrappedMonth? b;
    for (final m in months) {
      if (b == null || m.xp > b.xp) b = m;
    }
    return (b == null || b.xp <= 0) ? null : b;
  }

  bool get hasWatch => titles > 0;

  /// Ganti statistik nonton dengan versi lain (mis. dari riwayat di HP).
  WrappedData withWatch({
    required double hours,
    required int episodes,
    required int titles,
    required List<WrappedAnime> topAnime,
    int? topPercent,
  }) =>
      WrappedData(
        uid: uid,
        username: username,
        avatarUrl: avatarUrl,
        joinedAt: joinedAt,
        hours: hours,
        episodes: episodes,
        titles: titles,
        topPercent: topPercent ?? this.topPercent,
        topAnime: topAnime,
        months: months,
        level: level,
        nobarSessions: nobarSessions,
        nobarMessages: nobarMessages,
        nobarTopMovie: nobarTopMovie,
        partner: partner,
        partnerRooms: partnerRooms,
        affinityCount: affinityCount,
        affinityType: affinityType,
        affinityLevel: affinityLevel,
        affinitySince: affinitySince,
        affinityWith: affinityWith,
      );

  factory WrappedData.fromJson(Map<String, dynamic> j, {required String uid}) {
    final me = j['me'] is Map ? j['me'] as Map : const {};
    final w = j['watch'] is Map ? j['watch'] as Map : const {};
    final xp = j['xp'] is Map ? j['xp'] as Map : const {};
    final nb = j['nobar'] is Map ? j['nobar'] as Map : const {};
    final af = j['affinity'] is Map ? j['affinity'] as Map : const {};
    final best = af['best'] is Map ? af['best'] as Map : null;
    final pt = nb['partner'] is Map ? nb['partner'] as Map : null;
    return WrappedData(
      uid: uid,
      username: _str(me['username']),
      avatarUrl: _str(me['avatar_url']),
      joinedAt: _date(me['joined_at']),
      hours: _dbl(w['hours']),
      episodes: _int(w['episodes']),
      titles: _int(w['titles']),
      topPercent: _int(w['top_percent'], 100).clamp(1, 100).toInt(),
      topAnime: j['top_anime'] is List
          ? (j['top_anime'] as List).map(WrappedAnime.fromJson).whereType<WrappedAnime>().toList()
          : const [],
      months: j['months'] is List
          ? (j['months'] as List).map(WrappedMonth.fromJson).whereType<WrappedMonth>().toList()
          : const [],
      level: _int(xp['level'], 1),
      nobarSessions: _int(nb['sessions']),
      nobarMessages: _int(nb['messages']),
      nobarTopMovie: _str(nb['top_movie']),
      partner: WrappedPerson.fromJson(pt),
      partnerRooms: _int(pt?['rooms']),
      affinityCount: _int(af['count']),
      affinityType: best == null ? null : AffinityType.fromKey(best['type']?.toString()),
      affinityLevel: _int(best?['level']),
      affinitySince: _date(best?['since']),
      affinityWith: WrappedPerson.fromJson(best),
    );
  }
}

/// Genre favorit (dihitung di app dari detail anime teratas).
class WrappedGenre {
  const WrappedGenre(this.name, this.percent);

  final String name;
  final int percent;
}

/// Data rekap + genre (genre butuh panggilan API terpisah).
class WrappedBundle {
  const WrappedBundle(this.data, this.genres);

  final WrappedData data;
  final List<WrappedGenre> genres;

  /// Julukan lucu dari 2 genre teratas.
  String get viewerType {
    final g = genres.map((e) => e.name.toLowerCase()).toList();
    bool has(String k) => g.take(3).any((e) => e.contains(k));
    if (g.isEmpty) return 'Penjelajah anime';
    if (has('action') && has('romance')) return 'Pejuang shonen yang diam-diam bucin';
    if (has('isekai')) return 'Calon penghuni dunia lain';
    if (has('romance')) return 'Bucin garis keras';
    if (has('action')) return 'Pejuang shonen sejati';
    if (has('comedy')) return 'Tukang ngakak tengah malam';
    if (has('horror') || has('thriller')) return 'Pemberani jam 2 pagi';
    if (has('slice')) return 'Penikmat hidup santai';
    if (has('fantasy') || has('magic')) return 'Penyihir pemula';
    if (has('sport')) return 'Atlet dari kasur';
    if (has('mystery')) return 'Detektif dadakan';
    return 'Penjelajah ${genres.first.name}';
  }
}
