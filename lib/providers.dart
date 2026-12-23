import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/dio_client.dart';
import 'core/firebase_config.dart';
import 'data/api/anichin_network.dart';
import 'data/api/premium_token_manager.dart';
import 'data/models/anichin_models.dart';
import 'data/repository/anichin_repository.dart';
import 'data/api/api_service.dart';
import 'data/download/episode_download_manager.dart';
import 'data/local/local_store.dart';
import 'data/local/page_cache.dart';
import 'data/repository/account_repository.dart';
import 'data/repository/admin_repository.dart';
import 'data/repository/anime_repository.dart';
import 'data/repository/auth_repository.dart';
import 'data/repository/chat_repository.dart';
import 'data/repository/clan_repository.dart';
import 'data/repository/clan_chat_repository.dart';
import 'data/repository/clan_access_repository.dart';
import 'data/repository/chat_unread_repository.dart';
import 'data/repository/clan_daily_repository.dart';
import 'data/repository/sticker_repository.dart';
import 'data/models/sticker_models.dart';
import 'data/repository/public_profile_repository.dart';
import 'data/repository/safety_repository.dart';
import 'data/repository/comment_repository.dart';
import 'data/repository/friend_repository.dart';
import 'data/repository/private_chat_repository.dart';
import 'data/models/friend_models.dart';
import 'data/models/public_profile_models.dart';
import 'data/models/account_models.dart';
import 'data/models/chat_models.dart';
import 'data/models/clan_models.dart';
import 'data/models/comment_models.dart';
import 'data/models/wallpaper_models.dart' show CommentWallpaper;
import 'data/models/cuplix_item.dart';
import 'data/models/support_models.dart';
import 'data/models/xp_models.dart';
import 'data/repository/store_repository.dart';
import 'data/models/store_models.dart';
import 'data/repository/xp_repository.dart';
import 'data/repository/wallpaper_repository.dart';
import 'data/repository/avatar_frame_repository.dart';
import 'data/repository/profile_effect_repository.dart';
import 'data/repository/gift_repository.dart';
import 'data/repository/notification_repository.dart';
import 'data/repository/home_bootstrap_repository.dart';
import 'data/repository/screen_data_repository.dart';
import 'core/screen_seed.dart';
import 'data/models/home_bootstrap.dart';
import 'data/repository/tree_repository.dart';
import 'data/repository/level_badge_repository.dart';
import 'data/repository/name_deco_repository.dart';
import 'data/repository/chess_repository.dart';
import 'data/repository/nobar_repository.dart';
import 'data/supabase/supabase_client.dart';

/// Di-override di main() setelah LocalStore.open() selesai.
final localStoreProvider = ChangeNotifierProvider<LocalStore>(
  (ref) => throw UnimplementedError('localStoreProvider harus di-override di main()'),
);

/// Download episode offline (khusus Premium). Satu instance selama app hidup.
final episodeDownloadManagerProvider = Provider<EpisodeDownloadManager>(
  (ref) => EpisodeDownloadManager(ref.read(localStoreProvider)),
);

final dioProvider = Provider<Dio>((ref) => createDio());

final apiServiceProvider = Provider<ApiService>(
  (ref) => ApiService(ref.watch(dioProvider)),
);

/// Pakai `read` untuk store supaya repository tidak dibuat ulang tiap data lokal berubah.
final repositoryProvider = Provider<AnimeRepository>(
  (ref) => AnimeRepository(
    ref.watch(apiServiceProvider),
    ref.read(localStoreProvider),
    ref.watch(publicProfileRepositoryProvider),
  ),
);

/// Dio khusus Supabase Zenime (login + chat).
final supabaseDioProvider = Provider<Dio>((ref) => createSupabaseDio());

/// Sync favorit + riwayat tonton ke Supabase (port PublicProfileRepository.kt).
final publicProfileRepositoryProvider = Provider<PublicProfileRepository>(
  (ref) => PublicProfileRepository(ref.watch(supabaseDioProvider)),
);

/// Favorit/riwayat publik milik user lain (profil publik). Gagal = lempar error.
final publicProfileContentProvider =
    FutureProvider.autoDispose.family<PublicProfileContent, String>((ref, uid) {
  final repo = ref.watch(publicProfileRepositoryProvider);
  return viaScreenSeed<PublicProfileContent>(
      'content', uid, () => repo.getPublicContent(uid), () => repo.getPublicContent(uid));
});

/// Token premium bertanda tangan server (buat endpoint donghua).
final premiumTokenManagerProvider = Provider<PremiumTokenManager>(
  (ref) => PremiumTokenManager(ref.watch(supabaseDioProvider)),
);

/// Dio donghua: base URL tetap https://v1.anichin.space/ (bukan Remote Config,
/// untuk testing), token Premium ditempel ke request episode.
final anichinDioProvider = Provider<Dio>(
  (ref) => createAnichinDio(ref.watch(premiumTokenManagerProvider)),
);

final anichinRepositoryProvider = Provider<AnichinRepository>(
  (ref) => AnichinRepository(ref.watch(anichinDioProvider)),
);

/// 3 kartu donghua pertama buat section "Donghua" di Beranda (bento top 3).
/// Gagal / kosong -> section tidak tampil.
final donghuaHotProvider = FutureProvider.autoDispose<List<AnichinCard>>((ref) async {
  try {
    final res = await ref.watch(anichinRepositoryProvider).getHome();
    final seen = <String?>{};
    return res.results
        .expand((s) => s.cards)
        .where((c) => (c.slug ?? '').isNotEmpty && (c.thumbnail ?? '').isNotEmpty)
        .where((c) => seen.add(c.slug))
        .take(3)
        .toList();
  } catch (_) {
    return const [];
  }
});

