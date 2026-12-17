import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/remote_config_manager.dart';
import '../api/moviebox_network.dart';
import '../models/moviebox_models.dart';

/// Urutan daftar film.
enum MbSort {
  recommend('populer', 'Populer'),
  latest('latest', 'Terbaru');

  const MbSort(this.value, this.label);

  /// Path halaman daftar di LK21 (/populer, /latest).
  final String value;
  final String label;
}

/// Kategori daftar film LK21 (path halaman daftar, tanpa /page/N).
class MbCategory {
  const MbCategory(this.path, this.label);

  /// Mis. 'populer', 'latest', 'genre/action', 'country/japan', 'year/2026'.
  final String path;
  final String label;

  static const populer = MbCategory('populer', 'Populer');
  static const latest = MbCategory('latest', 'Terbaru');

  /// Pilihan cepat di baris atas layar Film.
  static const quick = <MbCategory>[
    populer,
    latest,
    MbCategory('genre/action', 'Action'),
    MbCategory('genre/animation', 'Anime'),
    MbCategory('genre/horror', 'Horror'),
    MbCategory('genre/comedy', 'Komedi'),
    MbCategory('genre/sci-fi', 'Sci-Fi'),
    MbCategory('genre/romance', 'Romance'),
    MbCategory('country/china', 'Cina'),
    MbCategory('country/india', 'India'),
    MbCategory('country/japan', 'Jepang'),
    MbCategory('country/south-korea', 'Korea'),
    MbCategory('country/thailand', 'Thailand'),
    MbCategory('quality/bluray', 'Bluray'),
    MbCategory('year/2026', '2026'),
    MbCategory('year/2025', '2025'),
  ];

  // Daftar sesuai situs LK21 (dropdown /rekomendasi-film-pintar + menu Negara),
  // (slug sama dengan opsi dropdown situs; sampel genre/negara/tahun baru dicek berisi film).
  static const genres = <MbCategory>[
    MbCategory('genre/action', 'Action'),
    MbCategory('genre/adventure', 'Adventure'),
    MbCategory('genre/animation', 'Anime'),
    MbCategory('genre/biography', 'Biografi'),
    MbCategory('genre/comedy', 'Komedi'),
    MbCategory('genre/crime', 'Kriminal'),
    MbCategory('genre/documentary', 'Dokumenter'),
    MbCategory('genre/drama', 'Drama'),
    MbCategory('genre/family', 'Keluarga'),
    MbCategory('genre/fantasy', 'Fantasi'),
    MbCategory('genre/film-noir', 'Film Noir'),
    MbCategory('genre/short', 'Film Pendek'),
    MbCategory('genre/tv-movie', 'Film TV'),
    MbCategory('genre/game-show', 'Game Show'),
    MbCategory('genre/wrestling', 'Gulat'),
    MbCategory('genre/horror', 'Horror'),
    MbCategory('genre/mystery', 'Misteri'),
    MbCategory('genre/musical', 'Musikal'),
    MbCategory('genre/sport', 'Olahraga'),
    MbCategory('genre/war', 'Perang'),
    MbCategory('genre/psychological', 'Psikologis'),
    MbCategory('genre/reality-tv', 'Reality TV'),
    MbCategory('genre/romance', 'Romance'),
    MbCategory('genre/sci-fi', 'Sci-Fi'),
    MbCategory('genre/history', 'Sejarah'),
    MbCategory('genre/supernatural', 'Supernatural'),
    MbCategory('genre/talk', 'Talk Show'),
    MbCategory('genre/thriller', 'Thriller'),
    MbCategory('genre/western', 'Western'),
  ];

