import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../../core/theme/app_colors.dart';
import '../../../data/models/store_models.dart' show formatRupiah;
import '../../../data/repository/store_payment_repository.dart';
import '../../glass/glass.dart';
import 'store_widgets.dart';

/// Status layar bayar.
enum _Phase { pick, loading, waiting, paid, failed, error }

/// Kepala layar bayar: judul paket + nominal + status.
class _PayHeader extends StatelessWidget {
  const _PayHeader({required this.title, required this.amount, required this.phase, this.note});

  final String title;
  final int? amount;
  final _Phase phase;
  final String? note;

  @override
  Widget build(BuildContext context) {
    final (label, color) = switch (phase) {
      _Phase.pick => ('Pilih metode', AppColors.textSecondary),
      _Phase.loading => ('Menyiapkan pembayaran...', AppColors.textSecondary),
      _Phase.waiting => (note ?? 'Menunggu pembayaran', kPremiumGold),
      _Phase.paid => ('Pembayaran berhasil', AppColors.successGreen),
      _Phase.failed => ('Pembayaran kedaluwarsa / gagal', AppColors.errorRed),
      _Phase.error => ('Gagal memuat', AppColors.errorRed),
    };
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surfaceCard,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(color: AppColors.textSecondary, fontSize: 12)),
                const SizedBox(height: 4),
                Text(
                  amount == null ? '—' : 'Rp ${formatRupiah(amount!)}',
                  style: const TextStyle(color: AppColors.textWhite, fontSize: 22, fontWeight: FontWeight.w800),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (phase == _Phase.pick)
                  Icon(Icons.qr_code_2_rounded, size: 14, color: color)
                else if (phase == _Phase.waiting || phase == _Phase.loading)
                  SizedBox(
                    width: 10,
                    height: 10,
                    child: CircularProgressIndicator(strokeWidth: 1.6, color: color),
                  )
                else
                  Icon(phase == _Phase.paid ? Icons.check_circle_rounded : Icons.error_rounded, size: 14, color: color),
                const SizedBox(width: 6),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 150),
                  child: Text(
                    label,
                    maxLines: 2,
                    style: TextStyle(color: color, fontSize: 11.5, fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Tampilan akhir: berhasil / gagal.
class _ResultView extends StatelessWidget {
  const _ResultView({
    required this.success,
    required this.message,
    required this.onDone,
    this.onRetry,
    this.successTitle = 'Premium aktif!',
  });

  final bool success;
  final String successTitle;
  final String message;
  final VoidCallback onDone;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final color = success ? AppColors.successGreen : AppColors.errorRed;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 84,
              height: 84,
              decoration: BoxDecoration(color: color.withValues(alpha: 0.14), shape: BoxShape.circle),
              child: Icon(success ? Icons.check_rounded : Icons.close_rounded, size: 46, color: color),
            ),
            const SizedBox(height: 18),
            Text(
              success ? successTitle : 'Pembayaran tidak selesai',
              style: const TextStyle(color: AppColors.textWhite, fontSize: 20, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.textSecondary, fontSize: 13.5, height: 1.4),
            ),
            const SizedBox(height: 22),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: onDone,
                style: FilledButton.styleFrom(
                  backgroundColor: success ? kPremiumGold : AppColors.surfaceElevated,
                  foregroundColor: success ? kPremiumOnGold : AppColors.textWhite,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: const StadiumBorder(),
                ),
                child: const Text('Selesai', style: TextStyle(fontWeight: FontWeight.w800)),
              ),
            ),
            if (onRetry != null) ...[
              const SizedBox(height: 8),
              TextButton(onPressed: onRetry, child: const Text('Coba lagi')),
            ],
          ],
        ),
      ),
    );
  }
}

// =====================================================================
// QRIS otomatis (Aulaa)
// =====================================================================

/// Bayar Premium via QRIS otomatis (Aulaa), di dalam app.
///
/// Seperti di web: tagihan dibuat, lalu halaman bayar Aulaa langsung terbuka
/// (di sini di dalam app, bukan browser). Status dicek tiap 5 detik; begitu
/// lunas, layar berganti "Premium aktif".
class QrisPaymentScreen extends StatefulWidget {
  const QrisPaymentScreen({
    super.key,
    required this.zenimeCode,
    required this.packageId,
    required this.title,
    this.amount,
    this.coin = false,
    this.onPaid,
  });

