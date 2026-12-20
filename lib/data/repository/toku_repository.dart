import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

// =============================================================================
// Tokusatsu (sumber: tokusatsuindo.com, WordPress).
//
// - Daftar / kategori / cari  -> REST API WordPress (JSON, paling awet).
// - Beranda "Series Tayang" & "Movie & Special" -> HTML beranda (kartu gmp-card).
// - Video -> rantai HTML: halaman episode (data-embed base64) -> /x/ -> /p/
//   -> stream.php (MP4, dukung Range) yang diputar ExoPlayer. Cadangan:
//   link Google Drive /preview (dibuka di browser).
// Token player berlaku ~2 jam, jadi rantai diambil ulang tiap episode dibuka.
// =============================================================================

class TokuNetwork {
  TokuNetwork._();

  static const base = 'https://www.tokusatsuindo.com';
  static const playerBase = 'https://player.tokusatsuindo.com';
  static const userAgent =
      'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0 Mobile Safari/537.36';

  static const imageHeaders = {'User-Agent': userAgent};

  /// Header untuk memutar stream.php (Referer tidak wajib, dikirim untuk jaga-jaga).
  static const streamHeaders = {
    'User-Agent': userAgent,
    'Referer': '$playerBase/',
  };

  static bool isTokuHost(String url) => (Uri.tryParse(url)?.host ?? '').contains('tokusatsuindo');
}

// ------------------------------------------------------------------ model

class TokuPost {
  const TokuPost({
    required this.slug,
    required this.title,
    this.id,
    this.poster = '',
    this.date,
    this.views,
    this.categoryIds = const [],
  });

  final int? id;
  final String slug;
  final String title;
  final String poster;
  final DateTime? date;
  final int? views;
  final List<int> categoryIds;

  /// Nomor episode dari slug/judul ("...-episode-14-..."), null = movie/special.
  double? get episodeNum => tokuEpisodeNum(slug) ?? tokuEpisodeNum(title);

  String? get episodeLabel {
    final n = episodeNum;
    if (n == null) return null;
    return n == n.roundToDouble() ? n.toInt().toString() : n.toString();
  }

  /// Judul pendek tanpa "Sub Indonesia".
  String get shortTitle => tokuCleanTitle(title);
}

class TokuCategory {
  const TokuCategory({
    required this.id,
    required this.name,
    required this.slug,
    required this.parent,
    required this.count,
  });

  final int id;
  final String name;
  final String slug;
  final int parent;
  final int count;

  factory TokuCategory.fromJson(Map<String, dynamic> j) => TokuCategory(
        id: (j['id'] as num).toInt(),
        name: _unescape('${j['name'] ?? ''}'),
        slug: '${j['slug'] ?? ''}',
        parent: (j['parent'] as num?)?.toInt() ?? 0,
        count: (j['count'] as num?)?.toInt() ?? 0,
      );
}

/// Isi halaman beranda yang tidak ada di REST API.
class TokuHome {
  const TokuHome({this.airing = const [], this.specials = const [], this.icons = const {}});

  /// Ikon series dari menu situs. Kunci: slug path ternormalisasi
  /// (`kamen-rider-x`) dan `grup:label` (`kamen:skyrider`).
  final Map<String, String> icons;

  /// Ikon untuk satu series (null = tidak ada di menu situs).
  String? iconFor(TokuCategory c) {
    final slug = c.slug;
    final direct = icons[_normPath(slug)];
    if (direct != null) return direct;
    final group = tokuGroupOfParent(c.parent);
    for (final cand in [
      _normLabel(c.name),
      _normLabel(slug),
      _normLabel(slug.replaceFirst(RegExp(r'^(kamen-rider|ultraman)-'), '')),
    ]) {
      final hit = icons['$group:$cand'];
      if (hit != null) return hit;
    }
    return null;
  }

  /// "Series Tayang" (pilihan admin, episode terbaru).
  final List<TokuPost> airing;

  /// "Movie & Special".
  final List<TokuPost> specials;
}

class TokuEpisodeDetail {
  const TokuEpisodeDetail({
    required this.slug,
    required this.title,
    this.poster = '',
    this.rating,
    this.year,
    this.seriesSlug,
    this.seriesName,
    this.genres = const [],
    this.source,
    this.related = const [],
    this.streamUrl,
    this.backupUrls = const [],
  });