final chatRepositoryProvider = Provider<ChatRepository>(
  (ref) => ChatRepository(ref.watch(supabaseDioProvider)),
);

final commentRepositoryProvider = Provider<CommentRepository>(
  (ref) => CommentRepository(ref.watch(supabaseDioProvider)),
);

/// Gift Premium (kirim hari premium ke user lain).
final giftRepositoryProvider = Provider<GiftRepository>(
  (ref) => GiftRepository(ref.watch(supabaseDioProvider)),
);

/// Top Giver sepanjang masa + clan & level tiap orang (carousel & halaman).
final topGiversProvider = FutureProvider<TopGiversData>((ref) {
  final gifts = ref.watch(giftRepositoryProvider);
  final chat = ref.read(chatRepositoryProvider);
  final xp = ref.read(xpRepositoryProvider);
  Future<TopGiversData> fetch() async {
    final givers = await gifts.topGivers();
    final uids = givers.map((g) => g.firebaseUid).where((u) => u.isNotEmpty).toList();
    if (uids.isEmpty) return TopGiversData(givers: givers);
    final clansF = chat.getClanTagsForUids(uids).catchError((_) => <String, String>{});
    final levelsF = xp.getLevelsForUids(uids).catchError((_) => <String, int>{});
    return TopGiversData(givers: givers, clanTags: await clansF, levels: await levelsF);
  }

  // Salinan terakhir di HP tampil dulu, data baru menyusul (page_cache.dart).
  return cacheFirst<TopGiversData>(
    ref,
    key: 'top_givers',
    fetch: fetch,
    encode: PageCodec.giversToJson,
    decode: (j) {
      final d = PageCodec.givers(j);
      return (d == null || d.givers.isEmpty) ? null : d;
    },
  );
});

/// Peringkat Top Giver satu user (null = tidak masuk leaderboard). Dipakai
/// tag "TOP GIVER" di profil, chat, dan leaderboard.
final topGiverRankProvider = Provider.family<int?, String>((ref, uid) {
  final data = ref.watch(topGiversProvider).valueOrNull;
  if (data == null) return null;
  for (final g in data.givers) {
    if (g.firebaseUid == uid) return g.rank;
  }
  return null;
});

/// Jumlah peringkat teratas XP bulanan yang dapat tag "TOP XP".
const int kTopXpBadgeLimit = 10;

/// Peta uid -> peringkat XP bulan [period] (format "yyyy-MM"). Di-key per
/// periode supaya otomatis refetch begitu ganti bulan. Gagal = tidak ada tag.
final topXpRanksProvider = FutureProvider.family<Map<String, int>, String>((ref, period) async {
  try {
    return await ref.watch(xpRepositoryProvider).getTopXpRanks(limit: kTopXpBadgeLimit);
  } catch (_) {
    return const <String, int>{};
  }
});

/// Peringkat XP bulanan satu user (null = tidak masuk top). Dipakai tag "TOP XP".
final topXpRankProvider = Provider.family<int?, String>((ref, uid) {
  final data = ref.watch(topXpRanksProvider(XpRepository.currentPeriod())).valueOrNull;
  return data?[uid];
});

/// Pohon ZCoin (mini game idle, Edge Function `tree-game`).
final treeRepositoryProvider = Provider<TreeRepository>(
  (ref) => TreeRepository(ref.watch(supabaseDioProvider)),
);

/// Shop badge level (Edge Function `zenime-level-badge`).
final levelBadgeRepositoryProvider = Provider<LevelBadgeRepository>(
  (ref) => LevelBadgeRepository(ref.watch(supabaseDioProvider)),
);

/// Shop dekorasi nama (Edge Function `zenime-name-deco`).
final nameDecoRepositoryProvider = Provider<NameDecoRepository>(
  (ref) => NameDecoRepository(ref.watch(supabaseDioProvider)),
);

/// Catur mabar (Edge Function `chess-game`).
final chessRepositoryProvider = Provider<ChessRepository>(
  (ref) => ChessRepository(ref.watch(supabaseDioProvider)),
);

/// Nobar + voice chat (Edge Function `nobar-room`).
final nobarRepositoryProvider = Provider<NobarRepository>(
  (ref) => NobarRepository(ref.watch(supabaseDioProvider)),
);

/// Wallpaper Komentar (gacha spin, koleksi, panel admin).
final wallpaperRepositoryProvider = Provider<WallpaperRepository>(
  (ref) => WallpaperRepository(ref.watch(supabaseDioProvider)),
);

final avatarFrameRepositoryProvider = Provider<AvatarFrameRepository>(
  (ref) => AvatarFrameRepository(ref.watch(supabaseDioProvider)),
);

final profileEffectRepositoryProvider = Provider<ProfileEffectRepository>(
  (ref) => ProfileEffectRepository(ref.watch(supabaseDioProvider)),
);

final xpRepositoryProvider = Provider<XpRepository>(
  (ref) => XpRepository(
    ref.watch(supabaseDioProvider),
    ref.watch(chatRepositoryProvider),
  ),
);

