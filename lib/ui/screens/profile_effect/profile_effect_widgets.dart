import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../../core/image_cache.dart';
import '../../../core/theme/app_colors.dart';
import '../../../data/models/account_models.dart' show formatZCoin;
import '../../../data/models/avatar_frame_models.dart' show AvatarFrameTier;
import '../../../data/models/profile_effect_models.dart';
import '../../components/game_badges.dart' show UserAvatar;
import '../../components/profile_effect.dart';

const Color kTicketColor = Color(0xFFFF9F43);
const Color kShardColor = Color(0xFF38D9F5);
const Color kTopGiverColor = Color(0xFFFFB020);

Color tierColor(AvatarFrameTier t) => switch (t) {
      AvatarFrameTier.basic => AppColors.textSecondary,
      AvatarFrameTier.standard => const Color(0xFF4FA3FF),
      AvatarFrameTier.premium => const Color(0xFFF5C451),
    };

/// Data diri untuk pratinjau efek di kartu profil mini.
class EffectMe {
  const EffectMe({required this.uid, required this.username, this.avatarUrl});

  final String uid;
  final String username;
  final String? avatarUrl;
}

/// Gambar pratinjau efek (ringan, untuk grid). Tanpa pratinjau = ikon.
class EffectThumb extends StatelessWidget {
  const EffectThumb({super.key, required this.item});

  final ProfileEffectItem? item;

  @override
  Widget build(BuildContext context) {
    final url = item?.thumbUrl;
    const fallback = DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [AppColors.surfaceVariantDark, AppColors.backgroundDarkSecondary],
        ),
      ),
      child: Center(
        child: Icon(Icons.auto_awesome_rounded, color: AppColors.textMuted, size: 26),
      ),
    );
    if (url == null) return fallback;
    return Image(
      image: CachedNetworkImageProvider(url, cacheManager: AppImageCache.images),
      fit: BoxFit.cover,
      gaplessPlayback: true,
      filterQuality: FilterQuality.medium,
      errorBuilder: (_, __, ___) => fallback,
    );
  }
}

class TierTag extends StatelessWidget {
  const TierTag({super.key, required this.item, this.small = false});

  final ProfileEffectItem item;
  final bool small;

  @override
  Widget build(BuildContext context) {
    final c = item.isTopGiver ? kTopGiverColor : tierColor(item.tier);
    final label = item.isTopGiver ? 'Top Giver' : item.tier.label;
    return Container(
      padding: EdgeInsets.symmetric(horizontal: small ? 6 : 9, vertical: small ? 2 : 3),
      decoration: BoxDecoration(
        color: AppColors.backgroundDark.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: c.withValues(alpha: 0.85)),
      ),
      child: Text(
        label,
        style: TextStyle(color: c, fontSize: small ? 9 : 11, fontWeight: FontWeight.w800),
      ),
    );
  }
}

/// Angka kecil dengan ikon (tiket / serpihan / ZCoin).
class WalletAmount extends StatelessWidget {
  const WalletAmount.ticket(this.value, {super.key, this.size = 14}) : kind = 0;
  const WalletAmount.shard(this.value, {super.key, this.size = 14}) : kind = 1;
  const WalletAmount.zcoin(this.value, {super.key, this.size = 14}) : kind = 2;

  final int value;
  final int kind;
  final double size;

  @override
  Widget build(BuildContext context) {
    final Widget icon = switch (kind) {
      0 => Icon(Icons.confirmation_number_rounded, size: size + 2, color: kTicketColor),
      1 => Icon(Icons.diamond_rounded, size: size + 1, color: kShardColor),
      _ => Image.asset('assets/images/ic_zcoin_badge.png', width: size, height: size),
    };
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        icon,
        const SizedBox(width: 4),
        Text(
          formatZCoin(value),
          style: TextStyle(
            color: AppColors.textWhite,
            fontWeight: FontWeight.w800,
            fontSize: size,
          ),
        ),
      ],
    );
  }
}

