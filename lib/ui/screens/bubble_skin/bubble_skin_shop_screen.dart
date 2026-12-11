import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../data/bubble_skin_cache.dart';
import '../../../data/repository/bubble_skin_repository.dart';
import '../../../providers.dart';
import '../../app_routes.dart';
import '../../components/bubble_skins.dart';
import '../../glass/glass.dart';
import '../store/coin_screen.dart';

final bubbleSkinRepositoryProvider = Provider<BubbleSkinRepository>(
  (ref) => BubbleSkinRepository(ref.watch(supabaseDioProvider)),
);

String _zc(int v) {
  final s = v.abs().toString();
  final b = StringBuffer(v < 0 ? '-' : '');
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write('.');
    b.write(s[i]);
  }
  return b.toString();
}

const Map<String, (String, Color)> _tiers = {
  'biasa': ('BIASA', Color(0xFF8CC3FF)),
  'langka': ('LANGKA', Color(0xFFFF9EC4)),
  'epik': ('EPIK', Color(0xFFC8ADFF)),
  'legenda': ('LEGENDA', Color(0xFFFFD76A)),
};

/// Pesan contoh di dalam bubble (toko & detail).
Widget _sample(BubbleSkin? skin, String text, {double? width}) {
  final content = Text(
    text,
    style: TextStyle(
      color: skin?.ink ?? AppColors.textWhite,
      fontSize: 13,
      height: 1.3,
      shadows: skin?.textShadow,
    ),
  );
  if (skin == null) {
    return Container(
      width: width,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(color: AppColors.surfaceCard, borderRadius: BorderRadius.circular(14)),
      child: content,
    );
  }
  return SkinnedBubble(skin: skin, width: width, child: content);
}

/// Toko Bubble Chat: beli skin bubble pakai ZCoin, lalu pasang.
/// Tampil di Chat Global dan Chat Clan untuk semua orang.
class BubbleSkinShopScreen extends ConsumerStatefulWidget {
  const BubbleSkinShopScreen({super.key});

  @override
  ConsumerState<BubbleSkinShopScreen> createState() => _BubbleSkinShopScreenState();
}

class _BubbleSkinShopScreenState extends ConsumerState<BubbleSkinShopScreen> {
  BubbleSkinShop? _shop;
  String? _error;
  String? _busyId; // '' = bubble biasa
  String _tab = 'semua';

