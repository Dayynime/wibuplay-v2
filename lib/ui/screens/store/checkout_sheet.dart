import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/theme/app_colors.dart';
import '../../../data/repository/store_payment_repository.dart';
import '../../../providers.dart';
import 'store_widgets.dart';
import '../../glass/glass.dart';

/// Bottom sheet checkout yang dipakai bareng halaman Premium dan ZCoin.
/// Port CheckoutSheet.kt: ringkasan pesanan, kode akun (bisa disalin), bayar
/// QRIS, dan opsi pembeli luar negeri (diverifikasi manual admin).
/// Pembayaran terjadi di halaman storefront (browser), KECUALI [onPayQris] /
/// [onPayManual] diisi: sheet ditutup lalu callback dipanggil dengan kode akun
/// (dipakai Premium untuk membuka layar bayar di dalam app).
Future<void> showCheckoutSheet(
  BuildContext context, {
  required String uid,
  required String title,
  required String priceText,
  required String packageId,
  required String qrisUrl,
  required String manualUrl,
  required Widget leading,
  required Gradient gradient,
  required Color onGradient,
  VoidCallback? onLaunched,
  void Function(String zenimeCode)? onPayQris,
  void Function(String zenimeCode)? onPayManual,
}) {
  return showGlassSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: AppColors.surfaceDark,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (_) => _CheckoutSheet(
      uid: uid,
      title: title,
      priceText: priceText,
      packageId: packageId,
      qrisUrl: qrisUrl,
      manualUrl: manualUrl,
      leading: leading,
      gradient: gradient,
      onGradient: onGradient,
      onLaunched: onLaunched,
      onPayQris: onPayQris,
      onPayManual: onPayManual,
    ),
  );
}

class _CheckoutSheet extends ConsumerStatefulWidget {
  const _CheckoutSheet({
    required this.uid,
    required this.title,
    required this.priceText,
    required this.packageId,
    required this.qrisUrl,
    required this.manualUrl,
    required this.leading,
    required this.gradient,
    required this.onGradient,
    this.onLaunched,
    this.onPayQris,
    this.onPayManual,
  });

  final String uid;
  final String title;
  final String priceText;
  final String packageId;
  final String qrisUrl;
  final String manualUrl;
  final Widget leading;
  final Gradient gradient;
  final Color onGradient;
  final VoidCallback? onLaunched;
  final void Function(String zenimeCode)? onPayQris;
  final void Function(String zenimeCode)? onPayManual;

  @override
  ConsumerState<_CheckoutSheet> createState() => _CheckoutSheetState();
}

class _CheckoutSheetState extends ConsumerState<_CheckoutSheet> {
  bool _copied = false;

  /// Bayar di dalam app: ikuti saklar Remote Config store (sama dengan web).
  /// null = belum dicek (tombol tetap aktif; server tetap menolak kalau mati).
  ({bool auto, bool manual})? _opts;

  @override
  void initState() {
    super.initState();
    if (widget.onPayQris != null || widget.onPayManual != null) {
      StorePaymentRepository().options().then((o) {
        if (mounted) setState(() => _opts = o);
      });
    }
  }

  bool get _qrisOff => widget.onPayQris != null && _opts?.auto == false;
  bool get _manualOff => widget.onPayManual != null && _opts?.manual == false;

  Future<void> _copy(String code) async {
    await Clipboard.setData(ClipboardData(text: code));
    if (mounted) setState(() => _copied = true);
  }

  /// Tutup sheet lalu buka layar bayar di dalam app.
  void _inApp(void Function(String) cb, String code) {
    Navigator.of(context).pop();
    cb(code);
  }