  static const countries = <MbCategory>[
    MbCategory('country/indonesia', 'Indonesia'),
    MbCategory('country/south-africa', 'Afrika Selatan'),
    MbCategory('country/usa', 'Amerika'),
    MbCategory('country/argentina', 'Argentina'),
    MbCategory('country/australia', 'Australia'),
    MbCategory('country/austria', 'Austria'),
    MbCategory('country/bangladesh', 'Bangladesh'),
    MbCategory('country/netherlands', 'Belanda'),
    MbCategory('country/belgium', 'Belgia'),
    MbCategory('country/brazil', 'Brasil'),
    MbCategory('country/czech-republic', 'Ceko'),
    MbCategory('country/china', 'Cina'),
    MbCategory('country/denmark', 'Denmark'),
    MbCategory('country/philippines', 'Filipina'),
    MbCategory('country/finland', 'Finlandia'),
    MbCategory('country/hong-kong', 'Hong Kong'),
    MbCategory('country/india', 'India'),
    MbCategory('country/uk', 'Inggris'),
    MbCategory('country/iran', 'Iran'),
    MbCategory('country/ireland', 'Irlandia'),
    MbCategory('country/israel', 'Israel'),
    MbCategory('country/italy', 'Italia'),
    MbCategory('country/japan', 'Jepang'),
    MbCategory('country/germany', 'Jerman'),
    MbCategory('country/canada', 'Kanada'),
    MbCategory('country/colombia', 'Kolombia'),
    MbCategory('country/south-korea', 'Korea'),
    MbCategory('country/malaysia', 'Malaysia'),
    MbCategory('country/mexico', 'Meksiko'),
    MbCategory('country/egypt', 'Mesir'),
    MbCategory('country/nigeria', 'Nigeria'),
    MbCategory('country/norway', 'Norwegia'),
    MbCategory('country/poland', 'Polandia'),
    MbCategory('country/portugal', 'Portugal'),
    MbCategory('country/france', 'Prancis'),
    MbCategory('country/romania', 'Rumania'),
    MbCategory('country/russia', 'Rusia'),
    MbCategory('country/new-zealand', 'Selandia Baru'),
    MbCategory('country/singapore', 'Singapura'),
    MbCategory('country/spain', 'Spanyol'),
    MbCategory('country/sweden', 'Swedia'),
    MbCategory('country/switzerland', 'Swiss'),
    MbCategory('country/taiwan', 'Taiwan'),
    MbCategory('country/thailand', 'Thailand'),
    MbCategory('country/turkey', 'Turki'),
    MbCategory('country/vietnam', 'Vietnam'),
    MbCategory('country/greece', 'Yunani'),
  ];

  static final years = <MbCategory>[
    for (var y = 2026; y >= 1920; y--) MbCategory('year/$y', '$y'),
  ];

  // ---- SERIES (situs Nontondrama). Path sama polanya: {path}/page/{n}.
  static const seriesOngoing = MbCategory('series/ongoing', 'Ongoing');
  static const seriesComplete = MbCategory('series/complete', 'Tamat');

  /// Pilihan cepat di baris atas mode Series.
  static const seriesQuick = <MbCategory>[
    populer,
    latest,
    seriesOngoing,
    seriesComplete,
    MbCategory('series/asian', 'Asia'),
    MbCategory('series/west', 'Barat'),
    MbCategory('country/south-korea', 'Korea'),
    MbCategory('country/china', 'Cina'),
    MbCategory('country/japan', 'Jepang'),
    MbCategory('country/thailand', 'Thailand'),
    MbCategory('genre/drama', 'Drama'),
    MbCategory('genre/romance', 'Romance'),
    MbCategory('genre/action', 'Action'),
    MbCategory('year/2026', '2026'),
    MbCategory('year/2025', '2025'),
  ];

  static const seriesSorts = <MbCategory>[populer, latest, seriesOngoing, seriesComplete];

  // Slug sesuai menu situs serial (sampel dari halaman /latest Nontondrama).
  static const _seriesGenreSlugs = {
    'action', 'adventure', 'animation', 'biography', 'comedy', 'crime', 'documentary', 'drama', //
    'family', 'fantasy', 'history', 'horror', 'musical', 'mystery', 'romance', 'sci-fi', 'sport', //
    'thriller', 'war', 'western',
  };
  static const _seriesCountrySlugs = {
    'australia', 'canada', 'china', 'france', 'germany', 'hong-kong', 'india', 'italy', 'japan', //
    'malaysia', 'mexico', 'philippines', 'romania', 'russia', 'south-korea', 'taiwan', 'thailand', //
    'uk', 'usa',
  };

  static final seriesGenres =
      genres.where((c) => _seriesGenreSlugs.contains(c.path.split('/').last)).toList();
  static final seriesCountries =
      countries.where((c) => _seriesCountrySlugs.contains(c.path.split('/').last)).toList();
  static final seriesYears = <MbCategory>[
    for (var y = 2026; y >= 2007; y--) MbCategory('year/$y', '$y'),
  ];

  @override
  bool operator ==(Object other) => other is MbCategory && other.path == path;

  @override
  int get hashCode => path.hashCode;
}