/// XP/level sendiri per uid. Gagal load dianggap "belum pernah dapat XP"
/// (null), bukan error. Di-invalidate setelah heartbeat sukses.
final myXpProvider = FutureProvider.family<UserXp?, String>((ref, uid) async {
  final repo = ref.watch(xpRepositoryProvider);
  Future<UserXp?> plain() async {
    try {
      return await repo.getMyXp(uid);
    } catch (_) {
      return null;
    }
  }

  return viaScreenSeed<UserXp?>('xp', uid,
      () => viaHomeBootstrap<UserXp?>(ref, uid, 'xp', (b) => b.xp, plain), plain);
});

final accountRepositoryProvider = Provider<AccountRepository>(
  (ref) => AccountRepository(ref.watch(supabaseDioProvider)),
);

/// Status Premium lengkap (is_premium + expires_at) per uid. Gagal cek = tidak premium.
final premiumStatusProvider = FutureProvider.family<PremiumStatus, String>((ref, uid) {
  final repo = ref.watch(accountRepositoryProvider);
  return viaScreenSeed<PremiumStatus>(
      'premium',
      uid,
      () => viaHomeBootstrap<PremiumStatus>(
          ref, uid, 'premium', (b) => b.premium, () => repo.getPremiumStatus(uid)),
      () => repo.getPremiumStatus(uid));
});

/// Status Premium per uid (gagal cek = tidak premium). Berbagi satu request
/// dengan [premiumStatusProvider] supaya Beranda tidak mengecek dua kali.
final premiumProvider = FutureProvider.family<bool, String>(
  (ref, uid) async => (await ref.watch(premiumStatusProvider(uid).future)).isPremium,
);

/// Kode akun + ID urut (kartu profil Beranda).
final profileIdentityProvider = FutureProvider.family<ProfileIdentity, String>((ref, uid) {
  final repo = ref.watch(accountRepositoryProvider);
  return viaHomeBootstrap<ProfileIdentity>(
      ref, uid, 'identity', (b) => b.identity, () => repo.getProfileIdentity(uid));
});

/// Saldo ZCoin per uid. Gagal = 0.
final coinBalanceProvider = FutureProvider.family<int, String>((ref, uid) {
  final repo = ref.watch(accountRepositoryProvider);
  return viaHomeBootstrap<int>(ref, uid, 'coins', (b) => b.coins, () => repo.getCoinBalance(uid));
});

final storeRepositoryProvider = Provider<StoreRepository>(
  (ref) => StoreRepository(ref.watch(supabaseDioProvider)),
);

/// Halaman Premium (paket + flash sale) dalam satu panggilan. Melempar kalau
/// gagal (UI tampilkan coba lagi).
final premiumStoreProvider = FutureProvider.autoDispose<PremiumStore>(
  (ref) => ref.watch(storeRepositoryProvider).getPremiumStore(),
);

/// Daftar paket Premium (turunan dari premiumStoreProvider, 1x fetch).
final premiumPackagesProvider = FutureProvider.autoDispose<List<PremiumPackage>>(
  (ref) async => (await ref.watch(premiumStoreProvider.future)).packages,
);

/// Status Flash Sale Premium (null = tidak sedang live). Dipakai kartu Home
/// dan harga coret di halaman Premium.
final flashSaleProvider = FutureProvider.autoDispose<FlashSale?>(
  (ref) async => (await ref.watch(premiumStoreProvider.future)).flashSale,
);

/// Daftar paket top up ZCoin. Melempar kalau gagal.
final coinPackagesProvider = FutureProvider.autoDispose<List<CoinPackage>>(
  (ref) => ref.watch(storeRepositoryProvider).getCoinPackages(),
);

/// Wallpaper yang dipasang user [uid] sebagai banner profil. Semua user boleh
/// (tidak khusus Premium); kalau ada, menang atas foto banner upload.
/// Gagal / belum dipasang = null.
final bannerWallpaperProvider = FutureProvider.family<CommentWallpaper?, String>((ref, uid) async {
  if (uid.isEmpty) return null;
  try {
    final m = await ref.watch(wallpaperRepositoryProvider).getBannerForUids([uid]);
    return m[uid];
  } catch (_) {
    return null;
  }
});

/// Banner profil yang tampil: wallpaper banner -> foto banner (Premium) -> null.
String? resolveProfileBanner({CommentWallpaper? wallpaper, required bool premium, String? customUrl}) {
  if (wallpaper != null) return wallpaper.url;
  if (premium && customUrl != null && customUrl.isNotEmpty) return customUrl;
  return null;
}

/// Kapan user [uid] terakhir aktif (tabel user_last_seen, dicatat server lewat
/// zenime-check-ban). Belum ada / gagal = null.
final lastSeenProvider = FutureProvider.autoDispose.family<DateTime?, String>((ref, uid) async {
  if (uid.isEmpty) return null;
  try {
    final res = await ref.watch(supabaseDioProvider).get<dynamic>(
      'rest/v1/user_last_seen',
      queryParameters: {'firebase_uid': 'eq.$uid', 'select': 'last_seen', 'limit': 1},
    );
    final d = res.data;
    if (d is List && d.isNotEmpty && d.first is Map) {
      final v = (d.first as Map)['last_seen'];
      if (v is String) return DateTime.tryParse(v);
    }
  } catch (_) {}
  return null;
});

/// Profil chat (username/avatar) per uid. Gagal = null.
final chatProfileProvider = FutureProvider.family<ChatProfile?, String>((ref, uid) async {
  final repo = ref.watch(chatRepositoryProvider);
  Future<ChatProfile?> plain() async {
    try {
      return await repo.getProfile(uid);
    } catch (_) {
      return null;
    }
  }

  return viaScreenSeed<ChatProfile?>('profile', uid,
      () => viaHomeBootstrap<ChatProfile?>(ref, uid, 'profile', (b) => b.profile, plain), plain);
});

