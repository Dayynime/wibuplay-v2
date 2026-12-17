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
enum _Phase { loading, waiting, paid, failed, error }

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
                if (phase == _Phase.waiting || phase == _Phase.loading)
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
  const _ResultView({required this.success, required this.message, required this.onDone, this.onRetry});

  final bool success;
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
              success ? 'Premium aktif!' : 'Pembayaran tidak selesai',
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
    this.onPaid,
  });

  final String zenimeCode;
  final String packageId;
  final String title;
  final VoidCallback? onPaid;

  @override
  State<QrisPaymentScreen> createState() => _QrisPaymentScreenState();
}

class _QrisPaymentScreenState extends State<QrisPaymentScreen> {
  final _repo = StorePaymentRepository();
  _Phase _phase = _Phase.loading;
  String? _error;
  StorePaymentDetail? _detail;
  WebViewController? _web;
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
    });
    try {
      final ref = await _repo.createQris(zenimeCode: widget.zenimeCode, packageId: widget.packageId);
      final d = await _repo.detail(ref);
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
      final s = await _repo.status(ref);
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
            _PayHeader(title: widget.title, amount: _detail?.amount, phase: _phase),
            const SizedBox(height: 12),
            Expanded(child: _body()),
          ],
        ),
      ),
    );
  }

  Widget _body() {
    switch (_phase) {
      case _Phase.loading:
        return const Center(child: CircularProgressIndicator());
      case _Phase.error:
        return _ResultView(
          success: false,
          message: _error ?? 'Gagal membuat pembayaran.',
          onDone: () => Navigator.of(context).maybePop(),
          onRetry: _start,
        );
      case _Phase.paid:
        return _ResultView(
          success: true,
          message: 'Terima kasih! Premium kamu sudah aktif.',
          onDone: () => Navigator.of(context).maybePop(),
        );
      case _Phase.failed:
        return _ResultView(
          success: false,
          message: 'Tagihan ini sudah kedaluwarsa atau gagal. Buat pembayaran baru untuk mencoba lagi.',
          onDone: () => Navigator.of(context).maybePop(),
          onRetry: _start,
        );
      case _Phase.waiting:
        final d = _detail!;
        final qr = d.qrImage;
        if (qr != null) return _QrView(image: qr, onCheck: _check);
        final web = _web;
        if (web == null) {
          return _ResultView(
            success: false,
            message: 'Server tidak mengirim halaman pembayaran. Coba lagi beberapa saat.',
            onDone: () => Navigator.of(context).maybePop(),
            onRetry: _start,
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

/// QR langsung (kalau server mengirim gambar QR, bukan halaman Aulaa).
class _QrView extends StatelessWidget {
  const _QrView({required this.image, required this.onCheck});

  final String image;
  final VoidCallback onCheck;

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
          const Text(
            'Scan QR di atas pakai aplikasi bank atau e-wallet. Premium aktif otomatis setelah pembayaran berhasil.',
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