/// Sumber film = LK21, di-scrape LANGSUNG dari HP user (IP server/VPS
/// diblokir Cloudflare LK21, IP rumah/seluler lolos). Nama class tetap
/// "MovieBox" supaya layar film, Nobar, Favorit, Riwayat tidak perlu diubah.
/// Id film = slug LK21 (mis. "jailer-2-2026").
///
/// Base URL dari Remote Config `lk21_base_url` (mis. https://tv12.lk21official.cc).
///   daftar   : {base}/{latest|populer|genre/x|country/x|year/x|quality/x}/page/{n}  (<article>)
///   cari     : {data-search_url}search.php?s=&page=              (JSON)
///   detail   : {base}/{slug}
///   video    : iframe {host}/iframe3/p2p/{id}
///              -> POST {host}/api.php host=p2p&id=     -> embedUrl {embed}/{slug}
///              -> GET  {embed-origin}/verify/{slug}     -> fileUrl (m3u8)
/// Subtitle LK21 sudah menempel di video (hardsub) -> tidak ada caption terpisah.
///
/// SERIES ada di situs terpisah (Nontondrama, mis. https://tv1.nontondrama.vip).
/// Domain: Remote Config `nontondrama_base_url`, atau dicari otomatis dari
/// halaman pengalihan {lk21}/nontondrama (daftar domain di script-nya).
///   daftar   : {series}/{populer|latest|series/ongoing|genre/x|...}/page/{n}   (<article>, sama)
///   judul    : {series}/{slug}            -> <script id="season-data"> (JSON season -> episode)
///   episode  : {series}/{slug-season-N-episode-N-tahun}  -> iframe3/p2p (jalur video sama dengan film)
/// Id series diberi prefix `tv_` (lihat kMbSeriesPrefix).
class MovieBoxRepository {
  MovieBoxRepository(this._subDio)
      : _dio = Dio(
          BaseOptions(
            connectTimeout: const Duration(seconds: 25),
            receiveTimeout: const Duration(seconds: 25),
            responseType: ResponseType.plain,
            followRedirects: true,
            validateStatus: (s) => s != null && s < 500,
            headers: {
              'User-Agent': _ua,
              'Accept-Language': 'id-ID,id;q=0.9,en;q=0.8',
            },
          ),
        );

  final Dio _dio;
  final Dio _subDio;

  static const String _ua = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36';

  static const int pageSize = 24;

  String? _searchUrl; // data-search_url dari halaman LK21 (domainnya disamarkan)
  String? _thumbUrl; // data-thumbnail_url

  // ------------------------------------------------------------- dasar

  String get _base {
    final b = RemoteConfigManager.lk21BaseUrl;
    if (b == null) throw Exception('Sumber film belum siap, coba lagi nanti');
    return b;
  }

  String? _seriesBaseCache;
  Future<String>? _seriesBaseLoading;

  /// Base URL situs serial (tanpa "/" akhir).
  Future<String> _seriesBase() {
    final rc = RemoteConfigManager.nontondramaBaseUrl;
    if (rc != null) return Future.value(rc);
    final c = _seriesBaseCache;
    if (c != null) return Future.value(c);
    return _seriesBaseLoading ??= _findSeriesBase().whenComplete(() => _seriesBaseLoading = null);
  }

