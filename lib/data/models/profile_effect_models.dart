import '../../core/supabase_config.dart';
import 'avatar_frame_models.dart' show AvatarFrameTier;

/// Efek Profil animasi (ditumpuk di atas kartu profil). Server menyimpan
/// katalog (id, nama, harga, tier, lapisan), kepemilikan, dan efek yang dipakai.
///
/// File ada di bucket Storage publik [kProfileEffectBucket]:
/// - l/<hash>.webp : lapisan animasi (WebP animasi, menutupi seluruh kartu)
/// - t/<id>.<ext>  : gambar pratinjau untuk grid Shop

const String kProfileEffectBucket = 'profile-effects';

final RegExp _kEffectIdRe = RegExp(r'^[a-z0-9_]{2,32}$');
final RegExp _kLayerFileRe = RegExp(r'^[0-9a-f]{8,64}$');
final RegExp _kThumbRe = RegExp(r'^t/[a-z0-9_]{2,32}\.(png|webp|gif|jpg)$');

bool isValidEffectId(String? id) => id != null && _kEffectIdRe.hasMatch(id);

String _publicUrl(String path) =>
    '${SupabaseConfig.url}/storage/v1/object/public/$kProfileEffectBucket/$path';

int _int(Object? v) => (v as num?)?.toInt() ?? 0;

int _ms(Object? v) {
  final n = _int(v);
  return n < 0 ? 0 : (n > 600000 ? 600000 : n);
}

/// Satu lapisan efek. Aturan waktunya meniru Discord:
/// - muncul setelah [startMs] sejak efek mulai diputar,
/// - main sekali (semua frame), lalu hilang,
/// - kalau [loop], muncul lagi setelah jeda [delayMs], terus berulang.
class ProfileEffectLayer {
  const ProfileEffectLayer({
    required this.files,
    required this.loop,
    required this.startMs,
    required this.delayMs,
    required this.z,
  });

  /// File pertama = utama; sisanya alternatif yang dipilih acak tiap putaran.
  final List<String> files;
  final bool loop;
  final int startMs;
  final int delayMs;
  final int z;

  String url(String file) => _publicUrl('l/$file.webp');

  static ProfileEffectLayer? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final main = raw['f'];
    if (main is! String || !_kLayerFileRe.hasMatch(main)) return null;
    final alt = raw['alt'];
    return ProfileEffectLayer(
      files: [
        main,
        if (alt is List) ...alt.whereType<String>().where(_kLayerFileRe.hasMatch),
      ],
      loop: raw['loop'] == true,
      startMs: _ms(raw['start']),
      delayMs: _ms(raw['delay']),
      z: _int(raw['z']),
    );
  }

  static List<ProfileEffectLayer> listFromJson(Object? raw) {
    if (raw is! List) return const [];
    final out = raw.map(fromJson).whereType<ProfileEffectLayer>().toList()
      ..sort((a, b) => a.z.compareTo(b.z));
    return out;
  }

  @override
  bool operator ==(Object other) =>
      other is ProfileEffectLayer &&
      other.loop == loop &&
      other.startMs == startMs &&
      other.delayMs == delayMs &&
      other.z == z &&
      other.files.join(',') == files.join(',');

  @override
  int get hashCode => Object.hash(files.join(','), loop, startMs, delayMs, z);
}

/// Efek yang siap diputar: id + lapisan (urut zIndex, bawah ke atas).
class ProfileEffect {
  const ProfileEffect({required this.id, required this.layers});

  final String id;
  final List<ProfileEffectLayer> layers;

  @override
  bool operator ==(Object other) => other is ProfileEffect && other.id == id;

  @override
  int get hashCode => id.hashCode;
}

class ProfileEffectItem {
  const ProfileEffectItem({
    required this.id,
    required this.name,
    required this.owned,
    required this.layers,
    this.thumb,
    this.tier = AvatarFrameTier.basic,
    this.exclusive,
  });

  final String id;
  final String name;
  final bool owned;
  final List<ProfileEffectLayer> layers;
  final String? thumb;
  final AvatarFrameTier tier;

  /// 'top_giver' = khusus Top Giver #1–#10 (tidak ada di spin, tidak bisa ditukar).
  final String? exclusive;

  bool get isTopGiver => exclusive == 'top_giver';

  String? get thumbUrl => thumb == null ? null : _publicUrl(thumb!);

  ProfileEffect get effect => ProfileEffect(id: id, layers: layers);