/// Kartu profil mini: efek diputar persis seperti di halaman profil.
class EffectProfilePreview extends StatelessWidget {
  const EffectProfilePreview({
    super.key,
    required this.me,
    required this.effect,
    this.height = 300,
    this.radius = 22,
  });

  final EffectMe me;
  final ProfileEffect? effect;
  final double height;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final avatar = (height * 0.28).clamp(56.0, 88.0).toDouble();
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: SizedBox(
        width: double.infinity,
        height: height,
        child: Stack(
          fit: StackFit.expand,
          children: [
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [AppColors.surfaceVariantDark, AppColors.backgroundDark],
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.only(top: height * 0.14),
              child: Column(
                children: [
                  UserAvatar(
                    username: me.username,
                    url: me.avatarUrl,
                    size: avatar,
                    frameUid: me.uid.isEmpty ? null : me.uid,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    me.username.isEmpty ? 'Kamu' : me.username,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppColors.textWhite,
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
            ProfileEffectView(effect: effect),
          ],
        ),
      ),
    );
  }
}

/// Kartu efek di grid koleksi.
class EffectGridCard extends StatelessWidget {
  const EffectGridCard({
    super.key,
    required this.item,
    required this.equipped,
    required this.exchangeCost,
    required this.onTap,
  });

  final ProfileEffectItem item;
  final bool equipped;
  final int exchangeCost;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final Widget status;
    if (equipped) {
      status = const Text('Dipakai',
          style: TextStyle(color: AppColors.successGreen, fontSize: 11, fontWeight: FontWeight.w800));
    } else if (item.owned) {
      status = const Text('Dimiliki',
          style: TextStyle(color: AppColors.textSecondary, fontSize: 11, fontWeight: FontWeight.w700));
    } else if (item.isTopGiver) {
      status = const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.workspace_premium_rounded, size: 13, color: kTopGiverColor),
          SizedBox(width: 3),
          Text('Top 10',
              style: TextStyle(color: kTopGiverColor, fontSize: 11, fontWeight: FontWeight.w800)),
        ],
      );
    } else {
      status = WalletAmount.shard(exchangeCost, size: 11);
    }

    return Material(
      color: AppColors.surfaceDark,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: equipped ? AppColors.successGreen : AppColors.surfaceElevated,
              width: equipped ? 1.6 : 1,
            ),
          ),
          padding: const EdgeInsets.all(7),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(11),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      EffectThumb(item: item),
                      if (!item.owned)
                        const ColoredBox(color: Color(0x73000000)),
                      Positioned(left: 5, top: 5, child: TierTag(item: item, small: true)),
                      if (!item.owned)
                        const Positioned(
                          right: 5,
                          top: 5,
                          child: Icon(Icons.lock_rounded, size: 14, color: Colors.white70),
                        ),
                      if (equipped)
                        const Positioned(
                          right: 5,
                          top: 5,
                          child: Icon(Icons.check_circle_rounded,
                              size: 16, color: AppColors.successGreen),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                item.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: AppColors.textWhite,
                  fontWeight: FontWeight.w700,
                  fontSize: 12,
                ),
              ),
              const SizedBox(height: 3),
              Align(alignment: Alignment.centerLeft, child: status),
            ],
          ),
        ),
      ),
    );
  }
}

/// Aksi dari sheet detail efek.
enum EffectAction { equip, unequip, exchange }

/// Sheet detail efek: pratinjau + cara mendapatkan / pasang / lepas / tukar.
class EffectDetailSheet extends StatelessWidget {
  const EffectDetailSheet({
    super.key,
    required this.item,
    required this.me,
    required this.state,
  });

  final ProfileEffectItem item;
  final EffectMe me;
  final ProfileEffectState state;

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    final equipped = item.id == state.equippedId;
    final cost = state.settings.exchangeCost(item.tier);
    final enough = state.shards >= cost;

    final ranks = [
      for (final r in state.rankRewards)
        if (r.tier == item.tier && !r.claimed) r.name,
    ];

