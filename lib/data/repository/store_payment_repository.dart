import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';

/// Pembayaran Premium langsung dari app, lewat API JSON Zenime Store
/// (https://www.zenime.biz.id) yang SAMA dengan yang dipakai halaman web
/// beli-premium & bayar-manual. App tidak memegang service key: validasi kode
/// akun, paket, rate limit, dan saklar metode bayar tetap di server store.
///
///   QRIS otomatis         : POST /payment/create (ZCoin: /coin-payment/create)
///                           GET  /api/payment/detail/<ref> (ZCoin: /api/coin-payment/detail)
///                           metode: QRIS_AULAA | QRIS_BUATQRIS | QRIS_KLIKQRIS
///   QRIS manual           : POST /api/manual-payment/create -> claim_id
///                           POST /api/manual-payment/upload-proof (base64)
///   Status (keduanya)     : GET  /api/payment/status/<ref>
class StorePaymentRepository {
  StorePaymentRepository()
      : _dio = Dio(
          BaseOptions(
            baseUrl: '$storeBaseUrl/',
            connectTimeout: const Duration(seconds: 20),
            receiveTimeout: const Duration(seconds: 30),
            sendTimeout: const Duration(seconds: 60),
            headers: {'Accept': 'application/json'},
            responseType: ResponseType.json,
          ),
        );

  // Pakai www: domain tanpa www dialihkan (308) ke www, dan Dio tidak
  // mengikuti pengalihan untuk POST (buat tagihan / upload bukti).
  static const String storeBaseUrl = 'https://www.zenime.biz.id';

  /// Gambar QRIS statis untuk pembayaran manual (sama dengan di web).
  static const String manualQrisUrl = '$storeBaseUrl/static/img/qris-manual.png';

  /// Ukuran bukti transfer maksimal (server menolak base64 > 7 juta karakter).
  static const int maxProofBytes = 5 * 1024 * 1024;

  final Dio _dio;

  static const Set<String> paidStatuses = {'paid', 'berhasil'};
  static const Set<String> failedStatuses = {'expired', 'failed', 'gagal'};

  String _message(Object e, String fallback) {
    if (e is DioException) {
      final d = e.response?.data;
      if (d is Map && d['message'] is String && (d['message'] as String).trim().isNotEmpty) {
        return (d['message'] as String).trim();
      }
      if (e.type == DioExceptionType.connectionError ||
          e.type == DioExceptionType.connectionTimeout ||
          e.type == DioExceptionType.receiveTimeout) {
        return 'Koneksi bermasalah. Cek internet lalu coba lagi.';
      }
    }
    return fallback;
  }

  Map<String, dynamic> _map(Object? data) {
    if (data is Map) return Map<String, dynamic>.from(data);
    if (data is String && data.trim().startsWith('{')) {
      final j = jsonDecode(data);
      if (j is Map) return Map<String, dynamic>.from(j);
    }
    throw const FormatException('Respons server tidak valid');
  }

  /// Metode yang sedang aktif (saklar Remote Config di store, sama dengan web).
  /// [auto] = QRIS Aulaa (saklar utama "auto" DAN saklar "aulaa" harus hidup).
  Future<({bool auto, bool manual})> options() async {
    try {
      final res = await _dio.get<dynamic>('api/payment-options');
      final d = _map(res.data);
      // "auto" di store = minimal satu gateway QRIS otomatis hidup (Aulaa,
      // BuatQris, atau KlikQRIS). Pilihan per gateway ada di [qrisMethods].
      return (auto: d['auto'] != false, manual: d['manual'] != false);
    } catch (_) {
      // Sama seperti store (fail-open): kalau gagal dicek, tampilkan saja.
      return (auto: true, manual: true);
    }
  }

  /// Metode QRIS otomatis dari store (GET /api/payment-methods):
  /// [active] = kode yang bisa dipakai, [maintenance] = kode yang lagi
  /// maintenance (saklar Remote Config payment_<gateway>_maintenance).
  /// null = gagal dicek (tampilkan semua; server tetap menolak yang mati).
  Future<({Set<String> active, Set<String> maintenance})?> qrisMethods() async {
    try {
      final res = await _dio.get<dynamic>('api/payment-methods');
      final d = _map(res.data);
      final list = d['methods'];
      if (list is! List) return null;
      final maint = d['maintenance'];
      return (
        active: {
          for (final m in list)
            if (m is Map && m['code'] is String) m['code'] as String,
        },
        maintenance: {
          if (maint is List)
            for (final c in maint)
              if (c is String) c,
        },
      );
    } catch (_) {
      return null;
    }
  }