  static ProfileEffectItem? fromJson(Map<String, dynamic> j) {
    final id = j['id'];
    if (id is! String || !isValidEffectId(id)) return null;
    final layers = ProfileEffectLayer.listFromJson(j['layers']);
    if (layers.isEmpty) return null;
    final thumb = j['thumb'];
    final ex = j['exclusive'];
    return ProfileEffectItem(
      id: id,
      name: (j['name'] as String?) ?? id,
      owned: j['owned'] == true,
      layers: layers,
      thumb: thumb is String && _kThumbRe.hasMatch(thumb) ? thumb : null,
      tier: AvatarFrameTier.parse(j['tier']),
      exclusive: ex is String && ex.isNotEmpty ? ex : null,
    );
  }

  ProfileEffectItem copyWith({bool? owned}) => ProfileEffectItem(
        id: id,
        name: name,
        owned: owned ?? this.owned,
        layers: layers,
        thumb: thumb,
        tier: tier,
        exclusive: exclusive,
      );
}

/// Angka-angka aturan dari server (harga spin, peluang, serpihan, tiket).
class ProfileEffectSettings {
  const ProfileEffectSettings({
    this.spinCost = 1000,
    this.spin10Cost = 9000,
    this.rateBasic = 75,
    this.rateStandard = 22,
    this.ratePremium = 3,
    this.exchange = const {},
    this.shardGain = const {},
    this.watchMinutesPerTicket = 60,
    this.watchTicketsPerDay = 2,
    this.dailyTickets = 1,
  });

  final int spinCost;
  final int spin10Cost;
  final int rateBasic;
  final int rateStandard;
  final int ratePremium;
  final Map<AvatarFrameTier, int> exchange;
  final Map<AvatarFrameTier, int> shardGain;
  final int watchMinutesPerTicket;
  final int watchTicketsPerDay;
  final int dailyTickets;

  int exchangeCost(AvatarFrameTier t) => exchange[t] ?? 0;
  int rate(AvatarFrameTier t) => switch (t) {
        AvatarFrameTier.basic => rateBasic,
        AvatarFrameTier.standard => rateStandard,
        AvatarFrameTier.premium => ratePremium,
      };

  static Map<AvatarFrameTier, int> _tierMap(Object? raw) {
    if (raw is! Map) return const {};
    return {
      for (final t in AvatarFrameTier.values)
        if (raw[t.name] is num) t: _int(raw[t.name]),
    };
  }

  factory ProfileEffectSettings.fromJson(Object? raw) {
    if (raw is! Map) return const ProfileEffectSettings();
    return ProfileEffectSettings(
      spinCost: _int(raw['spin_cost']),
      spin10Cost: _int(raw['spin10_cost']),
      rateBasic: _int(raw['rate_basic']),
      rateStandard: _int(raw['rate_standard']),
      ratePremium: _int(raw['rate_premium']),
      exchange: _tierMap(raw['exchange']),
      shardGain: _tierMap(raw['shard_gain']),
      watchMinutesPerTicket: _int(raw['watch_minutes_per_ticket']),
      watchTicketsPerDay: _int(raw['watch_tickets_per_day']),
      dailyTickets: _int(raw['daily_tickets']),
    );
  }
}

/// Hadiah rank: sekali per rank, pilih 1 efek dari tier rank itu.
class ProfileEffectRankReward {
  const ProfileEffectRankReward({
    required this.rank,
    required this.name,
    required this.minLevel,
    required this.tier,
    required this.reached,
    this.claimedEffect,
  });

  final String rank;
  final String name;
  final int minLevel;
  final AvatarFrameTier tier;
  final bool reached;
  final String? claimedEffect;

  bool get claimed => claimedEffect != null;
  bool get claimable => reached && !claimed;

  static ProfileEffectRankReward? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final rank = raw['rank'];
    if (rank is! String || rank.isEmpty) return null;
    final c = raw['claimed_effect'];
    return ProfileEffectRankReward(
      rank: rank,
      name: (raw['name'] as String?) ?? rank,
      minLevel: _int(raw['min_level']),
      tier: AvatarFrameTier.parse(raw['tier']),
      reached: raw['reached'] == true,
      claimedEffect: c is String && isValidEffectId(c) ? c : null,
    );
  }
}

class ProfileEffectState {
  const ProfileEffectState({
    required this.balance,
    required this.effects,
    this.equippedId,
    this.tickets = 0,
    this.shards = 0,
    this.pity = 0,
    this.pityMax = 30,
    this.dailyAvailable = false,
    this.watchMinutesToday = 0,
    this.watchTicketsToday = 0,
    this.level = 0,
    this.isTopGiver = false,
    this.settings = const ProfileEffectSettings(),
    this.rankRewards = const [],
  });

  /// Saldo ZCoin.
  final int balance;
  final List<ProfileEffectItem> effects;
  final String? equippedId;
  final int tickets;
  final int shards;
  final int pity;
  final int pityMax;
  final bool dailyAvailable;
  final int watchMinutesToday;
  final int watchTicketsToday;
  final int level;
  final bool isTopGiver;
  final ProfileEffectSettings settings;
  final List<ProfileEffectRankReward> rankRewards;

