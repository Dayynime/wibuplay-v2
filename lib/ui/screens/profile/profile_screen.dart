import 'dart:ui' show ImageFilter;

import 'profile_card.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../components/user_name_text.dart';
import '../../components/rarity_chip.dart';
import '../../../core/error_message.dart';
import '../../../core/firebase_config.dart';
import '../../../core/gif_quota.dart';
import '../../../core/image_prep.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../data/local/entities.dart';
import '../../../data/models/chat_models.dart';
import '../../../data/models/comment_models.dart';
import '../../../data/repository/profile_image_uploader.dart';
import '../../../providers.dart';
import '../../app_routes.dart';
import '../../components/cards.dart';
import '../../components/common_components.dart';
import '../../components/profile_badges.dart';
import '../../components/net_image.dart';
import '../../components/role_badges.dart';
import '../auth/login_screen.dart';
import '../clan/clan_browse_screen.dart';
import '../clan/clan_screen.dart';
import '../tree/tree_screen.dart';
import 'image_crop_screen.dart';
import '../comments/comments_section.dart' show openCommentThreadFromProfile;
import 'my_xp_card.dart';
import 'profile_hud.dart';
import 'profile_timeline.dart';
import 'settings_screen.dart';
import '../comic/comic_profile_section.dart';
import '../xp/xp_leaderboard_screen.dart';
import 'profile_controller.dart';
import '../../components/avatar_frame.dart';
import '../../components/join_date_stat.dart';
import '../../../data/models/avatar_frame_models.dart';
import '../../glass/glass.dart';
import '../../components/clan_tag_badge.dart';
import '../../components/rank_emblem.dart';
import '../../components/profile_effect.dart' show ProfileEffectOverlay;
import '../../redesign/z_kit.dart';
import '../affinity/affinity_strip.dart';

