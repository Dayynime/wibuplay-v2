import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/local/entities.dart' show WatchHistoryEntity;

/// Achievement (tanpa hadiah): dihitung LOKAL di HP ini dari aktivitas user.
///
/// Sumber data:
///  - Menonton & Kebiasaan : AnimeRepository.saveWatchProgress (dipanggil tiap
///    ~5 detik oleh player anime, donghua, film/series) -> [AchievementTracker.onProgress].
///  - Tamat anime / series : player melapor episode TERAKHIR lewat
///    [AchievementTracker.reportFinalEpisode]; tamat = episode itu selesai ditonton.
///  - Sosial               : nobar (create/join), komentar terkirim, danmaku
///    terkirim, cek keanggotaan clan.
/// Riwayat tontonan lama diimpor sekali (diam-diam) saat pertama dipasang.

enum AchCategory { menonton, kebiasaan, sosial }

extension AchCategoryLabel on AchCategory {
  String get label => switch (this) {
        AchCategory.menonton => 'Menonton',
        AchCategory.kebiasaan => 'Kebiasaan',
        AchCategory.sosial => 'Sosial',
      };
}

/// Bentuk inti emblem (lihat AchievementEmblem).
enum AchShape { shield, star, hex, pent, circle, diamond }

class AchievementDef {
  AchievementDef({
    required this.id,
    required this.title,
    required this.category,
    required this.shape,
    required this.icon,
    required this.tiers,
    required this.describe,
  });

  final String id;
  final String title;
  final AchCategory category;
  final AchShape shape;
  final IconData icon;

  /// Syarat Tier I..IV (Perunggu, Perak, Emas, Legenda), naik.
  final List<int> tiers;

  /// Kalimat syarat untuk angka [n], mis. "Tonton 100 episode".
  final String Function(int n) describe;
}

const List<String> kAchTierNames = ['Terkunci', 'Perunggu', 'Perak', 'Emas', 'Legenda'];
const int kAchMaxTier = 4;

String _fmt(int n) {
  final s = '$n';
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write('.');
    b.write(s[i]);
  }
  return b.toString();
}