/// Bio profil per uid. Gagal / belum ada = null (bio tidak ditampilkan).
final profileBioProvider = FutureProvider.family<String?, String>((ref, uid) async {
  if (uid.isEmpty) return null;
  try {
    return await ref.watch(chatRepositoryProvider).getBio(uid);
  } catch (_) {
    return null;
  }
});

/// Tanggal gabung Zenime per uid (Stat "Join Zenime" di profil). Gagal = null.
final joinDateProvider = FutureProvider.family<DateTime?, String>((ref, uid) async {
  if (uid.isEmpty) return null;
  final repo = ref.watch(chatRepositoryProvider);
  Future<DateTime?> plain() async {
    try {
      return await repo.getJoinDate(uid);
    } catch (_) {
      return null;
    }
  }

  return viaScreenSeed<DateTime?>('join', uid, plain, plain);
});

/// Status Premium user yang sedang login.
/// loading = belum tahu (auth / cek server belum selesai); belum login = false.
final myPremiumProvider = Provider<AsyncValue<bool>>((ref) {
  final auth = ref.watch(authUserProvider);
  if (auth.isLoading) return const AsyncLoading();
  final uid = auth.valueOrNull?.uid;
  if (uid == null || uid.isEmpty) return const AsyncData(false);
  return ref.watch(premiumProvider(uid));
});

/// Top 4 XP bulan ini buat slide carousel Beranda. Gagal = slide disembunyikan.
final heroTopXpProvider = FutureProvider.autoDispose<List<UserXpDisplay>>((ref) {
  final repo = ref.watch(xpRepositoryProvider);
  // Sinkron kalau salinan ada di memori -> tampil di frame pertama.
  return cacheFirstOr<List<UserXpDisplay>, List<UserXpDisplay>>(
    () => cacheFirst<List<UserXpDisplay>>(
      ref,
      key: 'hero_top_xp',
      fetch: () => repo.getTopXpDisplay(limit: 4),
      encode: (v) => [for (final u in v) PageCodec.xpToJson(u)],
      decode: (j) => nonEmpty(PageCodec.xpList(j)),
    ),
    (v) => v,
    const [],
  );
});

/// Top 4 clan buat slide carousel Beranda. Gagal = kolom clan kosong.
final heroTopClansProvider = FutureProvider.autoDispose<List<ClanSummary>>((ref) {
  final repo = ref.watch(chatRepositoryProvider);
  return cacheFirstOr<List<ClanSummary>, List<ClanSummary>>(
    () => cacheFirst<List<ClanSummary>>(
      ref,
      key: 'hero_top_clans',
      fetch: () => repo.getTopClans(limit: 4),
      encode: (v) => [for (final c in v) PageCodec.clanToJson(c)],
      decode: (j) => nonEmpty(PageCodec.clans(j)),
    ),
    (v) => v,
    const [],
  );
});

/// Panel Admin (role, ban akun/device). Aksi lewat Edge Function + Firebase ID Token.
final adminRepositoryProvider = Provider<AdminRepository>(
  (ref) => AdminRepository(ref.watch(supabaseDioProvider)),
);

final clanRepositoryProvider = Provider<ClanRepository>(
  (ref) => ClanRepository(
    ref.watch(supabaseDioProvider),
    ref.watch(chatRepositoryProvider),
  ),
);

/// Semua clan (urut level lalu XP) buat halaman Browse.
final allClansProvider = FutureProvider.autoDispose<List<Clan>>(
  (ref) => ref.watch(clanRepositoryProvider).browseClans(),
);

/// Clan yang diikuti user sekarang (null = belum gabung / belum login).
final myClanMembershipProvider = FutureProvider.autoDispose<ClanMember?>((ref) async {
  final uid = ref.watch(authUserProvider).valueOrNull?.uid;
  if (uid == null || uid.isEmpty) return null;
  return ref.watch(clanRepositoryProvider).getMyMembership(uid);
});

/// Relasi user dengan satu clan, menentukan tombol aksi di header.
enum ClanCta { login, join, pending, blockedOtherClan, member }

/// Semua data halaman detail clan.
class ClanDetailData {
  const ClanDetailData({
    required this.clan,
    required this.members,
    required this.levels,
    required this.premiumUids,
    required this.donations,
    required this.cta,
    required this.myUid,
    required this.myRole,
  });

  final Clan clan;
  final List<ClanMemberDisplay> members;
  final Map<String, int> levels;
  final Set<String> premiumUids;
  final List<ClanDonationEntry> donations;
  final ClanCta cta;
  final String myUid;

  /// Role user di clan INI (null kalau bukan member).
  final String? myRole;

  int get totalDonatedToday => donations.fold(0, (a, d) => a + d.amountToday);
}