  Future<void> _open(String base, String code) async {
    final uri = Uri.parse(base);
    final target = uri.replace(
      queryParameters: {
        ...uri.queryParameters,
        'code': code,
        'package_id': widget.packageId,
      },
    );
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final ok = await launchUrl(target, mode: LaunchMode.externalApplication);
    if (!ok) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Tidak ada browser untuk membuka halaman pembayaran')),
      );
      return;
    }
    widget.onLaunched?.call();
    if (navigator.mounted) navigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final identity = ref.watch(profileIdentityProvider(widget.uid));
    final bottom = MediaQuery.of(context).padding.bottom;

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, 10, 20, 20 + bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 38,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.surfaceElevated,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: AppColors.surfaceVariantDark,
                  borderRadius: BorderRadius.circular(16),
                ),
                alignment: Alignment.center,
                child: widget.leading,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Ringkasan pesanan',
                      style: TextStyle(color: AppColors.textMuted, fontSize: 11),
                    ),
                    Text(
                      widget.title,
                      style: const TextStyle(
                        color: AppColors.textWhite,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                widget.priceText,
                style: const TextStyle(
                  color: AppColors.textWhite,
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          identity.when(
            loading: () => const Padding(
              padding: EdgeInsets.symmetric(vertical: 36),
              child: Center(
                child: SizedBox(
                  width: 26,
                  height: 26,
                  child: CircularProgressIndicator(strokeWidth: 3),
                ),
              ),
            ),
            error: (_, _) => _codeError(),
            data: (id) {
              final code = id.zenimeCode;
              if (code == null || code.isEmpty) return _codeError();
              return _payment(code);
            },
          ),
        ],
      ),
    );
  }

  Widget _codeError() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.errorRed.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Gagal mengambil kode akun. Cek koneksi lalu coba lagi.',
            style: TextStyle(color: AppColors.errorRed, fontSize: 13),
          ),
          const SizedBox(height: 10),
          OutlinedButton(
            onPressed: () => ref.invalidate(profileIdentityProvider(widget.uid)),
            child: const Text('Coba Lagi'),
          ),
        ],
      ),
    );
  }

  Widget _payment(String code) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Kode akun kamu',
          style: TextStyle(color: AppColors.textMuted, fontSize: 11),
        ),
        const SizedBox(height: 6),
        Container(
          padding: const EdgeInsets.only(left: 16, right: 6),
          decoration: BoxDecoration(
            color: AppColors.surfaceVariantDark,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  code,
                  style: const TextStyle(
                    color: AppColors.accentVioletLight,
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1,
                  ),
                ),
              ),
              IconButton(
                tooltip: _copied ? 'Kode tersalin' : 'Salin kode',
                onPressed: () => _copy(code),
                icon: Icon(
                  _copied ? Icons.check : Icons.copy_rounded,
                  size: 18,
                  color: _copied ? AppColors.successGreen : AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Text(
          widget.onPayQris != null
              ? 'Pembayaran dibuka langsung di dalam app untuk akun ini.'
              : 'Kode ikut terkirim ke halaman pembayaran. Salin kalau perlu diisi manual.',
          style: const TextStyle(color: AppColors.textMuted, fontSize: 11),
        ),
        const SizedBox(height: 20),
        Material(
          color: Colors.transparent,
          child: Ink(
            decoration: BoxDecoration(
              // QRIS mati di Remote Config -> tombol abu-abu (tidak bisa ditekan).
              gradient: _qrisOff ? null : widget.gradient,
              color: _qrisOff ? AppColors.surfaceElevated : null,
              borderRadius: BorderRadius.circular(16),
            ),
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: _qrisOff
                  ? null
                  : () => widget.onPayQris != null
                      ? _inApp(widget.onPayQris!, code)
                      : _open(widget.qrisUrl, code),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.qr_code_2_rounded, size: 22, color: widget.onGradient),
                    const SizedBox(width: 10),
                    Text(
                      'Bayar dengan QRIS',
                      style: TextStyle(
                        color: widget.onGradient,
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 6),
        Center(
          child: Text(
            _qrisOff
                ? 'QRIS otomatis sedang tidak tersedia. Coba lagi nanti.'
                : 'Aktif otomatis setelah pembayaran berhasil.',
            style: TextStyle(color: _qrisOff ? AppColors.errorRed : AppColors.textMuted, fontSize: 11),
          ),
        ),
        const SizedBox(height: 14),
        OutlinedButton(
          onPressed: _manualOff
              ? null
              : () => widget.onPayManual != null
                  ? _inApp(widget.onPayManual!, code)
                  : _open(widget.manualUrl, code),
          style: OutlinedButton.styleFrom(
            side: const BorderSide(color: AppColors.surfaceElevated),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          ),
          child: const Row(
            children: [
              Icon(Icons.public, size: 18, color: AppColors.textSecondary),
              SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Bayar dari luar negeri',
                      style: TextStyle(
                        color: AppColors.textWhite,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      'QRIS lain, diverifikasi manual oleh admin',
                      style: TextStyle(color: AppColors.textMuted, fontSize: 11),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (_manualOff)
          const Padding(
            padding: EdgeInsets.only(top: 6),
            child: Text(
              'Pembayaran manual sedang tidak tersedia. Coba lagi nanti.',
              style: TextStyle(color: AppColors.errorRed, fontSize: 11),
            ),
          ),
        const SizedBox(height: 14),
        const Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.lock_outline, size: 12, color: AppColors.textMuted),
            SizedBox(width: 6),
            Text(
              'Pembayaran diproses lewat Zenime Store',
              style: TextStyle(color: AppColors.textMuted, fontSize: 11),
            ),
          ],
        ),
      ],
    );
  }
}
