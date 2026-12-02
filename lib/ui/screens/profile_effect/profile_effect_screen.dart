import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../data/models/account_models.dart' show formatZCoin;
import '../../../data/models/avatar_frame_models.dart' show AvatarFrameTier;
import '../../../data/models/profile_effect_models.dart';
import '../../../data/repository/profile_effect_repository.dart';
import '../../../providers.dart';
import '../../app_routes.dart' show fadeRoute;
import '../../components/profile_effect.dart';
import '../../glass/glass.dart';
import '../store/coin_screen.dart';
import 'profile_effect_widgets.dart';

enum _Filter { all, basic, standard, premium, exclusive }

/// Efek Profil (tanpa toko). Efek didapat dari:
/// - Spin Efek (tiket / ZCoin, pity Premium, duplikat jadi serpihan),
/// - tukar serpihan dengan efek pilihan,
/// - hadiah rank (pilih 1 efek dari tier rank itu),
/// - eksklusif Top Giver #1–#10 (selama masih di Top 10).
/// Semua angka, peluang & kepemilikan dari server.
class ProfileEffectScreen extends ConsumerStatefulWidget {
  const ProfileEffectScreen({super.key});

  @override
  ConsumerState<ProfileEffectScreen> createState() => _ProfileEffectScreenState();
}

class _ProfileEffectScreenState extends ConsumerState<ProfileEffectScreen> {
  ProfileEffectState? _state;
  bool _loading = true;
  bool _busy = false;
  String? _error;
  bool _mine = false;
  _Filter _filter = _Filter.all;
  String _pay = 'ticket';