  /// true = top up ZCoin (pakai endpoint coin-payment), false = Premium.
  final bool coin;

  final String zenimeCode;
  final String packageId;
  final String title;

  /// Harga paket (buat ringkasan & batas maksimal BuatQris). Opsional.
  final int? amount;
  final VoidCallback? onPaid;

  @override
  State<QrisPaymentScreen> createState() => _QrisPaymentScreenState();
}

class _QrisPaymentScreenState extends State<QrisPaymentScreen> {
  final _repo = StorePaymentRepository();
  _Phase _phase = _Phase.pick;

  /// Metode aktif dari store. null = belum/gagal dicek.
  Set<String>? _active;
  Set<String> _maintenance = const {};
  bool _methodsLoaded = false;
  String? _method;
  String? _error;
  StorePaymentDetail? _detail;
  WebViewController? _web;
  Timer? _poll;
  bool _checking = false;

  @override
  void initState() {
    super.initState();
    unawaited(_loadMethods());
  }

  Future<void> _loadMethods() async {
    final res = await _repo.qrisMethods();
    if (!mounted) return;
    setState(() {
      _active = res?.active;
      _maintenance = res?.maintenance ?? const {};
      _methodsLoaded = true;
      final keep = _qrisMethods.where((m) => m.code == _method).firstOrNull;
      _method = (keep != null && _blockReason(keep) == null) ? keep.code : _firstAvailable();
    });
  }

  /// Alasan metode tidak bisa dipilih, null = bisa.
  String? _blockReason(_QrisMethod m) {
    if (_maintenance.contains(m.code)) return 'Maintenance';
    final active = _active;
    if (active != null && !active.contains(m.code)) return 'Tidak tersedia';
    final amt = widget.amount;
    if (m.maxAmount != null && amt != null && amt > m.maxAmount!) return 'Melebihi batas';
    return null;
  }

  String? _firstAvailable() {
    for (final m in _qrisMethods) {
      if (_blockReason(m) == null) return m.code;
    }
    return null;
  }