  /// Buat tagihan QRIS otomatis lewat gateway [method] (QRIS_AULAA,
  /// QRIS_BUATQRIS, QRIS_KLIKQRIS). Return reference_id.
  ///
  /// [coin] = top up ZCoin (endpoint coin-payment), bukan Premium.
  Future<String> createQris({
    required String zenimeCode,
    required String packageId,
    String method = 'QRIS_AULAA',
    bool coin = false,
  }) async {
    try {
      final res = await _dio.post<dynamic>(
        coin ? 'coin-payment/create' : 'payment/create',
        data: {
          'zenime_code': zenimeCode,
          'package_id': packageId,
          'method': method,
          'gateway': method,
        },
      );
      final d = _map(res.data);
      final ref = d['reference_id'];
      if (d['ok'] != true || ref is! String || ref.isEmpty) {
        throw StorePaymentException((d['message'] as String?) ?? 'Pembayaran gagal dibuat');
      }
      return ref;
    } on StorePaymentException {
      rethrow;
    } catch (e) {
      throw StorePaymentException(_message(e, 'Gagal membuat pembayaran. Coba beberapa saat lagi.'));
    }
  }

  /// Buat klaim pembayaran manual. Return claim_id.
  Future<String> createManual({required String zenimeCode, required String packageId}) async {
    try {
      final res = await _dio.post<dynamic>(
        'api/manual-payment/create',
        data: {'zenime_code': zenimeCode, 'package_id': packageId},
      );
      final d = _map(res.data);
      final id = d['claim_id'];
      if (d['ok'] != true || id is! String || id.isEmpty) {
        throw StorePaymentException((d['message'] as String?) ?? 'Klaim gagal dibuat');
      }
      return id;
    } on StorePaymentException {
      rethrow;
    } catch (e) {
      throw StorePaymentException(_message(e, 'Gagal membuat klaim pembayaran manual.'));
    }
  }

  Future<StorePaymentDetail> detail(String referenceId, {bool coin = false}) async {
    try {
      final path = coin ? 'api/coin-payment/detail' : 'api/payment/detail';
      final res = await _dio.get<dynamic>('$path/${Uri.encodeComponent(referenceId)}');
      final d = _map(res.data);
      if (d['ok'] != true) {
        throw StorePaymentException((d['message'] as String?) ?? 'Gagal memuat detail pembayaran');
      }
      return StorePaymentDetail.fromJson(d);
    } on StorePaymentException {
      rethrow;
    } catch (e) {
      throw StorePaymentException(_message(e, 'Gagal memuat detail pembayaran.'));
    }
  }

  /// Status terbaru (huruf kecil): pending | paid | berhasil | expired | failed | gagal.
  Future<String> status(String referenceId, {bool coin = false}) async {
    final path = coin ? 'api/coin-payment/status' : 'api/payment/status';
    final res = await _dio.get<dynamic>('$path/${Uri.encodeComponent(referenceId)}');
    final d = _map(res.data);
    return '${d['status'] ?? 'pending'}'.toLowerCase();
  }

  Future<void> uploadProof({required String claimId, required Uint8List bytes}) async {
    if (bytes.isEmpty) throw const StorePaymentException('File bukti kosong');
    if (bytes.length > maxProofBytes) {
      throw const StorePaymentException('Ukuran bukti maksimal 5 MB. Pakai screenshot saja.');
    }
    try {
      final res = await _dio.post<dynamic>(
        'api/manual-payment/upload-proof',
        data: {'claim_id': claimId, 'proof_base64': base64Encode(bytes), 'proof_filename': 'bukti.jpg'},
      );
      final d = _map(res.data);
      if (d['ok'] != true) {
        throw StorePaymentException((d['message'] as String?) ?? 'Gagal mengunggah bukti transfer');
      }
    } on StorePaymentException {
      rethrow;
    } catch (e) {
      throw StorePaymentException(_message(e, 'Gagal mengunggah bukti transfer.'));
    }
  }
}

class StorePaymentException implements Exception {
  const StorePaymentException(this.message);

  final String message;

  @override
  String toString() => message;
}

class StorePaymentDetail {
  const StorePaymentDetail({
    required this.referenceId,
    required this.status,
    required this.amount,
    this.packageLabel,
    this.qrImage,
    this.checkoutUrl,
    this.expiresAt,
  });

  final String referenceId;
  final String status;
  final int amount;
  final String? packageLabel;

  /// URL gambar atau data URI (data:image/png;base64,...).
  final String? qrImage;

  /// Halaman bayar Aulaa (dibuka di dalam app, seperti popup di web).
  final String? checkoutUrl;
  final DateTime? expiresAt;

  static String? _s(Object? v) {
    final s = v?.toString().trim();
    return (s == null || s.isEmpty || s == 'null') ? null : s;
  }

  factory StorePaymentDetail.fromJson(Map<String, dynamic> j) => StorePaymentDetail(
        referenceId: '${j['reference_id'] ?? ''}',
        status: '${j['status'] ?? 'pending'}'.toLowerCase(),
        amount: (j['amount'] as num?)?.toInt() ?? int.tryParse('${j['amount']}') ?? 0,
        packageLabel: _s(j['package_label']),
        qrImage: _s(j['qr_image']),
        checkoutUrl: _s(j['checkout_url']),
        expiresAt: _s(j['expires_at']) == null ? null : DateTime.tryParse(_s(j['expires_at'])!)?.toLocal(),
      );
}