  TokuEpisodeDetail withStream(String? stream, List<String> backups) => TokuEpisodeDetail(
        slug: slug,
        title: title,
        poster: poster,
        rating: rating,
        year: year,
        seriesSlug: seriesSlug,
        seriesName: seriesName,
        genres: genres,
        source: source,
        related: related,
        streamUrl: stream,
        backupUrls: backups,
      );

  final String slug;
  final String title;
  final String poster;
  final String? rating;
  final String? year;

  /// Kategori series (mis. "kamen-rider-my-th") untuk daftar episode.
  final String? seriesSlug;
  final String? seriesName;
  final List<String> genres;

  /// "sumber: xxxfansub.com".
  final String? source;
  final List<TokuPost> related;

  /// MP4 proxy (stream.php) untuk ExoPlayer.
  final String? streamUrl;

  /// Cadangan Google Drive /preview (dibuka di browser).
  final List<String> backupUrls;

  String? get episodeLabel => TokuPost(slug: slug, title: title).episodeLabel;
}

// ------------------------------------------------------------------ util

final RegExp _epNumRe = RegExp(r'(?:episode|eps?)[\s_-]*(\d+(?:[.,]\d+)?)', caseSensitive: false);

double? tokuEpisodeNum(String s) {
  final m = _epNumRe.firstMatch(s);
  return m == null ? null : double.tryParse(m.group(1)!.replaceAll(',', '.'));
}

String tokuCleanTitle(String t) => t
    .replaceAll(RegExp(r'\s*sub(?:title)?\s*indo(?:nesia)?\s*$', caseSensitive: false), '')
    .trim();

String _unescape(String s) => s
    .replaceAll(RegExp(r'<[^>]+>'), '')
    .replaceAll('&amp;', '&')
    .replaceAll('&#038;', '&')
    .replaceAll('&#8211;', '–')
    .replaceAll('&#8217;', '’')
    .replaceAll('&#8216;', '‘')
    .replaceAll('&#8220;', '“')
    .replaceAll('&#8221;', '”')
    .replaceAll('&quot;', '"')
    .replaceAll('&#039;', "'")
    .replaceAll('&#39;', "'")
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>')
    .replaceAll('&nbsp;', ' ')
    .replaceAll('&#8230;', '…')
    .trim();

String _slugOfUrl(String url) {
  final segs = Uri.tryParse(url)?.pathSegments.where((e) => e.isNotEmpty).toList() ?? const [];
  return segs.isEmpty ? '' : segs.last;
}

/// Gambar ukuran kecil WordPress (152x228) -> ukuran asli kalau bisa.
String _fullImage(String src) => src.replaceAll(RegExp(r'-\d{2,4}x\d{2,4}(?=\.(?:jpe?g|png|webp)$)'), '');

// ------------------------------------------------------------------ repository

class TokuRepository {
  TokuRepository()
      : _dio = Dio(BaseOptions(
          baseUrl: TokuNetwork.base,
          connectTimeout: const Duration(seconds: 15),
          receiveTimeout: const Duration(seconds: 25),
          headers: {'User-Agent': TokuNetwork.userAgent},
          responseType: ResponseType.plain,
        ));

  final Dio _dio;
  List<TokuCategory>? _categories;

  Future<String> _html(String pathOrUrl, {String? referer}) async {
    final r = await _dio.get<String>(
      pathOrUrl,
      options: Options(headers: {if (referer != null) 'Referer': referer}),
    );
    return r.data ?? '';
  }

  Future<dynamic> _json(String path, Map<String, dynamic> q) async {
    final r = await _dio.get<String>(path, queryParameters: q);
    return jsonDecode(r.data ?? 'null');
  }

  static const _postFields = 'id,slug,title,date,views,categories,_links,_embedded';

  TokuPost _postFromJson(Map<String, dynamic> j) {
    var poster = '';
    final media = (j['_embedded']?['wp:featuredmedia'] as List?)?.firstOrNull;
    if (media is Map) {
      final sizes = media['media_details']?['sizes'];
      final pick = sizes is Map ? (sizes['medium'] ?? sizes['medium_large'] ?? sizes['full']) : null;
      poster = '${(pick is Map ? pick['source_url'] : null) ?? media['source_url'] ?? ''}';
    }
    return TokuPost(
      id: (j['id'] as num?)?.toInt(),
      slug: '${j['slug'] ?? ''}',
      title: _unescape('${j['title']?['rendered'] ?? ''}'),
      poster: poster,
      date: DateTime.tryParse('${j['date'] ?? ''}'),
      views: (j['views'] as num?)?.toInt(),
      categoryIds: [for (final c in (j['categories'] as List? ?? const [])) (c as num).toInt()],
    );
  }