  void _backToPick() {
    _poll?.cancel();
    setState(() {
      _phase = _Phase.pick;
      _error = null;
      _detail = null;
      _web = null;
    });
    unawaited(_loadMethods());
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _start() async {
    setState(() {
      _phase = _Phase.loading;
      _error = null;
    });
    try {
      final ref = await _repo.createQris(
        zenimeCode: widget.zenimeCode,
        packageId: widget.packageId,
        method: _method ?? 'QRIS_AULAA',
        coin: widget.coin,
      );
      final d = await _repo.detail(ref, coin: widget.coin);
      if (!mounted) return;
      final url = d.checkoutUrl;
      if (url != null && (d.qrImage == null)) {
        _web = WebViewController()
          ..setJavaScriptMode(JavaScriptMode.unrestricted)
          ..setBackgroundColor(Colors.white)
          ..setNavigationDelegate(
            NavigationDelegate(
              onNavigationRequest: (req) {
                final u = Uri.tryParse(req.url);
                // Halaman hasil di store = selesai; cek status di app saja.
                if (u != null && u.host.endsWith('zenime.biz.id')) {
                  unawaited(_check());
                  return NavigationDecision.prevent;
                }
                // Skema non-web (mis. buka app bank / e-wallet) -> serahkan ke sistem.
                if (u != null && u.scheme != 'http' && u.scheme != 'https') {
                  unawaited(launchUrl(u, mode: LaunchMode.externalApplication));
                  return NavigationDecision.prevent;
                }
                return NavigationDecision.navigate;
              },
            ),
          )
          ..loadRequest(Uri.parse(url));
      }
      setState(() {
        _detail = d;
        _phase = _phaseOf(d.status);
      });
      _poll = Timer.periodic(const Duration(seconds: 5), (_) => unawaited(_check()));
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _phase = _Phase.error;
        _error = e.toString();
      });
    }
  }

  _Phase _phaseOf(String s) => StorePaymentRepository.paidStatuses.contains(s)
      ? _Phase.paid
      : StorePaymentRepository.failedStatuses.contains(s)
          ? _Phase.failed
          : _Phase.waiting;

  Future<void> _check() async {
    final ref = _detail?.referenceId;
    if (ref == null || _checking || _phase != _Phase.waiting) return;
    _checking = true;
    try {
      final s = await _repo.status(ref, coin: widget.coin);
      if (!mounted) return;
      final p = _phaseOf(s);
      if (p != _Phase.waiting) {
        _poll?.cancel();
        setState(() => _phase = p);
        if (p == _Phase.paid) widget.onPaid?.call();
      }
    } catch (_) {
      // Satu kali gagal cek tidak mengubah status; coba lagi di siklus berikutnya.
    } finally {
      _checking = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return GlassScaffold(
      backgroundColor: AppColors.backgroundDark,
      body: SafeArea(
        child: Column(
          children: [
            const StoreTopBar(title: 'Bayar QRIS'),
            _PayHeader(title: widget.title, amount: _detail?.amount ?? widget.amount, phase: _phase),
            const SizedBox(height: 12),
            Expanded(child: _body()),
          ],
        ),
      ),
    );
  }

  Widget _body() {
    switch (_phase) {
      case _Phase.pick:
        return _MethodPicker(
          item: widget.coin ? 'ZCoin masuk' : 'Premium aktif',
          loaded: _methodsLoaded,
          selected: _method,
          blockReason: _blockReason,
          onSelect: (code) => setState(() => _method = code),
          onContinue: _method == null ? null : _start,
        );
      case _Phase.loading:
        return const Center(child: CircularProgressIndicator());
      case _Phase.error:
        return _ResultView(
          success: false,
          message: _error ?? 'Gagal membuat pembayaran.',
          onDone: () => Navigator.of(context).maybePop(),
          onRetry: _backToPick,
        );
      case _Phase.paid:
        return _ResultView(
          success: true,
          successTitle: widget.coin ? 'ZCoin masuk!' : 'Premium aktif!',
          message: widget.coin
              ? 'Terima kasih! ZCoin sudah masuk ke saldo kamu.'
              : 'Terima kasih! Premium kamu sudah aktif.',
          onDone: () => Navigator.of(context).maybePop(),
        );
      case _Phase.failed:
        return _ResultView(
          success: false,
          message: 'Tagihan ini sudah kedaluwarsa atau gagal. Buat pembayaran baru untuk mencoba lagi.',
          onDone: () => Navigator.of(context).maybePop(),
          onRetry: _backToPick,
        );
      case _Phase.waiting:
        final d = _detail!;
        final qr = d.qrImage;
        if (qr != null) return _QrView(image: qr, onCheck: _check, coin: widget.coin);
        final web = _web;
        if (web == null) {
          return _ResultView(
            success: false,
            message: 'Server tidak mengirim halaman pembayaran. Coba lagi beberapa saat.',
            onDone: () => Navigator.of(context).maybePop(),
            onRetry: _backToPick,
          );
        }
        return Column(
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: WebViewWidget(controller: web),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => unawaited(
                        launchUrl(Uri.parse(d.checkoutUrl!), mode: LaunchMode.externalApplication),
                      ),
                      icon: const Icon(Icons.open_in_new_rounded, size: 18),
                      label: const Text('Buka di browser'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: _check,
                      icon: const Icon(Icons.refresh_rounded, size: 18),
                      label: const Text('Cek status'),
                      style: FilledButton.styleFrom(backgroundColor: kPremiumGold, foregroundColor: kPremiumOnGold),
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
    }
  }
}


// =====================================================================
// Pilih metode QRIS (sebelum tagihan dibuat)
// =====================================================================

class _QrisMethod {
  const _QrisMethod({
    required this.code,
    required this.name,
    required this.chips,
    required this.steps,
    required this.warn,
    this.recommended = false,
    this.maxAmount,
  });

  final String code;
  final String name;
  final List<String> chips;
  final List<String> steps;
  final String warn;
  final bool recommended;

  /// Batas maksimal per transaksi di gateway (null = tanpa batas di app).
  final int? maxAmount;
}

const List<_QrisMethod> _qrisMethods = [
  _QrisMethod(
    code: 'QRIS_KLIKQRIS',
    name: 'QRIS KlikQRIS',
    recommended: true,
    chips: ['Biaya layanan ditanggung pembeli', 'Batas bayar 5 menit', 'Semua paket'],
    steps: [
      'Tap Lanjut. QRIS muncul di layar.',
      'Screenshot QR-nya, atau scan langsung dari HP lain.',
      'Buka e-wallet / m-banking, pilih Bayar QRIS, lalu ambil dari galeri.',
      'Bayar sesuai total di layar (sudah termasuk biaya layanan).',
      'Balik ke Zenime. {item} otomatis dalam beberapa detik.',
    ],
    warn: 'QR cuma berlaku 5 menit. Siapkan saldo dulu sebelum tap Lanjut.',
  ),
  _QrisMethod(
    code: 'QRIS_BUATQRIS',
    name: 'QRIS BuatQris',
    maxAmount: 1000000,
    chips: ['Ada kode unik', 'Batas bayar 30 menit', 'Maks Rp 1.000.000'],
    steps: [
      'Tap Lanjut. QRIS dan total bayar muncul di layar.',
      'Screenshot QR-nya, atau scan langsung dari HP lain.',
      'Buka e-wallet / m-banking, pilih Bayar QRIS, lalu ambil dari galeri.',
      'Bayar PERSIS sesuai total, termasuk kode unik (beberapa ratus rupiah).',
      'Balik ke Zenime. {item} otomatis setelah terdeteksi.',
    ],
    warn: 'Nominal beda sedikit = tidak terdeteksi otomatis. Paket di atas Rp 1.000.000 pakai KlikQRIS.',
  ),
  _QrisMethod(
    code: 'QRIS_AULAA',
    name: 'QRIS Aulaa',
    chips: ['Bayar sesuai nominal', 'Semua paket'],
    steps: [
      'Tap Lanjut. Halaman bayar Aulaa terbuka.',
      'Scan QRIS dari e-wallet / m-banking.',
      'Bayar sesuai nominal.',
      '{item} otomatis setelah pembayaran berhasil.',
    ],
    warn: 'Kalau QRIS gagal dibuat, kembali dan pilih KlikQRIS atau BuatQris.',
  ),
];

class _MethodPicker extends StatelessWidget {
  const _MethodPicker({
    required this.item,
    required this.loaded,
    required this.selected,
    required this.blockReason,
    required this.onSelect,
    required this.onContinue,
  });

  /// Pengganti {item} di langkah cara bayar, mis. "Premium aktif" / "ZCoin masuk".
  final String item;
  final bool loaded;
  final String? selected;
  final String? Function(_QrisMethod) blockReason;
  final ValueChanged<String> onSelect;
  final VoidCallback? onContinue;

  @override
  Widget build(BuildContext context) {
    if (!loaded) return const Center(child: CircularProgressIndicator());
    final cur = _qrisMethods.where((m) => m.code == selected).firstOrNull;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
      children: [
        const Text(
          'Pilih metode QRIS',
          style: TextStyle(color: AppColors.textWhite, fontSize: 16, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 4),
        const Text(
          'Semua metode bisa dibayar pakai e-wallet & m-banking apa aja. Kalau satu lagi gangguan, pilih yang lain.',
          style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5, height: 1.45),
        ),
        const SizedBox(height: 12),
        for (final m in _qrisMethods) ...[
          _MethodCard(
            method: m,
            selected: m.code == selected,
            blockReason: blockReason(m),
            onTap: () => onSelect(m.code),
          ),
          const SizedBox(height: 10),
        ],
        if (cur == null)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Text(
              'QRIS otomatis sedang tidak tersedia. Coba lagi nanti atau pakai Bayar dari luar negeri.',
              style: TextStyle(color: AppColors.errorRed, fontSize: 12.5, height: 1.4),
            ),
          )
        else ...[
          const SizedBox(height: 4),
          _HowToPay(method: cur, item: item),
        ],
        const SizedBox(height: 16),
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            onPressed: onContinue,
            icon: const Icon(Icons.qr_code_2_rounded, size: 20),
            label: Text(
              cur == null ? 'Tidak ada metode aktif' : 'Lanjut ke ${cur.name}',
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
            ),
            style: FilledButton.styleFrom(
              backgroundColor: kPremiumGold,
              foregroundColor: kPremiumOnGold,
              disabledBackgroundColor: AppColors.surfaceElevated,
              padding: const EdgeInsets.symmetric(vertical: 16),
              shape: const StadiumBorder(),
            ),
          ),
        ),
      ],
    );
  }
}