  String get _uid => ref.read(authUserProvider).valueOrNull?.uid ?? '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final shop = await ref.read(bubbleSkinRepositoryProvider).getShop(_uid);
      if (!mounted) return;
      BubbleSkinCache.instance.prime(_uid, shop.equipped);
      setState(() {
        _shop = shop;
        _error = null;
      });
    } on BubbleSkinException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  void _toast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _buy(BubbleSkinOffer o, int balance) async {
    final skin = kBubbleSkins[o.id];
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surfaceDark,
        title: Text('Beli ${o.label}?', style: const TextStyle(fontWeight: FontWeight.w800)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Center(child: _sample(skin, 'Halo, ini bubble baruku!')),
            ),
            const SizedBox(height: 10),
            Text(
              '${_zc(o.price)} ZCoin dipotong dari saldomu (sisa ${_zc(balance - o.price)}). '
              'Bubble langsung dipasang dan jadi milikmu selamanya.',
              style: const TextStyle(color: AppColors.textSecondary, height: 1.4),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Batal')),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Beli', style: TextStyle(fontWeight: FontWeight.w800)),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _busyId = o.id);
    try {
      await ref.read(bubbleSkinRepositoryProvider).buy(o.id);
      HapticFeedback.mediumImpact();
      BubbleSkinCache.instance.prime(_uid, o.id);
      ref.invalidate(coinBalanceProvider(_uid));
      await _load();
      _toast('${o.label} dibeli dan dipasang');
    } on BubbleSkinException catch (e) {
      _toast(e.message);
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  Future<void> _equip(String? id, String label) async {
    setState(() => _busyId = id ?? '');
    try {
      await ref.read(bubbleSkinRepositoryProvider).equip(id);
      HapticFeedback.selectionClick();
      BubbleSkinCache.instance.prime(_uid, id);
      await _load();
      _toast('$label dipasang');
    } on BubbleSkinException catch (e) {
      _toast(e.message);
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final uid = ref.watch(authUserProvider).valueOrNull?.uid ?? '';
    final balance = uid.isEmpty ? null : ref.watch(coinBalanceProvider(uid)).valueOrNull;
    return GlassScaffold(
      backgroundColor: AppColors.backgroundDark,
      appBar: GlassAppBar(
        backgroundColor: AppColors.backgroundDark,
        leading: IconButton(
          onPressed: () => Navigator.of(context).maybePop(),
          tooltip: 'Kembali',
          icon: const Icon(Icons.arrow_back_rounded, color: AppColors.textWhite),
        ),
        title: const Text(
          'Bubble Chat',
          style: TextStyle(color: AppColors.textWhite, fontSize: 18, fontWeight: FontWeight.w700),
        ),
      ),
      body: _body(uid, balance),
    );
  }

  Widget _body(String uid, int? balance) {
    final shop = _shop;
    if (uid.isEmpty) {
      return const Center(
        child: Text('Login dulu untuk membeli bubble chat', style: TextStyle(color: AppColors.textSecondary)),
      );
    }
    if (shop == null) {
      if (_error == null) {
        return const Center(child: CircularProgressIndicator(color: AppColors.accentViolet, strokeWidth: 3));
      }
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: AppColors.textSecondary)),
              const SizedBox(height: 12),
              TextButton(
                onPressed: () {
                  setState(() => _error = null);
                  _load();
                },
                child: const Text('Coba lagi'),
              ),
            ],
          ),
        ),
      );
    }

    final bal = balance ?? 0;
    final current = shop.equipped;
    final offers = shop.offers
        .where((o) => kBubbleSkins.containsKey(o.id))
        .where((o) => _tab == 'semua' || o.style == _tab)
        .toList();

    return RefreshIndicator(
      color: AppColors.accentViolet,
      onRefresh: () async {
        ref.invalidate(coinBalanceProvider(uid));
        await _load();
      },
      child: ListView(
        physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
        padding: EdgeInsets.fromLTRB(14, 6, 14, 28 + MediaQuery.paddingOf(context).bottom),
        children: [
          Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: () => Navigator.of(context).push<void>(fadeRoute(const CoinScreen())).then((_) {
                if (mounted) ref.invalidate(coinBalanceProvider(uid));
              }),
              child: Ink(
                padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(18),
                  gradient: const LinearGradient(colors: [Color(0xFF2A1A4A), AppColors.surfaceCard]),
                  border: Border.all(color: const Color(0xFF8B5CF6).withValues(alpha: 0.35)),
                ),
                child: Row(
                  children: [
                    Image.asset('assets/images/ic_zcoin_badge.png', width: 30, height: 30),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Saldo ZCoin', style: TextStyle(color: AppColors.textSecondary, fontSize: 12)),
                          Text(
                            balance == null ? '—' : _zc(bal),
                            style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800),
                          ),
                        ],
                      ),
                    ),
                    const Text('Top up', style: TextStyle(color: Color(0xFFB79BFF), fontWeight: FontWeight.w800, fontSize: 13)),
                    const Icon(Icons.chevron_right_rounded, color: Color(0xFFB79BFF)),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            'Gaya bubble pesanmu di Chat Global dan Chat Clan, terlihat oleh semua orang.',
            style: TextStyle(color: AppColors.textSecondary.withValues(alpha: 0.9), fontSize: 12.5, height: 1.4),
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 34,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                for (final (id, label) in const [('semua', 'Semua'), ('imut', 'Imut'), ('keren', 'Keren'), ('mewah', 'Mewah')])
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Text(label),
                      selected: _tab == id,
                      onSelected: (_) => setState(() => _tab = id),
                      showCheckmark: false,
                      selectedColor: AppColors.accentViolet,
                      backgroundColor: AppColors.surfaceCard,
                      labelStyle: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 12),
                      side: BorderSide.none,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          // Bubble biasa (lepas skin).
          _Card(
            preview: _sample(null, 'halo semua!'),
            title: 'Bubble biasa',
            tier: null,
            selected: current == null,
            busy: _busyId == '',
            action: current == null ? 'Dipakai' : 'Pakai',
            onAction: current == null ? null : () => _equip(null, 'Bubble biasa'),
          ),
          const SizedBox(height: 10),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: offers.length,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              mainAxisExtent: 176,
            ),
            itemBuilder: (context, i) {
              final o = offers[i];
              final on = current == o.id;
              return _Card(
                preview: _sample(kBubbleSkins[o.id], 'halo semua!'),
                title: o.label,
                tier: o.tier,
                selected: on,
                busy: _busyId == o.id,
                action: on ? 'Dipakai' : (o.owned ? 'Pakai' : '${_zc(o.price)} ZCoin'),
                price: !o.owned,
                onAction: on
                    ? null
                    : () => o.owned ? _equip(o.id, o.label) : _buy(o, bal),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({
    required this.preview,
    required this.title,
    required this.tier,
    required this.selected,
    required this.busy,
    required this.action,
    required this.onAction,
    this.price = false,
  });

  final Widget preview;
  final String title;
  final String? tier;
  final bool selected;
  final bool busy;
  final String action;
  final bool price;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final t = tier == null ? null : _tiers[tier];
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFF151A27),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: selected ? const Color(0xFFFFC53D) : const Color(0x14FFFFFF), width: selected ? 1.6 : 1),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            height: 84,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(color: AppColors.backgroundDark, borderRadius: BorderRadius.circular(12)),
            alignment: Alignment.centerLeft,
            child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: preview),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text(title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w800)),
              ),
              if (t != null)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(color: t.$2.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(5)),
                  child: Text(t.$1, style: TextStyle(color: t.$2, fontSize: 9, fontWeight: FontWeight.w900, letterSpacing: 0.4)),
                ),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 32,
            child: TextButton(
              onPressed: busy ? null : onAction,
              style: TextButton.styleFrom(
                backgroundColor: onAction == null
                    ? const Color(0x2234D399)
                    : (price ? const Color(0x26FFC53D) : AppColors.accentViolet),
                foregroundColor: onAction == null ? const Color(0xFF34D399) : (price ? const Color(0xFFFFD76A) : Colors.white),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                padding: EdgeInsets.zero,
              ),
              child: busy
                  ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : Text(action, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12)),
            ),
          ),
        ],
      ),
    );
  }
}

/// Pratinjau kecil untuk kartu di hub Zenime Decoration.
class BubbleSkinPreview extends StatelessWidget {
  const BubbleSkinPreview({super.key});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _sample(kBubbleSkins['kelinci'], 'halo!'),
              const SizedBox(height: 6),
              _sample(kBubbleSkins['galaxy'], 'nobar yuk'),
            ],
          ),
        ),
      ),
    );
  }
}