  /// Postingan terbaru ("Last Post"), [page] mulai 1.
  Future<List<TokuPost>> latest({int page = 1, int perPage = 21}) => _posts({'page': page, 'per_page': perPage});

  /// Cari judul.
  Future<List<TokuPost>> search(String q, {int page = 1}) =>
      _posts({'search': q, 'page': page, 'per_page': 21});

  /// Postingan dalam satu kategori (series / movie).
  Future<List<TokuPost>> byCategory(int categoryId, {int page = 1, int perPage = 100}) =>
      _posts({'categories': categoryId, 'page': page, 'per_page': perPage});

  Future<List<TokuPost>> _posts(Map<String, dynamic> q) async {
    try {
      final data = await _json('/wp-json/wp/v2/posts', {
        ...q,
        '_embed': 'wp:featuredmedia',
        '_fields': _postFields,
      });
      return [for (final e in (data as List? ?? const [])) _postFromJson(e as Map<String, dynamic>)];
    } on DioException catch (e) {
      // WordPress membalas 400 "rest_post_invalid_page_number" di luar halaman terakhir.
      if (e.response?.statusCode == 400) return const [];
      rethrow;
    }
  }

  /// Semua kategori (di-cache selama app hidup).
  Future<List<TokuCategory>> categories() async {
    final cached = _categories;
    if (cached != null) return cached;
    final all = <TokuCategory>[];
    for (var page = 1; page <= 10; page++) {
      List data;
      try {
        data = await _json('/wp-json/wp/v2/categories', {
          'per_page': 100,
          'page': page,
          '_fields': 'id,name,slug,parent,count',
        }) as List;
      } on DioException catch (e) {
        if (e.response?.statusCode == 400) break;
        rethrow;
      }
      all.addAll(data.map((e) => TokuCategory.fromJson(e as Map<String, dynamic>)));
      if (data.length < 100) break;
    }
    _categories = all;
    return all;
  }

  Future<TokuCategory?> categoryBySlug(String slug) async {
    final all = await categories();
    for (final c in all) {
      if (c.slug == slug) return c;
    }
    return null;
  }

  /// Semua episode/movie satu series, Episode 1 dulu; movie/special di akhir.
  Future<List<TokuPost>> seriesPosts(int categoryId) async {
    final out = <TokuPost>[];
    for (var page = 1; page <= 20; page++) {
      final list = await byCategory(categoryId, page: page);
      out.addAll(list);
      if (list.length < 100) break;
    }
    out.sort((a, b) {
      final x = a.episodeNum, y = b.episodeNum;
      if (x != null && y != null) return x.compareTo(y);
      if (x != null) return -1;
      if (y != null) return 1;
      return (a.date ?? DateTime(0)).compareTo(b.date ?? DateTime(0));
    });
    return out;
  }

  /// Poster terbaru sebuah kategori (sampul kartu series).
  Future<String> categoryCover(int categoryId) async {
    final list = await byCategory(categoryId, perPage: 1);
    return list.isEmpty ? '' : list.first.poster;
  }

  // -------------------------------------------------------------- beranda

  Future<TokuHome> home() async {
    final s = await _html('/');
    return TokuHome(
      airing: _cardsInSection(s, 'Series Tayang'),
      specials: _cardsInSection(s, 'Movie &amp; Special'),
      icons: _menuIcons(s),
    );
  }

  static final _menuLinkRe = RegExp(r'<a\b[^>]*href="([^"]*)"[^>]*>([\s\S]*?)</a>');
  static final _menuImgRe = RegExp(r'src="([^"]+/wp-content/uploads/[^"]+\.(?:png|webp|jpe?g|gif))"');