final List<AchievementDef> kAchievements = [
  // ---- Menonton
  AchievementDef(
    id: 'penonton',
    title: 'Penonton Sejati',
    category: AchCategory.menonton,
    shape: AchShape.shield,
    icon: Icons.play_arrow_rounded,
    tiers: const [10, 100, 500, 1000],
    describe: (n) => 'Tonton ${_fmt(n)} episode',
  ),
  AchievementDef(
    id: 'tamat',
    title: 'Tamat',
    category: AchCategory.menonton,
    shape: AchShape.star,
    icon: Icons.check_rounded,
    tiers: const [1, 10, 50, 150],
    describe: (n) => 'Tamatkan ${_fmt(n)} anime',
  ),
  AchievementDef(
    id: 'film',
    title: 'Pecinta Film',
    category: AchCategory.menonton,
    shape: AchShape.diamond,
    icon: Icons.movie_rounded,
    tiers: const [5, 25, 100, 300],
    describe: (n) => 'Tonton ${_fmt(n)} film sampai selesai',
  ),
  AchievementDef(
    id: 'series',
    title: 'Pemburu Series',
    category: AchCategory.menonton,
    shape: AchShape.hex,
    icon: Icons.live_tv_rounded,
    tiers: const [1, 5, 20, 50],
    describe: (n) => 'Tamatkan ${_fmt(n)} series',
  ),
  AchievementDef(
    id: 'donghua',
    title: 'Donghua Lover',
    category: AchCategory.menonton,
    shape: AchShape.circle,
    icon: Icons.auto_awesome_rounded,
    tiers: const [10, 100, 300, 800],
    describe: (n) => 'Tonton ${_fmt(n)} episode donghua',
  ),
  AchievementDef(
    id: 'jam',
    title: 'Jam Terbang',
    category: AchCategory.menonton,
    shape: AchShape.pent,
    icon: Icons.schedule_rounded,
    tiers: const [10, 100, 500, 1500],
    describe: (n) => 'Total ${_fmt(n)} jam menonton',
  ),
  // ---- Kebiasaan
  AchievementDef(
    id: 'begadang',
    title: 'Begadang',
    category: AchCategory.kebiasaan,
    shape: AchShape.hex,
    icon: Icons.nightlight_round,
    tiers: const [1, 10, 30, 100],
    describe: (n) => 'Nonton jam 00–04 di ${_fmt(n)} hari',
  ),
  AchievementDef(
    id: 'maraton',
    title: 'Maraton',
    category: AchCategory.kebiasaan,
    shape: AchShape.pent,
    icon: Icons.bolt_rounded,
    tiers: const [5, 10, 20, 40],
    describe: (n) => 'Tonton ${_fmt(n)} episode dalam sehari',
  ),
  AchievementDef(
    id: 'pagi',
    title: 'Pagi Cerah',
    category: AchCategory.kebiasaan,
    shape: AchShape.circle,
    icon: Icons.wb_sunny_rounded,
    tiers: const [1, 10, 30, 100],
    describe: (n) => 'Nonton jam 05–07 di ${_fmt(n)} hari',
  ),
  AchievementDef(
    id: 'setia',
    title: 'Setia',
    category: AchCategory.kebiasaan,
    shape: AchShape.star,
    icon: Icons.local_fire_department_rounded,
    tiers: const [3, 7, 30, 100],
    describe: (n) => 'Nonton ${_fmt(n)} hari berturut-turut',
  ),
  // ---- Sosial
  AchievementDef(
    id: 'nobar',
    title: 'Nobar Master',
    category: AchCategory.sosial,
    shape: AchShape.circle,
    icon: Icons.groups_rounded,
    tiers: const [1, 10, 50, 150],
    describe: (n) => 'Ikut ${_fmt(n)} sesi Nobar',
  ),
  AchievementDef(
    id: 'komen',
    title: 'Tukang Komen',
    category: AchCategory.sosial,
    shape: AchShape.diamond,
    icon: Icons.chat_bubble_rounded,
    tiers: const [5, 50, 200, 1000],
    describe: (n) => 'Kirim ${_fmt(n)} komentar',
  ),
  AchievementDef(
    id: 'danmaku',
    title: 'Danmaku',
    category: AchCategory.sosial,
    shape: AchShape.shield,
    icon: Icons.subtitles_rounded,
    tiers: const [10, 100, 500, 2000],
    describe: (n) => 'Kirim ${_fmt(n)} danmaku',
  ),
  AchievementDef(
    id: 'clan',
    title: 'Anggota Clan',
    category: AchCategory.sosial,
    shape: AchShape.hex,
    icon: Icons.flag_rounded,
    tiers: const [1, 30, 100, 365],
    describe: (n) => 'Aktif di clan selama ${_fmt(n)} hari',
  ),
];

/// Penghitung achievement (singleton, ChangeNotifier untuk UI).
class AchievementTracker extends ChangeNotifier {
  AchievementTracker._(this._prefs);

  static AchievementTracker? _instance;

  /// null kalau belum di-init (mis. di test). Semua hook memakai `?.`.
  static AchievementTracker? get instance => _instance;

  static const String _key = 'achievements_v1';

  final SharedPreferences _prefs;

  /// Penghitung angka: episodes, animeFinished, films, seriesFinished,
  /// donghuaEps, watchMs, bestDayEps, bestStreak, nobar, comments, danmaku.
  final Map<String, int> _stats = {};
  final Map<String, int> _tier = {}; // id -> tier terbuka
  final Map<String, int> _tierAt = {}; // id -> waktu tier terakhir terbuka (ms)
  final Set<String> _completed = {}; // episodeId yang sudah selesai ditonton
  final Set<String> _finished = {}; // movieId yang sudah tamat
  final Set<String> _nightDays = {};
  final Set<String> _morningDays = {};
  final Set<String> _clanDays = {};
  final List<String> _nobarRooms = []; // dedupe room terakhir (dibatasi)
  String? _lastActiveDay;
  int _streak = 0;
  String? _countDay;
  int _dayEps = 0;