  /// Cari domain serial yang hidup: ambil daftar domain dari halaman
  /// pengalihan LK21, lalu buka satu per satu (redirect diikuti -> domain akhir).
  Future<String> _findSeriesBase() async {
    final hosts = <String>[];
    try {
      final res = await _dio.get<dynamic>('$_base/nontondrama?page=latest',
          options: Options(headers: {'Referer': '$_base/'}));
      final html = _str(res.data);
      final list = RegExp(r"const\s+domains\s*=\s*\[([^\]]*)\]").firstMatch(html)?.group(1) ?? '';
      hosts.addAll(RegExp(r"'([a-z0-9.-]+)'").allMatches(list).map((m) => m.group(1)!));
      // for (let i = tvStart; i <= tvMax; i++) domains.push('tv' + i + '.domain');
      final start = int.tryParse(RegExp(r'tvStart\s*=\s*(\d+)').firstMatch(html)?.group(1) ?? '');
      final max = int.tryParse(RegExp(r'tvMax\s*=\s*(\d+)').firstMatch(html)?.group(1) ?? '');
      final tvHost = RegExp(r"domains\.push\('tv'\s*\+\s*i\s*\+\s*'\.([a-z0-9.-]+)'\)").firstMatch(html)?.group(1);
      if (start != null && max != null && tvHost != null && max - start < 20) {
        for (var i = start; i <= max; i++) {
          hosts.add('tv$i.$tvHost');
        }
      }
      final fb = RegExp(r"fallbackDomain\s*=\s*'([a-z0-9.-]+)'").firstMatch(html)?.group(1);
      if (fb != null) hosts.add(fb);
      final open = RegExp(r'id="openNow"[^>]+href="https?://([a-z0-9.-]+)/').firstMatch(html)?.group(1);
      if (open != null) hosts.insert(0, open);
    } catch (_) {}
    if (hosts.isEmpty) hosts.addAll(const ['dramamu.lk21.de', 'vip.lk21online.de']);

    for (final h in {...hosts}) {
      try {
        final res = await _dio.get<dynamic>('https://$h/latest');
        final code = res.statusCode ?? 0;
        final body = _str(res.data);
        if (code != 200 || _isChallenge(code, body) || !body.contains('<article')) continue;
        final u = res.realUri;
        final base = '${u.scheme}://${u.host}';
        _rememberUrls(body);
        return _seriesBaseCache = base;
      } catch (_) {}
    }
    throw Exception('Server series sedang tidak bisa diakses, coba lagi nanti');
  }

  static String _str(Object? data) => data is String ? data : (data == null ? '' : '$data');

  static bool _isChallenge(int code, String body) =>
      code == 403 && (body.contains('Just a moment') || body.contains('challenge'));

  /// GET halaman LK21. Mengembalikan (html, alamat akhir).
  Future<(String, Uri)> _page(String url, {String? referer}) async {
    final res = await _dio.get<dynamic>(url, options: Options(headers: {'Referer': '${referer ?? _base}/'}));
    final code = res.statusCode ?? 0;
    final body = _str(res.data);
    if (_isChallenge(code, body)) {
      throw Exception('Server film sedang menolak akses, coba lagi nanti');
    }
    if (code == 404) throw Exception('Film tidak ditemukan');
    if (code >= 400) throw Exception('Server film bermasalah (kode $code)');
    _rememberUrls(body);
    return (body, res.realUri);
  }

  void _rememberUrls(String html) {
    final s = RegExp(r'''data-search_url=['"]([^'"]+)['"]''').firstMatch(html)?.group(1);
    if (s != null && s.startsWith('http')) _searchUrl = s.endsWith('/') ? s : '$s/';
    final t = RegExp(r'''data-thumbnail_url=['"]([^'"]+)['"]''').firstMatch(html)?.group(1);
    if (t != null && t.startsWith('http')) _thumbUrl = t.endsWith('/') ? t : '$t/';
  }

  static String _unescape(String s) => s
      .replaceAll('&amp;', '&')
      .replaceAll('&quot;', '"')
      .replaceAll('&#039;', "'")
      .replaceAll('&#39;', "'")
      .replaceAll('&#8217;', '’')
      .replaceAll('&#8211;', '–')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&nbsp;', ' ');

  static String _stripTags(String s) =>
      _unescape(s.replaceAll(RegExp(r'<[^>]+>'), ' ')).replaceAll(RegExp(r'\s+'), ' ').trim();

  static String? _yearOf(String slug) => RegExp(r'-(\d{4})$').firstMatch(slug)?.group(1);

  // ------------------------------------------------------------- daftar

  List<MbItem> _parseCards(String html, {bool series = false}) {
    final out = <MbItem>[];
    final seen = <String>{};
    for (final m in RegExp(r'<article\b[^>]*>(.*?)</article>', dotAll: true).allMatches(html)) {
      final a = m.group(1)!;
      // Hanya link relatif (serial dialihkan ke situs lain -> dilewati).
      final slug = RegExp(r'href="/([a-z0-9-]+)/?"').firstMatch(a)?.group(1);
      if (slug == null || !seen.add(slug)) continue;
      final title = RegExp(r'class="poster-title"[^>]*>(.*?)</h3>', dotAll: true).firstMatch(a)?.group(1) ??
          RegExp(r'<img[^>]+alt="([^"]+)"').firstMatch(a)?.group(1);
      final img = RegExp(r'<img[^>]+src="(https?://[^"]+)"').firstMatch(a)?.group(1);
      final rating = RegExp(r'itemprop="ratingValue">([^<]+)<').firstMatch(a)?.group(1)?.trim();
      final year = RegExp(r'class="year"[^>]*>(\d{4})<').firstMatch(a)?.group(1) ?? _yearOf(slug);
      out.add(MbItem(
        id: series ? '$kMbSeriesPrefix$slug' : slug,
        title: title == null ? slug : _stripTags(title),
        cover: img,
        rating: (rating == null || rating.isEmpty || rating == '0') ? null : rating,
        year: year,
        subjectType: series ? 2 : 1,
      ));
    }
    return out;
  }