  /// Ikon tiap series dari menu situs (`<a href=…><img src=…>Nama</a>`).
  Map<String, String> _menuIcons(String html) {
    final out = <String, String>{};
    for (final m in _menuLinkRe.allMatches(html)) {
      final inner = m.group(2)!;
      if (inner.length > 1500 || inner.contains('gmp-card')) continue;
      final img = _menuImgRe.firstMatch(inner)?.group(1);
      if (img == null) continue;
      final label = _unescape(inner.replaceAll(RegExp(r'<[^>]+>'), ' '));
      if (label.isEmpty || label.length > 40) continue;
      final segs = Uri.tryParse(m.group(1)!)?.pathSegments.where((e) => e.isNotEmpty).toList() ?? const <String>[];
      if (segs.length < 2) continue; // menu induk (Home, Showa, Kamen Rider, ...)
      out.putIfAbsent(_normPath(segs.last), () => img);
      out.putIfAbsent('${tokuGroupOfPath(segs.first)}:${_normLabel(label)}', () => img);
    }
    return out;
  }

  static final _cardRe = RegExp(
    r'<article class="gmp-card[^"]*">\s*<a class="gmp-card__poster" href="([^"]+)"[^>]*>\s*<img src="([^"]+)"[\s\S]*?<h3><a[^>]*>([\s\S]*?)</a></h3>[\s\S]*?</article>',
  );
  static final _viewsRe = RegExp(r'◉\s*([\d.,]+)\s*views');

  List<TokuPost> _cardsInSection(String html, String heading) {
    final i = html.indexOf('<h2>$heading</h2>');
    if (i < 0) return const [];
    var end = html.indexOf('</section>', i);
    if (end < 0) end = html.length;
    final seg = html.substring(i, end);
    return [
      for (final m in _cardRe.allMatches(seg))
        TokuPost(
          slug: _slugOfUrl(m.group(1)!),
          title: _unescape(m.group(3)!),
          poster: m.group(2)!,
          views: int.tryParse(
            (_viewsRe.firstMatch(m.group(0)!)?.group(1) ?? '').replaceAll(RegExp(r'[.,]'), ''),
          ),
        ),
    ];
  }

  // -------------------------------------------------------------- episode

  static final _embedRe = RegExp(r'data-embed="([A-Za-z0-9+/=]+)"');
  static final _iframeSrcRe = RegExp(r'src="(https://player\.tokusatsuindo\.com/[^"]+)"');
  static final _pSrcRe = RegExp(r'data-src="(https://player\.tokusatsuindo\.com/p/[^"]+)"');
  static final _streamRe = RegExp(r'https://player\.tokusatsuindo\.com/stream\.php\?t=[A-Za-z0-9._\-]+');
  static final _driveRe = RegExp(r'https://drive\.google\.com/file/d/[A-Za-z0-9_\-]+/preview');
  static final _h1Re = RegExp(r'<h1>([\s\S]*?)</h1>');
  static final _posterRe = RegExp(r'class="gmp-detail__poster" src="([^"]+)"');
  static final _metaRe = RegExp(r'<div class="gmp-detail__meta">([\s\S]*?)</div>');
  static final _spanRe = RegExp(r'<span>([^<]+)</span>');
  static final _catLinkRe = RegExp(r'<a href="https://www\.tokusatsuindo\.com/([^"]+)/">([^<]+)</a>');
  static final _sourceRe = RegExp(r'gmp-player-source"><span>Sumber</span><div>([\s\S]*?)</div>');
  static final _relRe = RegExp(
    r'<article class="gmp-recommendation-card">\s*<a class="gmp-recommendation-card__poster" href="([^"]+)"><img src="([^"]+)"[\s\S]*?<h3><a[^>]*>([\s\S]*?)</a></h3>',
  );

  /// Kategori umum yang bukan nama series.
  static const _genericCats = {
    'kamen-rider', 'super-sentai', 'ultraman', 'other-tokusatsu', 'sub-indonesia', 'movie',
    'movie-kamen-rider', 'movie-super-sentai', 'movie-ultraman', 'movie-other', 'garo',
    'uncategorized',
  };

  // Cache episode: info halaman (tanpa batas waktu selama app hidup) dan
  // link video (token player berlaku ~2 jam, dipakai ulang maks 90 menit).
  final Map<String, TokuEpisodeDetail> _infoCache = {};
  final Map<String, String?> _xUrlCache = {};
  final Map<String, Future<TokuEpisodeDetail>> _infoInflight = {};
  final Map<String, (DateTime, TokuEpisodeDetail)> _fullCache = {};
  final Map<String, Future<TokuEpisodeDetail>> _fullInflight = {};
  static const _streamTtl = Duration(minutes: 90);