    final List<Widget> info;
    if (item.owned) {
      info = [
        Text(
          equipped ? 'Sedang kamu pakai' : 'Sudah ada di koleksi kamu',
          style: TextStyle(
            color: equipped ? AppColors.successGreen : AppColors.textSecondary,
            fontWeight: FontWeight.w700,
          ),
        ),
        if (item.isTopGiver)
          const Padding(
            padding: EdgeInsets.only(top: 6),
            child: Text(
              'Efek Top Giver hanya bisa dipakai selama kamu masih di Top 10.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.textMuted, fontSize: 12),
            ),
          ),
      ];
    } else if (item.isTopGiver) {
      info = const [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.workspace_premium_rounded, color: kTopGiverColor, size: 18),
            SizedBox(width: 6),
            Text('Khusus Top Giver #1–#10',
                style: TextStyle(color: kTopGiverColor, fontWeight: FontWeight.w800)),
          ],
        ),
        SizedBox(height: 6),
        Text(
          'Masuk 10 besar pemberi gift untuk membuka efek ini. '
          'Bisa dipakai selama kamu masih di Top 10.',
          textAlign: TextAlign.center,
          style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5, height: 1.35),
        ),
      ];
    } else {
      info = [
        const Text('Cara mendapatkan',
            style: TextStyle(color: AppColors.textWhite, fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        _HowRow(
          icon: Icons.casino_rounded,
          color: AppColors.accentViolet,
          text: 'Spin Efek (peluang ${item.tier.label} ${state.settings.rate(item.tier)}%)',
        ),
        _HowRow(
          icon: Icons.diamond_rounded,
          color: kShardColor,
          text: 'Tukar ${formatZCoin(cost)} serpihan (punya ${formatZCoin(state.shards)})',
        ),
        if (ranks.isNotEmpty)
          _HowRow(
            icon: Icons.military_tech_rounded,
            color: tierColor(item.tier),
            text: 'Pilih sebagai hadiah rank ${ranks.join(', ')}',
          ),
      ];
    }

    Widget button;
    if (equipped) {
      button = OutlinedButton(
        onPressed: () => Navigator.pop(context, EffectAction.unequip),
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.successGreen,
          side: const BorderSide(color: AppColors.successGreen),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
        child: const Text('Lepas efek', style: TextStyle(fontWeight: FontWeight.w700)),
      );
    } else if (item.owned) {
      button = FilledButton(
        onPressed: () => Navigator.pop(context, EffectAction.equip),
        style: FilledButton.styleFrom(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
        child: const Text('Pasang efek', style: TextStyle(fontWeight: FontWeight.w700)),
      );
    } else if (item.isTopGiver) {
      button = OutlinedButton(
        onPressed: () => Navigator.pop(context),
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.textSecondary,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
        child: const Text('Tutup'),
      );
    } else {
      button = FilledButton(
        onPressed: enough ? () => Navigator.pop(context, EffectAction.exchange) : null,
        style: FilledButton.styleFrom(
          backgroundColor: kShardColor.withValues(alpha: 0.9),
          foregroundColor: AppColors.backgroundDark,
          disabledBackgroundColor: AppColors.surfaceElevated,
          disabledForegroundColor: AppColors.textMuted,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
        child: Text(
          enough
              ? 'Tukar ${formatZCoin(cost)} serpihan'
              : 'Serpihan kurang (${formatZCoin(state.shards)}/${formatZCoin(cost)})',
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
      );
    }

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 8, 20, 18 + bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  item.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.textWhite,
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              TierTag(item: item),
            ],
          ),
          const SizedBox(height: 12),
          EffectProfilePreview(me: me, effect: item.effect, height: 300),
          const SizedBox(height: 14),
          ...info,
          const SizedBox(height: 14),
          SizedBox(width: double.infinity, height: 50, child: button),
        ],
      ),
    );
  }
}

class _HowRow extends StatelessWidget {
  const _HowRow({required this.icon, required this.color, required this.text});

  final IconData icon;
  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          Icon(icon, size: 17, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(text,
                style: const TextStyle(color: AppColors.textSecondary, fontSize: 12.5)),
          ),
        ],
      ),
    );
  }
}