  /// [category] (mis. 'genre/action') mengganti [sort] kalau diisi.
  Future<List<MbItem>> getMovies({int page = 1, MbSort sort = MbSort.recommend, String? category}) async {
    final c = category ?? sort.value;
    final path = page <= 1 ? '/$c' : '/$c/page/$page';
    final (html, _) = await _page('$_base$path');
    return _parseCards(html);
  }

  /// Daftar series (situs Nontondrama). [category] mis. 'populer', 'series/ongoing'.
  Future<List<MbItem>> getSeries({int page = 1, String category = 'populer'}) async {
    final base = await _seriesBase();
    final path = page <= 1 ? '/$category' : '/$category/page/$page';
    final (html, _) = await _page('$base$path', referer: base);
    return _parseCards(html, series: true);
  }

  /// Semua episode sebuah judul serial ([showId] = `tv_<slug>`).
  Future<List<MbEpisode>> getSeriesEpisodes(String showId) async {
    final d = await getDetail(showId);
    if (d.episodes.isEmpty) throw Exception('Episode series ini belum tersedia');
    return d.episodes;
  }

  // ------------------------------------------------------------- cari

  /// [series] true = hanya series, false = hanya film.
  Future<List<MbItem>> search(String query, {bool series = false}) async {
    final q = query.trim();
    if (q.isEmpty) return const [];
    if (_searchUrl == null) await _page('$_base/latest'); // ambil data-search_url
    final su = _searchUrl;
    if (su == null) throw Exception('Pencarian film belum tersedia');

    Future<Map<String, dynamic>?> fetch(int p) async {
      try {
        final res = await _dio.get<dynamic>(
          '${su}search.php',
          queryParameters: {'s': q, 'page': p},
          options: Options(headers: {'Referer': '$_base/', 'Origin': _base}),
        );
        final j = jsonDecode(_str(res.data));
        return j is Map ? Map<String, dynamic>.from(j) : null;
      } catch (_) {
        return null;
      }
    }

    final first = await fetch(1);
    if (first == null) throw Exception('Pencarian film gagal, coba lagi');
    final total = int.tryParse('${first['totalPages'] ?? first['total_pages'] ?? 1}') ?? 1;
    final pages = [first, if (total > 1) await fetch(2)];

    final thumb = _thumbUrl ?? '';
    final seen = <String>{};
    final out = <MbItem>[];
    for (final p in pages) {
      final list = (p?['data'] ?? p?['items']);
      if (list is! List) continue;
      for (final e in list) {
        if (e is! Map) continue;
        final isSeries = '${e['type'] ?? 'movie'}' == 'series';
        if (isSeries != series) continue;
        final slug = '${e['slug'] ?? ''}'.trim();
        if (slug.isEmpty || !seen.add(slug)) continue;
        final poster = '${e['poster'] ?? ''}'.trim();
        final rating = '${e['rating'] ?? ''}'.trim();
        out.add(MbItem(
          id: isSeries ? '$kMbSeriesPrefix$slug' : slug,
          title: _unescape('${e['title'] ?? slug}')
              .replaceAll(RegExp(r'\s*-\s*Series\s*$', caseSensitive: false), '')
              .replaceAll(RegExp(r'\s*\(\d{4}\)\s*$'), ''),
          cover: poster.isEmpty ? null : (poster.startsWith('http') ? poster : '$thumb$poster'),
          rating: (rating.isEmpty || rating == '0') ? null : rating,
          year: '${e['year'] ?? ''}'.trim().isEmpty ? _yearOf(slug) : '${e['year']}',
          subjectType: isSeries ? 2 : 1,
        ));
      }
    }
    return out;
  }

  // ------------------------------------------------------------- detail

  final Map<String, String> _detailHtml = {}; // slug -> html (dipakai lagi untuk link video)

