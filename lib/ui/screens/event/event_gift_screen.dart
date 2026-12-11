import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../data/repository/event_repository.dart';
import '../../../providers.dart';
import '../../components/app_toast.dart';
import 'event_widgets.dart';

/// Kalender kado harian 24 Des - 1 Jan.
class EventGiftScreen extends ConsumerStatefulWidget {
  const EventGiftScreen({super.key});

  @override
  ConsumerState<EventGiftScreen> createState() => _EventGiftScreenState();
}

class _EventGiftScreenState extends ConsumerState<EventGiftScreen> {
  String? _busy;

  Future<void> _claim(EventGiftDay d) async {
    if (_busy != null) return;
    if (d.claimed) {
      showAppToast(context, 'Kado ini sudah kamu buka', kind: ToastKind.info);
      return;
    }
    if (!d.open) {
      showAppToast(context, 'Kado tanggal ${d.dayOfMonth} belum bisa dibuka', kind: ToastKind.info);
      return;
    }
    setState(() => _busy = d.day);
    try {
      final r = await ref.read(eventRepositoryProvider).claim(d.day);
      HapticFeedback.mediumImpact();
      ref.invalidate(eventStatusProvider);
      final uid = ref.read(authRepositoryProvider).currentUser?.uid ?? '';
      if (uid.isNotEmpty) ref.invalidate(coinBalanceProvider(uid));
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        barrierColor: const Color(0xB3000000),
        builder: (_) => _OpenedDialog(result: r, isNewYear: d.isNewYear),
      );
    } catch (e) {
      if (mounted) showAppToast(context, e.toString(), kind: ToastKind.error);
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(eventStatusProvider);
    final s = async.valueOrNull;
    final regular = s?.days.where((d) => !d.isNewYear).toList() ?? const <EventGiftDay>[];
    final ny = s?.days.where((d) => d.isNewYear).firstOrNull;

    return Scaffold(
      backgroundColor: AppColors.backgroundDark,
      body: Stack(
        children: [
          const Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xFF0F1838), AppColors.backgroundDark],
                  stops: [0, 0.6],
                ),
              ),
            ),
          ),
          const Positioned.fill(child: EventSnowLayer()),
          SafeArea(
            child: RefreshIndicator(
              onRefresh: () async => ref.refresh(eventStatusProvider.future),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 30),
                children: [
                  Row(
                    children: [
                      IconButton(
                        onPressed: () => Navigator.of(context).maybePop(),
                        icon: const Icon(Icons.arrow_back, color: Colors.white),
                      ),
                      const Text('Kado Harian', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w900)),
                    ],
                  ),
                  const Padding(
                    padding: EdgeInsets.fromLTRB(4, 0, 4, 12),
                    child: Text(
                      'Festival Salju Zenime: buka 1 kado tiap hari, 24 Des sampai 1 Jan. '
                      'Kado yang terlewat masih bisa dibuka sampai 2 Januari.',
                      style: TextStyle(color: Color(0xFFB7BAD0), fontSize: 12.5, height: 1.4),
                    ),
                  ),
                  if (s == null)
                    Padding(
                      padding: const EdgeInsets.all(40),
                      child: Center(
                        child: async.hasError
                            ? Text(async.error.toString(), style: const TextStyle(color: AppColors.textSecondary))
                            : const CircularProgressIndicator(color: kEventGold, strokeWidth: 2.5),
                      ),
                    )
                  else ...[
                    GridView.count(
                      crossAxisCount: 4,
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      mainAxisSpacing: 9,
                      crossAxisSpacing: 9,
                      childAspectRatio: 0.72,
                      children: [for (final d in regular) _box(d)],
                    ),
                    if (ny != null) ...[const SizedBox(height: 9), _bigBox(ny)],
                    const SizedBox(height: 14),
                    _bonus(s),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _box(EventGiftDay d) {
    final today = d.open && !d.claimed;
    final busy = _busy == d.day;
    return GestureDetector(
      onTap: () => _claim(d),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          color: d.claimed ? const Color(0x0FFFFFFF) : (today ? null : const Color(0xFF16203A)),
          gradient: today ? const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [kEventRed, Color(0xFF8A1027)]) : null,
          border: today ? Border.all(color: kEventGold, width: 2) : (d.claimed ? null : Border.all(color: const Color(0x22FFFFFF))),
          boxShadow: today ? const [BoxShadow(color: Color(0x66E4344A), blurRadius: 18)] : null,
        ),
        child: Stack(
          children: [
            Positioned(
              left: 8,
              top: 6,
              child: Text('${d.dayOfMonth}',
                  style: TextStyle(color: d.claimed ? AppColors.textMuted : Colors.white, fontSize: 13, fontWeight: FontWeight.w900)),
            ),
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (busy)
                    const SizedBox(width: 26, height: 26, child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white))
                  else if (d.claimed)
                    const Icon(Icons.check_rounded, color: Color(0xFF5FE3A6), size: 30)
                  else
                    GiftIcon(
                      size: today ? 42 : 32,
                      box: today ? Colors.white : const Color(0xFF3A4A7A),
                      ribbon: today ? kEventRed : const Color(0xFF7F87A8),
                    ),
                  const SizedBox(height: 4),
                  Text(
                    d.claimed ? '${d.zcoin} ZCoin' : (today ? 'Buka!' : 'Terkunci'),
                    style: TextStyle(
                      color: d.claimed ? AppColors.textMuted : (today ? Colors.white : const Color(0xFF7F87A8)),
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _bigBox(EventGiftDay d) {
    final ready = d.open && !d.claimed;
    return GestureDetector(
      onTap: () => _claim(d),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          gradient: const LinearGradient(colors: [Color(0xFFFFD76A), Color(0xFFFF9A3C)]),
          boxShadow: ready ? const [BoxShadow(color: Color(0x66FFB020), blurRadius: 20)] : null,
        ),
        child: Row(
          children: [
            if (_busy == d.day)
              const SizedBox(width: 52, height: 52, child: Padding(padding: EdgeInsets.all(12), child: CircularProgressIndicator(strokeWidth: 2.6, color: Color(0xFF2A1500))))
            else if (d.claimed)
              const SizedBox(width: 52, height: 52, child: Icon(Icons.check_circle_rounded, color: Color(0xFF2A1500), size: 40))
            else
              const GiftIcon(size: 52, box: kEventRed, ribbon: Colors.white),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('1 JANUARI', style: TextStyle(color: Color(0xFF5A2E00), fontSize: 11, fontWeight: FontWeight.w900, letterSpacing: 1)),
                  Text(d.label.isNotEmpty ? d.label : 'Kado Spesial Tahun Baru',
                      style: const TextStyle(color: Color(0xFF2A1500), fontSize: 16, fontWeight: FontWeight.w900)),
                  Text(
                    d.claimed ? 'Sudah dibuka · ${d.zcoin} ZCoin' : (ready ? 'Ketuk untuk membuka · ${d.zcoin} ZCoin' : 'Terbuka tepat tengah malam'),
                    style: const TextStyle(color: Color(0xFF5A2E00), fontSize: 12),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _bonus(EventStatus s) {
    final total = s.days.length;
    final got = s.claimed;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF141720),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0x14FFFFFF)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Bonus rajin: buka semua $total kado',
              style: const TextStyle(color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.w800)),
          Text(
            s.bonusClaimed ? 'Bonus ${s.bonusZcoin} ZCoin sudah masuk. Mantap!' : 'Dapat tambahan ${s.bonusZcoin} ZCoin',
            style: const TextStyle(color: Color(0xFFB7BAD0), fontSize: 12),
          ),
          const SizedBox(height: 9),
          ClipRRect(
            borderRadius: BorderRadius.circular(5),
            child: LinearProgressIndicator(
              value: total == 0 ? 0 : got / total,
              minHeight: 8,
              backgroundColor: const Color(0x1AFFFFFF),
              valueColor: const AlwaysStoppedAnimation(kEventGold),
            ),
          ),
          const SizedBox(height: 5),
          Text('$got dari $total', style: const TextStyle(color: AppColors.textMuted, fontSize: 11.5)),
        ],
      ),
    );
  }
}

class _OpenedDialog extends StatefulWidget {
  const _OpenedDialog({required this.result, required this.isNewYear});

  final EventClaimResult result;
  final bool isNewYear;

  @override
  State<_OpenedDialog> createState() => _OpenedDialogState();
}

class _OpenedDialogState extends State<_OpenedDialog> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..forward();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.result;
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 36),
      child: Container(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF2A1430), Color(0xFF151824)]),
          border: Border.all(color: const Color(0x66FFC53D)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              height: 120,
              child: ScaleTransition(
                scale: CurvedAnimation(parent: _c, curve: Curves.elasticOut),
                child: const GiftIcon(size: 104, box: kEventRed, ribbon: kEventGold),
              ),
            ),
            Text(widget.isNewYear ? 'Selamat Tahun Baru!' : 'Kado dibuka!',
                style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            Text('+${r.zcoin} ZCoin',
                style: const TextStyle(color: kEventGold, fontSize: 26, fontWeight: FontWeight.w900)),
            if (r.bonus > 0) ...[
              const SizedBox(height: 4),
              Text('Bonus semua kado: +${r.bonus} ZCoin',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Color(0xFF5FE3A6), fontSize: 13, fontWeight: FontWeight.w700)),
            ],
            const SizedBox(height: 4),
            Text('${r.got} dari ${r.total} kado sudah dibuka',
                style: const TextStyle(color: AppColors.textSecondary, fontSize: 12)),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              height: 44,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: const LinearGradient(colors: [kEventGold, Color(0xFFFF9A3C)]),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Oke', style: TextStyle(color: Color(0xFF2A1500), fontWeight: FontWeight.w800)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