/// Bangun [ClanDetailData] dari satu respons `screen-data` (aksi clan) dengan
/// aturan yang SAMA persis dengan jalur lama di bawah. null = data kurang
/// lengkap, pakai jalur lama.
Future<ClanDetailData?> _clanDetailFromScreenData(
  Map<String, dynamic> d,
  String clanId,
  String uid,
  ClanRepository repo,
) async {
  final clanRaw = d['clan'];
  if (clanRaw == null) throw const ClanException('Clan tidak ditemukan');
  if (clanRaw is! Map) return null;
  final clan = Clan.fromJson(Map<String, dynamic>.from(clanRaw));

  final membersRaw = d['members'];
  final profilesRaw = d['profiles'];
  if (membersRaw is! List || profilesRaw is! Map) return null;
  final profiles = Map<String, dynamic>.from(profilesRaw);
  Map<String, dynamic>? prof(String u) => profiles[u] is Map ? Map<String, dynamic>.from(profiles[u] as Map) : null;
  String nameOf(String u) {
    final n = (prof(u)?['username'] as String?) ?? '';
    return n.isEmpty ? 'Pengguna' : n;
  }

  final raw = membersRaw.whereType<Map>().map((e) => ClanMember.fromJson(Map<String, dynamic>.from(e))).toList();
  final list = [
    for (final m in raw)
      ClanMemberDisplay(
        firebaseUid: m.firebaseUid,
        role: m.role,
        totalContribution: m.totalContribution,
        joinedAt: m.joinedAt,
        username: nameOf(m.firebaseUid),
        avatarUrl: prof(m.firebaseUid)?['avatar_url'] as String?,
        userNumber: (prof(m.firebaseUid)?['user_number'] as num?)?.toInt(),
      ),
  ];
  final indexed = list.asMap().entries.toList()
    ..sort((a, b) {
      final byRole = ClanRoles.rank(b.value.role).compareTo(ClanRoles.rank(a.value.role));
      return byRole != 0 ? byRole : a.key.compareTo(b.key);
    });
  final members = indexed.map((e) => e.value).toList();

  // Keanggotaan sendiri (null = gagal dibaca server -> anggap belum gabung,
  // sama dengan catchError jalur lama).
  ClanMember? myMem;
  final memRaw = d['my_membership'];
  if (memRaw is Map && memRaw['row'] is Map) {
    myMem = ClanMember.fromJson(Map<String, dynamic>.from(memRaw['row'] as Map));
  }

  ClanCta cta;
  String? myRole;
  if (myMem == null) {
    final pending = d['pending'];
    cta = (pending is bool ? pending : await repo.getMyJoinRequestPending(clanId))
        ? ClanCta.pending
        : ClanCta.join;
  } else if (myMem.clanId != clanId) {
    cta = ClanCta.blockedOtherClan;
  } else {
    cta = ClanCta.member;
    myRole = myMem.role;
  }

  final levels = <String, int>{};
  final levelsRaw = d['levels'];
  if (levelsRaw is Map) {
    levelsRaw.forEach((k, v) {
      if (k is String && v is num) levels[k] = v.toInt();
    });
  }
  final premiumRaw = d['premium_uids'];
  final premiumUids = premiumRaw is List ? premiumRaw.whereType<String>().toSet() : <String>{};

  final roleByUid = {for (final m in members) m.firebaseUid: m.role};
  final sums = <String, int>{};
  final counts = <String, int>{};
  final donationsRaw = d['donations'];
  if (donationsRaw is List) {
    for (final row in donationsRaw.whereType<Map>()) {
      final u = (row['firebase_uid'] as String?) ?? '';
      if (u.isEmpty) continue;
      sums[u] = (sums[u] ?? 0) + ((row['amount'] as num?)?.toInt() ?? 0);
      counts[u] = (counts[u] ?? 0) + 1;
    }
  }
  final donations = [
    for (final e in sums.entries)
      ClanDonationEntry(
        firebaseUid: e.key,
        username: nameOf(e.key),
        avatarUrl: prof(e.key)?['avatar_url'] as String?,
        role: roleByUid[e.key] ?? ClanRoles.member,
        amountToday: e.value,
        donationCountToday: counts[e.key] ?? 0,
      ),
  ]..sort((a, b) => b.amountToday.compareTo(a.amountToday));

  return ClanDetailData(
    clan: clan,
    members: members,
    levels: levels,
    premiumUids: premiumUids,
    donations: donations,
    cta: cta,
    myUid: uid,
    myRole: myRole,
  );
}

final clanDetailProvider =
    FutureProvider.autoDispose.family<ClanDetailData, String>((ref, clanId) async {
  final repo = ref.watch(clanRepositoryProvider);
  final uid = ref.watch(authUserProvider).valueOrNull?.uid ?? '';
  final screenRepo = ref.watch(screenDataRepositoryProvider);
  final xpRepo = ref.watch(xpRepositoryProvider);

  // Jalur cepat: semua data halaman lewat SATU request (screen-data). Gagal
  // apa pun (kecuali clan memang tidak ada) -> jalur lama di bawah.
  if (uid.isNotEmpty) {
    try {
      final now = DateTime.now();
      final since = DateTime(now.year, now.month, now.day).toUtc().toIso8601String();
      final d = await screenRepo.clan(clanId, since);
      final built = await _clanDetailFromScreenData(d, clanId, uid, repo);
      if (built != null) return built;
    } on ClanException {
      rethrow;
    } catch (_) {}
  }

  final clan = await repo.getClan(clanId);
  // Daftar member wajib duluan (donasi, level, premium butuh uid-nya);
  // cek keanggotaan sendiri tidak saling butuh, jalan bareng.
  final membersF = repo.getMembers(clanId);
  final myMemF = uid.isEmpty
      ? Future<ClanMember?>.value(null)
      : repo.getMyMembership(uid).then<ClanMember?>((m) => m).catchError((_) => null);
  final members = await membersF;
  final myMem = await myMemF;

  ClanCta cta;
  String? myRole;
  if (uid.isEmpty) {
    cta = ClanCta.login;
  } else if (myMem == null) {
    cta = await repo.getMyJoinRequestPending(clanId) ? ClanCta.pending : ClanCta.join;
  } else if (myMem.clanId != clanId) {
    cta = ClanCta.blockedOtherClan;
  } else {
    cta = ClanCta.member;
    myRole = myMem.role;
  }

  final uids = members.map((m) => m.firebaseUid).toList();
  final donationsF = repo
      .getTodayDonations(clanId, roleByUid: {for (final m in members) m.firebaseUid: m.role})
      .catchError((_) => <ClanDonationEntry>[]);
  final levelsF = uids.isEmpty
      ? Future.value(<String, int>{})
      : xpRepo.getLevelsForUids(uids).catchError((_) => <String, int>{});
  final premiumF = uids.isEmpty
      ? Future.value(<String>{})
      : xpRepo.getPremiumUids(uids).catchError((_) => <String>{});

  return ClanDetailData(
    clan: clan,
    members: members,
    levels: await levelsF,
    premiumUids: await premiumF,
    donations: await donationsF,
    cta: cta,
    myUid: uid,
    myRole: myRole,
  );
});