  Future<String> _detailPage(String slug) async {
    final cached = _detailHtml[slug];
    if (cached != null) return cached;
    if (isMbSeriesId(slug)) {
      final sb = await _seriesBase();
      final (html, _) = await _page('$sb/${Uri.encodeComponent(mbSeriesSlug(slug))}', referer: sb);
      if (_detailHtml.length > 20) _detailHtml.remove(_detailHtml.keys.first);
      _detailHtml[slug] = html;
      return html;
    }
    final base = Uri.parse(_base);
    final (html, finalUri) = await _page('$_base/${Uri.encodeComponent(slug)}');
    if (finalUri.host.isNotEmpty && finalUri.host != base.host) {
      throw Exception('Judul ini serial, belum didukung');
    }
    if (_detailHtml.length > 20) _detailHtml.remove(_detailHtml.keys.first);
    _detailHtml[slug] = html;
    return html;
  }

  static String? _meta(String html, String prop) {
    final v = RegExp('<meta[^>]+(?:property|name)="${RegExp.escape(prop)}"[^>]+content="([^"]*)"')
            .firstMatch(html)
            ?.group(1) ??
        RegExp('<meta[^>]+content="([^"]*)"[^>]+(?:property|name)="${RegExp.escape(prop)}"')
            .firstMatch(html)
            ?.group(1);
    final t = v == null ? null : _unescape(v).trim();
    return (t == null || t.isEmpty) ? null : t;
  }

  /// Node schema.org Movie dari ld+json (kalau ada).
  static Map<String, dynamic>? _ldMovie(String html) {
    for (final m in RegExp(r'<script type="application/ld\+json">(.*?)</script>', dotAll: true)
        .allMatches(html)) {
      try {
        final j = jsonDecode(m.group(1)!.trim());
        final nodes = <Object?>[
          if (j is Map && j['@graph'] is List) ...(j['@graph'] as List),
          if (j is List) ...j,
          if (j is Map) j,
        ];
        for (final n in nodes) {
          if (n is Map && '${n['@type']}'.contains('Movie')) return Map<String, dynamic>.from(n);
        }
      } catch (_) {}
    }
    return null;
  }

  static String? _isoDuration(Object? v) {
    final m = RegExp(r'PT(?:(\d+)H)?(?:(\d+)M)?').firstMatch('${v ?? ''}');
    if (m == null || (m.group(1) == null && m.group(2) == null)) return null;
    final h = int.tryParse(m.group(1) ?? '0') ?? 0;
    final mi = int.tryParse(m.group(2) ?? '0') ?? 0;
    return [if (h > 0) '${h}h', if (mi > 0) '${mi}m'].join(' ');
  }

  static Map<String, dynamic>? _jsonScript(String html, String id) {
    final m = RegExp('<script[^>]+id="${RegExp.escape(id)}"[^>]*>(.*?)</script>', dotAll: true).firstMatch(html);
    if (m == null) return null;
    try {
      final j = jsonDecode(m.group(1)!.trim());
      return j is Map ? Map<String, dynamic>.from(j) : null;
    } catch (_) {
      return null;
    }
  }

  /// Node ld+json bertipe [type] (TVSeries / TVEpisode).
  static Map<String, dynamic>? _ldOf(String html, String type) {
    for (final m in RegExp(r'<script type="application/ld\+json">(.*?)</script>', dotAll: true)
        .allMatches(html)) {
      try {
        final j = jsonDecode(m.group(1)!.trim());
        if (j is Map && '${j['@type']}' == type) return Map<String, dynamic>.from(j);
      } catch (_) {}
    }
    return null;
  }

