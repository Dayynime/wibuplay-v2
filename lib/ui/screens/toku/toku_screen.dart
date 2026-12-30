import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/error_message.dart';
import '../../../core/theme/app_colors.dart';
import '../../../data/repository/toku_repository.dart';
import '../../../providers.dart';
import '../../components/common_components.dart';
import '../../components/net_image.dart';
import '../../glass/glass.dart';
import 'toku_widgets.dart';

/// Halaman Tokusatsu (sumber dari Remote Config). Beranda berupa hub: kartu
/// franchise (ikon sama dengan menu situs), lanjut nonton, Series Tayang,
/// Movie & Special, lalu daftar episode terbaru. Tab franchise berisi grid
/// series, tab Movie berisi semua movie.
class TokuScreen extends ConsumerStatefulWidget {
  const TokuScreen({
    super.key,
    required this.onBackClick,
    required this.onPostClick,
    required this.onSeriesClick,
  });

  final VoidCallback onBackClick;

  /// Buka episode / movie (slug postingan).
  final ValueChanged<String> onPostClick;

  /// Buka halaman series (kategori).
  final ValueChanged<TokuCategory> onSeriesClick;

  @override
  ConsumerState<TokuScreen> createState() => _TokuScreenState();
}

class _TokuScreenState extends ConsumerState<TokuScreen> {
  static const _tabs = ['Beranda', 'Kamen Rider', 'Super Sentai', 'Ultraman', 'Lainnya', 'Movie'];
  int _tab = 0;

