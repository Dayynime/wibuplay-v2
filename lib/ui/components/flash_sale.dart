import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../data/models/store_models.dart';
import '../../providers.dart';
import '../app_routes.dart';
import '../screens/store/store_widgets.dart' show kPremiumGold, kPremiumGoldDeep, kGoldGradient, kPremiumOnGold;

/// Hitung mundur flash sale (berdetak tiap detik). Kalau [endsAt] null atau
/// sudah lewat, tidak menampilkan apa pun (SizedBox.shrink).
class FlashSaleCountdown extends StatefulWidget {
  const FlashSaleCountdown({super.key, required this.endsAt, this.onEnd, this.compact = false});

  final DateTime? endsAt;
  final VoidCallback? onEnd;

  /// compact: angka lebih kecil (buat kartu rapat).
  final bool compact;

  @override
  State<FlashSaleCountdown> createState() => _FlashSaleCountdownState();
}

class _FlashSaleCountdownState extends State<FlashSaleCountdown> {
  Timer? _timer;
  late Duration _left;
  bool _ended = false;

  @override
  void initState() {
    super.initState();
    _recompute();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _recompute());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _recompute() {
    final end = widget.endsAt;
    final left = end == null ? Duration.zero : end.difference(DateTime.now());
    if (end != null && left.isNegative && !_ended) {
      _ended = true;
      _timer?.cancel();
      widget.onEnd?.call();
    }
    if (mounted) setState(() => _left = left.isNegative ? Duration.zero : left);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.endsAt == null) return const SizedBox.shrink();
    final d = _left;
    final days = d.inDays;
    final h = d.inHours % 24;
    final m = d.inMinutes % 60;
    final s = d.inSeconds % 60;
    String two(int v) => v.toString().padLeft(2, '0');

    final boxes = <Widget>[
      if (days > 0) _box('${days}h'),
      _box(two(h)),
      _box(two(m)),
      _box(two(s)),
    ];
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < boxes.length; i++) ...[
          if (i > 0) const Padding(
            padding: EdgeInsets.symmetric(horizontal: 3),
            child: Text(':', style: TextStyle(color: kPremiumOnGold, fontWeight: FontWeight.w800)),
          ),
          boxes[i],
        ],
      ],
    );
  }

  Widget _box(String text) {
    final fs = widget.compact ? 12.0 : 14.0;
    return Container(
      padding: EdgeInsets.symmetric(horizontal: widget.compact ? 6 : 8, vertical: widget.compact ? 3 : 4),
      decoration: BoxDecoration(
        color: kPremiumOnGold.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(7),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: kPremiumOnGold,
          fontSize: fs,
          fontWeight: FontWeight.w800,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}

/// Kartu Flash Sale di Home. Tampil hanya saat sale live; ketuk -> buka Premium.
/// Kalau tidak ada sale, tidak memakan ruang (SizedBox.shrink).
class FlashSaleHomeCard extends ConsumerWidget {
  const FlashSaleHomeCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sale = ref.watch(flashSaleProvider).valueOrNull;
    if (sale == null || !sale.isLive) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: GestureDetector(
        onTap: () => openPremium(context),
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          decoration: BoxDecoration(
            gradient: kGoldGradient,
            borderRadius: BorderRadius.circular(18),
            boxShadow: [
              BoxShadow(
                color: kPremiumGoldDeep.withValues(alpha: 0.35),
                blurRadius: 18,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: kPremiumOnGold.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: const Icon(Icons.bolt_rounded, color: kPremiumOnGold, size: 26),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            sale.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: kPremiumOnGold,
                              fontSize: 15.5,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                        if (sale.percent > 0) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                            decoration: BoxDecoration(
                              color: kPremiumOnGold,
                              borderRadius: BorderRadius.circular(100),
                            ),
                            child: Text(
                              '-${sale.percent}%',
                              style: const TextStyle(
                                color: kPremiumGold,
                                fontSize: 11,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      sale.subtitle ?? 'Harga Premium lagi turun, buruan!',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: kPremiumOnGold.withValues(alpha: 0.85),
                        fontSize: 12,
                      ),
                    ),
                    if (sale.endsAt != null) ...[
                      const SizedBox(height: 8),
                      FlashSaleCountdown(endsAt: sale.endsAt, compact: true),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              const Icon(Icons.chevron_right_rounded, color: kPremiumOnGold),
            ],
          ),
        ),
      ),
    );
  }
}

/// Banner tipis di dalam halaman Premium (judul + hitung mundur).
class FlashSaleBanner extends StatelessWidget {
  const FlashSaleBanner({super.key, required this.sale});

  final FlashSale sale;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      decoration: BoxDecoration(
        gradient: kGoldGradient,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          const Icon(Icons.bolt_rounded, color: kPremiumOnGold, size: 24),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  sale.percent > 0 ? '${sale.title} · Diskon ${sale.percent}%' : sale.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: kPremiumOnGold,
                    fontSize: 14,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                if (sale.subtitle != null)
                  Text(
                    sale.subtitle!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: kPremiumOnGold.withValues(alpha: 0.85), fontSize: 11.5),
                  ),
              ],
            ),
          ),
          if (sale.endsAt != null) ...[
            const SizedBox(width: 8),
            FlashSaleCountdown(endsAt: sale.endsAt, compact: true),
          ],
        ],
      ),
    );
  }
}
