import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../data/models/store_models.dart';
import '../../../providers.dart';

/// Sama dengan AdminRun di admin_screen.dart (loading + banner + refresh).
typedef FlashSaleAdminRun = Future<void> Function(
  Future<void> Function() action,
  String okMessage,
);

const Color _border = Color(0x14FFFFFF);
const Color _gold = Color(0xFFF2C46D);

/// Tab "Flash Sale" di Panel Admin (developer & admin). Atur diskon persen +
/// pembulatan + waktu berakhir. Harga asli paket tidak diubah; diskon dihitung
/// server saat checkout. Role dicek ULANG di server.
class AdminFlashSaleTab extends ConsumerStatefulWidget {
  const AdminFlashSaleTab({
    super.key,
    required this.refresh,
    required this.busy,
    required this.onAction,
  });

  final ValueListenable<int> refresh;
  final bool busy;
  final FlashSaleAdminRun onAction;

  @override
  ConsumerState<AdminFlashSaleTab> createState() => _AdminFlashSaleTabState();
}

class _AdminFlashSaleTabState extends ConsumerState<AdminFlashSaleTab> {
  final _title = TextEditingController();
  final _subtitle = TextEditingController();
  final _percent = TextEditingController(text: '0');
  int _roundTo = 500;
  bool _active = false;
  DateTime? _endsAt;

  bool _loading = true;
  String? _error;

  static const List<int> _roundOptions = [100, 500, 1000];

  @override
  void initState() {
    super.initState();
    widget.refresh.addListener(_reload);
    Future.microtask(() {
      if (mounted) _load();
    });
  }

  @override
  void dispose() {
    widget.refresh.removeListener(_reload);
    _title.dispose();
    _subtitle.dispose();
    _percent.dispose();
    super.dispose();
  }