  /// Info episode dari halaman saja (judul, poster, series, rekomendasi),
  /// tanpa link video. Cepat (1 request) supaya layar bisa langsung terisi.
  Future<TokuEpisodeDetail> episodeInfo(String slug) {
    final hit = _infoCache[slug];
    if (hit != null) return Future.value(hit);
    return _infoInflight[slug] ??= _fetchInfo(slug).whenComplete(() => _infoInflight.remove(slug));
  }

  /// Info + link video (rantai player). [slug] = slug postingan.
  Future<TokuEpisodeDetail> episode(String slug) {
    final hit = _fullCache[slug];
    if (hit != null && DateTime.now().difference(hit.$1) < _streamTtl) return Future.value(hit.$2);
    return _fullInflight[slug] ??= _fetchFull(slug).whenComplete(() => _fullInflight.remove(slug));
  }

  /// Siapkan link episode di belakang layar (mis. episode berikutnya).
  void prefetch(String slug) {
    unawaited(episode(slug).then((_) {}, onError: (_) {}));
  }

  /// Buang cache link (dipakai tombol "Muat ulang" / link kedaluwarsa).
  void forgetStream(String slug) {
    _fullCache.remove(slug);
    _infoCache.remove(slug);
    _xUrlCache.remove(slug);
  }

  Future<TokuEpisodeDetail> _fetchFull(String slug) async {
    final info = await episodeInfo(slug);
    String? stream;
    final backups = <String>[];
    final xUrl = _xUrlCache[slug];
    if (xUrl != null) {
      final x = await _html(xUrl, referer: '${TokuNetwork.base}/');
      final pUrl = _pSrcRe.firstMatch(x)?.group(1)?.replaceAll('&amp;', '&');
      // Beberapa versi player langsung memuat stream di /x/.
      final first = pUrl == null ? x : await _html(pUrl, referer: '${TokuNetwork.playerBase}/');
      stream = _streamRe.firstMatch(first)?.group(0);
      backups.addAll(_driveRe.allMatches(first).map((m) => m.group(0)!).toSet());
    }
    final full = info.withStream(stream, backups);
    if (stream != null) _fullCache[slug] = (DateTime.now(), full);
    return full;
  }

  Future<TokuEpisodeDetail> _fetchInfo(String slug) async {
    final page = await _html('/$slug/');
    final title = _unescape(_h1Re.firstMatch(page)?.group(1) ?? slug);
    final poster = _fullImage(_posterRe.firstMatch(page)?.group(1) ?? '');

    String? rating, year, seriesSlug, seriesName;
    final genres = <String>[];
    final meta = _metaRe.firstMatch(page)?.group(1) ?? '';
    for (final m in _spanRe.allMatches(meta)) {
      final t = _unescape(m.group(1)!);
      if (t.startsWith('★')) {
        rating = t.replaceAll('★', '').trim();
      } else if (RegExp(r'^\d{4}$').hasMatch(t)) {
        year = t;
      }
    }
    for (final m in _catLinkRe.allMatches(meta)) {
      final path = m.group(1)!;
      final name = _unescape(m.group(2)!);
      final slugPart = path.split('/').last;
      genres.add(name);
      // Series = kategori anak (dua segmen path) yang bukan kategori umum.
      if (seriesSlug == null && path.contains('/') && !_genericCats.contains(slugPart)) {
        seriesSlug = slugPart;
        seriesName = name;
      }
    }
    final source = _unescape(_sourceRe.firstMatch(page)?.group(1) ?? '');
    final related = [
      for (final m in _relRe.allMatches(page))
        TokuPost(slug: _slugOfUrl(m.group(1)!), title: _unescape(m.group(3)!), poster: _fullImage(m.group(2)!)),
    ];

    // Rantai player: data-embed (base64 iframe) -> /x/ -> /p/ -> stream.php.
    // Di sini cukup ambil alamat /x/; sisanya di _fetchFull.
    final embed = _embedRe.firstMatch(page)?.group(1);
    String? xUrl;
    if (embed != null) {
      final iframe = utf8.decode(base64.decode(embed), allowMalformed: true);
      xUrl = _iframeSrcRe.firstMatch(iframe)?.group(1)?.replaceAll('&amp;', '&');
    }
    _xUrlCache[slug] = xUrl;

    final info = TokuEpisodeDetail(
      slug: slug,
      title: title,
      poster: poster,
      rating: rating,
      year: year,
      seriesSlug: seriesSlug,
      seriesName: seriesName,
      genres: genres,
      source: source.isEmpty ? null : source,
      related: related,
    );
    _infoCache[slug] = info;
    return info;
  }
}