  /// Sisa spin sampai Premium dijamin keluar.
  int get pityLeft => (pityMax - pity).clamp(1, pityMax < 1 ? 1 : pityMax).toInt();

  ProfileEffectItem? byId(String? id) {
    if (id == null) return null;
    for (final e in effects) {
      if (e.id == id) return e;
    }
    return null;
  }

  ProfileEffectItem? get equipped => byId(equippedId);

  factory ProfileEffectState.fromJson(Map<String, dynamic> j) {
    final raw = j['effects'];
    final effects = raw is List
        ? raw
            .whereType<Map>()
            .map((e) => ProfileEffectItem.fromJson(Map<String, dynamic>.from(e)))
            .whereType<ProfileEffectItem>()
            .toList()
        : <ProfileEffectItem>[];
    final rr = j['rank_rewards'];
    final eq = j['equipped_id'];
    return ProfileEffectState(
      balance: _int(j['zcoin'] ?? j['balance']),
      effects: effects,
      equippedId: eq is String && isValidEffectId(eq) ? eq : null,
      tickets: _int(j['tickets']),
      shards: _int(j['shards']),
      pity: _int(j['pity']),
      pityMax: _int(j['pity_max']) > 0 ? _int(j['pity_max']) : 30,
      dailyAvailable: j['daily_available'] == true,
      watchMinutesToday: _int(j['watch_minutes_today']),
      watchTicketsToday: _int(j['watch_tickets_today']),
      level: _int(j['level']),
      isTopGiver: j['is_top_giver'] == true,
      settings: ProfileEffectSettings.fromJson(j['settings']),
      rankRewards: rr is List
          ? rr.map(ProfileEffectRankReward.fromJson).whereType<ProfileEffectRankReward>().toList()
          : const [],
    );
  }

  ProfileEffectState copyWith({
    int? balance,
    List<ProfileEffectItem>? effects,
    String? Function()? equippedId,
    int? tickets,
    int? shards,
    int? pity,
    bool? dailyAvailable,
  }) =>
      ProfileEffectState(
        balance: balance ?? this.balance,
        effects: effects ?? this.effects,
        equippedId: equippedId != null ? equippedId() : this.equippedId,
        tickets: tickets ?? this.tickets,
        shards: shards ?? this.shards,
        pity: pity ?? this.pity,
        pityMax: pityMax,
        dailyAvailable: dailyAvailable ?? this.dailyAvailable,
        watchMinutesToday: watchMinutesToday,
        watchTicketsToday: watchTicketsToday,
        level: level,
        isTopGiver: isTopGiver,
        settings: settings,
        rankRewards: rankRewards,
      );
}

/// Satu hasil spin.
class ProfileEffectSpinResult {
  const ProfileEffectSpinResult({required this.item, required this.duplicate, required this.shards});

  /// [ProfileEffectItem.owned] selalu true (efek masuk koleksi).
  final ProfileEffectItem item;
  final bool duplicate;
  final int shards;

  static ProfileEffectSpinResult? fromJson(Object? raw) {
    if (raw is! Map || raw['effect'] is! Map) return null;
    final item = ProfileEffectItem.fromJson(
        {...Map<String, dynamic>.from(raw['effect'] as Map), 'owned': true});
    if (item == null) return null;
    return ProfileEffectSpinResult(
      item: item,
      duplicate: raw['duplicate'] == true,
      shards: _int(raw['shards']),
    );
  }
}

class ProfileEffectSpinOutcome {
  const ProfileEffectSpinOutcome({
    required this.results,
    required this.shardsGained,
    required this.tickets,
    required this.shards,
    required this.pity,
    required this.balance,
  });

  final List<ProfileEffectSpinResult> results;
  final int shardsGained;
  final int tickets;
  final int shards;
  final int pity;
  final int balance;

  /// Hasil terbaik (tier tertinggi; seri = yang baru didapat).
  ProfileEffectSpinResult? get best {
    ProfileEffectSpinResult? b;
    for (final r in results) {
      if (b == null ||
          r.item.tier.index > b.item.tier.index ||
          (r.item.tier == b.item.tier && b.duplicate && !r.duplicate)) {
        b = r;
      }
    }
    return b;
  }

  factory ProfileEffectSpinOutcome.fromJson(Map<String, dynamic> j) {
    final raw = j['results'];
    return ProfileEffectSpinOutcome(
      results: raw is List
          ? raw.map(ProfileEffectSpinResult.fromJson).whereType<ProfileEffectSpinResult>().toList()
          : const [],
      shardsGained: _int(j['shards_gained']),
      tickets: _int(j['tickets']),
      shards: _int(j['shards']),
      pity: _int(j['pity']),
      balance: _int(j['zcoin']),
    );
  }
}