/// Sheet hadiah rank: pilih 1 efek dari tier rank itu (yang belum dimiliki).
/// Mengembalikan id efek yang dipilih.
class RankRewardPickerSheet extends StatefulWidget {
  const RankRewardPickerSheet({
    super.key,
    required this.reward,
    required this.options,
    required this.me,
  });

  final ProfileEffectRankReward reward;
  final List<ProfileEffectItem> options;
  final EffectMe me;

  @override
  State<RankRewardPickerSheet> createState() => _RankRewardPickerSheetState();
}

class _RankRewardPickerSheetState extends State<RankRewardPickerSheet> {
  late ProfileEffectItem? _pick = widget.options.isEmpty ? null : widget.options.first;

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final c = tierColor(widget.reward.tier);
    return SizedBox(
      height: mq.size.height * 0.86,
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, 6, 16, 14 + mq.padding.bottom),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Hadiah Rank ${widget.reward.name}',
              style: const TextStyle(
                color: AppColors.textWhite,
                fontSize: 18,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              'Pilih 1 efek ${widget.reward.tier.label}. Hadiah ini cuma bisa diambil sekali.',
              style: TextStyle(color: c, fontSize: 12.5, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 12),
            if (_pick == null)
              const Expanded(
                child: Center(
                  child: Text(
                    'Semua efek di tier ini sudah kamu miliki.',
                    style: TextStyle(color: AppColors.textSecondary),
                  ),
                ),
              )
            else ...[
              EffectProfilePreview(me: widget.me, effect: _pick!.effect, height: 210, radius: 18),
              const SizedBox(height: 6),
              Text(
                _pick!.name,
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.textWhite, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 10),
              Expanded(
                child: GridView.builder(
                  padding: EdgeInsets.zero,
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 4,
                    mainAxisSpacing: 8,
                    crossAxisSpacing: 8,
                    childAspectRatio: 0.8,
                  ),
                  itemCount: widget.options.length,
                  itemBuilder: (_, i) {
                    final f = widget.options[i];
                    final sel = f.id == _pick?.id;
                    return GestureDetector(
                      onTap: () => setState(() => _pick = f),
                      child: Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: sel ? c : AppColors.surfaceElevated,
                            width: sel ? 2 : 1,
                          ),
                        ),
                        padding: const EdgeInsets.all(3),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(9),
                          child: EffectThumb(item: f),
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                height: 50,
                child: FilledButton(
                  onPressed: () => Navigator.pop(context, _pick!.id),
                  style: FilledButton.styleFrom(
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  child: Text(
                    'Ambil ${_pick!.name}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Pilihan setelah halaman hasil spin ditutup.
enum SpinResultAction { equip, again }

/// Halaman hasil spin: hasil terbaik besar di atas, sisanya kotak kecil.
class SpinResultPage extends StatelessWidget {
  const SpinResultPage({
    super.key,
    required this.outcome,
    required this.me,
    required this.againLabel,
  });

  final ProfileEffectSpinOutcome outcome;
  final EffectMe me;
  final String againLabel;

  @override
  Widget build(BuildContext context) {
    final best = outcome.best!;
    final mq = MediaQuery.of(context);
    final still = mq.disableAnimations;
    final c = tierColor(best.item.tier);
    final many = outcome.results.length > 1;

    return Scaffold(
      backgroundColor: AppColors.backgroundDark,
      body: Stack(
        fit: StackFit.expand,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: const Alignment(0, -0.45),
                radius: 0.9,
                colors: [c.withValues(alpha: 0.28), AppColors.backgroundDark],
              ),
            ),
          ),
          SafeArea(
            child: Column(
              children: [
                Row(
                  children: [
                    IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close_rounded, color: AppColors.textWhite),
                    ),
                    const Expanded(
                      child: Text(
                        'Hasil Spin',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: AppColors.textWhite,
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const SizedBox(width: 48),
                  ],
                ),
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
                    child: Column(
                      children: [
                        _Pop(
                          still: still,
                          delay: 0,
                          child: Container(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(24),
                              border: Border.all(color: c.withValues(alpha: 0.9), width: 2),
                              boxShadow: [
                                BoxShadow(color: c.withValues(alpha: 0.35), blurRadius: 28),
                              ],
                            ),
                            child: EffectProfilePreview(
                              me: me,
                              effect: best.item.effect,
                              height: many ? 290 : 380,
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Flexible(
                              child: Text(
                                best.item.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: AppColors.textWhite,
                                  fontSize: 20,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            TierTag(item: best.item),
                          ],
                        ),
                        const SizedBox(height: 6),
                        _ResultLabel(result: best, big: true),
                        if (many) ...[
                          const SizedBox(height: 18),
                          GridView.builder(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: 5,
                              mainAxisSpacing: 8,
                              crossAxisSpacing: 8,
                              childAspectRatio: 0.62,
                            ),
                            itemCount: outcome.results.length,
                            itemBuilder: (_, i) {
                              final r = outcome.results[i];
                              final rc = tierColor(r.item.tier);
                              return _Pop(
                                still: still,
                                delay: 120 + i * 70,
                                child: Column(
                                  children: [
                                    Expanded(
                                      child: Container(
                                        decoration: BoxDecoration(
                                          borderRadius: BorderRadius.circular(10),
                                          border: Border.all(color: rc, width: 1.4),
                                        ),
                                        padding: const EdgeInsets.all(2),
                                        child: ClipRRect(
                                          borderRadius: BorderRadius.circular(8),
                                          child: EffectThumb(item: r.item),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    _ResultLabel(result: r),
                                  ],
                                ),
                              );
                            },
                          ),
                        ],
                        if (outcome.shardsGained > 0) ...[
                          const SizedBox(height: 14),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Text('Total serpihan didapat: ',
                                  style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5)),
                              WalletAmount.shard(outcome.shardsGained, size: 13),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 14),
                  child: Row(
                    children: [
                      Expanded(
                        child: SizedBox(
                          height: 50,
                          child: OutlinedButton(
                            onPressed: () => Navigator.pop(context, SpinResultAction.again),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.textWhite,
                              side: const BorderSide(color: AppColors.surfaceElevated),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                            ),
                            child: Text(againLabel,
                                style: const TextStyle(fontWeight: FontWeight.w700)),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: SizedBox(
                          height: 50,
                          child: FilledButton(
                            onPressed: () => Navigator.pop(context, SpinResultAction.equip),
                            style: FilledButton.styleFrom(
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                            ),
                            child: const Text('Pasang',
                                style: TextStyle(fontWeight: FontWeight.w800)),
                          ),
                        ),
                      ),
                    ],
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

class _ResultLabel extends StatelessWidget {
  const _ResultLabel({required this.result, this.big = false});

  final ProfileEffectSpinResult result;
  final bool big;

  @override
  Widget build(BuildContext context) {
    if (!result.duplicate) {
      return Container(
        padding: EdgeInsets.symmetric(horizontal: big ? 10 : 5, vertical: big ? 3 : 1),
        decoration: BoxDecoration(
          color: AppColors.accentViolet,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          'BARU',
          style: TextStyle(
            color: Colors.white,
            fontSize: big ? 12 : 9,
            fontWeight: FontWeight.w900,
          ),
        ),
      );
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('+', style: TextStyle(color: kShardColor, fontSize: big ? 13 : 10, fontWeight: FontWeight.w800)),
        WalletAmount.shard(result.shards, size: big ? 13 : 9),
      ],
    );
  }
}

/// Muncul dengan skala + fade. Mode Ringan / animasi mati: langsung tampil.
class _Pop extends StatelessWidget {
  const _Pop({required this.still, required this.delay, required this.child});

  final bool still;
  final int delay;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (still) return child;
    final total = 420 + delay;
    final start = delay / total;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: total),
      builder: (_, t, c) {
        final v = Curves.easeOutBack.transform(((t - start) / (1 - start)).clamp(0.0, 1.0));
        return Opacity(
          opacity: v.clamp(0.0, 1.0),
          child: Transform.scale(scale: 0.6 + 0.4 * v, child: c),
        );
      },
      child: child,
    );
  }
}
