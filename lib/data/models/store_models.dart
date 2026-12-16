import 'account_models.dart';

int _int(dynamic v) {
  if (v is num) return v.toInt();
  if (v is String) return int.tryParse(v.trim()) ?? 0;
  return 0;
}

String? _strOrNull(dynamic v) {
  if (v == null) return null;
  final s = v.toString().trim();
  return s.isEmpty ? null : s;
}

/// "Rp" tanpa simbol: 1500000 -> "1.500.000".
String formatRupiah(int amount) => formatZCoin(amount);

/// Paket Premium dari Edge Function `zenime-list-packages`.
/// Port PremiumPackage di Zenime.
class PremiumPackage {
  const PremiumPackage({
    required this.id,
    required this.label,
    required this.durationText,
    required this.price,
    this.badge,
    this.bonusCoin = 0,
    this.bonusXp = 0,
    this.salePrice,
  });

  final String id;
  final String label;
  final String durationText;
  final int price;
  final String? badge;

  /// Harga flash sale dari server (sudah dibulatkan, SAMA dengan yang ditagih
  /// saat checkout). null = tidak sedang diskon. Hanya dipakai di app.
  final int? salePrice;

  /// Bonus XP (masuk level & leaderboard bulanan) setelah pembayaran
  /// terverifikasi. 0 = tanpa bonus / server belum kirim field-nya.
  final int bonusXp;

  /// Bonus ZCoin yang dikasih server setelah pembayaran premium terverifikasi
  /// (0 = tanpa bonus / server belum kirim field-nya).
  final int bonusCoin;

  factory PremiumPackage.fromJson(Map<String, dynamic> j) {
    final price = _int(j['price']);
    final rawSale = j['sale_price'];
    int? sale;
    if (rawSale != null) {
      final s = _int(rawSale);
      // Anggap diskon hanya kalau benar-benar lebih murah dari harga asli.
      if (s > 0 && s < price) sale = s;
    }
    return PremiumPackage(
      id: j['id']?.toString() ?? '',
      label: j['label']?.toString() ?? '',
      durationText: j['duration_text']?.toString() ?? '',
      price: price,
      badge: _strOrNull(j['badge']),
      bonusCoin: _int(j['bonus_coin']),
      bonusXp: _int(j['bonus_xp']),
      salePrice: sale,
    );
  }

  /// Sedang diskon flash sale?
  bool get onSale => salePrice != null;

  /// Harga yang berlaku sekarang (diskon kalau ada, kalau tidak harga asli).
  int get effectivePrice => salePrice ?? price;

  /// "12 bulan" -> 12, "1 tahun" -> 12. null kalau teks durasi tidak berangka.
  int? get months {
    final m = RegExp(r'\d+').firstMatch(durationText);
    final n = m == null ? null : int.tryParse(m.group(0)!);
    if (n == null || n <= 0) return null;
    return durationText.toLowerCase().contains('tahun') ? n * 12 : n;
  }

  /// Harga per bulan, hanya untuk paket lebih dari sebulan.
  int? get perMonth {
    final m = months;
    return (m != null && m > 1) ? price ~/ m : null;
  }
}

/// Persen hemat tiap paket, dibanding harga per bulan tertinggi (biasanya
/// paket 1 bulan). Hanya paket yang hemat minimal 5% yang masuk.
Map<String, int> premiumSavingPercents(List<PremiumPackage> packages) {
  double? base;
  for (final p in packages) {
    final m = p.months;
    if (m == null) continue;
    final perMonth = p.price / m;
    if (base == null || perMonth > base) base = perMonth;
  }
  final out = <String, int>{};
  final b = base;
  if (b == null || b <= 0) return out;
  for (final p in packages) {
    final m = p.months;
    if (m == null || m <= 1) continue;
    final pct = (((b - p.price / m) / b) * 100).toInt();
    if (pct >= 5) out[p.id] = pct;
  }
  return out;
}

/// Status Flash Sale Premium dari server (top-level `flash_sale` di
/// `zenime-list-packages`, atau hasil `zenime-admin-flash-sale`).
class FlashSale {
  const FlashSale({
    required this.active,
    required this.title,
    this.subtitle,
    this.percent = 0,
    this.roundTo = 500,
    this.endsAt,
  });

  final bool active;
  final String title;
  final String? subtitle;
  final int percent;

  /// Pembulatan harga (rupiah). Hanya relevan di form admin.
  final int roundTo;

  /// Waktu berakhir (UTC dari server). null = tanpa batas waktu.
  final DateTime? endsAt;

  /// Aktif DAN belum lewat waktunya (dipakai untuk tampilan).
  bool get isLive =>
      active && (endsAt == null || endsAt!.isAfter(DateTime.now()));

  factory FlashSale.fromJson(Map<String, dynamic> j) {
    DateTime? ends;
    final raw = j['ends_at'];
    if (raw is String && raw.trim().isNotEmpty) {
      ends = DateTime.tryParse(raw)?.toLocal();
    }
    return FlashSale(
      active: j['active'] == true,
      title: j['title']?.toString().trim().isNotEmpty == true
          ? j['title'].toString()
          : 'Flash Sale Premium',
      subtitle: _strOrNull(j['subtitle']),
      percent: _int(j['percent']),
      roundTo: j['round_to'] == null ? 500 : _int(j['round_to']),
      endsAt: ends,
    );
  }
}

/// Isi halaman Premium dalam satu panggilan `zenime-list-packages`:
/// daftar paket + status flash sale (null kalau tidak sedang live).
class PremiumStore {
  const PremiumStore({required this.packages, this.flashSale});

  final List<PremiumPackage> packages;
  final FlashSale? flashSale;

  factory PremiumStore.fromJson(Map<String, dynamic> j) {
    final rawP = j['packages'];
    final pkgs = rawP is List
        ? rawP
            .whereType<Map>()
            .map((e) => PremiumPackage.fromJson(Map<String, dynamic>.from(e)))
            .toList()
        : <PremiumPackage>[];
    final rawFs = j['flash_sale'];
    final fs = rawFs is Map
        ? FlashSale.fromJson(Map<String, dynamic>.from(rawFs))
        : null;
    return PremiumStore(
      packages: pkgs,
      flashSale: (fs != null && fs.isLive) ? fs : null,
    );
  }
}

/// Paket top up ZCoin dari `zenime-list-coin-packages`. Port CoinPackage.
class CoinPackage {
  const CoinPackage({
    required this.id,
    required this.label,
    required this.coinAmount,
    required this.bonusCoin,
    required this.price,
  });

  final String id;
  final String label;
  final int coinAmount;
  final int bonusCoin;
  final int price;

  factory CoinPackage.fromJson(Map<String, dynamic> j) => CoinPackage(
        id: j['id']?.toString() ?? '',
        label: j['label']?.toString() ?? '',
        coinAmount: _int(j['coin_amount']),
        bonusCoin: _int(j['bonus_coin']),
        price: _int(j['price']),
      );

  /// Total ZCoin yang diterima (pokok + bonus).
  int get totalCoin => coinAmount + bonusCoin;

  /// Bonus dalam persen dari jumlah pokok (dibulatkan ke bawah).
  int get bonusPercent => coinAmount > 0 ? bonusCoin * 100 ~/ coinAmount : 0;
}