  static int? _int(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');

  /// Detail judul serial ATAU episode (halaman episode juga memuat daftar episode).
  Future<MbDetail> _seriesDetail(String id) async {
    final html = await _detailPage(id);
    final info = _jsonScript(html, 'watch-history-data') ?? const <String, dynamic>{};
    final seasons = _jsonScript(html, 'season-data') ?? const <String, dynamic>{};
    final ep = _ldOf(html, 'TVEpisode');
    final show = _ldOf(html, 'TVSeries');
    final ld = ep ?? show;

    final episodes = <MbEpisode>[];
    final seen = <String>{};
    seasons.forEach((k, v) {
      if (v is! List) return;
      for (final e in v) {
        if (e is! Map) continue;
        final slug = '${e['slug'] ?? ''}'.trim();
        if (slug.isEmpty || !seen.add(slug)) continue;
        episodes.add(MbEpisode(
          id: '$kMbSeriesPrefix$slug',
          season: _int(e['s']) ?? int.tryParse(k) ?? 1,
          episode: _int(e['episode_no']) ?? episodes.length + 1,
          title: e['title'] == null ? null : _unescape('${e['title']}'),
        ));
      }
    });
    episodes.sort((a, b) => a.season != b.season ? a.season.compareTo(b.season) : a.episode.compareTo(b.episode));

    final showSlug = '${info['slug'] ?? ''}'.trim();
    final showId = showSlug.isNotEmpty ? '$kMbSeriesPrefix$showSlug' : mbSeriesShowIdOf(id);

    var title = '${info['title'] ?? ''}'.trim();
    if (title.isEmpty) {
      final part = ep?['partOfSeries'];
      title = (part is Map ? '${part['name'] ?? ''}' : '${show?['name'] ?? ''}')
          .replaceFirst(RegExp(r'^(Lk21\s+)?Nonton\s+', caseSensitive: false), '')
          .replaceFirst(RegExp(r'\s+Series\s+Sub Indo.*$', caseSensitive: false), '')
          .replaceFirst(RegExp(r'\s*\(\d{4}\)\s*$'), '')
          .trim();
    }
    title = _unescape(title);

    // Sinopsis asli ada di div.synopsis; deskripsi ld+json cuma kalimat SEO.
    final syn = RegExp(r'<div class="synopsis[^"]*"[^>]*>(.*?)</div>', dotAll: true).firstMatch(html)?.group(1);
    final synText = syn == null ? '' : _stripTags(syn);
    final desc = synText.length > 30 ? synText : (_meta(html, 'og:description') ?? ld?['description']?.toString());

    final img = ld?['image'];
    final cover = '${info['poster'] ?? ''}'.trim().isNotEmpty
        ? '${info['poster']}'.trim()
        : ((img is String ? img : (img is Map ? img['url']?.toString() : null)) ?? _meta(html, 'og:image'));

    final rating = '${info['rating'] ?? ''}'.trim();
    final g = ld?['genre'];
    final genre = g is List ? g.join(', ') : g?.toString();
    final year = '${info['year'] ?? ''}'.trim();

    final isEp = isMbSeriesEpisodeId(id);
    final epNo = isEp ? (_int(info['current_eps']) ?? _int(ep?['episodeNumber'])) : null;
    final sNo = isEp ? (_int(info['current_season']) ?? _int(ep?['seasonNumber'])) : null;
    final total = _int(info['total_eps']);

    return MbDetail(
      id: id,
      title: title.isEmpty ? mbSeriesSlug(showId) : title,
      description: desc == null ? null : _unescape(desc),
      releaseDate: year.isNotEmpty ? year : _yearOf(mbSeriesSlug(showId)),
      duration: total != null && total > 0 ? '$total Episode' : null,
      rating: (rating.isEmpty || rating == '0') ? null : rating,
      genre: (genre == null || genre.isEmpty) ? null : genre,
      cover: cover,
      subjectType: 2,
      showId: showId,
      seasonNo: sNo,
      episodeNo: epNo,
      episodes: episodes,
    );
  }

  Future<MbDetail> getDetail(String id) async {
    if (isMbSeriesId(id)) return _seriesDetail(id);
    final html = await _detailPage(id);
    final ld = _ldMovie(html);

    var title = ld?['name']?.toString();
    if (title == null || title.isEmpty) {
      final h1 = RegExp(r'<h1[^>]*>(.*?)</h1>', dotAll: true).firstMatch(html)?.group(1);
      title = h1 == null ? null : _stripTags(h1);
    }
    if (title == null || title.isEmpty) {
      final og = _meta(html, 'og:title') ?? '';
      title = RegExp(r'Nonton (.+?) Sub Indo').firstMatch(og)?.group(1) ?? og;
    }
    title = title
        .replaceFirst(RegExp(r'^(Lk21\s+)?Nonton\s+', caseSensitive: false), '')
        .replaceFirst(RegExp(r'\s+Sub Indo.*$', caseSensitive: false), '')
        .replaceFirst(RegExp(r'\s*\(\d{4}\)\s*$'), '')
        .trim();

    final ldDesc = ld?['description']?.toString();
    final itemDesc = RegExp(r'itemprop="description"[^>]*>(.*?)</', dotAll: true).firstMatch(html)?.group(1);
    final desc = (ldDesc != null && ldDesc.trim().length > 30)
        ? _unescape(ldDesc.trim())
        : (itemDesc != null && _stripTags(itemDesc).length > 30)
            ? _stripTags(itemDesc)
            : (_meta(html, 'og:description') ?? _meta(html, 'description'));

    final img = ld?['image'];
    final cover = (img is String ? img : (img is Map ? img['url']?.toString() : null)) ??
        _meta(html, 'og:image');

    final agg = ld?['aggregateRating'];
    final rating = agg is Map ? agg['ratingValue']?.toString() : null;

    final g = ld?['genre'];
    final genre = g is List ? g.join(', ') : g?.toString();

    final date = ld?['datePublished']?.toString() ?? _yearOf(id);

    return MbDetail(
      id: id,
      title: title.isEmpty ? id : title,
      description: desc,
      releaseDate: date,
      duration: _isoDuration(ld?['duration']),
      rating: (rating == null || rating == '0') ? null : rating,
      genre: (genre == null || genre.isEmpty) ? null : genre,
      cover: cover,
      subjectType: 1,
    );
  }

  // ------------------------------------------------------------- video

  /// Link m3u8 lewat server "p2p" (hydrax terenkripsi, cast belum didukung).
  /// Untuk series, [id] harus id EPISODE (halaman judul serial tidak punya video).
  Future<List<MbStream>> getStreams(String id, {String? detailPath}) async {
    if (isMbSeriesShowId(id)) throw Exception('Pilih episode dulu');
    final html = await _detailPage(id);
    final m = RegExp(r'(https?://[^"/\s]+)/iframe3/p2p/([A-Za-z0-9_-]+)').firstMatch(html);
    if (m == null) {
      throw Exception(isMbSeriesId(id) ? 'Episode ini belum bisa diputar' : 'Film ini belum bisa diputar di Zenime');
    }
    final nodeOrigin = m.group(1)!;
    final nodeId = m.group(2)!;

    // 1. videonode api.php -> embedUrl
    final r1 = await _dio.post<dynamic>(
      '$nodeOrigin/api.php',
      data: 'host=p2p&id=${Uri.encodeQueryComponent(nodeId)}',
      options: Options(
        contentType: Headers.formUrlEncodedContentType,
        headers: {'Referer': '$nodeOrigin/iframe3/p2p/$nodeId', 'Origin': nodeOrigin},
      ),
    );
    final b1 = _str(r1.data);
    if (_isChallenge(r1.statusCode ?? 0, b1)) {
      throw Exception('Server video sedang menolak akses, coba lagi nanti');
    }
    String? embed;
    try {
      final j = jsonDecode(b1);
      if (j is Map) embed = j['embedUrl']?.toString();
    } catch (_) {}
    if (embed == null || embed.isEmpty) throw Exception('Link video tidak ditemukan');

    // 2. playcdn /verify/{slug} -> fileUrl (m3u8)
    final eu = Uri.parse(embed);
    final segs = eu.pathSegments.where((s) => s.isNotEmpty).toList();
    if (segs.isEmpty) throw Exception('Link video tidak dikenali');
    final origin = '${eu.scheme}://${eu.host}';
    final r2 = await _dio.get<dynamic>(
      '$origin/verify/${segs.last}',
      options: Options(headers: {'Referer': embed, 'X-Requested-With': 'XMLHttpRequest'}),
    );
    String? file;
    try {
      final j = jsonDecode(_str(r2.data));
      if (j is Map && '${j['status']}' == 'success') file = j['fileUrl']?.toString();
    } catch (_) {}
    if (file == null || file.isEmpty) throw Exception('Video belum tersedia, coba lagi nanti');

    final headers = <String, String>{'User-Agent': _ua, 'Referer': '$origin/'};
    MovieBoxNetwork.rememberHeaders(file, headers);
    return [
      MbStream(
        url: file,
        quality: 'HD',
        qualityValue: 720,
        format: 'HLS',
        codec: 'h264',
        source: 'LK21',
        headers: headers,
      ),
    ];
  }

  /// LK21 memakai subtitle yang sudah menempel di video.
  Future<List<MbCaption>> getCaptions(String id) async => const [];

  /// Isi file subtitle (SRT/VTT).
  Future<String> fetchSubtitle(String url) async {
    final res = await _subDio.get<List<int>>(url);
    return utf8.decode(res.data ?? const [], allowMalformed: true);
  }
}

final movieBoxRepositoryProvider = Provider<MovieBoxRepository>(
  (ref) => MovieBoxRepository(MovieBoxNetwork.createSubtitleDio()),
);