class _MethodCard extends StatelessWidget {
  const _MethodCard({
    required this.method,
    required this.selected,
    required this.blockReason,
    required this.onTap,
  });

  final _QrisMethod method;
  final bool selected;
  final String? blockReason;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final off = blockReason != null;
    final maint = blockReason == 'Maintenance';
    final (badge, badgeFg, badgeBg) = maint
        ? ('Maintenance', AppColors.warningAmber, AppColors.warningAmber.withValues(alpha: 0.14))
        : off
        ? (blockReason!, AppColors.errorRed, AppColors.errorRed.withValues(alpha: 0.14))
        : method.recommended
            ? ('Disarankan', const Color(0xFF0B0E14), const Color(0xFF7FD9A8))
            : ('Tersedia', const Color(0xFF9FD3FF), const Color(0xFF13253A));
    return Opacity(
      opacity: off ? 0.55 : 1,
      child: Semantics(
        button: true,
        selected: selected,
        enabled: !off,
        child: Material(
          color: selected ? const Color(0xFF1F1B12) : AppColors.surfaceCard,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: BorderSide(color: selected ? kPremiumGold : AppColors.surfaceElevated, width: 2),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: off ? null : onTap,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        selected ? Icons.radio_button_checked_rounded : Icons.radio_button_unchecked_rounded,
                        size: 20,
                        color: selected ? kPremiumGold : AppColors.textMuted,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          method.name,
                          style: TextStyle(
                            color: off ? AppColors.textMuted : AppColors.textWhite,
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                        decoration: BoxDecoration(color: badgeBg, borderRadius: BorderRadius.circular(20)),
                        child: Text(
                          badge,
                          style: TextStyle(color: badgeFg, fontSize: 10.5, fontWeight: FontWeight.w800),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Padding(
                    padding: const EdgeInsets.only(left: 30),
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final c in (blockReason == 'Maintenance'
                            ? const ['Sedang maintenance, pakai metode lain']
                            : blockReason == 'Tidak tersedia'
                                ? const ['Sedang gangguan, pakai metode lain']
                                : method.chips))
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: AppColors.surfaceVariantDark,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              c,
                              style: const TextStyle(color: AppColors.textSecondary, fontSize: 11.5),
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
      ),
    );
  }
}

class _HowToPay extends StatelessWidget {
  const _HowToPay({required this.method, required this.item});

  final _QrisMethod method;
  final String item;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF121722),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.surfaceElevated),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.info_outline_rounded, size: 18, color: kPremiumGold),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Cara bayar · ${method.name}',
                  style: const TextStyle(color: AppColors.textWhite, fontSize: 14, fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          for (var i = 0; i < method.steps.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 24,
                    height: 24,
                    alignment: Alignment.center,
                    decoration: const BoxDecoration(color: Color(0xFF2A2416), shape: BoxShape.circle),
                    child: Text(
                      '${i + 1}',
                      style: const TextStyle(color: kPremiumGold, fontSize: 12, fontWeight: FontWeight.w800),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      method.steps[i].replaceAll('{item}', item),
                      style: const TextStyle(color: Color(0xFFC9D1DD), fontSize: 13, height: 1.45),
                    ),
                  ),
                ],
              ),
            ),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: const Color(0xFF1E1A10), borderRadius: BorderRadius.circular(12)),
            child: Text(
              method.warn,
              style: const TextStyle(color: Color(0xFFF2D9A2), fontSize: 12.5, height: 1.45),
            ),
          ),
        ],
      ),
    );
  }
}