  bool _searchOpen = false;
  final TextEditingController _search = TextEditingController();
  Timer? _debounce;
  String _query = '';

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _onSearch(String q) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 450), () {
      if (mounted) setState(() => _query = q.trim());
    });
  }

  void _closeSearch() {
    _debounce?.cancel();
    _search.clear();
    setState(() {
      _searchOpen = false;
      _query = '';
    });
  }

  @override
  Widget build(BuildContext context) {
    return GlassScaffold(
      backgroundColor: AppColors.backgroundDark,
      appBar: GlassAppBar(
        leading: IconButton(
          onPressed: _searchOpen ? _closeSearch : widget.onBackClick,
          icon: const Icon(Icons.arrow_back_rounded),
        ),
        title: _searchOpen
            ? TextField(
                controller: _search,
                autofocus: true,
                onChanged: _onSearch,
                textInputAction: TextInputAction.search,
                style: const TextStyle(color: AppColors.textWhite, fontSize: 15),
                cursorColor: AppColors.accentViolet,
                decoration: const InputDecoration(
                  border: InputBorder.none,
                  hintText: 'Cari judul tokusatsu…',
                  hintStyle: TextStyle(color: AppColors.textMuted),
                ),
              )
            : const Text('Tokusatsu', style: TextStyle(fontWeight: FontWeight.w800)),
        actions: [
          if (!_searchOpen)
            IconButton(
              tooltip: 'Cari',
              onPressed: () => setState(() => _searchOpen = true),
              icon: const Icon(Icons.search_rounded),
            )
          else if (_search.text.isNotEmpty)
            IconButton(
              tooltip: 'Hapus',
              onPressed: () {
                _search.clear();
                setState(() => _query = '');
              },
              icon: const Icon(Icons.close_rounded),
            ),
        ],
      ),
      body: _searchOpen && _query.isNotEmpty
          ? _PagedPostGrid(
              key: ValueKey('search-$_query'),
              load: (page) => ref.read(tokuRepositoryProvider).search(_query, page: page),
              onPostClick: widget.onPostClick,
              emptyText: 'Tidak ada hasil untuk "$_query"',
            )
          : Column(
              children: [
                SizedBox(
                  height: 52,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
                    itemCount: _tabs.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 8),
                    itemBuilder: (_, i) {
                      final sel = i == _tab;
                      final icon = i == 0
                          ? null
                          : (i == _tabs.length - 1 ? tokuMovieIcon : TokuFranchise.all[i - 1].icon);
                      return Material(
                        color: sel ? AppColors.accentViolet : AppColors.surfaceDark,
                        borderRadius: BorderRadius.circular(18),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: () => setState(() => _tab = i),
                          child: Padding(
                            padding: EdgeInsets.fromLTRB(icon == null ? 14 : 5, 5, 14, 5),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (icon != null) ...[
                                  ClipOval(child: SizedBox(width: 26, height: 26, child: NetImage(icon))),
                                  const SizedBox(width: 7),
                                ],
                                Text(
                                  _tabs[i],
                                  style: TextStyle(
                                    color: sel ? Colors.white : AppColors.textSecondary,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
                Expanded(child: _body()),
              ],
            ),
    );
  }

  Widget _body() {
    if (_tab == 0) {
      return _HomeTab(
        onPostClick: widget.onPostClick,
        onOpenTab: (i) => setState(() => _tab = i),
        onSearchTap: () => setState(() => _searchOpen = true),
      );
    }
    if (_tab == _tabs.length - 1) {
      return _PagedPostGrid(
        key: const ValueKey('movie'),
        load: (page) async {
          final repo = ref.read(tokuRepositoryProvider);
          final cat = await repo.categoryBySlug('movie');
          if (cat == null) return const <TokuPost>[];
          return repo.byCategory(cat.id, page: page, perPage: 21);
        },
        onPostClick: widget.onPostClick,
        emptyText: 'Belum ada movie',
      );
    }
    return _FranchiseTab(index: _tab - 1, onSeriesClick: widget.onSeriesClick);
  }
}

// ---------------------------------------------------------------- Beranda

class _HomeTab extends ConsumerWidget {
  const _HomeTab({required this.onPostClick, required this.onOpenTab, required this.onSearchTap});

  final ValueChanged<String> onPostClick;

  /// Pindah ke tab lain (1..4 franchise, 5 Movie).
  final ValueChanged<int> onOpenTab;
  final VoidCallback onSearchTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final home = ref.watch(tokuHomeProvider);
    final cats = ref.watch(tokuCategoriesProvider).valueOrNull;
    int? movieCount;
    for (final c in cats ?? const <TokuCategory>[]) {
      if (c.slug == 'movie') movieCount = c.count;
    }
    final history = ref.watch(localStoreProvider.select((s) => s.history));
    final seen = <String>{};
    final resume = [
      for (final h in history)
        if (h.episodeId.startsWith(kTokuEpisodePrefixHome) && seen.add(h.movieId)) h,
    ]..sort((a, b) => b.lastWatchedTime.compareTo(a.lastWatchedTime));

    Widget franchise(int i) {
      final f = TokuFranchise.all[i];
      final n = ref.watch(tokuFranchiseSeriesProvider(i)).valueOrNull?.length;
      return TokuFranchiseTile(
        label: f.label,
        subtitle: n == null ? 'Series' : '$n series',
        icon: f.icon,
        color: Color(f.color),
        onTap: () => onOpenTab(i + 1),
      );
    }

    Widget row(String title, List<TokuPost> list, {VoidCallback? onMore}) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SectionHeader(title: title, actionText: onMore == null ? null : 'Lihat semua', onActionClick: onMore),
            const SizedBox(height: 8),
            SizedBox(
              height: 214,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: list.length,
                separatorBuilder: (_, __) => const SizedBox(width: 10),
                itemBuilder: (_, i) => TokuPosterCard(
                  post: list[i],
                  width: 108,
                  onTap: () => onPostClick(list[i].slug),
                ),
              ),
            ),
            const SizedBox(height: 14),
          ],
        );

    return _PagedPostGrid(
      asList: true,
      load: (page) => ref.read(tokuRepositoryProvider).latest(page: page),
      onPostClick: onPostClick,
      emptyText: 'Belum ada postingan',
      onRefresh: () async => ref.invalidate(tokuHomeProvider),
      header: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: Material(
            color: AppColors.surfaceDark,
            borderRadius: BorderRadius.circular(14),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onSearchTap,
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                child: Row(
                  children: [
                    Icon(Icons.search_rounded, color: AppColors.textMuted, size: 20),
                    SizedBox(width: 10),
                    Text('Cari series atau movie…', style: TextStyle(color: AppColors.textMuted, fontSize: 14)),
                  ],
                ),
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(
            children: [
              Row(children: [Expanded(child: franchise(0)), const SizedBox(width: 10), Expanded(child: franchise(1))]),
              const SizedBox(height: 10),
              Row(children: [Expanded(child: franchise(2)), const SizedBox(width: 10), Expanded(child: franchise(3))]),
              const SizedBox(height: 10),
              TokuFranchiseTile(
                wide: true,
                label: 'Movie & Special',
                subtitle: movieCount == null ? 'Semua movie' : '$movieCount judul',
                icon: tokuMovieIcon,
                color: const Color(0xFF4A3A7A),
                onTap: () => onOpenTab(5),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        if (resume.isNotEmpty) ...[
          const SectionHeader(title: 'Lanjut Nonton'),
          const SizedBox(height: 8),
          SizedBox(
            height: 82,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: resume.length.clamp(0, 12).toInt(),
              separatorBuilder: (_, __) => const SizedBox(width: 10),
              itemBuilder: (_, i) {
                final h = resume[i];
                final p = h.durationMs <= 0 ? 0.0 : (h.playbackPositionMs / h.durationMs).clamp(0.0, 1.0).toDouble();
                return Material(
                  color: AppColors.surfaceDark,
                  borderRadius: BorderRadius.circular(12),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => onPostClick(h.episodeId.substring(kTokuEpisodePrefixHome.length)),
                    child: SizedBox(
                      width: 236,
                      child: Padding(
                        padding: const EdgeInsets.all(8),
                        child: Row(
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: SizedBox(
                                width: 46,
                                height: 66,
                                child: ColoredBox(
                                  color: AppColors.surfaceVariantDark,
                                  child: h.moviePoster.isEmpty ? const SizedBox.expand() : NetImage(h.moviePoster),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    h.movieTitle,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(color: AppColors.textWhite, fontSize: 13, fontWeight: FontWeight.w700),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(h.episodeTitle, style: const TextStyle(color: AppColors.textMuted, fontSize: 11.5)),
                                  const SizedBox(height: 8),
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(2),
                                    child: LinearProgressIndicator(
                                      value: p,
                                      minHeight: 3,
                                      color: AppColors.accentViolet,
                                      backgroundColor: AppColors.surfaceElevated,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 16),
        ],
        home.when(
          loading: () => const Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: CircularProgressIndicator(color: AppColors.accentViolet)),
          ),
          error: (e, _) => Padding(
            padding: const EdgeInsets.all(16),
            child: ErrorState(
              message: errorMessage(e, 'Gagal memuat beranda tokusatsu.'),
              onRetry: () => ref.invalidate(tokuHomeProvider),
            ),
          ),
          data: (h) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (h.airing.isNotEmpty) row('Series Tayang', h.airing),
              if (h.specials.isNotEmpty) row('Movie & Special', h.specials, onMore: () => onOpenTab(5)),
            ],
          ),
        ),
        const SectionHeader(title: 'Episode Terbaru'),
        const SizedBox(height: 4),
      ],
    );
  }
}

/// Sama dengan `kTokuEpisodePrefix` di player (disalin supaya tidak impor melingkar).
const kTokuEpisodePrefixHome = 'toku:';

// ---------------------------------------------------------------- Franchise

class _FranchiseTab extends ConsumerWidget {
  const _FranchiseTab({required this.index, required this.onSeriesClick});

  final int index;
  final ValueChanged<TokuCategory> onSeriesClick;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(tokuFranchiseSeriesProvider(index));
    return async.when(
      loading: () => const Center(child: CircularProgressIndicator(color: AppColors.accentViolet)),
      error: (e, _) => Center(
        child: ErrorState(
          message: errorMessage(e, 'Gagal memuat daftar series.'),
          onRetry: () => ref.invalidate(tokuCategoriesProvider),
        ),
      ),
      data: (list) {
        if (list.isEmpty) {
          return const Center(
            child: Text('Belum ada series', style: TextStyle(color: AppColors.textSecondary)),
          );
        }
        return GridView.builder(
          padding: EdgeInsets.fromLTRB(16, 4, 16, 24 + MediaQuery.paddingOf(context).bottom),
          gridDelegate: tokuSeriesGridDelegate,
          itemCount: list.length,
          itemBuilder: (_, i) => TokuSeriesCard(
            category: list[i],
            onTap: () => onSeriesClick(list[i]),
          ),
        );
      },
    );
  }
}

// ---------------------------------------------------------------- Grid bertahap

/// Grid poster dengan muat-otomatis saat di-scroll ke bawah.
class _PagedPostGrid extends StatefulWidget {
  const _PagedPostGrid({
    super.key,
    required this.load,
    required this.onPostClick,
    required this.emptyText,
    this.header = const [],
    this.onRefresh,
    this.asList = false,
  });

  /// true = baris episode (TokuEpisodeRow), false = grid poster.
  final bool asList;

  final Future<List<TokuPost>> Function(int page) load;
  final ValueChanged<String> onPostClick;
  final String emptyText;
  final List<Widget> header;
  final Future<void> Function()? onRefresh;

  @override
  State<_PagedPostGrid> createState() => _PagedPostGridState();
}

class _PagedPostGridState extends State<_PagedPostGrid> {
  final List<TokuPost> _items = [];
  final ScrollController _scroll = ScrollController();
  int _page = 0;
  bool _loading = false;
  bool _hasMore = true;
  String? _error;
  int _gen = 0;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.position.pixels > _scroll.position.maxScrollExtent - 700) _more();
    });
    _more();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _more() async {
    if (_loading || !_hasMore) return;
    final gen = _gen;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await widget.load(_page + 1);
      if (!mounted || gen != _gen) return;
      final seen = _items.map((e) => e.slug).toSet();
      setState(() {
        _page++;
        _items.addAll(list.where((e) => seen.add(e.slug)));
        _hasMore = list.isNotEmpty;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || gen != _gen) return;
      setState(() {
        _loading = false;
        _error = errorMessage(e, 'Gagal memuat daftar.');
      });
    }
  }

  Future<void> _refresh() async {
    _gen++;
    setState(() {
      _items.clear();
      _page = 0;
      _hasMore = true;
      _loading = false;
    });
    await widget.onRefresh?.call();
    await _more();
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    return RefreshIndicator(
      color: AppColors.accentViolet,
      onRefresh: _refresh,
      child: CustomScrollView(
        controller: _scroll,
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          if (widget.header.isNotEmpty)
            SliverToBoxAdapter(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: widget.header),
            ),
          if (widget.asList)
            SliverList(
              delegate: SliverChildBuilderDelegate(
                (_, i) => TokuEpisodeRow(
                  post: _items[i],
                  onTap: () => widget.onPostClick(_items[i].slug),
                ),
                childCount: _items.length,
              ),
            )
          else
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            sliver: SliverGrid(
              gridDelegate: tokuGridDelegate,
              delegate: SliverChildBuilderDelegate(
                (_, i) => TokuPosterCard(
                  post: _items[i],
                  onTap: () => widget.onPostClick(_items[i].slug),
                ),
                childCount: _items.length,
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.fromLTRB(16, 16, 16, 24 + bottom),
              child: _loading
                  ? const Center(child: CircularProgressIndicator(color: AppColors.accentViolet))
                  : _error != null
                      ? ErrorState(message: _error!, onRetry: _more)
                      : (_items.isEmpty && !_hasMore)
                          ? Center(
                              child: Text(widget.emptyText, style: const TextStyle(color: AppColors.textSecondary)),
                            )
                          : const SizedBox.shrink(),
            ),
          ),
        ],
      ),
    );
  }
}