/// Profil Saya ala Zenime: banner full-bleed menyatu dengan avatar, identitas
/// + cincin XP & pin level di avatar, tag clan di depan nama, role + pencapaian di bawahnya, stat row 4 kolom, tombol pill
/// Clan / Leaderboard, CTA Edit Profil, lalu tab Semua / Favorit / Komentar /
/// Riwayat / Pengaturan.
class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({
    super.key,
    required this.onAnimeClick,
    required this.onWatchEpisode,
  });

  final ValueChanged<String> onAnimeClick;
  final void Function(String movieId, String episodeId) onWatchEpisode;

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  static const List<String> _tabs = [
    'Semua',
    'Favorit',
    'Komentar',
    'Riwayat',
    'Timeline',
  ];

  int _selectedTab = 0;

  ProfileController get _controller => ref.read(profileControllerProvider);

  @override
  Widget build(BuildContext context) {
    final favorites = ref.watch(profileFavoritesProvider);
    final history = ref.watch(profileHistoryProvider);
    final authUser = ref.watch(authUserProvider).valueOrNull;
    final user = (authUser != null && FirebaseConfig.ready) ? authUser : null;

    final premium =
        user != null && (ref.watch(premiumProvider(user.uid)).valueOrNull ?? false);
    final profile = _zenimeProfile(user);
    final name = _resolvedName(user, profile.data, profile.loading);
    final avatarUrl = _resolvedAvatar(user, profile.data, profile.loading);

    // Material (bukan ColoredBox) supaya efek ripple InkWell tab terlihat.
    return Material(
      color: AppColors.backgroundDark,
      child: Stack(
        fit: StackFit.expand,
        children: [
          SingleChildScrollView(
            padding: const EdgeInsets.only(bottom: 135),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildHero(
                  user: user,
                  profile: profile.data,
                  name: name,
                  avatarUrl: avatarUrl,
                  premium: premium,
                  favorites: favorites,
                  history: history,
                ),
                const SizedBox(height: 8),
                _buildTabs(),
                const SizedBox(height: 16),
                _buildTabContent(favorites, history, user, premium, name, avatarUrl),
              ],
            ),
          ),
          // Efek profil menutupi seluruh layar, tidak ikut scroll.
          Positioned.fill(child: ProfileEffectOverlay(uid: user?.uid ?? '')),
        ],
      ),
    );
  }

  // ------------------------------------------------------------------- hero

  static bool _has(String? s) => s != null && s.isNotEmpty;

  /// Banner full-bleed + avatar + identitas + stat + tombol, satu kesatuan.
  /// Gambar banner otomatis mengikuti tinggi isi (Positioned.fill di Stack).
  Widget _buildHero({
    required User? user,
    required ChatProfile? profile,
    required String name,
    required String? avatarUrl,
    required bool premium,
    required List<FavoriteEntity> favorites,
    required List<WatchHistoryEntity> history,
  }) {
    final uid = user?.uid ?? '';

    // Banner: wallpaper banner (semua user) -> foto custom (khusus Premium)
    // -> poster favorit pertama -> poster riwayat pertama -> warna solid.
    final wpBanner = uid.isEmpty ? null : ref.watch(bannerWallpaperProvider(uid)).valueOrNull;
    String? backdrop = resolveProfileBanner(wallpaper: wpBanner, premium: premium, customUrl: profile?.bannerUrl);
    if (backdrop != null) {
      // sudah dipilih
    } else if (favorites.isNotEmpty && _has(favorites.first.posterUrl)) {
      backdrop = favorites.first.posterUrl;
    } else if (history.isNotEmpty && _has(history.first.moviePoster)) {
      backdrop = history.first.moviePoster;
    }

    final clanTag = uid.isEmpty ? null : ref.watch(userClanTagProvider(uid)).valueOrNull;
    final commentCount =
        uid.isEmpty ? 0 : (ref.watch(myCommentCountProvider(uid)).valueOrNull ?? 0);
    final uniqueAnime = history.map((h) => h.movieId).toSet().length;
    final topPad = MediaQuery.paddingOf(context).top;

    return Stack(
      children: [
        Positioned.fill(
          child: _has(backdrop)
              ? NetImage(backdrop!)
              : const ColoredBox(color: AppColors.surfaceVariantDark),
        ),
        const Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                // Gelap bertahap: banner tetap kelihatan di atas, teks jelas di bawah.
                stops: [0, 0.3, 0.62, 1],
                colors: [
                  Color(0x33000000),
                  Color(0x40000000),
                  Color(0xCC0B0E14),
                  AppColors.backgroundDark,
                ],
              ),
            ),
          ),
        ),
        Padding(
          padding: EdgeInsets.only(top: topPad + 28, bottom: 20),
          child: Column(
            children: [
              ProfileHeroAvatar(
                uid: uid,
                url: avatarUrl,
                seed: uid.isEmpty ? name : uid,
                label: name,
                showXpRing: true,
              ),
              const SizedBox(height: 10),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    if (_has(clanTag)) ...[
                      Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: ClanTagBadge(text: clanTag!, nameTag: true, height: 20),
                      ),
                      const SizedBox(width: 6),
                    ],
                    // Nama selalu putih (dulu Premium bergradien emas).
                    Flexible(
                      child: UserNameText(
                        uid: uid,
                        name: name,
                        style: ZFont.display(size: 24, height: 1.1).copyWith(color: AppColors.textWhite),
                        decoScale: .64,
                      ),
                    ),
                    // Badge role (Developer, dll.) di kanan nama.
                    if (uid.isNotEmpty) ...[
                      const SizedBox(width: 6),
                      Padding(
                        padding: const EdgeInsets.only(bottom: 2),
                        child: RoleBadge(firebaseUid: uid, height: 22, rounded: true),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 10),
              // Baris kedua: nama clan, ID + centang, jumlah teman.
              if (uid.isNotEmpty)
                ProfileMetaRow(uid: uid, userNumber: profile?.userNumber, premium: premium),
              // Bio langsung di bawah baris meta (satu baris + "selengkapnya").
              if (uid.isNotEmpty) ProfileBioInline(uid: uid),
              const SizedBox(height: 18),
              // Kartu statistik bergaya HUD.
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: HudCard(
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 12),
                  child: Row(
                    children: [
                      JoinDateStat(firebaseUid: uid, fallback: user?.metadata.creationTime?.toLocal()),
                      _statDivider(),
                      _stat(uniqueAnime, 'Anime Ditonton', Icons.live_tv_rounded),
                      _statDivider(),
                      _stat(history.length, 'Episode', Icons.layers_rounded),
                      _statDivider(),
                      _stat(commentCount, 'Komentar', Icons.chat_bubble_outline_rounded),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 10),
              // Kartu Level (tap = buka leaderboard).
              if (uid.isNotEmpty) ...[
                MyXpCard(firebaseUid: uid),
                const SizedBox(height: 10),
                // Rank & Afinitas berdampingan.
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    children: [
                      Expanded(flex: 23, child: ProfileRankCard(uid: uid, compact: true)),
                      const SizedBox(width: 8),
                      Expanded(flex: 20, child: AffinityStrip(uid: uid, name: name, compact: true)),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
              ],
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: HudMenuCard(
                  items: [
                    HudMenuItem(
                      icon: Icons.groups,
                      label: 'Clan',
                      color: const Color(0xFFC9CED8),
                      onTap: () => Navigator.of(context)
                          .push<void>(fadeRoute(const ClanBrowseScreen())),
                    ),
                    HudMenuItem(
                      icon: Icons.park_rounded,
                      label: 'Pohon',
                      color: const Color(0xFF4ADE80),
                      onTap: () => user == null
                          ? _openLogin()
                          : Navigator.of(context).push<void>(fadeRoute(const TreeScreen())),
                    ),
                    HudMenuItem(
                      icon: Icons.leaderboard,
                      label: 'Leaderboard',
                      color: AppColors.accentViolet,
                      onTap: () => Navigator.of(context)
                          .push<void>(fadeRoute(const XpLeaderboardScreen())),
                    ),
                  ],
                ),
              ),
              // Edit Profil, Teman, dan Wallpaper Komentar dipindah ke Pengaturan
              // (ikon gear kanan atas). Di sini cuma tombol Masuk saat belum login.
              if (user == null) ...[
                const SizedBox(height: 14),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: FilledButton.icon(
                      onPressed: _openLogin,
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.accentViolet,
                        shape: const StadiumBorder(),
                      ),
                      icon: const Icon(Icons.login, size: 18),
                      label: const Text('Masuk', style: TextStyle(fontWeight: FontWeight.w700)),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        // Badge rarity kalau banner berasal dari wallpaper komentar
        // (kiri atas, sejajar tombol pengaturan; tidak menutupi avatar).
        // Kiri atas: badge rarity banner, lalu gelembung Top Giver / Top XP.
        Positioned(
          top: topPad + 20,
          left: 16,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (wpBanner != null) ...[
                BannerRarityBadge(rarity: wpBanner.rarity),
                const SizedBox(height: 8),
              ],
              ProfileRankBubble(uid: uid, maxWidth: profileRankBubbleMaxWidth(context)),
            ],
          ),
        ),
        // Kartu profil (simpan / bagikan sebagai gambar).
        if (uid.isNotEmpty)
          Positioned(
            top: topPad + 8,
            right: 64,
            child: Material(
              color: const Color(0x59000000),
              shape: const CircleBorder(),
              child: IconButton(
                onPressed: () => showProfileCard(
                  context,
                  uid: uid,
                  favorites: favorites,
                  animeCount: uniqueAnime,
                  episodeCount: history.length,
                ),
                tooltip: 'Kartu profil',
                icon: const Icon(Icons.badge_outlined, color: Colors.white),
              ),
            ),
          ),
        Positioned(
          top: topPad + 8,
          right: 12,
          child: Material(
            color: const Color(0x59000000),
            shape: const CircleBorder(),
            child: IconButton(
              onPressed: () => Navigator.of(context)
                  .push<void>(fadeRoute(const ProfileSettingsScreen())),
              tooltip: 'Pengaturan',
              icon: const Icon(Icons.settings_outlined, color: Colors.white),
            ),
          ),
        ),
      ],
    );
  }

  Widget _stat(int value, String label, [IconData? icon]) {
    return Expanded(
      child: Column(
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 15, color: AppColors.accentViolet),
                const SizedBox(width: 4),
              ],
              TweenAnimationBuilder<int>(
                tween: IntTween(begin: 0, end: value),
                duration: const Duration(milliseconds: 1200),
                builder: (context, v, _) => Text('$v', style: ZFont.display(size: 20, height: 1.1)),
              ),
            ],
          ),
          const SizedBox(height: 3),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.textMuted, fontSize: 11, fontWeight: FontWeight.w500),
          ),
        ],
      ),
    );
  }

  Widget _statDivider() => Container(width: 1, height: 28, color: const Color(0x14FFFFFF));

  // -------------------------------------------------------------------- tab

  /// Tab bergaya segmented (redesain Samudra): indikator pill yang bergeser
  /// halus ke tab terpilih.
  Widget _buildTabs() {
    return ProfileUnderlineTabs(
      tabs: _tabs,
      selected: _selectedTab,
      onChanged: (i) => setState(() => _selectedTab = i),
    );
  }

  Widget _buildTabContent(
    List<FavoriteEntity> favorites,
    List<WatchHistoryEntity> history,
    User? user,
    bool premium,
    String name,
    String? avatarUrl,
  ) {
    switch (_selectedTab) {
      case 0:
        return _buildAll(user, premium, name, avatarUrl, history);
      case 1:
        return _buildFavorites(favorites);
      case 2:
        return _buildComments(user, premium, name, avatarUrl);
      case 4:
        return _buildTimeline(history, user);
      default:
        return _buildHistory(history, user, premium, name, avatarUrl);
    }
  }

  // ------------------------------------------------------------------ semua

  /// Tab Semua: gabungan komentar + riwayat tontonan, urut dari yang terbaru.
  Widget _buildAll(
    User? user,
    bool premium,
    String name,
    String? avatarUrl,
    List<WatchHistoryEntity> history,
  ) {
    final commentsAsync = user == null ? null : ref.watch(myCommentsProvider(user.uid));
    final comments = commentsAsync?.valueOrNull ?? const <EpisodeComment>[];
    final loadingComments = commentsAsync?.isLoading == true && comments.isEmpty;

    // (waktu, widget) lalu diurutkan terbaru dulu.
    final entries = <(DateTime, Widget)>[];
    for (final h in history) {
      entries.add((
        DateTime.fromMillisecondsSinceEpoch(h.lastWatchedTime),
        ProfileWatchHistoryRow(
          key: ValueKey('h-${h.id}'),
          history: h,
          firebaseUid: user?.uid ?? '',
          username: name,
          avatarUrl: avatarUrl,
          isPremium: premium,
          onPlay: () => widget.onWatchEpisode(h.movieId, h.episodeId),
          onDelete: () => _controller.deleteHistory(h.id),
        ),
      ));
    }
    if (user != null) {
      for (final c in comments) {
        entries.add((
          c.time ?? DateTime.fromMillisecondsSinceEpoch(0),
          ProfileCommentFeedRow(
            key: ValueKey('c-${c.id}'),
            item: c,
            firebaseUid: user.uid,
            username: name,
            avatarUrl: avatarUrl,
            isPremium: premium,
            onTap: () => openCommentThreadFromProfile(context, c),
          ),
        ));
      }
    }
    entries.sort((x, y) => y.$1.compareTo(x.$1));
    final shown = entries.take(40).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (user == null) ...[
          ProfileInfoCard(
            text: 'Masuk pakai akun Zenime buat dapat Level, Clan, dan Chat Global',
            action: 'Masuk',
            onTap: _openLogin,
          ),
          const SizedBox(height: 8),
        ],
        const ProfileSectionHeader(icon: Icons.dynamic_feed, title: 'Aktivitas Terbaru'),
        if (shown.isEmpty && loadingComments)
          const SizedBox(
            height: 130,
            child: Center(
              child: SizedBox(
                width: 28,
                height: 28,
                child: CircularProgressIndicator(strokeWidth: 3, color: AppColors.accentViolet),
              ),
            ),
          )
        else if (shown.isEmpty)
          const ProfileEmptyBox(text: 'Belum ada aktivitas. Mulai nonton atau komentar, yuk!')
        else
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              children: [
                for (var i = 0; i < shown.length; i++) ...[
                  shown[i].$2,
                  if (i != shown.length - 1) const SizedBox(height: 22),
                ],
              ],
            ),
          ),
      ],
    );
  }

  // --------------------------------------------------------------- timeline

  /// Tab Timeline: nonton + komentar, urut terbaru, dikelompokkan per hari.
  Widget _buildTimeline(List<WatchHistoryEntity> history, User? user) {
    final commentsAsync = user == null ? null : ref.watch(myCommentsProvider(user.uid));
    final comments = commentsAsync?.valueOrNull ?? const <EpisodeComment>[];
    final loading = commentsAsync?.isLoading == true && comments.isEmpty;

    final entries = <TimelineEntry>[];
    for (final h in history) {
      entries.add(TimelineEntry(
        time: DateTime.fromMillisecondsSinceEpoch(h.lastWatchedTime),
        kind: TimelineKind.watch,
        title: h.movieTitle,
        subtitle: h.episodeTitle.isNotEmpty ? h.episodeTitle : 'Episode ${h.episodeIndex}',
        posterUrl: h.moviePoster,
        progress: h.progressFraction,
        onTap: () => widget.onWatchEpisode(h.movieId, h.episodeId),
      ));
    }
    for (final c in comments) {
      final t = c.time;
      if (t == null) continue;
      final ep = (c.episodeIndex ?? '').isNotEmpty ? 'Ep ${c.episodeIndex} · ' : '';
      entries.add(TimelineEntry(
        time: t,
        kind: TimelineKind.comment,
        title: (c.animeTitle ?? '').isNotEmpty ? c.animeTitle! : 'Komentar',
        subtitle: '$ep${c.comment}',
        posterUrl: c.animePosterUrl,
        onTap: () => openCommentThreadFromProfile(context, c),
      ));
    }
    entries.sort((a, b) => b.time.compareTo(a.time));
    final shown = entries.take(60).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const ProfileSectionHeader(icon: Icons.timeline, title: 'Timeline'),
        if (shown.isEmpty && loading)
          const SizedBox(
            height: 130,
            child: Center(
              child: SizedBox(
                width: 28,
                height: 28,
                child: CircularProgressIndicator(strokeWidth: 3, color: AppColors.accentViolet),
              ),
            ),
          )
        else if (shown.isEmpty)
          const ProfileEmptyBox(text: 'Belum ada jejak. Mulai nonton atau komentar, yuk!')
        else
          ProfileTimeline(entries: shown),
      ],
    );
  }

  // ---------------------------------------------------------------- favorit

  Widget _buildFavorites(List<FavoriteEntity> favorites) {
    final anime = favorites.where((f) => !f.isDonghua && !f.isFilm).toList();
    final donghua = favorites.where((f) => f.isDonghua).toList();
    final films = favorites.where((f) => f.isFilm).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ProfileSectionHeader(
          icon: Icons.favorite,
          title: 'Anime Favorit',
          trailing: anime.isEmpty ? null : '${anime.length} Anime',
        ),
        if (anime.isEmpty)
          const ProfileEmptyBox(text: 'Belum ada anime favorit.')
        else
          _favoriteRow(anime),
        if (donghua.isNotEmpty) ...[
          const SizedBox(height: 8),
          ProfileSectionHeader(
            icon: Icons.movie_filter_rounded,
            title: 'Donghua Favorit',
            trailing: '${donghua.length} Donghua',
          ),
          _favoriteRow(donghua),
        ],
        if (films.isNotEmpty) ...[
          const SizedBox(height: 8),
          ProfileSectionHeader(
            icon: Icons.movie_rounded,
            title: 'Film Favorit',
            trailing: '${films.length} Film',
          ),
          _favoriteRow(films),
        ],
        const ComicFavoritesBlock(),
      ],
    );
  }

  Widget _favoriteRow(List<FavoriteEntity> list) {
    const double cardW = 120;
    return SizedBox(
      height: cardW * 1.5 + 62,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: list.length,
        separatorBuilder: (_, __) => const SizedBox(width: 12),
        itemBuilder: (context, i) {
          final fav = list[i];
          return SizedBox(
            width: cardW,
            child: Stack(
              key: ValueKey(fav.id),
              children: [
                AnimePosterCard(
                  anime: fav.toAnimeItem(),
                  width: cardW,
                  onTap: () => (fav.isDonghua || fav.isFilm) ? openFavorite(context, fav) : widget.onAnimeClick(fav.id),
                ),
                // Tombol hapus favorit (kiri atas poster).
                Positioned(
                  top: 6,
                  left: 6,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => _confirmRemoveFavorite(fav),
                    child: Container(
                      width: 28,
                      height: 28,
                      decoration: const BoxDecoration(
                        color: Color(0xB30B0E14),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.delete_outline,
                        color: AppColors.errorRed,
                        size: 17,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _confirmRemoveFavorite(FavoriteEntity fav) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surfaceDark,
        surfaceTintColor: Colors.transparent,
        title: const Text(
          'Hapus dari Favorit?',
          style: TextStyle(color: AppColors.textWhite),
        ),
        content: Text(
          '"${fav.title}" akan dihapus dari daftar favoritmu.',
          style: const TextStyle(color: AppColors.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Batal', style: TextStyle(color: AppColors.textSecondary)),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: FilledButton.styleFrom(backgroundColor: AppColors.errorRed),
            child: const Text('Hapus', style: TextStyle(color: AppColors.textWhite)),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await _controller.removeFavorite(fav.id);
    }
  }

  // --------------------------------------------------------------- komentar

  Widget _buildComments(User? user, bool premium, String name, String? avatarUrl) {
    Widget body;
    if (user == null) {
      body = const ProfileEmptyBox(text: 'Masuk untuk melihat komentarmu.');
    } else {
      final async = ref.watch(myCommentsProvider(user.uid));
      body = async.when(
        loading: () => const SizedBox(
          height: 130,
          child: Center(
            child: SizedBox(
              width: 28,
              height: 28,
              child: CircularProgressIndicator(
                strokeWidth: 3,
                color: AppColors.accentViolet,
              ),
            ),
          ),
        ),
        error: (e, _) => ProfileEmptyBox(text: errorMessage(e, 'Gagal memuat komentar')),
        data: (list) => list.isEmpty
            ? const ProfileEmptyBox(text: 'Belum pernah komentar di episode manapun.')
            : Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Column(
                  children: [
                    for (var i = 0; i < list.length; i++) ...[
                      ProfileCommentFeedRow(
                        item: list[i],
                        firebaseUid: user.uid,
                        username: name,
                        avatarUrl: avatarUrl,
                        isPremium: premium,
                        onTap: () => openCommentThreadFromProfile(context, list[i]),
                      ),
                      if (i != list.length - 1) const SizedBox(height: 22),
                    ],
                  ],
                ),
              ),
      );
    }
    final count = user == null
        ? 0
        : (ref.watch(myCommentsProvider(user.uid)).valueOrNull?.length ?? 0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ProfileSectionHeader(
          icon: Icons.chat,
          title: 'Komentar',
          trailing: count == 0 ? null : '$count Komentar',
        ),
        body,
      ],
    );
  }

  // --------------------------------------------------------------- riwayat

  Widget _buildHistory(
    List<WatchHistoryEntity> history,
    User? user,
    bool premium,
    String name,
    String? avatarUrl,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 8, 4),
          child: Row(
            children: [
              const Icon(Icons.history, color: AppColors.accentViolet, size: 20),
              const SizedBox(width: 8),
              const Text(
                'Riwayat Tontonan',
                style: TextStyle(
                  color: AppColors.textWhite,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const Spacer(),
              if (history.isNotEmpty)
                IconButton(
                  onPressed: _confirmClearHistory,
                  tooltip: 'Hapus Semua Riwayat',
                  icon: const Icon(Icons.delete_sweep, color: AppColors.accentViolet),
                ),
            ],
          ),
        ),
        if (history.isEmpty)
          const ProfileEmptyBox(text: 'Belum ada riwayat tontonan.')
        else
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Column(
              children: [
                for (var i = 0; i < history.length; i++) ...[
                  ProfileWatchHistoryRow(
                    key: ValueKey(history[i].id),
                    history: history[i],
                    firebaseUid: user?.uid ?? '',
                    username: name,
                    avatarUrl: avatarUrl,
                    isPremium: premium,
                    onPlay: () =>
                        widget.onWatchEpisode(history[i].movieId, history[i].episodeId),
                    onDelete: () => _controller.deleteHistory(history[i].id),
                  ),
                  if (i != history.length - 1) const SizedBox(height: 22),
                ],
              ],
            ),
          ),
        const ComicProgressBlock(),
      ],
    );
  }

  // ------------------------------------------------------------ pengaturan

  Future<void> _confirmClearHistory() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surfaceDark,
        surfaceTintColor: Colors.transparent,
        title: const Text(
          'Hapus Semua Riwayat?',
          style: TextStyle(color: AppColors.textWhite),
        ),
        content: const Text(
          'Semua riwayat tontonan dan posisi pemutaran akan dihapus dari perangkat.',
          style: TextStyle(color: AppColors.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Batal', style: TextStyle(color: AppColors.textSecondary)),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: FilledButton.styleFrom(backgroundColor: AppColors.errorRed),
            child: const Text('Hapus', style: TextStyle(color: AppColors.textWhite)),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await _controller.clearAllHistory();
    }
  }

  /// Profil Zenime (chat_profiles) user yang login; loading = masih dimuat.
  ({ChatProfile? data, bool loading}) _zenimeProfile(User? user) {
    if (user == null || !FirebaseConfig.ready) return (data: null, loading: false);
    final async = ref.watch(chatProfileProvider(user.uid));
    return (data: async.valueOrNull, loading: async.isLoading);
  }

  String _resolvedName(User? user, ChatProfile? profile, bool loading) {
    final zenime = profile?.username.trim() ?? '';
    if (zenime.isNotEmpty) return zenime;
    if (loading) return 'Pengguna Zenime';
    return _displayName(user);
  }

  String? _resolvedAvatar(User? user, ChatProfile? profile, bool loading) {
    final zenime = profile?.avatarUrl ?? '';
    if (zenime.isNotEmpty) return zenime;
    if (loading) return null;
    final google = user?.photoURL ?? '';
    return google.isNotEmpty ? google : null;
  }

  String _displayName(User? user) {
    final name = user?.displayName;
    if (name != null && name.trim().isNotEmpty) return name.trim();
    final email = user?.email;
    if (email != null && email.contains('@')) return email.substring(0, email.indexOf('@'));
    return user == null ? 'Wibu Sejati' : 'Pengguna';
  }

  Future<bool> _openLogin() async {
    final ok = await Navigator.of(context).push<bool>(fadeRoute(const LoginScreen()));
    return ok == true;
  }

}

// ====================================================== widget pendukung

/// Avatar besar di header profil (milik sendiri & publik).
/// Ruang di atas/bawah ikut menyesuaikan kanvas border yang dipasang,
/// supaya hiasan besar (sayap, halo) tidak menabrak nama di bawahnya.
class ProfileHeroAvatar extends ConsumerWidget {
  const ProfileHeroAvatar({
    super.key,
    required this.uid,
    required this.url,
    required this.seed,
    required this.label,
    this.showXpRing = false,
    this.leading,
    this.trailing,
  });

  static const double size = 96;

  /// Badge di kiri & kanan pin level (mis. Top XP / Top Giver), sejajar pin.
  final Widget? leading;
  final Widget? trailing;

  final String uid;
  final String? url;
  final String seed;
  final String label;

  /// Tampilkan cincin XP + pin level di sekeliling avatar (header Profil).
  final bool showXpRing;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    String? frame;
    if (uid.isNotEmpty) {
      ref.read(avatarFrameCacheProvider.notifier).request(uid);
      frame = ref.watch(avatarFrameCacheProvider.select((m) => m[uid]));
    }
    final ext = frame == null ? 0.0 : size * (avatarFrameScale(frame) - 1) / 2;
    final avatar = FramedAvatar(
      uid: uid,
      size: size,
      child: ProfileAvatar(url: url, seed: seed, label: label, size: size),
    );
    if (!showXpRing || uid.isEmpty) {
      return Padding(padding: EdgeInsets.symmetric(vertical: ext), child: avatar);
    }
    // Kotak cincin sudah menambah ringExtent di tiap sisi; sisa ruang frame
    // (kalau frame lebih besar dari cincin) + pin level ditambah di sini.
    const ring = ProfileXpRing.ringExtent;
    final top = ext > ring ? ext - ring : 0.0;
    final bottom = ext - ring > ProfileXpRing.pinOverhang
        ? ext - ring
        : ProfileXpRing.pinOverhang;
    final ringW = ProfileXpRing(uid: uid, avatarSize: size, child: avatar);
    if (leading == null && trailing == null) {
      return Padding(padding: EdgeInsets.only(top: top, bottom: bottom), child: ringW);
    }
    // Badge samping: bawahnya sejajar bawah cincin lalu digeser turun
    // setengah tinggi pin, jadi titik tengahnya segaris dengan pin level.
    final gap = (ext > ring ? ext - ring : 0.0) + 8;
    Widget side(Widget? w, Alignment a) => Expanded(
          child: Align(
            alignment: a,
            child: w == null
                ? const SizedBox.shrink()
                : Transform.translate(
                    offset: const Offset(0, ProfileXpRing.pinOverhang),
                    child: FittedBox(fit: BoxFit.scaleDown, child: w),
                  ),
          ),
        );
    return Padding(
      padding: EdgeInsets.only(top: top, bottom: bottom),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          side(leading, Alignment.bottomRight),
          SizedBox(width: gap),
          ringW,
          SizedBox(width: gap),
          side(trailing, Alignment.bottomLeft),
        ],
      ),
    );
  }
}