  final Map<String, int> _lastPos = {}; // memori saja: posisi terakhir per episode
  final Map<String, String> _finalEp = {}; // memori: movieId -> episode terakhir

  Timer? _saveTimer;

  /// Dipanggil saat tier baru terbuka (diisi UI untuk menampilkan toast).
  void Function(AchievementDef def, int tier)? onUnlock;

  /// Tidak pernah melempar error: kalau gagal, achievement saja yang nonaktif.
  static Future<void> init(List<WatchHistoryEntity> history) async {
    try {
      await _init(history);
    } catch (e) {
      debugPrint('achievement init: $e');
    }
  }

  static Future<void> _init(List<WatchHistoryEntity> history) async {
    if (_instance != null) return;
    final prefs = await SharedPreferences.getInstance();
    final t = AchievementTracker._(prefs);
    final raw = prefs.getString(_key);
    if (raw != null && raw.isNotEmpty && t._load(raw)) {
      t._evaluate(silent: true);
    } else {
      t._backfill(history);
      t._evaluate(silent: true);
      t._saveNow();
    }
    _instance = t;
  }

  // ------------------------------------------------------------ baca

  int valueOf(AchievementDef d) => switch (d.id) {
        'penonton' => _s('episodes'),
        'tamat' => _s('animeFinished'),
        'film' => _s('films'),
        'series' => _s('seriesFinished'),
        'donghua' => _s('donghuaEps'),
        'jam' => _s('watchMs') ~/ 3600000,
        'begadang' => _nightDays.length,
        'maraton' => _s('bestDayEps'),
        'pagi' => _morningDays.length,
        'setia' => _s('bestStreak'),
        'nobar' => _s('nobar'),
        'komen' => _s('comments'),
        'danmaku' => _s('danmaku'),
        'clan' => _clanDays.length,
        _ => 0,
      };

  int tierOf(AchievementDef d) => _tier[d.id] ?? 0;

