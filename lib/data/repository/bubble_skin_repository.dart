import 'package:dio/dio.dart';

import 'authed_function.dart';

class BubbleSkinException implements Exception {
  const BubbleSkinException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Satu skin bubble di toko (harga dari tabel `bubble_skin_catalog`).
class BubbleSkinOffer {
  const BubbleSkinOffer({
    required this.id,
    required this.label,
    required this.price,
    required this.tier,
    required this.style,
    required this.owned,
  });

  final String id;
  final String label;
  final int price;

  /// biasa | langka | epik | legenda
  final String tier;

  /// imut | keren | mewah
  final String style;
  final bool owned;
}

class BubbleSkinShop {
  const BubbleSkinShop({required this.offers, required this.equipped});

  final List<BubbleSkinOffer> offers;

  /// Skin yang sedang dipasang; null = bubble biasa.
  final String? equipped;
}

/// Toko bubble chat: baca katalog/kepemilikan lewat PostgREST, beli & pasang
/// lewat Edge Function `bubble-skin` (UID dari token, ZCoin dipotong di server).
class BubbleSkinRepository {
  BubbleSkinRepository(this._dio);

  final Dio _dio;

  static const String _fn = 'bubble-skin';
  static final RegExp _uidRe = RegExp(r'^[A-Za-z0-9_-]{1,128}$');

  static List<Map<String, dynamic>> _rows(dynamic data) => data is List
      ? data.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
      : const <Map<String, dynamic>>[];

  String _msg(Object e, String fallback) {
    if (e is DioException) {
      final d = e.response?.data;
      if (d is Map && d['error'] is String) return d['error'] as String;
      return 'Koneksi bermasalah, coba lagi.';
    }
    final s = e.toString().replaceFirst('Exception: ', '').trim();
    return s.isEmpty || s.length > 200 ? fallback : s;
  }

  Future<BubbleSkinShop> getShop(String uid) async {
    if (!_uidRe.hasMatch(uid)) throw const BubbleSkinException('Kamu harus login dulu');
    try {
      final results = await Future.wait([
        _dio.get<dynamic>('rest/v1/bubble_skin_catalog', queryParameters: {
          'select': 'id,label,price,tier,style,active,sort',
          'active': 'eq.true',
          'order': 'sort.asc',
        }),
        _dio.get<dynamic>('rest/v1/bubble_skins_owned', queryParameters: {
          'firebase_uid': 'eq.$uid',
          'select': 'skin_id',
        }),
        _dio.get<dynamic>('rest/v1/bubble_skin_equipped', queryParameters: {
          'firebase_uid': 'eq.$uid',
          'select': 'skin_id',
          'limit': 1,
        }),
      ]);
      final owned = {for (final r in _rows(results[1].data)) (r['skin_id'] as String?) ?? ''};
      final eq = _rows(results[2].data);
      return BubbleSkinShop(
        equipped: eq.isEmpty ? null : eq.first['skin_id'] as String?,
        offers: [
          for (final r in _rows(results[0].data))
            BubbleSkinOffer(
              id: (r['id'] as String?) ?? '',
              label: (r['label'] as String?) ?? '',
              price: (r['price'] as num?)?.toInt() ?? 0,
              tier: (r['tier'] as String?) ?? 'biasa',
              style: (r['style'] as String?) ?? 'imut',
              owned: owned.contains(r['id']),
            ),
        ],
      );
    } catch (e) {
      throw BubbleSkinException(_msg(e, 'Gagal memuat toko bubble'));
    }
  }

  /// Beli lalu langsung pasang. Return saldo ZCoin terbaru.
  Future<int> buy(String skinId) async {
    try {
      final d = await callAuthedFunction(_dio, _fn, {'action': 'buy', 'skin_id': skinId});
      return d is Map ? (d['balance'] as num?)?.toInt() ?? 0 : 0;
    } catch (e) {
      throw BubbleSkinException(_msg(e, 'Gagal membeli bubble'));
    }
  }

  /// Pasang skin milik sendiri; [skinId] null = bubble biasa.
  Future<void> equip(String? skinId) async {
    try {
      await callAuthedFunction(_dio, _fn, {'action': 'equip', 'skin_id': skinId});
    } catch (e) {
      throw BubbleSkinException(_msg(e, 'Gagal memasang bubble'));
    }
  }
}