  ProfileEffectRepository get _repo => ref.read(profileEffectRepositoryProvider);
  String get _uid => ref.read(authUserProvider).valueOrNull?.uid ?? '';

  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      if (mounted) _load();
    });
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final s = await _repo.getState();
      if (!mounted) return;
      setState(() {
        _state = s;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  void _toast(String msg) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(msg)));
  }

  EffectMe _me() {
    final uid = _uid;
    final p = uid.isEmpty ? null : ref.read(chatProfileProvider(uid)).valueOrNull;
    return EffectMe(uid: uid, username: p?.username ?? '', avatarUrl: p?.avatarUrl);
  }

  void _refreshCoins() {
    final uid = _uid;
    if (uid.isNotEmpty) ref.invalidate(coinBalanceProvider(uid));
  }

  Future<T?> _run<T>(Future<T> Function() job) async {
    if (_busy) return null;
    setState(() => _busy = true);
    try {
      return await job();
    } catch (e) {
      _toast(e.toString());
      return null;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // ------------------------------------------------------------------ aksi

  Future<void> _claimDaily() async {
    final tickets = await _run(_repo.daily);
    if (tickets == null || !mounted) return;
    HapticFeedback.mediumImpact();
    setState(() => _state = _state?.copyWith(tickets: tickets, dailyAvailable: false));
    _toast('Tiket harian diambil');
  }

  int _cost(int count) {
    final st = _state!.settings;
    return count == 10 ? st.spin10Cost : st.spinCost;
  }

  Future<void> _spin(int count) async {
    final s = _state;
    if (s == null || _busy) return;
    final pay = _pay;
    if (pay == 'ticket' && s.tickets < count) {
      _toast('Tiket kurang (punya ${s.tickets}, butuh $count). Bisa pakai ZCoin.');
      return;
    }
    if (pay == 'zcoin' && s.balance < _cost(count)) {
      final go = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          backgroundColor: AppColors.surfaceDark,
          title: const Text('ZCoin kurang'),
          content: Text(
            'Spin ${count}x butuh ${formatZCoin(_cost(count))} ZCoin. '
            'Saldo kamu ${formatZCoin(s.balance)} ZCoin.',
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Nanti')),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Top up ZCoin')),
          ],
        ),
      );
      if (go == true && mounted) {
        await Navigator.of(context).push<void>(fadeRoute(const CoinScreen()));
        if (mounted) _load();
      }
      return;
    }

    final out = await _run(() => _repo.spin(count, pay));
    if (out == null || !mounted || out.best == null) return;
    HapticFeedback.heavyImpact();
    if (pay == 'zcoin') _refreshCoins();

    final got = {for (final r in out.results) r.item.id};
    setState(() {
      _state = s.copyWith(
        tickets: out.tickets,
        shards: out.shards,
        pity: out.pity,
        balance: pay == 'zcoin' ? out.balance : s.balance,
        effects: [for (final x in s.effects) got.contains(x.id) && !x.owned ? x.copyWith(owned: true) : x],
      );
    });

    final action = await Navigator.of(context).push<SpinResultAction>(
      fadeRoute(SpinResultPage(
        outcome: out,
        me: _me(),
        againLabel: pay == 'ticket' ? 'Spin lagi (${count}🎟)' : 'Spin lagi',
      )),
    );
    if (!mounted) return;
    switch (action) {
      case SpinResultAction.equip:
        await _equip(out.best!.item);
      case SpinResultAction.again:
        await _spin(count);
      case null:
        break;
    }
  }

  Future<void> _equip(ProfileEffectItem? f) async {
    final ok = await _run(() async {
      await _repo.equip(f?.id);
      return true;
    });
    if (ok != true || !mounted) return;
    final uid = _uid;
    if (uid.isNotEmpty) ref.read(profileEffectCacheProvider.notifier).setLocal(uid, f?.effect);
    setState(() => _state = _state?.copyWith(equippedId: () => f?.id));
    _toast(f == null ? 'Efek dilepas' : 'Efek ${f.name} dipasang');
  }

  Future<void> _exchange(ProfileEffectItem f) async {
    final s = _state!;
    final cost = s.settings.exchangeCost(f.tier);
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: AppColors.surfaceDark,
        title: Text('Tukar ${f.name}?'),
        content: Text('${formatZCoin(cost)} serpihan akan dipakai. '
            'Sisa serpihan: ${formatZCoin(s.shards - cost)}.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Batal')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Tukar')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final shards = await _run(() => _repo.exchange(f.id));
    if (shards == null || !mounted) return;
    HapticFeedback.mediumImpact();
    final cur = _state!;
    setState(() {
      _state = cur.copyWith(
        shards: shards,
        effects: [for (final x in cur.effects) x.id == f.id ? x.copyWith(owned: true) : x],
      );
    });
    _toast('${f.name} masuk koleksi kamu');
  }

  Future<void> _claimRank(ProfileEffectRankReward r) async {
    final s = _state!;
    final options = [
      for (final f in s.effects)
        if (f.tier == r.tier && f.exclusive == null && !f.owned) f,
    ];
    final id = await showGlassSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => RankRewardPickerSheet(reward: r, options: options, me: _me()),
    );
    if (id == null || !mounted) return;
    final ok = await _run(() async {
      await _repo.rankClaim(r.rank, id);
      return true;
    });
    if (ok != true || !mounted) return;
    HapticFeedback.mediumImpact();
    _toast('Hadiah rank ${r.name} diambil: ${s.byId(id)?.name ?? id}');
    await _load();
  }

  Future<void> _openDetail(ProfileEffectItem f) async {
    final s = _state;
    if (s == null) return;
    final act = await showGlassSheet<EffectAction>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => EffectDetailSheet(item: f, me: _me(), state: s),
    );
    if (!mounted) return;
    switch (act) {
      case EffectAction.equip:
        await _equip(f);
      case EffectAction.unequip:
        await _equip(null);
      case EffectAction.exchange:
        await _exchange(f);
      case null:
        break;
    }
  }

  // ------------------------------------------------------------------ UI

  @override
  Widget build(BuildContext context) {
    final s = _state;
    return GlassScaffold(
      backgroundColor: AppColors.backgroundDark,
      appBar: GlassAppBar(
        backgroundColor: AppColors.backgroundDark,
        title: const Text('Efek Profil'),
        actions: [
          if (s != null) ...[
            WalletAmount.ticket(s.tickets),
            const SizedBox(width: 12),
            WalletAmount.shard(s.shards),
            const SizedBox(width: 16),
          ],
        ],
      ),
      body: _body(),
    );
  }

  Widget _body() {
    if (_loading && _state == null) {
      return const Center(child: CircularProgressIndicator());
    }
    final s = _state;
    if (s == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _error ?? 'Gagal memuat efek',
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.textSecondary),
              ),
              const SizedBox(height: 12),
              FilledButton(onPressed: _load, child: const Text('Coba lagi')),
            ],
          ),
        ),
      );
    }

    final visible = _visible(s);
    return RefreshIndicator(
      onRefresh: _load,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            sliver: SliverList.list(
              children: [
                _equippedCard(s),
                const SizedBox(height: 14),
                _spinCard(s),
                const SizedBox(height: 14),
                _ticketCard(s),
                if (s.rankRewards.isNotEmpty) ...[
                  const SizedBox(height: 18),
                  _sectionTitle('Hadiah Rank', 'Lv kamu ${s.level}'),
                  const SizedBox(height: 10),
                  _rankList(s),
                ],
                const SizedBox(height: 18),
                _collectionTabs(s),
                const SizedBox(height: 10),
                _filterChips(),
                const SizedBox(height: 12),
              ],
            ),
          ),
          if (visible.isEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 24, 24, 48),
                child: Text(
                  _mine ? 'Belum ada efek di sini. Coba Spin Efek!' : 'Belum ada efek di kategori ini',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AppColors.textSecondary),
                ),
              ),
            )
          else
            SliverPadding(
              padding: EdgeInsets.fromLTRB(16, 0, 16, 28 + MediaQuery.paddingOf(context).bottom),
              sliver: SliverGrid.builder(
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3,
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  childAspectRatio: 0.66,
                ),
                itemCount: visible.length,
                itemBuilder: (_, i) {
                  final f = visible[i];
                  return EffectGridCard(
                    item: f,
                    equipped: f.id == s.equippedId,
                    exchangeCost: s.settings.exchangeCost(f.tier),
                    onTap: () => _openDetail(f),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }

  List<ProfileEffectItem> _visible(ProfileEffectState s) {
    final out = [
      for (final f in s.effects)
        if ((!_mine || f.owned) &&
            switch (_filter) {
              _Filter.all => true,
              _Filter.basic => f.tier == AvatarFrameTier.basic && f.exclusive == null,
              _Filter.standard => f.tier == AvatarFrameTier.standard && f.exclusive == null,
              _Filter.premium => f.tier == AvatarFrameTier.premium && f.exclusive == null,
              _Filter.exclusive => f.exclusive != null,
            })
          f,
    ];
    // Yang dipakai paling depan, lalu yang dimiliki.
    out.sort((a, b) {
      int rank(ProfileEffectItem x) => x.id == s.equippedId ? 0 : (x.owned ? 1 : 2);
      return rank(a).compareTo(rank(b));
    });
    return out;
  }

  Widget _box({required Widget child, EdgeInsets? padding, Color? border}) => Container(
        padding: padding ?? const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.surfaceDark,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: border ?? AppColors.surfaceElevated),
        ),
        child: child,
      );

  Widget _sectionTitle(String title, [String? trailing]) => Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: const TextStyle(
                color: AppColors.textWhite,
                fontSize: 16,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          if (trailing != null)
            Text(trailing, style: const TextStyle(color: AppColors.textSecondary, fontSize: 12)),
        ],
      );

  Widget _equippedCard(ProfileEffectState s) {
    final eq = s.equipped;
    return _box(
      padding: const EdgeInsets.all(10),
      child: Row(
        children: [
          SizedBox(
            width: 92,
            height: 120,
            child: EffectProfilePreview(me: _me(), effect: eq?.effect, height: 120, radius: 12),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Efek dipakai',
                    style: TextStyle(color: AppColors.textSecondary, fontSize: 12)),
                const SizedBox(height: 4),
                Text(
                  eq?.name ?? 'Belum ada',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.textWhite,
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                if (eq != null) ...[
                  const SizedBox(height: 6),
                  TierTag(item: eq, small: true),
                ],
                const SizedBox(height: 10),
                Text(
                  '${s.effects.where((f) => f.owned).length} / ${s.effects.length} efek dimiliki',
                  style: const TextStyle(color: AppColors.textMuted, fontSize: 12),
                ),
              ],
            ),
          ),
          if (eq != null)
            TextButton(
              onPressed: _busy ? null : () => _equip(null),
              child: const Text('Lepas'),
            ),
        ],
      ),
    );
  }

  Widget _spinCard(ProfileEffectState s) {
    final st = s.settings;
    final pityPct = s.pityMax <= 0 ? 0.0 : (s.pity / s.pityMax).clamp(0.0, 1.0);
    return _box(
      border: AppColors.accentViolet.withValues(alpha: 0.45),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Row(
            children: [
              Icon(Icons.casino_rounded, color: AppColors.accentViolet),
              SizedBox(width: 8),
              Text(
                'Spin Efek',
                style: TextStyle(
                  color: AppColors.textWhite,
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              for (final t in AvatarFrameTier.values) ...[
                Expanded(child: _rateChip(t, st.rate(t))),
                if (t != AvatarFrameTier.premium) const SizedBox(width: 8),
              ],
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Premium dijamin dalam ${s.pityLeft} spin lagi',
                  style: const TextStyle(color: AppColors.textSecondary, fontSize: 12),
                ),
              ),
              Text('${s.pity}/${s.pityMax}',
                  style: const TextStyle(color: AppColors.textMuted, fontSize: 12)),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: pityPct,
              minHeight: 7,
              backgroundColor: AppColors.surfaceElevated,
              valueColor: AlwaysStoppedAnimation(tierColor(AvatarFrameTier.premium)),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Dapat efek yang sudah dimiliki = serpihan '
            '(Basic ${st.shardGain[AvatarFrameTier.basic] ?? 0}, '
            'Standard ${st.shardGain[AvatarFrameTier.standard] ?? 0}, '
            'Premium ${st.shardGain[AvatarFrameTier.premium] ?? 0}).',
            style: const TextStyle(color: AppColors.textMuted, fontSize: 11.5, height: 1.3),
          ),
          const SizedBox(height: 12),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(
                value: 'ticket',
                label: Text('Tiket'),
                icon: Icon(Icons.confirmation_number_rounded, size: 16),
              ),
              ButtonSegment(
                value: 'zcoin',
                label: Text('ZCoin'),
                icon: Icon(Icons.toll_rounded, size: 16),
              ),
            ],
            selected: {_pay},
            showSelectedIcon: false,
            onSelectionChanged: (v) => setState(() => _pay = v.first),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(child: _spinButton(s, 1)),
              const SizedBox(width: 10),
              Expanded(child: _spinButton(s, 10)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _rateChip(AvatarFrameTier t, int pct) {
    final c = tierColor(t);
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 7),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: c.withValues(alpha: 0.5)),
      ),
      child: Column(
        children: [
          Text(t.label, style: TextStyle(color: c, fontSize: 11, fontWeight: FontWeight.w700)),
          Text('$pct%',
              style: const TextStyle(
                  color: AppColors.textWhite, fontSize: 15, fontWeight: FontWeight.w800)),
        ],
      ),
    );
  }

  Widget _spinButton(ProfileEffectState s, int count) {
    final ticket = _pay == 'ticket';
    final Widget price = ticket
        ? WalletAmount.ticket(count, size: 13)
        : WalletAmount.zcoin(_cost(count), size: 13);
    return SizedBox(
      height: 56,
      child: FilledButton(
        onPressed: _busy ? null : () => _spin(count),
        style: FilledButton.styleFrom(
          padding: EdgeInsets.zero,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
        child: _busy
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('Spin ${count}x',
                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                  const SizedBox(height: 2),
                  price,
                ],
              ),
      ),
    );
  }

  Widget _ticketCard(ProfileEffectState s) {
    final st = s.settings;
    final per = st.watchMinutesPerTicket <= 0 ? 60 : st.watchMinutesPerTicket;
    final maxed = s.watchTicketsToday >= st.watchTicketsPerDay;
    final progress = maxed ? per : s.watchMinutesToday % per;
    return _box(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.confirmation_number_rounded, color: kTicketColor, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Tiket kamu: ${s.tickets}',
                  style: const TextStyle(color: AppColors.textWhite, fontWeight: FontWeight.w800),
                ),
              ),
              FilledButton.tonal(
                onPressed: s.dailyAvailable && !_busy ? _claimDaily : null,
                style: FilledButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                child: Text(s.dailyAvailable ? 'Ambil +${st.dailyTickets} harian' : 'Harian diambil'),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            maxed
                ? 'Tiket dari nonton hari ini sudah maksimal (${st.watchTicketsPerDay}/${st.watchTicketsPerDay}).'
                : 'Nonton anime: $progress/$per menit untuk tiket berikutnya '
                    '(${s.watchTicketsToday}/${st.watchTicketsPerDay} hari ini)',
            style: const TextStyle(color: AppColors.textSecondary, fontSize: 12),
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: (progress / per).clamp(0.0, 1.0),
              minHeight: 6,
              backgroundColor: AppColors.surfaceElevated,
              valueColor: AlwaysStoppedAnimation(
                  maxed ? AppColors.successGreen : kTicketColor),
            ),
          ),
        ],
      ),
    );
  }

  Widget _rankList(ProfileEffectState s) {
    return SizedBox(
      height: 132,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: s.rankRewards.length,
        separatorBuilder: (_, __) => const SizedBox(width: 10),
        itemBuilder: (_, i) {
          final r = s.rankRewards[i];
          final c = tierColor(r.tier);
          final claimedItem = s.byId(r.claimedEffect);
          final Widget bottom;
          if (r.claimed) {
            bottom = Row(
              children: [
                const Icon(Icons.check_circle_rounded, size: 14, color: AppColors.successGreen),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    claimedItem?.name ?? 'Diambil',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: AppColors.successGreen, fontSize: 11),
                  ),
                ),
              ],
            );
          } else if (r.reached) {
            bottom = SizedBox(
              height: 30,
              width: double.infinity,
              child: FilledButton(
                onPressed: _busy ? null : () => _claimRank(r),
                style: FilledButton.styleFrom(
                  padding: EdgeInsets.zero,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
                ),
                child: const Text('Pilih efek', style: TextStyle(fontSize: 12)),
              ),
            );
          } else {
            bottom = Row(
              children: [
                const Icon(Icons.lock_rounded, size: 13, color: AppColors.textMuted),
                const SizedBox(width: 4),
                Text('Lv ${r.minLevel}',
                    style: const TextStyle(color: AppColors.textMuted, fontSize: 11.5)),
              ],
            );
          }
          return Container(
            width: 124,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppColors.surfaceDark,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: r.claimable ? c.withValues(alpha: 0.9) : AppColors.surfaceElevated,
                width: r.claimable ? 1.5 : 1,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  r.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.textWhite,
                    fontWeight: FontWeight.w800,
                    fontSize: 14,
                  ),
                ),
                Text('Lv ${r.minLevel}+',
                    style: const TextStyle(color: AppColors.textMuted, fontSize: 11)),
                const SizedBox(height: 6),
                Text('1 efek ${r.tier.label}',
                    style: TextStyle(color: c, fontSize: 11.5, fontWeight: FontWeight.w700)),
                const Spacer(),
                bottom,
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _collectionTabs(ProfileEffectState s) {
    final owned = s.effects.where((f) => f.owned).length;
    Widget tab(String label, bool mine) {
      final sel = _mine == mine;
      return Expanded(
        child: InkWell(
          onTap: () => setState(() => _mine = mine),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(
                  color: sel ? AppColors.accentViolet : AppColors.surfaceElevated,
                  width: sel ? 2.5 : 1,
                ),
              ),
            ),
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: sel ? AppColors.textWhite : AppColors.textSecondary,
                fontWeight: sel ? FontWeight.w800 : FontWeight.w600,
              ),
            ),
          ),
        ),
      );
    }

    return Row(
      children: [
        tab('Semua (${s.effects.length})', false),
        tab('Milikku ($owned)', true),
      ],
    );
  }

  Widget _filterChips() {
    const labels = {
      _Filter.all: 'Semua',
      _Filter.basic: 'Basic',
      _Filter.standard: 'Standard',
      _Filter.premium: 'Premium',
      _Filter.exclusive: 'Eksklusif',
    };
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final e in labels.entries) ...[
            ChoiceChip(
              label: Text(e.value),
              selected: _filter == e.key,
              onSelected: (_) => setState(() => _filter = e.key),
              visualDensity: VisualDensity.compact,
            ),
            const SizedBox(width: 8),
          ],
        ],
      ),
    );
  }
}