  /// Waktu tier terakhir terbuka (null kalau masih terkunci).
  DateTime? unlockedAt(AchievementDef d) {
    final ms = _tierAt[d.id];
    return ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);
  }

  int get unlockedTiers => _tier.values.fold(0, (a, b) => a + b);

  // ------------------------------------------------------------ server

  static const String _syncKey = 'achievements_sync_sig';

  /// Tier yang sudah terbuka, untuk dikirim ke server (`achievement-sync`).
  Map<String, int> tiersForSync() => {
        for (final d in kAchievements)
          if ((_tier[d.id] ?? 0) > 0) d.id: _tier[d.id]!,
      };

  /// Tanda data terakhir yang sukses dikirim (uid + tier), supaya tidak kirim ulang.
  String? get lastSyncSig => _prefs.getString(_syncKey);
  Future<void> setLastSyncSig(String sig) => _prefs.setString(_syncKey, sig);

  /// Gabungkan tier dari server (mis. HP lain): ambil yang lebih tinggi, tanpa toast.
  void mergeRemote(Map<String, int> remote) {
    var changed = false;
    final now = DateTime.now().millisecondsSinceEpoch;
    for (final d in kAchievements) {
      final r = (remote[d.id] ?? 0).clamp(0, kAchMaxTier);
      if (r > (_tier[d.id] ?? 0)) {
        _tier[d.id] = r;
        _tierAt[d.id] = now;
        changed = true;
      }
    }
    if (changed) {
      _saveNow();
      notifyListeners();
    }
  }
  int get totalTiers => kAchievements.length * kAchMaxTier;

  int _s(String k) => _stats[k] ?? 0;
  void _inc(String k, [int by = 1]) => _stats[k] = _s(k) + by;
  void _max(String k, int v) => _stats[k] = math.max(_s(k), v);

  // ------------------------------------------------------------ hook

  /// Progres tonton dari semua player (lewat saveWatchProgress).
  void onProgress({
    required String movieId,
    required String episodeId,
    required int positionMs,
    required int durationMs,
  }) =>
      _safe(() => _onProgress(movieId, episodeId, positionMs, durationMs));

  void _onProgress(String movieId, String episodeId, int positionMs, int durationMs) {
    if (episodeId.isEmpty || durationMs <= 0) return;
    var changed = false;

    // Waktu tonton: selisih posisi antar-simpan (tiap ~5 dtk). Lompatan besar
    // (seek / lanjut dari riwayat) tidak dihitung.
    final last = _lastPos[episodeId];
    _lastPos[episodeId] = positionMs;
    if (last != null) {
      final d = positionMs - last;
      if (d > 0 && d <= 20000) {
        _inc('watchMs', d);
        _markActive(DateTime.now());
        changed = true;
      }
    }

    // Selesai = >= 90% dan durasi > 1 menit. Satu episode dihitung sekali.
    if (durationMs >= 60000 && positionMs >= durationMs * 0.9 && _completed.add(episodeId)) {
      _countCompletion(movieId, episodeId, DateTime.now());
      changed = true;
    }
    if (changed) _changed();
  }

  /// Player melapor: [episodeId] adalah episode TERAKHIR dari [movieId]
  /// (anime yang sudah tidak ongoing / series). Selesai ditonton = tamat.
  void reportFinalEpisode(String movieId, String episodeId) => _safe(() {
        if (movieId.isEmpty || episodeId.isEmpty) return;
        _finalEp[movieId] = episodeId;
        if (_completed.contains(episodeId) && _markFinished(movieId)) _changed();
      });

  /// Masuk / membuat room Nobar.
  void onNobar(String roomId) => _safe(() {
        if (roomId.isEmpty || _nobarRooms.contains(roomId)) return;
        _nobarRooms.add(roomId);
        if (_nobarRooms.length > 300) _nobarRooms.removeAt(0);
        _inc('nobar');
        _changed();
      });

  void onComment() => _safe(() {
        _inc('comments');
        _changed();
      });

  void onDanmaku() => _safe(() {
        _inc('danmaku');
        _changed();
      });

  /// Keanggotaan clan terkonfirmasi hari ini.
  void onClanActive() => _safe(() {
        if (_clanDays.add(_day(DateTime.now()))) _changed();
      });

  /// Achievement cuma pelengkap: apa pun yang gagal di sini ditelan supaya
  /// nonton, nobar, komentar, danmaku, dan clan tetap jalan normal.
  static void _safe(void Function() f) {
    try {
      f();
    } catch (e) {
      debugPrint('achievement: $e');
    }
  }

  // ------------------------------------------------------------ logika

  void _countCompletion(String movieId, String episodeId, DateTime when) {
    final isFilm = episodeId.startsWith('moviebox:') && !episodeId.startsWith('moviebox:tv_');
    if (isFilm) {
      _inc('films');
    } else {
      _inc('episodes');
      if (episodeId.startsWith('donghua:')) _inc('donghuaEps');
      final today = _day(when);
      if (_countDay != today) {
        _countDay = today;
        _dayEps = 0;
      }
      _dayEps++;
      _max('bestDayEps', _dayEps);
    }
    if (_finalEp[movieId] == episodeId) _markFinished(movieId);
  }

  bool _markFinished(String movieId) {
    if (!_finished.add(movieId)) return false;
    _inc(movieId.startsWith('moviebox_tv_') ? 'seriesFinished' : 'animeFinished');
    return true;
  }

  void _markActive(DateTime now) {
    final today = _day(now);
    if (now.hour < 4) _nightDays.add(today);
    if (now.hour >= 5 && now.hour < 7) _morningDays.add(today);
    if (_lastActiveDay != today) {
      final yesterday = _day(now.subtract(const Duration(days: 1)));
      _streak = _lastActiveDay == yesterday ? _streak + 1 : 1;
      _lastActiveDay = today;
      _max('bestStreak', _streak);
    }
  }

  static String _day(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  void _changed() {
    if (_evaluate(silent: false)) {
      _saveNow();
    } else {
      _saveTimer ??= Timer(const Duration(seconds: 10), _saveNow);
    }
    notifyListeners();
  }

  /// true = ada tier baru.
  bool _evaluate({required bool silent}) {
    var any = false;
    final now = DateTime.now().millisecondsSinceEpoch;
    for (final d in kAchievements) {
      final v = valueOf(d);
      final t = d.tiers.where((x) => v >= x).length;
      final old = _tier[d.id] ?? 0;
      if (t > old) {
        _tier[d.id] = t;
        _tierAt[d.id] = now;
        any = true;
        if (!silent) {
          try {
            onUnlock?.call(d, t);
          } catch (e) {
            debugPrint('achievement toast: $e');
          }
        }
      }
    }
    return any;
  }

  /// Impor riwayat lama (sekali). Waktu tonton diperkirakan dari posisi terakhir.
  void _backfill(List<WatchHistoryEntity> history) {
    for (final h in history) {
      if (h.episodeId.isEmpty || h.durationMs <= 0) continue;
      _inc('watchMs', math.min(h.playbackPositionMs, h.durationMs));
      if (h.durationMs >= 60000 && h.playbackPositionMs >= h.durationMs * 0.9 && _completed.add(h.episodeId)) {
        _countCompletion(h.movieId, h.episodeId, DateTime.fromMillisecondsSinceEpoch(h.lastWatchedTime));
      }
    }
  }

  // ------------------------------------------------------------ simpan

  bool _load(String raw) {
    try {
      final j = jsonDecode(raw);
      if (j is! Map) return false;
      Map<String, int> ints(Object? o) => {
            if (o is Map)
              for (final e in o.entries)
                if (e.value is num) '${e.key}': (e.value as num).toInt(),
          };
      List<String> strs(Object? o) => [if (o is List) for (final e in o) '$e'];
      _stats.addAll(ints(j['stats']));
      _tier.addAll(ints(j['tier']));
      _tierAt.addAll(ints(j['at']));
      _completed.addAll(strs(j['completed']));
      _finished.addAll(strs(j['finished']));
      _nightDays.addAll(strs(j['night']));
      _morningDays.addAll(strs(j['morning']));
      _clanDays.addAll(strs(j['clan']));
      _nobarRooms.addAll(strs(j['nobar']));
      _lastActiveDay = j['lastDay'] as String?;
      _streak = (j['streak'] as num?)?.toInt() ?? 0;
      _countDay = j['countDay'] as String?;
      _dayEps = (j['dayEps'] as num?)?.toInt() ?? 0;
      return true;
    } catch (_) {
      return false;
    }
  }

  void _saveNow() {
    _saveTimer?.cancel();
    _saveTimer = null;
    final data = {
      'v': 1,
      'stats': _stats,
      'tier': _tier,
      'at': _tierAt,
      'completed': _completed.toList(),
      'finished': _finished.toList(),
      'night': _nightDays.toList(),
      'morning': _morningDays.toList(),
      'clan': _clanDays.toList(),
      'nobar': _nobarRooms,
      'lastDay': _lastActiveDay,
      'streak': _streak,
      'countDay': _countDay,
      'dayEps': _dayEps,
    };
    unawaited(_prefs.setString(_key, jsonEncode(data)));
  }
}