/// Request join yang menunggu persetujuan (khusus officer ke atas).
final clanPendingRequestsProvider = FutureProvider.autoDispose
    .family<List<PendingJoinRequestDisplay>, String>(
  (ref, clanId) => ref.watch(clanRepositoryProvider).getPendingJoinRequests(clanId),
);

/// Top 3 donatur buat slide carousel Beranda. Gagal = slide disembunyikan.
final topSupportersProvider = FutureProvider.autoDispose<List<TopSupporter>>((ref) {
  final repo = ref.watch(xpRepositoryProvider);
  return cacheFirstOr<List<TopSupporter>, List<TopSupporter>>(
    () => cacheFirst<List<TopSupporter>>(
      ref,
      key: 'top_supporters_home',
      fetch: () => repo.getTopSupporters(),
      encode: (v) => [for (final s in v.take(3)) PageCodec.supporterToJson(s)],
      decode: (j) => nonEmpty(PageCodec.supporters(j)),
    ),
    (all) => all.take(3).toList(),
    const [],
  );
});

/// Daftar Top Support lengkap buat halaman Top Support. Melempar kalau gagal
/// (UI menampilkan error + coba lagi).
final topSupportersFullProvider = FutureProvider.autoDispose<List<TopSupporter>>((ref) {
  final repo = ref.watch(xpRepositoryProvider);
  return cacheFirst<List<TopSupporter>>(
    ref,
    key: 'top_supporters_full',
    fetch: () => repo.getTopSupporters(),
    encode: (v) => [for (final s in v) PageCodec.supporterToJson(s)],
    decode: (j) => nonEmpty(PageCodec.supporters(j)),
  );
});

final xpLeaderboardProvider = FutureProvider.autoDispose<List<UserXpDisplay>>((ref) {
  final repo = ref.watch(xpRepositoryProvider);
  return cacheFirst<List<UserXpDisplay>>(
    ref,
    key: 'xp_leaderboard',
    fetch: () => repo.getLeaderboardDisplay(),
    encode: (v) => [for (final u in v) PageCodec.xpToJson(u)],
    decode: (j) => nonEmpty(PageCodec.xpList(j)),
  );
});

/// Leaderboard XP per periode (harian / mingguan / bulanan).
final xpLeaderboardByPeriodProvider =
    FutureProvider.autoDispose.family<List<UserXpDisplay>, XpPeriod>((ref, period) {
  if (period == XpPeriod.monthly) return ref.watch(xpLeaderboardProvider.future);
  final repo = ref.watch(xpRepositoryProvider);
  return cacheFirst<List<UserXpDisplay>>(
    ref,
    key: 'xp_leaderboard_${period.name}',
    fetch: () => repo.getLeaderboardDisplay(period: period),
    encode: (v) => [for (final u in v) PageCodec.xpToJson(u)],
    decode: (j) => nonEmpty(PageCodec.xpList(j)),
  );
});

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  final repo = AuthRepository(
    ref.watch(chatRepositoryProvider),
    ref.watch(supabaseDioProvider),
  );
  ref.onDispose(repo.dispose);
  return repo;
});

/// User yang sedang login (null = belum login / email belum diverifikasi).
final authUserProvider = StreamProvider<User?>(
  (ref) => ref.watch(authRepositoryProvider).userStream,
);

/// Klip Cuplix untuk section "Cuplix" di Beranda (10 klip teratas). Gagal ->
/// list kosong, jadi section-nya saja yang hilang dan Beranda tetap jalan.
final homeCuplixProvider = FutureProvider.autoDispose<List<CuplixItem>>((ref) async {
  try {
    final (list, _) = await ref.watch(repositoryProvider).getCuplixScroll();
    return list.where((c) => c.thumbnailUrl.isNotEmpty).take(10).toList();
  } catch (_) {
    return const [];
  }
});

/// Tag clan satu user (null = belum gabung clan / gagal).
/// Clan user [uid] (id, nama, tag) untuk pil clan di header profil.
final userClanInfoProvider =
    FutureProvider.autoDispose.family<({String id, String name, String tag})?, String>((ref, uid) async {
  if (uid.isEmpty) return null;
  try {
    return await ref.watch(chatRepositoryProvider).getClanInfoForUid(uid);
  } catch (_) {
    return null;
  }
});