// ------------------------------------------------------------------ providers

final tokuRepositoryProvider = Provider<TokuRepository>((ref) => TokuRepository());

final tokuHomeProvider = FutureProvider.autoDispose<TokuHome>((ref) {
  ref.keepAlive();
  return ref.watch(tokuRepositoryProvider).home();
});

final tokuCategoriesProvider = FutureProvider<List<TokuCategory>>(
  (ref) => ref.watch(tokuRepositoryProvider).categories(),
);

final tokuCoverProvider = FutureProvider.family<String, int>(
  (ref, id) => ref.watch(tokuRepositoryProvider).categoryCover(id),
);

final tokuSeriesPostsProvider = FutureProvider.autoDispose.family<List<TokuPost>, int>(
  (ref, id) => ref.watch(tokuRepositoryProvider).seriesPosts(id),
);

/// Info episode tanpa link video (1 request, untuk mengisi layar duluan).
final tokuEpisodeInfoProvider = FutureProvider.autoDispose.family<TokuEpisodeDetail, String>(
  (ref, slug) => ref.watch(tokuRepositoryProvider).episodeInfo(slug),
);

/// Detail episode (link video). autoDispose: token player cuma ~2 jam.
final tokuEpisodeProvider = FutureProvider.autoDispose.family<TokuEpisodeDetail, String>(
  (ref, slug) => ref.watch(tokuRepositoryProvider).episode(slug),
);

/// Episode satu series berdasarkan slug kategori (untuk grid di player).
final tokuEpisodesBySlugProvider = FutureProvider.autoDispose.family<List<TokuPost>, String>((ref, slug) async {
  final repo = ref.watch(tokuRepositoryProvider);
  final cat = await repo.categoryBySlug(slug);
  if (cat == null) return const [];
  return repo.seriesPosts(cat.id);
});

String _normPath(String slug) => slug.toLowerCase().replaceFirst(RegExp(r'-\d+$'), '');
String _normLabel(String s) => s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

/// Grup franchise dari id kategori induk.
String tokuGroupOfParent(int parent) => switch (parent) {
      1 => 'kamen',
      61 => 'sentai',
      96 => 'ultra',
      _ => 'other',
    };

/// Grup franchise dari segmen pertama path menu situs.
String tokuGroupOfPath(String seg) {
  if (seg.startsWith('kamen-rider')) return 'kamen';
  if (seg.startsWith('super-sentai')) return 'sentai';
  if (seg.startsWith('ultraman')) return 'ultra';
  return 'other';
}

const _tokuUploads = 'https://www.tokusatsuindo.com/wp-content/uploads';

/// Ikon menu situs untuk Movie & Special.
const tokuMovieIcon = '$_tokuUploads/2021/08/kikcaider-chubi.png';

/// Tab franchise di halaman Tokusatsu: label, slug kategori induk, ikon
/// (sama dengan menu situs) dan warna kartu.
class TokuFranchise {
  const TokuFranchise(this.label, this.slugs, this.icon, this.color);
  final String label;
  final List<String> slugs;
  final String icon;
  final int color;

  static const all = [
    TokuFranchise('Kamen Rider', ['kamen-rider'], '$_tokuUploads/2021/08/kamen-chubi.png', 0xFF1D5E3A),
    TokuFranchise('Super Sentai', ['super-sentai'], '$_tokuUploads/2021/08/sentaicbui.png', 0xFF8A2C2C),
    TokuFranchise('Ultraman', ['ultraman'], '$_tokuUploads/2021/08/ultachub.png', 0xFF24508A),
    TokuFranchise('Lainnya', ['other-tokusatsu', 'garo'], '$_tokuUploads/2021/08/gavancbiu.png', 0xFF6B4A12),
  ];
}

/// Daftar series (kategori anak) dalam satu franchise, terbaru dulu.
final tokuFranchiseSeriesProvider = FutureProvider.family<List<TokuCategory>, int>((ref, index) async {
  final cats = await ref.watch(tokuCategoriesProvider.future);
  final f = TokuFranchise.all[index];
  final parents = {for (final c in cats) if (f.slugs.contains(c.slug)) c.id};
  final list = [
    for (final c in cats)
      if (parents.contains(c.parent) && c.count > 0 && !TokuRepository._genericCats.contains(c.slug)) c,
  ]..sort((a, b) => b.id.compareTo(a.id));
  return list;
});