/// QR langsung (kalau server mengirim gambar QR, bukan halaman Aulaa).
class _QrView extends StatelessWidget {
  const _QrView({required this.image, required this.onCheck, this.coin = false});

  final String image;
  final VoidCallback onCheck;
  final bool coin;

  @override
  Widget build(BuildContext context) {
    Widget img;
    if (image.startsWith('data:image')) {
      final comma = image.indexOf(',');
      Uint8List? bytes;
      try {
        bytes = base64Decode(image.substring(comma + 1));
      } catch (_) {}
      img = bytes == null ? const Icon(Icons.broken_image_rounded, size: 60) : Image.memory(bytes, fit: BoxFit.contain);
    } else {
      img = Image.network(image, fit: BoxFit.contain);
    }
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
            child: AspectRatio(aspectRatio: 1, child: img),
          ),
          const SizedBox(height: 12),
          Text(
            'Scan QR di atas pakai aplikasi bank atau e-wallet. '
            '${coin ? 'ZCoin masuk' : 'Premium aktif'} otomatis setelah pembayaran berhasil.',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5, height: 1.4),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: onCheck,
            icon: const Icon(Icons.refresh_rounded, size: 18),
            label: const Text('Cek status'),
            style: FilledButton.styleFrom(backgroundColor: kPremiumGold, foregroundColor: kPremiumOnGold),
          ),
        ],
      ),
    );
  }
}