final userClanTagProvider = FutureProvider.autoDispose.family<String?, String>((ref, uid) async {
  if (uid.isEmpty) return null;
  final repo = ref.watch(chatRepositoryProvider);
  Future<String?> plain() async {
    try {
      final map = await repo.getClanTagsForUids([uid]);
      return map[uid];
    } catch (_) {
      return null;
    }
  }

  return viaScreenSeed<String?>('clan_tag', uid, plain, plain);
});

/// Komentar milik 1 user (tab Komentar di Profil). Gagal = error (UI tampil pesan).
final myCommentsProvider =
    FutureProvider.autoDispose.family<List<EpisodeComment>, String>(
  (ref, uid) => ref.watch(commentRepositoryProvider).getMyComments(uid),
);

/// Total komentar milik 1 user (stat di Profil). Gagal = null.
final myCommentCountProvider = FutureProvider.autoDispose.family<int?, String>((ref, uid) async {
  final repo = ref.watch(commentRepositoryProvider);
  Future<int?> plain() async {
    try {
      return await repo.getMyCommentCount(uid);
    } catch (_) {
      return null;
    }
  }

  return viaScreenSeed<int?>('comment_count', uid, plain, plain);
});

final friendRepositoryProvider = Provider<FriendRepository>(
  (ref) => FriendRepository(
    ref.watch(supabaseDioProvider),
    ref.watch(chatRepositoryProvider),
  ),
);

final clanChatRepositoryProvider = Provider<ClanChatRepository>(
  (ref) => ClanChatRepository(ref.watch(supabaseDioProvider)),
);

/// Absen harian clan (Edge Function `clan-daily`).
final clanDailyRepositoryProvider = Provider<ClanDailyRepository>(
  (ref) => ClanDailyRepository(ref.watch(supabaseDioProvider)),
);

/// Mode join, level minimal & undangan clan (Edge Function `clan-access`).
final clanAccessRepositoryProvider = Provider<ClanAccessRepository>(
  (ref) => ClanAccessRepository(ref.watch(supabaseDioProvider)),
);

/// Jumlah chat belum dibaca untuk badge tab Teman & Clan.
final chatUnreadRepositoryProvider = Provider<ChatUnreadRepository>(
  (ref) => ChatUnreadRepository(ref.watch(supabaseDioProvider)),
);

/// Stiker (katalog publik + upload Premium + review admin).
final stickerRepositoryProvider = Provider<StickerRepository>(
  (ref) => StickerRepository(ref.watch(supabaseDioProvider)),
);

/// Katalog stiker yang disetujui, per kode. Disimpan selama app hidup;
/// di-refresh saat lembar stiker dibuka.
final stickerCatalogProvider = FutureProvider<Map<String, Sticker>>((ref) async {
  final list = await ref.watch(stickerRepositoryProvider).catalog();
  return {for (final s in list) s.code: s};
});

/// Satu stiker untuk dirender di pesan. Cari di katalog dulu; kalau belum ada
/// (baru disetujui setelah katalog dimuat), ambil satu dari server.
/// null = kode tidak ada / sudah diturunkan.
final stickerByCodeProvider = FutureProvider.family<Sticker?, String>((ref, code) async {
  final catalog = await ref.watch(stickerCatalogProvider.future).catchError((_) => <String, Sticker>{});
  final hit = catalog[code];
  if (hit != null) return hit;
  try {
    return await ref.read(stickerRepositoryProvider).byCode(code);
  } catch (_) {
    return null;
  }
});

final privateChatRepositoryProvider = Provider<PrivateChatRepository>(
  (ref) => PrivateChatRepository(ref.watch(supabaseDioProvider)),
);

/// Jumlah permintaan pertemanan masuk yang belum direspon (badge di Profil).
/// Gagal / belum login = 0.
final incomingFriendRequestsProvider = FutureProvider.autoDispose<int>((ref) async {
  final uid = ref.watch(authUserProvider).valueOrNull?.uid;
  if (uid == null || uid.isEmpty) return 0;
  final repo = ref.watch(friendRepositoryProvider);
  return viaHomeBootstrap<int>(ref, uid, 'friend_requests', (b) => b.friendRequests, () async {
    try {
      return await repo.countIncomingRequests(uid);
    } catch (_) {
      return 0;
    }
  });
});

/// Data satu layar dalam satu request (Edge Function `screen-data`).
final screenDataRepositoryProvider = Provider<ScreenDataRepository>(
  (ref) => ScreenDataRepository(ref.watch(supabaseDioProvider)),
);

// ---------------------------------------------------------------------------
// Data awal Beranda dalam SATU request (Edge Function `home-bootstrap`).
//
// Alur buka app untuk akun sendiri:
//  1. Salinan terakhir di HP langsung ditampilkan (tanpa nunggu jaringan).
//  2. home-bootstrap diambil sekali; begitu datang, semua kartu ikut terbarui.
//  3. Setelah itu tiap provider kembali ke jalur lamanya sendiri (mis. saldo
//     di-invalidate setelah beli -> ambil saldo terbaru, bukan data awal).
// Kalau home-bootstrap gagal / belum dideploy, semua otomatis pakai jalur lama.

final homeBootstrapRepositoryProvider = Provider<HomeBootstrapRepository>(
  (ref) => HomeBootstrapRepository(ref.watch(supabaseDioProvider)),
);