  void _reload() => _load();

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final fs = await ref.read(adminRepositoryProvider).getFlashSale();
      if (!mounted) return;
      setState(() {
        _active = fs.active;
        _title.text = fs.title;
        _subtitle.text = fs.subtitle ?? '';
        _percent.text = fs.percent.toString();
        _roundTo = _roundOptions.contains(fs.roundTo) ? fs.roundTo : 500;
        _endsAt = fs.endsAt;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString();
      });
    }
  }

  int get _percentValue {
    final v = int.tryParse(_percent.text.trim()) ?? 0;
    return v.clamp(0, 90);
  }

  /// Mirror premium_effective_price di SQL (buat preview di layar admin).
  int _effective(int price) {
    final pct = _percentValue;
    if (pct <= 0) return price;
    final r = _roundTo < 1 ? 1 : _roundTo;
    var out = ((price * (100 - pct) / 100.0) / r).round() * r;
    if (out < r) out = r;
    if (out > price) out = price;
    return out;
  }

  Future<void> _pickEnds() async {
    final now = DateTime.now();
    final base = _endsAt ?? now.add(const Duration(days: 1));
    final date = await showDatePicker(
      context: context,
      initialDate: base.isBefore(now) ? now : base,
      firstDate: now,
      lastDate: now.add(const Duration(days: 365)),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(base),
    );
    if (time == null || !mounted) return;
    setState(() {
      _endsAt = DateTime(date.year, date.month, date.day, time.hour, time.minute);
    });
  }

  String _fmt(DateTime d) {
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(d.day)}/${two(d.month)}/${d.year} ${two(d.hour)}:${two(d.minute)}';
  }

  Future<void> _save() async {
    if (_active && _endsAt != null && !_endsAt!.isAfter(DateTime.now())) {
      _snack('Waktu berakhir harus di masa depan');
      return;
    }
    final title = _title.text.trim();
    final subtitle = _subtitle.text.trim();
    await widget.onAction(() async {
      final fs = await ref.read(adminRepositoryProvider).saveFlashSale(
            active: _active,
            percent: _percentValue,
            roundTo: _roundTo,
            title: title.isEmpty ? null : title,
            subtitle: subtitle.isEmpty ? null : subtitle,
            endsAt: _endsAt,
          );
      if (mounted) {
        setState(() {
          _active = fs.active;
          _percent.text = fs.percent.toString();
          _endsAt = fs.endsAt;
        });
      }
    }, _active ? 'Flash sale diaktifkan' : 'Flash sale disimpan');
  }

  void _snack(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(
        child: CircularProgressIndicator(color: AppColors.accentViolet, strokeWidth: 3),
      );
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: AppColors.textSecondary)),
              const SizedBox(height: 8),
              TextButton(onPressed: _load, child: const Text('Coba lagi')),
            ],
          ),
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
      children: [
        _card(
          child: SwitchListTile(
            contentPadding: EdgeInsets.zero,
            activeColor: _gold,
            value: _active,
            onChanged: widget.busy ? null : (v) => setState(() => _active = v),
            title: const Text(
              'Aktifkan Flash Sale',
              style: TextStyle(color: AppColors.textWhite, fontWeight: FontWeight.w800, fontSize: 15),
            ),
            subtitle: Text(
              _active ? 'Diskon sedang berlaku untuk semua paket Premium.' : 'Sedang mati.',
              style: const TextStyle(color: AppColors.textSecondary, fontSize: 12.5),
            ),
          ),
        ),
        const SizedBox(height: 10),
        _card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Diskon (%)',
                  style: TextStyle(color: AppColors.textWhite, fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              TextField(
                controller: _percent,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(2)],
                onChanged: (_) => setState(() {}),
                style: const TextStyle(color: Colors.white),
                cursorColor: _gold,
                decoration: _dec('0 - 90'),
              ),
              const SizedBox(height: 16),
              const Text('Pembulatan harga',
                  style: TextStyle(color: AppColors.textWhite, fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  for (final r in _roundOptions)
                    ChoiceChip(
                      label: Text('Rp ${r.toString().replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+$)'), (m) => '${m[1]}.')}'),
                      selected: _roundTo == r,
                      onSelected: widget.busy ? null : (_) => setState(() => _roundTo = r),
                      selectedColor: _gold,
                      backgroundColor: AppColors.surfaceDark,
                      showCheckmark: false,
                      labelStyle: TextStyle(
                        color: _roundTo == r ? const Color(0xFF3A2A05) : AppColors.textSecondary,
                        fontWeight: FontWeight.w700,
                        fontSize: 12.5,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              _PricePreview(effective: _effective, percent: _percentValue),
            ],
          ),
        ),
        const SizedBox(height: 10),
        _card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Judul & subjudul',
                  style: TextStyle(color: AppColors.textWhite, fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              TextField(
                controller: _title,
                maxLength: 80,
                style: const TextStyle(color: Colors.white),
                cursorColor: _gold,
                decoration: _dec('Flash Sale Premium'),
              ),
              TextField(
                controller: _subtitle,
                maxLength: 140,
                style: const TextStyle(color: Colors.white),
                cursorColor: _gold,
                decoration: _dec('Harga Premium lagi turun, buruan!'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        _card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Berakhir pada',
                  style: TextStyle(color: AppColors.textWhite, fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              const Text('Kosongkan = tanpa batas waktu (sampai dimatikan).',
                  style: TextStyle(color: AppColors.textMuted, fontSize: 12)),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: widget.busy ? null : _pickEnds,
                      icon: const Icon(Icons.schedule, size: 18),
                      label: Text(_endsAt == null ? 'Pilih waktu' : _fmt(_endsAt!)),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.textWhite,
                        side: const BorderSide(color: _border),
                      ),
                    ),
                  ),
                  if (_endsAt != null)
                    IconButton(
                      onPressed: widget.busy ? null : () => setState(() => _endsAt = null),
                      icon: const Icon(Icons.close, color: AppColors.textMuted),
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: _gold,
            foregroundColor: const Color(0xFF3A2A05),
            padding: const EdgeInsets.symmetric(vertical: 14),
          ),
          onPressed: widget.busy ? null : _save,
          child: const Text('Simpan', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
        ),
      ],
    );
  }

  InputDecoration _dec(String hint) => InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(color: AppColors.textMuted, fontSize: 13),
        filled: true,
        fillColor: AppColors.surfaceDark,
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: _border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: _gold),
        ),
      );

  Widget _card({required Widget child}) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.surfaceCard,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: _border),
        ),
        child: child,
      );
}

/// Contoh hasil harga diskon untuk beberapa harga patokan Zenime.
class _PricePreview extends StatelessWidget {
  const _PricePreview({required this.effective, required this.percent});

  final int Function(int) effective;
  final int percent;

  @override
  Widget build(BuildContext context) {
    const samples = [8000, 25000, 100000, 1449000];
    String rp(int v) => v.toString().replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+$)'), (m) => '${m[1]}.');
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _gold.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            percent <= 0 ? 'Belum ada diskon' : 'Contoh harga diskon:',
            style: const TextStyle(color: _gold, fontWeight: FontWeight.w800, fontSize: 12.5),
          ),
          if (percent > 0) ...[
            const SizedBox(height: 6),
            for (final s in samples)
              Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: Text(
                  'Rp ${rp(s)}  →  Rp ${rp(effective(s))}',
                  style: const TextStyle(color: AppColors.textSecondary, fontSize: 12.5),
                ),
              ),
          ],
        ],
      ),
    );
  }
}