// =====================================================================
// QRIS manual (luar negeri / QRIS lain) + upload bukti
// =====================================================================

/// Bayar Premium manual: scan QRIS statis, upload bukti, admin verifikasi.
class ManualPaymentScreen extends StatefulWidget {
  const ManualPaymentScreen({
    super.key,
    required this.zenimeCode,
    required this.packageId,
    required this.title,
    this.onPaid,
  });

  final String zenimeCode;
  final String packageId;
  final String title;
  final VoidCallback? onPaid;

  @override
  State<ManualPaymentScreen> createState() => _ManualPaymentScreenState();
}

class _ManualPaymentScreenState extends State<ManualPaymentScreen> {
  final _repo = StorePaymentRepository();
  final _picker = ImagePicker();
  _Phase _phase = _Phase.loading;
  String? _error;
  StorePaymentDetail? _detail;
  Uint8List? _proof;
  bool _uploading = false;
  bool _submitted = false;
  Timer? _poll;
  bool _checking = false;

  @override
  void initState() {
    super.initState();
    unawaited(_start());
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _start() async {
    setState(() {
      _phase = _Phase.loading;
      _error = null;
      _submitted = false;
      _proof = null;
    });
    try {
      final id = await _repo.createManual(zenimeCode: widget.zenimeCode, packageId: widget.packageId);
      final d = await _repo.detail(id);
      if (!mounted) return;
      setState(() {
        _detail = d;
        _phase = _Phase.waiting;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _phase = _Phase.error;
        _error = e.toString();
      });
    }
  }

  void _snack(String m) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  Future<void> _pick() async {
    final x = await _picker.pickImage(source: ImageSource.gallery, imageQuality: 85, maxWidth: 1600);
    if (x == null) return;
    final bytes = await x.readAsBytes();
    if (!mounted) return;
    if (bytes.length > StorePaymentRepository.maxProofBytes) {
      _snack('Ukuran bukti maksimal 5 MB. Pakai screenshot saja.');
      return;
    }
    setState(() => _proof = bytes);
  }

  Future<void> _upload() async {
    final d = _detail;
    final bytes = _proof;
    if (d == null || bytes == null || _uploading) return;
    setState(() => _uploading = true);
    try {
      await _repo.uploadProof(claimId: d.referenceId, bytes: bytes);
      if (!mounted) return;
      setState(() => _submitted = true);
      _poll?.cancel();
      _poll = Timer.periodic(const Duration(seconds: 10), (_) => unawaited(_check()));
    } catch (e) {
      if (mounted) _snack(e.toString());
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _check() async {
    final ref = _detail?.referenceId;
    if (ref == null || _checking || _phase != _Phase.waiting) return;
    _checking = true;
    try {
      final s = await _repo.status(ref);
      if (!mounted) return;
      if (StorePaymentRepository.paidStatuses.contains(s)) {
        _poll?.cancel();
        setState(() => _phase = _Phase.paid);
        widget.onPaid?.call();
      } else if (StorePaymentRepository.failedStatuses.contains(s)) {
        _poll?.cancel();
        setState(() => _phase = _Phase.failed);
      }
    } catch (_) {
    } finally {
      _checking = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return GlassScaffold(
      backgroundColor: AppColors.backgroundDark,
      body: SafeArea(
        child: Column(
          children: [
            const StoreTopBar(title: 'Bayar manual'),
            _PayHeader(
              title: widget.title,
              amount: _detail?.amount,
              phase: _phase,
              note: _submitted ? 'Menunggu verifikasi admin' : 'Menunggu bukti transfer',
            ),
            const SizedBox(height: 12),
            Expanded(child: _body()),
          ],
        ),
      ),
    );
  }

  Widget _body() {
    switch (_phase) {
      // Layar manual tidak punya langkah pilih metode.
      case _Phase.pick:
      case _Phase.loading:
        return const Center(child: CircularProgressIndicator());
      case _Phase.error:
        return _ResultView(
          success: false,
          message: _error ?? 'Gagal membuat klaim pembayaran manual.',
          onDone: () => Navigator.of(context).maybePop(),
          onRetry: _start,
        );
      case _Phase.paid:
        return _ResultView(
          success: true,
          message: 'Pembayaran kamu sudah diverifikasi admin. Premium sudah aktif.',
          onDone: () => Navigator.of(context).maybePop(),
        );
      case _Phase.failed:
        return _ResultView(
          success: false,
          message: 'Klaim ini ditolak atau kedaluwarsa. Hubungi admin kalau kamu sudah transfer.',
          onDone: () => Navigator.of(context).maybePop(),
          onRetry: _start,
        );
      case _Phase.waiting:
        final d = _detail!;
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
                child: AspectRatio(
                  aspectRatio: 1,
                  child: Image.network(
                    StorePaymentRepository.manualQrisUrl,
                    fit: BoxFit.contain,
                    errorBuilder: (_, _, _) => const Center(
                      child: Text('Gambar QRIS gagal dimuat', style: TextStyle(color: Colors.black54)),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              _RefRow(reference: d.referenceId),
              const SizedBox(height: 14),
              const _Steps(),
              const SizedBox(height: 16),
              if (_submitted)
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.successGreen.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Text(
                    'Bukti terkirim. Admin akan memverifikasi, biasanya tidak lama. '
                    'Halaman ini akan berubah otomatis begitu Premium aktif, atau bisa kamu tutup dulu.',
                    style: TextStyle(color: AppColors.textWhite, fontSize: 12.5, height: 1.4),
                  ),
                )
              else ...[
                if (_proof != null)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: Image.memory(_proof!, height: 180, fit: BoxFit.cover),
                  ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: _uploading ? null : _pick,
                  icon: const Icon(Icons.image_rounded, size: 18),
                  label: Text(_proof == null ? 'Pilih bukti transfer' : 'Ganti bukti'),
                ),
                const SizedBox(height: 8),
                FilledButton(
                  onPressed: _proof == null || _uploading ? null : _upload,
                  style: FilledButton.styleFrom(
                    backgroundColor: kPremiumGold,
                    foregroundColor: kPremiumOnGold,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: const StadiumBorder(),
                  ),
                  child: _uploading
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2, color: kPremiumOnGold),
                        )
                      : const Text('Kirim bukti', style: TextStyle(fontWeight: FontWeight.w800)),
                ),
              ],
            ],
          ),
        );
    }
  }
}