/// Salinan terakhir di HP untuk akun yang login.
final cachedHomeBootstrapProvider = FutureProvider<HomeBootstrap?>((ref) async {
  final uid = ref.watch(authUserProvider.select((a) => a.valueOrNull?.uid));
  if (uid == null || uid.isEmpty) return null;
  return ref.watch(homeBootstrapRepositoryProvider).loadCache(uid);
});

/// Data segar dari server (null = gagal, pakai jalur lama).
final homeBootstrapProvider = FutureProvider<HomeBootstrap?>((ref) async {
  final uid = ref.watch(authUserProvider.select((a) => a.valueOrNull?.uid));
  if (uid == null || uid.isEmpty) return null;
  final repo = ref.watch(homeBootstrapRepositoryProvider);
  try {
    final b = await repo.fetch();
    if (b.uid != uid) return null;
    await repo.saveCache(b);
    return b;
  } catch (_) {
    return null;
  }
});

/// Bagian (field|uid) yang sudah memakai data segar home-bootstrap.
final Set<String> _homeBootstrapUsed = <String>{};

/// Ambil satu bagian data akun sendiri dari home-bootstrap (cache dulu, lalu
/// data segar). Untuk uid orang lain, atau setelah data awal terpakai, atau
/// kalau bagian itu kosong, langsung pakai [fallback] (jalur lama).
Future<T> viaHomeBootstrap<T>(
  Ref<Object?> ref,
  String uid,
  String field,
  T? Function(HomeBootstrap b) pick,
  Future<T> Function() fallback,
) async {
  final me = ref.watch(authUserProvider.select((a) => a.valueOrNull?.uid));
  final key = '$field|$uid';
  if (me == null || me.isEmpty || me != uid || _homeBootstrapUsed.contains(key)) {
    return fallback();
  }
  final fresh = ref.watch(homeBootstrapProvider);
  if (fresh.hasValue) {
    _homeBootstrapUsed.add(key);
    final b = fresh.value;
    final v = b == null ? null : pick(b);
    return v ?? await fallback();
  }
  // Data segar belum datang: tampilkan salinan terakhir kalau ada. Provider
  // ini otomatis jalan ulang begitu data segar tiba (karena di-watch).
  final cached = ref.watch(cachedHomeBootstrapProvider).valueOrNull;
  final c = cached == null ? null : pick(cached);
  if (c != null) return c;
  // Belum ada salinan: tunggu data segar. Kunci TIDAK ditandai di sini; begitu
  // data segar tiba provider jalan ulang lewat cabang hasValue di atas (tanpa
  // request tambahan) dan menandainya di sana.
  final b = await ref.watch(homeBootstrapProvider.future);
  final v = b == null ? null : pick(b);
  return v ?? await fallback();
}

// ---------------------------------------------------------------------------
// Notifikasi (lonceng + push), Edge Function `zenime-notify`.

final notificationRepositoryProvider = Provider<NotificationRepository>(
  (ref) => NotificationRepository(ref.watch(supabaseDioProvider)),
);

/// Jumlah notif belum dibaca (badge lonceng Beranda). Gagal = 0.
/// Pertama kali dari home-bootstrap (tanpa request tambahan); setelah itu
/// di-refresh lewat invalidate (push masuk, buka/tutup layar Notifikasi).
final unreadNotificationsProvider = FutureProvider<int>((ref) async {
  final uid = ref.watch(authUserProvider).valueOrNull?.uid;
  if (uid == null || uid.isEmpty) return 0;
  final repo = ref.watch(notificationRepositoryProvider);
  return viaHomeBootstrap<int>(ref, uid, 'unread', (b) => b.unread, () async {
    try {
      return await repo.unreadCount();
    } catch (_) {
      return 0;
    }
  });
});

// ---------------------------------------------------------------------------
// Keamanan: laporkan, blokir, hapus akun (Edge Function `zenime-safety`).

final safetyRepositoryProvider = Provider<SafetyRepository>(
  (ref) => SafetyRepository(ref.watch(supabaseDioProvider)),
);

/// Set uid yang diblokir user yang sedang login. Pesan dari uid ini
/// disembunyikan di Chat Global dan percakapan DM-nya ditutup.
final blockedUsersProvider =
    NotifierProvider<BlockedUsersNotifier, Set<String>>(BlockedUsersNotifier.new);

class BlockedUsersNotifier extends Notifier<Set<String>> {
  bool _loaded = false;

  @override
  Set<String> build() {
    // Ganti akun / logout -> daftar blokir dimuat ulang.
    ref.watch(authUserProvider.select((a) => a.valueOrNull?.uid));
    _loaded = false;
    Future.microtask(refresh);
    return const {};
  }

  bool get _loggedIn =>
      FirebaseConfig.ready && FirebaseAuth.instance.currentUser != null;

  Future<void> refresh() async {
    if (!_loggedIn) return;
    try {
      final list = await ref.read(safetyRepositoryProvider).listBlocks();
      state = list.map((e) => e.uid).toSet();
      _loaded = true;
    } catch (_) {
      // Gagal ambil daftar: biarkan state lama, coba lagi nanti.
    }
  }

  Future<void> ensureLoaded() async {
    if (!_loaded) await refresh();
  }

  Future<void> block(String uid) async {
    await ref.read(safetyRepositoryProvider).block(uid);
    state = {...state, uid};
  }

  Future<void> unblock(String uid) async {
    await ref.read(safetyRepositoryProvider).unblock(uid);
    state = {...state}..remove(uid);
  }
}