/// Pil nama clan di header profil (ketuk = buka halaman clan).
class ProfileClanPill extends ConsumerWidget {
  const ProfileClanPill({super.key, required this.uid});

  final String uid;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final info = ref.watch(userClanInfoProvider(uid)).valueOrNull;
    if (info == null || info.name.isEmpty) return const SizedBox.shrink();
    return Material(
      color: const Color(0x8C0B0E14),
      shape: StadiumBorder(side: BorderSide(color: Colors.white.withValues(alpha: 0.18))),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.of(context).push<void>(fadeRoute(ClanScreen(clanId: info.id))),
        child: Container(
          height: 24,
          constraints: const BoxConstraints(maxWidth: 170),
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.shield_rounded, size: 13, color: Color(0xFFFFC54D)),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  info.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.textWhite,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.3,
                    height: 1.1,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Jumlah teman milik [uid] (null = gagal / belum ada data).
final profileFriendCountProvider = FutureProvider.autoDispose.family<int?, String>((ref, uid) async {
  if (uid.isEmpty) return null;
  try {
    return await ref.watch(friendRepositoryProvider).countFriends(uid);
  } catch (_) {
    return null;
  }
});

/// Lebar maksimal gelembung peringkat supaya tidak menabrak avatar di tengah.
double profileRankBubbleMaxWidth(BuildContext context) {
  final w = MediaQuery.sizeOf(context).width;
  return (w / 2 - 60 - 16 - 12).clamp(80.0, 150.0).toDouble();
}

/// Gelembung kaca transparan (seperti pesan) berisi Top Giver & Top XP,
/// ekor kecil di kanan bawah mengarah ke avatar. Kosong kalau tidak masuk
/// peringkat mana pun.
class ProfileRankBubble extends ConsumerWidget {
  const ProfileRankBubble({super.key, required this.uid, this.maxWidth = 130});

  final String uid;
  final double maxWidth;

  static const BorderRadius _radius = BorderRadius.only(
    topLeft: Radius.circular(14),
    topRight: Radius.circular(14),
    bottomLeft: Radius.circular(14),
    bottomRight: Radius.circular(4),
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (uid.isEmpty) return const SizedBox.shrink();
    final giver = ref.watch(topGiverRankProvider(uid));
    final xp = ref.watch(topXpRankProvider(uid));
    if (giver == null && xp == null) return const SizedBox.shrink();

    Widget row(IconData icon, String label, int rank, Color color) => Row(
          children: [
            Icon(icon, size: 13, color: color),
            const SizedBox(width: 5),
            Text(
              label,
              style: const TextStyle(color: Color(0xFFE6E9F0), fontSize: 10.5, fontWeight: FontWeight.w700),
            ),
            const Spacer(),
            const SizedBox(width: 8),
            Text(
              '#$rank',
              style: TextStyle(color: color, fontSize: 10.5, fontWeight: FontWeight.w800),
            ),
          ],
        );

    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Padding(
          padding: const EdgeInsets.only(right: 8),
          child: CustomPaint(
            painter: const _BubbleTailPainter(),
            child: ClipRRect(
              borderRadius: _radius,
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                child: Container(
                  padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
                  decoration: BoxDecoration(
                    color: const Color(0x520B0E14),
                    borderRadius: _radius,
                    border: Border.all(color: const Color(0x29FFFFFF)),
                  ),
                  child: IntrinsicWidth(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (giver != null)
                          row(Icons.card_giftcard, 'Top Giver', giver, ProfileAchievementBadges.giverColor),
                        if (giver != null && xp != null) const SizedBox(height: 5),
                        if (xp != null)
                          row(Icons.bolt_rounded, 'Top XP', xp, ProfileAchievementBadges.xpColor),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Ekor gelembung di kanan bawah (digambar di luar kotak).
class _BubbleTailPainter extends CustomPainter {
  const _BubbleTailPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final path = Path()
      ..moveTo(w - 2, h - 10)
      ..quadraticBezierTo(w + 1, h - 2, w + 7, h)
      ..lineTo(w - 4, h)
      ..close();
    canvas.drawPath(path, Paint()..color = const Color(0x520B0E14));
    final edge = Path()
      ..moveTo(w - 0.5, h - 9)
      ..quadraticBezierTo(w + 1, h - 2, w + 7, h - 0.5)
      ..lineTo(w - 4, h - 0.5);
    canvas.drawPath(
      edge,
      Paint()
        ..color = const Color(0x29FFFFFF)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
  }

  @override
  bool shouldRepaint(covariant _BubbleTailPainter oldDelegate) => false;
}

/// Bio sebagai gelembung kaca (kembaran [ProfileRankBubble]) di KANAN
/// avatar: ekor kecil di kiri bawah mengarah ke avatar. Kosong kalau bio
/// kosong.
class ProfileBioBubble extends ConsumerWidget {
  const ProfileBioBubble({super.key, required this.uid, this.maxWidth = 130});

  final String uid;
  final double maxWidth;

  static const BorderRadius _radius = BorderRadius.only(
    topLeft: Radius.circular(14),
    topRight: Radius.circular(14),
    bottomLeft: Radius.circular(4),
    bottomRight: Radius.circular(14),
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (uid.isEmpty) return const SizedBox.shrink();
    final bio = ref.watch(profileBioProvider(uid)).valueOrNull?.trim();
    if (bio == null || bio.isEmpty) return const SizedBox.shrink();

    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: Padding(
        padding: const EdgeInsets.only(left: 8),
        child: CustomPaint(
          painter: const _BubbleTailLeftPainter(),
          child: ClipRRect(
            borderRadius: _radius,
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
              child: Container(
                padding: const EdgeInsets.fromLTRB(9, 7, 9, 7),
                decoration: BoxDecoration(
                  color: const Color(0x520B0E14),
                  borderRadius: _radius,
                  border: Border.all(color: const Color(0x29FFFFFF)),
                ),
                child: Text(
                  bio,
                  // Maks 5 baris supaya tidak turun menabrak nama.
                  maxLines: 5,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xFFE6E9F0),
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    height: 1.35,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Ekor gelembung di KIRI bawah (cermin [_BubbleTailPainter]).
class _BubbleTailLeftPainter extends CustomPainter {
  const _BubbleTailLeftPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final h = size.height;
    final path = Path()
      ..moveTo(2, h - 10)
      ..quadraticBezierTo(-1, h - 2, -7, h)
      ..lineTo(4, h)
      ..close();
    canvas.drawPath(path, Paint()..color = const Color(0x520B0E14));
    final edge = Path()
      ..moveTo(0.5, h - 9)
      ..quadraticBezierTo(-1, h - 2, -7, h - 0.5)
      ..lineTo(4, h - 0.5);
    canvas.drawPath(
      edge,
      Paint()
        ..color = const Color(0x29FFFFFF)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
  }

  @override
  bool shouldRepaint(covariant _BubbleTailLeftPainter oldDelegate) => false;
}

/// Baris kedua header profil: pil nama clan, pil ID + centang, pil jumlah teman.
class ProfileMetaRow extends ConsumerWidget {
  const ProfileMetaRow({super.key, required this.uid, required this.userNumber, required this.premium});

  final String uid;
  final int? userNumber;
  final bool premium;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final friends = ref.watch(profileFriendCountProvider(uid)).valueOrNull;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        runSpacing: 8,
        children: [
          ProfileClanPill(uid: uid),
          ProfileMetaPill(
            children: [
              if (userNumber != null) ...[
                const Text('ID ', style: TextStyle(color: AppColors.textMuted, fontSize: 11.5, fontWeight: FontWeight.w600)),
                Text(
                  '#$userNumber',
                  style: const TextStyle(color: AppColors.textWhite, fontSize: 11.5, fontWeight: FontWeight.w800),
                ),
                const SizedBox(width: 5),
              ],
              UserCheckBadge(firebaseUid: uid, isPremium: premium, size: 13),
            ],
          ),
          if (friends != null)
            ProfileMetaPill(
              children: [
                const Icon(Icons.people_alt_rounded, size: 13, color: Color(0xFFE6E9F0)),
                const SizedBox(width: 5),
                Text(
                  '$friends',
                  style: const TextStyle(color: AppColors.textWhite, fontSize: 11.5, fontWeight: FontWeight.w800),
                ),
                const Text(' teman', style: TextStyle(color: AppColors.textMuted, fontSize: 11.5, fontWeight: FontWeight.w600)),
              ],
            ),
        ],
      ),
    );
  }
}

/// Bio satu baris di bawah baris meta, dengan tautan "selengkapnya" untuk
/// membuka seluruh isi. Tidak tampil kalau bio kosong.
class ProfileBioInline extends ConsumerStatefulWidget {
  const ProfileBioInline({super.key, required this.uid});

  final String uid;

  @override
  ConsumerState<ProfileBioInline> createState() => _ProfileBioInlineState();
}

class _ProfileBioInlineState extends ConsumerState<ProfileBioInline> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final bio = ref.watch(profileBioProvider(widget.uid)).valueOrNull?.trim();
    if (bio == null || bio.isEmpty) return const SizedBox.shrink();
    const style = TextStyle(color: AppColors.textSecondary, fontSize: 12.5, height: 1.4);
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 10, 24, 0),
      child: LayoutBuilder(
        builder: (context, c) {
          final tp = TextPainter(
            text: TextSpan(text: bio, style: style),
            maxLines: 1,
            textDirection: TextDirection.ltr,
          )..layout(maxWidth: c.maxWidth);
          final long = tp.didExceedMaxLines;
          if (!long || _open) {
            return GestureDetector(
              onTap: long ? () => setState(() => _open = false) : null,
              child: Text(bio, textAlign: TextAlign.center, style: style),
            );
          }
          return GestureDetector(
            onTap: () => setState(() => _open = true),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const SizedBox(width: 0),
                Flexible(
                  child: Text(bio, maxLines: 1, overflow: TextOverflow.ellipsis, style: style),
                ),
                const SizedBox(width: 6),
                const Text(
                  'selengkapnya',
                  style: TextStyle(
                    color: AppColors.accentVioletLight,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    decoration: TextDecoration.underline,
                    decorationColor: AppColors.accentVioletLight,
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// Bio profil di bawah baris meta. Tidak tampil kalau bio kosong.
class ProfileBio extends ConsumerWidget {
  const ProfileBio({super.key, required this.uid});

  final String uid;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bio = ref.watch(profileBioProvider(uid)).valueOrNull;
    if (bio == null || bio.trim().isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(28, 12, 28, 0),
      child: Text(
        bio,
        textAlign: TextAlign.center,
        maxLines: 4,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(color: AppColors.textSecondary, fontSize: 13, height: 1.4),
      ),
    );
  }
}

/// Pil kecil transparan (gaya sama dengan [ProfileClanPill]).
class ProfileMetaPill extends StatelessWidget {
  const ProfileMetaPill({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 24,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: ShapeDecoration(
        color: const Color(0x8C0B0E14),
        shape: StadiumBorder(side: BorderSide(color: Colors.white.withValues(alpha: 0.18))),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: children),
    );
  }
}

/// Avatar bulat: foto kalau ada, kalau tidak avatar otomatis (warna + inisial).
class ProfileAvatar extends StatelessWidget {
  const ProfileAvatar({
    required this.url,
    required this.seed,
    required this.label,
    required this.size,
    this.frameUid,
  });

  final String? url;
  final String seed;
  final String label;
  final double size;

  /// Kalau diisi, border avatar milik uid ini ikut tampil.
  final String? frameUid;

  @override
  Widget build(BuildContext context) {
    final fu = frameUid;
    if (fu != null && fu.isNotEmpty) {
      return FramedAvatar(
        uid: fu,
        size: size,
        child: ProfileAvatar(url: url, seed: seed, label: label, size: size),
      );
    }
    final has = url != null && url!.isNotEmpty;
    return Container(
      width: size,
      height: size,
      clipBehavior: Clip.antiAlias,
      decoration: const BoxDecoration(
        color: AppColors.surfaceDark,
        shape: BoxShape.circle,
      ),
      child: has
          ? NetImage(url!)
          : GeneratedAvatar(seed: seed, label: label, size: size),
    );
  }
}

class ProfilePillButton extends StatelessWidget {
  const ProfilePillButton({
    required this.icon,
    required this.label,
    required this.color,
    required this.borderColor,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color color;
  final Color borderColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    // Pil modern: isi warna lembut + tepi tipis + ikon (bentuk pil seperti
    // semula, lebih bersih). [borderColor] = warna tepi.
    final tint = color == Colors.white ? AppColors.textWhite : color;
    return ZPress(
      onTap: onTap,
      child: Container(
        height: 46,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: tint.withValues(alpha: color == Colors.white ? 0.08 : 0.12),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: borderColor.withValues(alpha: 0.45)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 17, color: tint),
            const SizedBox(width: 5),
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  maxLines: 1,
                  style: TextStyle(color: tint, fontSize: 13, fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class ProfileSectionHeader extends StatelessWidget {
  const ProfileSectionHeader({required this.icon, required this.title, this.trailing});

  final IconData icon;
  final String title;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Row(
        children: [
          Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              color: AppColors.accentViolet.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(9),
            ),
            child: Icon(icon, color: AppColors.accentVioletLight, size: 16),
          ),
          const SizedBox(width: 10),
          Text(title, style: ZFont.display(size: 17)),
          const Spacer(),
          if (trailing != null)
            Text(trailing!, style: const TextStyle(color: Color(0x80FFFFFF), fontSize: 11)),
        ],
      ),
    );
  }
}

class ProfileEmptyBox extends StatelessWidget {
  const ProfileEmptyBox({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Container(
        height: 110,
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        decoration: BoxDecoration(
          color: AppColors.surfaceDark,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: const TextStyle(color: AppColors.textMuted, fontSize: 13),
        ),
      ),
    );
  }
}

class ProfileInfoCard extends StatelessWidget {
  const ProfileInfoCard({
    required this.text,
    required this.action,
    required this.onTap,
    this.outlined = false,
  });

  final String text;
  final String action;
  final VoidCallback onTap;
  final bool outlined;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Material(
        color: AppColors.surfaceDark,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: outlined
              ? BorderSide(color: AppColors.accentViolet.withValues(alpha: 0.4))
              : BorderSide.none,
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    text,
                    style: const TextStyle(color: Color(0xD9FFFFFF), fontSize: 12.5),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  action,
                  style: const TextStyle(
                    color: AppColors.accentViolet,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Baris komentar flat ala feed: avatar mini + nama + waktu, thumbnail anime
/// + judul + episode, isi komentar, jumlah balasan.
class ProfileCommentFeedRow extends StatelessWidget {
  const ProfileCommentFeedRow({
    super.key,
    required this.item,
    required this.firebaseUid,
    required this.username,
    required this.avatarUrl,
    required this.isPremium,
    required this.onTap,
  });

  final EpisodeComment item;
  final String firebaseUid;
  final String username;
  final String? avatarUrl;
  final bool isPremium;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final created = item.time?.millisecondsSinceEpoch ?? 0;
    final poster = item.animePosterUrl ?? '';
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              ProfileAvatar(url: avatarUrl, seed: firebaseUid, label: username, size: 28, frameUid: firebaseUid),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  username,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.textWhite,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              UserCheckBadge(firebaseUid: firebaseUid, isPremium: isPremium, size: 14),
              const Spacer(),
              Text(
                ProfileWatchHistoryRow._relative(created),
                style: const TextStyle(color: Color(0x73FFFFFF), fontSize: 11),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: SizedBox(
                  width: 72,
                  height: 72,
                  child: ColoredBox(
                    color: AppColors.surfaceDark,
                    child: poster.isEmpty ? null : NetImage(poster),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.animeTitle ?? 'Anime',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppColors.textWhite,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if ((item.episodeIndex ?? '').isNotEmpty)
                        Text(
                          'Episode ${item.episodeIndex}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Color(0x99FFFFFF), fontSize: 11),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if ((item.replyToUsername ?? '').isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 2),
              child: Text(
                'Balasan untuk @${item.replyToUsername}',
                style: const TextStyle(
                  color: AppColors.accentViolet,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          Text(
            item.comment,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Color(0xD9FFFFFF), fontSize: 14, height: 1.35),
          ),
          if (item.parentId == null && item.replyCount > 0) ...[
            const SizedBox(height: 6),
            Text(
              '${item.replyCount} Balasan',
              style: const TextStyle(
                color: Color(0x80FFFFFF),
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Buka sheet Edit Profil (dipanggil dari halaman Pengaturan).
Future<void> showEditProfileSheet(
  BuildContext context, {
  required User user,
  required ChatProfile? profile,
  required String fallbackName,
  required String? fallbackAvatar,
  required bool premium,
}) {
  return showGlassSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: AppColors.surfaceDark,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => _EditProfileSheet(
      uid: user.uid,
      premium: premium,
      fallbackName: fallbackName,
      fallbackAvatar: fallbackAvatar,
      initialProfile: profile,
    ),
  );
}

/// Bottom sheet Edit Profil: foto profil (semua user), banner (khusus
/// Premium), username, dan toggle privasi Favorit / Riwayat. Semua perubahan
/// disimpan ke `chat_profiles`, yang sama dengan Zenime.
class _EditProfileSheet extends ConsumerStatefulWidget {
  const _EditProfileSheet({
    required this.uid,
    required this.premium,
    required this.fallbackName,
    required this.fallbackAvatar,
    required this.initialProfile,
  });

  final String uid;
  final bool premium;
  final String fallbackName;
  final String? fallbackAvatar;
  final ChatProfile? initialProfile;

  @override
  ConsumerState<_EditProfileSheet> createState() => _EditProfileSheetState();
}

class _EditProfileSheetState extends ConsumerState<_EditProfileSheet> {
  static const int _maxUsername = 24;
  static const int _maxBio = 150;

  final _picker = ImagePicker();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _bioCtrl;
  bool _savingBio = false;
  String? _bioError;
  String? _bioSaved;

  late String _username;
  String? _avatarUrl;
  String? _bannerUrl;
  String? _usernameColor;
  bool _favPublic = false;
  bool _histPublic = false;

  bool _savingName = false;
  bool _uploadingAvatar = false;
  bool _uploadingBanner = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final p = widget.initialProfile;
    _username = (p?.username.trim().isNotEmpty ?? false) ? p!.username : widget.fallbackName;
    _avatarUrl = (p?.avatarUrl?.isNotEmpty ?? false) ? p!.avatarUrl : widget.fallbackAvatar;
    _bannerUrl = p?.bannerUrl;
    _usernameColor = p?.usernameColor;
    _favPublic = p?.favoritesPublic ?? false;
    _histPublic = p?.historyPublic ?? false;
    _nameCtrl = TextEditingController(text: _username);
    _bioSaved = ref.read(profileBioProvider(widget.uid)).valueOrNull;
    _bioCtrl = TextEditingController(text: _bioSaved ?? '');
    // Bio belum termuat (sheet dibuka sebelum profil selesai dimuat): ambil.
    if (_bioSaved == null) {
      ref.read(profileBioProvider(widget.uid).future).then((b) {
        if (!mounted || b == null || _bioCtrl.text.isNotEmpty) return;
        setState(() {
          _bioSaved = b;
          _bioCtrl.text = b;
        });
      });
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _bioCtrl.dispose();
    super.dispose();
  }

  Future<void> _saveBio() async {
    final text = _bioCtrl.text;
    if (text.characters.length > _maxBio) {
      setState(() => _bioError = 'Bio maksimal $_maxBio karakter');
      return;
    }
    if ('\n'.allMatches(text.trim()).length > 3) {
      setState(() => _bioError = 'Bio maksimal 4 baris');
      return;
    }
    setState(() {
      _savingBio = true;
      _bioError = null;
    });
    try {
      final saved = await ref.read(chatRepositoryProvider).saveBio(text);
      ref.invalidate(profileBioProvider(widget.uid));
      if (!mounted) return;
      setState(() {
        _savingBio = false;
        _bioSaved = saved;
        _bioCtrl.text = saved ?? '';
      });
      FocusScope.of(context).unfocus();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _savingBio = false;
        _bioError = errorMessage(e, 'Gagal menyimpan bio');
      });
    }
  }

  /// Upsert menimpa SEMUA kolom, jadi nilai yang tidak diubah ikut dikirim.
  Future<void> _persist({
    String? username,
    String? avatar,
    String? banner,
    bool? fav,
    bool? hist,
  }) async {
    await ref.read(chatRepositoryProvider).saveProfile(
          firebaseUid: widget.uid,
          username: username ?? _username,
          avatarUrl: avatar ?? _avatarUrl,
          bannerUrl: banner ?? _bannerUrl,
          usernameColor: _usernameColor,
          favoritesPublic: fav ?? _favPublic,
          historyPublic: hist ?? _histPublic,
        );
    ref.invalidate(chatProfileProvider(widget.uid));
  }

  Future<void> _saveName() async {
    final trimmed = _nameCtrl.text.trim();
    final next = trimmed.length > _maxUsername ? trimmed.substring(0, _maxUsername) : trimmed;
    if (next.isEmpty) {
      setState(() => _error = 'Username gak boleh kosong');
      return;
    }
    setState(() {
      _savingName = true;
      _error = null;
    });
    try {
      await _persist(username: next);
      if (!mounted) return;
      setState(() {
        _username = next;
        _savingName = false;
      });
      FocusScope.of(context).unfocus();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _savingName = false;
        _error = errorMessage(e, 'Gagal menyimpan username');
      });
    }
  }

  /// Cek aturan GIF. Return pesan error kalau ditolak, null kalau boleh.
  /// Khusus Premium dan maks [GifQuota.maxPerDay]x ganti per hari.
  Future<String?> _gifBlockReason(String path) async {
    if (!await ImagePrep.isGif(path)) return null;
    if (!widget.premium) return 'GIF khusus member Premium';
    if (await GifQuota.remaining(widget.uid) <= 0) {
      return 'Jatah ganti GIF hari ini habis (maks ${GifQuota.maxPerDay}x per hari)';
    }
    return null;
  }

  Future<void> _pickAvatar() async {
    // Tanpa resize di picker: GIF harus tetap utuh (resize/kompres picker
    // mengubahnya jadi JPEG statis). Pengecilan dilakukan ImagePrep.
    final x = await _picker.pickImage(source: ImageSource.gallery);
    if (x == null || !mounted) return;
    final block = await _gifBlockReason(x.path);
    if (block != null) {
      if (mounted) setState(() => _error = block);
      return;
    }
    final isGif = await ImagePrep.isGif(x.path);
    if (!mounted) return;
    // Pratinjau + atur posisi dulu (GIF: pratinjau saja).
    final cropped = await ImageCropScreen.open(
      context,
      path: x.path,
      shape: CropShape.avatar,
      isGif: isGif,
    );
    if (cropped == null || !mounted) return;
    setState(() {
      _uploadingAvatar = true;
      _error = null;
    });
    try {
      final path = isGif ? await ImagePrep.prepare(cropped, maxSide: 512) : cropped;
      final url = await ProfileImageUploader.uploadAvatar(path, widget.uid);
      await _persist(avatar: url);
      if (isGif) await GifQuota.consume(widget.uid);
      if (!mounted) return;
      setState(() {
        _avatarUrl = url;
        _uploadingAvatar = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _uploadingAvatar = false;
        _error = errorMessage(e, 'Gagal upload foto profil');
      });
    }
  }

  Future<void> _pickBanner() async {
    if (!widget.premium) {
      setState(() => _error = 'Upload banner profil khusus buat member Premium');
      return;
    }
    final x = await _picker.pickImage(source: ImageSource.gallery);
    if (x == null || !mounted) return;
    final block = await _gifBlockReason(x.path);
    if (block != null) {
      if (mounted) setState(() => _error = block);
      return;
    }
    final isGif = await ImagePrep.isGif(x.path);
    if (!mounted) return;
    final cropped = await ImageCropScreen.open(
      context,
      path: x.path,
      shape: CropShape.banner,
      isGif: isGif,
    );
    if (cropped == null || !mounted) return;
    setState(() {
      _uploadingBanner = true;
      _error = null;
    });
    try {
      final path = isGif ? await ImagePrep.prepare(cropped, maxSide: 1280) : cropped;
      final url = await ProfileImageUploader.uploadBanner(path, widget.uid);
      await _persist(banner: url);
      if (isGif) await GifQuota.consume(widget.uid);
      // Foto banner baru = yang terakhir dipilih, jadi wallpaper banner dilepas.
      if (ref.read(bannerWallpaperProvider(widget.uid)).valueOrNull != null) {
        try {
          await ref.read(wallpaperRepositoryProvider).equipBanner(null);
        } catch (_) {}
        ref.invalidate(bannerWallpaperProvider(widget.uid));
      }
      if (!mounted) return;
      setState(() {
        _bannerUrl = url;
        _uploadingBanner = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _uploadingBanner = false;
        _error = errorMessage(e, 'Gagal upload banner');
      });
    }
  }

  Future<void> _togglePrivacy({bool? fav, bool? hist}) async {
    final prevFav = _favPublic;
    final prevHist = _histPublic;
    setState(() {
      if (fav != null) _favPublic = fav;
      if (hist != null) _histPublic = hist;
      _error = null;
    });
    try {
      await _persist(fav: fav, hist: hist);
    } catch (e) {
      // Gagal simpan: balikin toggle supaya UI tidak bohong soal privasi.
      if (!mounted) return;
      setState(() {
        _favPublic = prevFav;
        _histPublic = prevHist;
        _error = errorMessage(e, 'Gagal menyimpan pengaturan privasi');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    // Wallpaper banner (kalau dipasang) yang tampil di profil, jadi pratinjau ikut.
    final shownBanner = resolveProfileBanner(
      wallpaper: ref.watch(bannerWallpaperProvider(widget.uid)).valueOrNull,
      premium: true,
      customUrl: _bannerUrl,
    );
    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: SingleChildScrollView(
        // Bawah dikasih ruang ekstra setinggi tombol navigasi sistem supaya
        // toggle terakhir (Riwayat publik) tidak ketutup.
        padding: EdgeInsets.fromLTRB(
          20,
          12,
          20,
          24 + MediaQuery.viewPaddingOf(context).bottom,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.white24,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Edit Profil',
              style: TextStyle(
                color: AppColors.textWhite,
                fontSize: 18,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 16),
            // Banner + avatar menimpa di kiri bawah.
            SizedBox(
              height: 150,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned(
                    left: 0,
                    right: 0,
                    top: 0,
                    height: 110,
                    child: GestureDetector(
                      onTap: _uploadingBanner ? null : _pickBanner,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            shownBanner != null
                                ? NetImage(shownBanner)
                                : const ColoredBox(color: AppColors.surfaceVariantDark),
                            Container(
                              color: Colors.black38,
                              alignment: Alignment.center,
                              child: _uploadingBanner
                                  ? const SizedBox(
                                      width: 24,
                                      height: 24,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 3,
                                        color: Colors.white,
                                      ),
                                    )
                                  : Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          widget.premium ? Icons.photo_camera : Icons.lock,
                                          color: Colors.white,
                                          size: 18,
                                        ),
                                        const SizedBox(width: 6),
                                        Text(
                                          widget.premium ? 'Ganti banner' : 'Banner (Premium)',
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 12,
                                            fontWeight: FontWeight.w600,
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
                  Positioned(
                    left: 16,
                    bottom: 0,
                    child: GestureDetector(
                      onTap: _uploadingAvatar ? null : _pickAvatar,
                      child: Stack(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(3),
                            decoration: const BoxDecoration(
                              color: AppColors.surfaceDark,
                              shape: BoxShape.circle,
                            ),
                            child: ProfileAvatar(
                              url: _avatarUrl,
                              seed: widget.uid,
                              label: _username,
                              size: 80,
                            ),
                          ),
                          Positioned.fill(
                            child: Container(
                              margin: const EdgeInsets.all(3),
                              decoration: const BoxDecoration(
                                color: Colors.black38,
                                shape: BoxShape.circle,
                              ),
                              alignment: Alignment.center,
                              child: _uploadingAvatar
                                  ? const SizedBox(
                                      width: 22,
                                      height: 22,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 3,
                                        color: Colors.white,
                                      ),
                                    )
                                  : const Icon(Icons.photo_camera, color: Colors.white, size: 22),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _nameCtrl,
              maxLength: _maxUsername,
              style: const TextStyle(color: AppColors.textWhite),
              cursorColor: AppColors.accentViolet,
              decoration: InputDecoration(
                labelText: 'Username',
                labelStyle: const TextStyle(color: AppColors.textSecondary),
                counterStyle: const TextStyle(color: AppColors.textMuted),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: Color(0x33FFFFFF)),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: AppColors.accentViolet),
                ),
              ),
            ),
            SizedBox(
              height: 48,
              child: FilledButton(
                onPressed: _savingName ? null : _saveName,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.accentViolet,
                  shape: const StadiumBorder(),
                ),
                child: _savingName
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white),
                      )
                    : const Text('Simpan Username', style: TextStyle(fontWeight: FontWeight.w700)),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(
                _error!,
                style: const TextStyle(color: AppColors.errorRed, fontSize: 12.5),
              ),
            ],
            const SizedBox(height: 16),
            TextField(
              controller: _bioCtrl,
              maxLength: _maxBio,
              minLines: 2,
              maxLines: 4,
              keyboardType: TextInputType.multiline,
              textCapitalization: TextCapitalization.sentences,
              style: const TextStyle(color: AppColors.textWhite),
              cursorColor: AppColors.accentViolet,
              decoration: InputDecoration(
                labelText: 'Bio',
                hintText: 'Ceritain sedikit tentang dirimu',
                hintStyle: const TextStyle(color: AppColors.textMuted),
                alignLabelWithHint: true,
                labelStyle: const TextStyle(color: AppColors.textSecondary),
                counterStyle: const TextStyle(color: AppColors.textMuted),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: Color(0x33FFFFFF)),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: AppColors.accentViolet),
                ),
              ),
            ),
            SizedBox(
              height: 48,
              child: FilledButton(
                onPressed: _savingBio ? null : _saveBio,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.accentViolet,
                  shape: const StadiumBorder(),
                ),
                child: _savingBio
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white),
                      )
                    : const Text('Simpan Bio', style: TextStyle(fontWeight: FontWeight.w700)),
              ),
            ),
            if (_bioError != null) ...[
              const SizedBox(height: 10),
              Text(
                _bioError!,
                style: const TextStyle(color: AppColors.errorRed, fontSize: 12.5),
              ),
            ],
            const SizedBox(height: 16),
            const Text(
              'Privasi',
              style: TextStyle(
                color: AppColors.accentViolet,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              activeThumbColor: AppColors.accentViolet,
              title: const Text('Favorit publik', style: TextStyle(color: AppColors.textWhite)),
              subtitle: const Text(
                'Pengguna lain bisa lihat daftar favoritmu',
                style: TextStyle(color: AppColors.textMuted, fontSize: 12),
              ),
              value: _favPublic,
              onChanged: (v) => _togglePrivacy(fav: v),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              activeThumbColor: AppColors.accentViolet,
              title: const Text('Riwayat publik', style: TextStyle(color: AppColors.textWhite)),
              subtitle: const Text(
                'Pengguna lain bisa lihat riwayat tontonanmu',
                style: TextStyle(color: AppColors.textMuted, fontSize: 12),
              ),
              value: _histPublic,
              onChanged: (v) => _togglePrivacy(hist: v),
            ),
          ],
        ),
      ),
    );
  }
}


/// Baris riwayat flat ala feed Zenime: avatar mini + nama + waktu relatif di
/// atas, thumbnail + judul/episode, lalu ikon play + progress bar + label waktu.
class ProfileWatchHistoryRow extends StatelessWidget {
  const ProfileWatchHistoryRow({
    super.key,
    required this.history,
    required this.firebaseUid,
    required this.username,
    required this.avatarUrl,
    required this.isPremium,
    required this.onPlay,
    this.onDelete,
  });

  final WatchHistoryEntity history;
  final String firebaseUid;
  final String username;
  final String? avatarUrl;
  final bool isPremium;
  final VoidCallback onPlay;

  /// null = tidak ada tombol hapus (dipakai di profil publik orang lain).
  final VoidCallback? onDelete;

  static String _duration(int ms) {
    if (ms <= 0) return '00:00';
    final total = ms ~/ 1000;
    final h = total ~/ 3600;
    final m = (total % 3600) ~/ 60;
    final sec = total % 60;
    String two(int n) => n.toString().padLeft(2, '0');
    return h > 0 ? '$h:${two(m)}:${two(sec)}' : '${two(m)}:${two(sec)}';
  }

  static String _relative(int ms) {
    final diff = DateTime.now().millisecondsSinceEpoch - ms;
    final d = diff < 0 ? 0 : diff;
    final minutes = d ~/ 60000;
    final hours = d ~/ 3600000;
    final days = d ~/ 86400000;
    if (minutes < 1) return 'Baru saja';
    if (minutes < 60) return '$minutes menit lalu';
    if (hours < 24) return '$hours jam lalu';
    if (days < 30) return '$days hari lalu';
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun',
      'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des',
    ];
    final dt = DateTime.fromMillisecondsSinceEpoch(ms);
    return '${dt.day} ${months[dt.month - 1]} ${dt.year}';
  }

  @override
  Widget build(BuildContext context) {
    final title = history.episodeTitle.toLowerCase();
    final epLabel = history.episodeTitle.trim().isEmpty
        ? 'Episode ${history.episodeIndex}'
        : (title.contains('episode') || title.contains('ep'))
            ? history.episodeTitle
            : 'Episode ${history.episodeIndex}';

    return InkWell(
      onTap: onPlay,
      borderRadius: BorderRadius.circular(8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Baris atas: avatar mini + nama + badge premium, waktu di kanan.
          Row(
            children: [
              ProfileAvatar(url: avatarUrl, seed: firebaseUid, label: username, size: 28, frameUid: firebaseUid),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  username,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.textWhite,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              UserCheckBadge(firebaseUid: firebaseUid, isPremium: isPremium, size: 14),
              const Spacer(),
              Text(
                _relative(history.lastWatchedTime),
                style: const TextStyle(color: Color(0x73FFFFFF), fontSize: 11),
              ),
              if (onDelete != null) ...[
                const SizedBox(width: 4),
                InkWell(
                  onTap: onDelete,
                  customBorder: const CircleBorder(),
                  child: const Padding(
                    padding: EdgeInsets.all(4),
                    child: Icon(Icons.delete_outline, color: AppColors.textMuted, size: 18),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 10),
          // Thumbnail + judul/episode.
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: SizedBox(
                  width: 72,
                  height: 72,
                  child: ColoredBox(
                    color: AppColors.surfaceDark,
                    child: NetImage(history.moviePoster),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        history.movieTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppColors.textWhite,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        epLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Color(0x99FFFFFF),
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          // Ikon play + progress bar + label waktu.
          Row(
            children: [
              Container(
                width: 26,
                height: 26,
                decoration: const BoxDecoration(
                  color: Color(0x14FFFFFF),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.play_arrow, color: AppColors.textWhite, size: 15),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(2),
                  child: SizedBox(
                    height: 3,
                    child: LinearProgressIndicator(
                      value: history.progressFraction,
                      color: AppColors.accentViolet,
                      backgroundColor: const Color(0x26FFFFFF),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Text(
                '${_duration(history.playbackPositionMs)} / ${_duration(history.durationMs)}',
                maxLines: 1,
                style: const TextStyle(color: Color(0x80FFFFFF), fontSize: 10),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