class _RefRow extends StatelessWidget {
  const _RefRow({required this.reference});

  final String reference;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.only(left: 14, right: 4),
      decoration: BoxDecoration(color: AppColors.surfaceCard, borderRadius: BorderRadius.circular(14)),
      child: Row(
        children: [
          const Text('No. referensi  ', style: TextStyle(color: AppColors.textMuted, fontSize: 12)),
          Expanded(
            child: Text(
              reference,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: AppColors.textWhite, fontSize: 12.5, fontWeight: FontWeight.w700),
            ),
          ),
          IconButton(
            tooltip: 'Salin',
            onPressed: () {
              unawaited(Clipboard.setData(ClipboardData(text: reference)));
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Nomor referensi disalin')));
            },
            icon: const Icon(Icons.copy_rounded, size: 18, color: AppColors.textSecondary),
          ),
        ],
      ),
    );
  }
}

class _Steps extends StatelessWidget {
  const _Steps();

  @override
  Widget build(BuildContext context) {
    const steps = [
      'Scan QRIS di atas lewat aplikasi bank atau e-wallet kamu.',
      'Bayar sesuai nominal di atas, jangan kurang.',
      'Screenshot bukti transfer, lalu kirim di bawah.',
      'Admin memverifikasi, lalu Premium aktif otomatis.',
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < steps.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 20,
                  height: 20,
                  alignment: Alignment.center,
                  decoration: const BoxDecoration(color: AppColors.surfaceElevated, shape: BoxShape.circle),
                  child: Text('${i + 1}', style: const TextStyle(color: AppColors.textWhite, fontSize: 11, fontWeight: FontWeight.w700)),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(steps[i], style: const TextStyle(color: AppColors.textSecondary, fontSize: 12.5, height: 1.4)),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
