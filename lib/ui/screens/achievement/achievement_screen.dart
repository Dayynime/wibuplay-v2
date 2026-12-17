import 'dart:async';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../core/achievements.dart';
import '../../../data/repository/achievement_repository.dart' show AchievementSync;
import '../../../core/theme/app_colors.dart';
import '../../app_routes.dart' show appNavigatorKey, fadeRoute;
import '../../components/achievement_emblem.dart';
import '../../glass/glass.dart';

const Color _cyan = Color(0xFF67E8F9);
const Color _panel = Color(0xEB0C1120);
const Color _muted = Color(0xFF94A3B8);

TextStyle _orb(double size, {FontWeight w = FontWeight.w600, Color color = Colors.white, double ls = 1.2}) =>
    GoogleFonts.orbitron(fontSize: size, fontWeight: w, color: color, letterSpacing: ls);

/// Halaman Achievement: ringkasan, lalu kategori Menonton / Kebiasaan / Sosial.
class AchievementScreen extends StatelessWidget {
  const AchievementScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final tracker = AchievementTracker.instance;
    AchievementSync.schedule();
    return GlassScaffold(
      backgroundColor: const Color(0xFF060912),
      body: SafeArea(
        bottom: false,
        child: tracker == null
            ? const Center(child: Text('Achievement belum siap', style: TextStyle(color: _muted)))
            : AnimatedBuilder(
                animation: tracker,
                builder: (context, _) => _body(context, tracker),
              ),
      ),
    );
  }

  Widget _body(BuildContext context, AchievementTracker tr) {
    final bottom = MediaQuery.viewPaddingOf(context).bottom;
    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(4, 4, 16, 0),
            child: Row(
              children: [
                IconButton(
                  tooltip: 'Kembali',
                  onPressed: () => Navigator.of(context).maybePop(),
                  icon: const Icon(Icons.arrow_back, color: Colors.white),
                ),
                Text('ACHIEVEMENT', style: _orb(18, w: FontWeight.w800, ls: 2)),
              ],
            ),
          ),
        ),
        SliverToBoxAdapter(child: _summary(tr)),
        for (final cat in AchCategory.values) ...[
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 26, 16, 14),
              child: Row(
                children: [
                  Text(cat.label.toUpperCase(), style: _orb(14, ls: 2)),
                  const SizedBox(width: 12),
                  Expanded(child: Container(height: 1, color: _cyan.withValues(alpha: 0.25))),
                ],
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            sliver: SliverGrid(
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 220,
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
                mainAxisExtent: 250,
              ),
              delegate: SliverChildListDelegate([
                for (final d in kAchievements.where((d) => d.category == cat))
                  _AchCard(def: d, tracker: tr, onTap: () => showAchievementDetail(context, d)),
              ]),
            ),
          ),
        ],
        SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.fromLTRB(16, 24, 16, 28 + bottom),
            child: const Text(
              'Progres achievement disimpan di HP ini.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.textMuted, fontSize: 12),
            ),
          ),
        ),
      ],
    );
  }

  Widget _summary(AchievementTracker tr) {
    final done = tr.unlockedTiers;
    final total = tr.totalTiers;
    final maxed = kAchievements.where((d) => tr.tierOf(d) == kAchMaxTier).length;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: _panel,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _cyan.withValues(alpha: 0.22)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('WIBUPLAY // PROGRES', style: _orb(11, color: _cyan, ls: 3)),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text('$done', style: _orb(34, w: FontWeight.w800, ls: 1)),
              Padding(
                padding: const EdgeInsets.only(bottom: 6, left: 6),
                child: Text('/ $total tier terbuka', style: const TextStyle(color: _muted, fontSize: 13)),
              ),
              const Spacer(),
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text('$maxed Legenda', style: _orb(12, color: achievementTierColor(4))),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _Bar(value: total == 0 ? 0 : done / total, color: _cyan),
        ],
      ),
    );
  }
}

class _Bar extends StatelessWidget {
  const _Bar({required this.value, required this.color});

  final double value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(3),
      child: SizedBox(
        height: 6,
        child: Stack(
          children: [
            const Positioned.fill(child: ColoredBox(color: Color(0xFF1E2433))),
            FractionallySizedBox(
              widthFactor: value.clamp(0.0, 1.0),
              child: ColoredBox(color: color, child: const SizedBox.expand()),
            ),
          ],
        ),
      ),
    );
  }
}

class _AchCard extends StatelessWidget {
  const _AchCard({required this.def, required this.tracker, required this.onTap});

  final AchievementDef def;
  final AchievementTracker tracker;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tier = tracker.tierOf(def);
    final value = tracker.valueOf(def);
    final maxed = tier >= kAchMaxTier;
    final next = maxed ? def.tiers.last : def.tiers[tier];
    final accent = achievementTierColor(tier);
    return Material(
      color: _panel,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: const Color(0x2994A3B8)),
          ),
          padding: const EdgeInsets.fromLTRB(12, 14, 12, 14),
          child: Column(
            children: [
              AchievementEmblem(shape: def.shape, icon: def.icon, tier: tier, size: 112),
              const SizedBox(height: 8),
              Text(
                def.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: _orb(12.5, ls: 0.8),
              ),
              const SizedBox(height: 4),
              Text(
                maxed ? 'Tier maksimal' : def.describe(next),
                maxLines: 2,
                textAlign: TextAlign.center,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: _muted, fontSize: 11.5, height: 1.3),
              ),
              const Spacer(),
              _Bar(value: maxed ? 1 : value / next, color: tier == 0 ? _cyan : accent),
              const SizedBox(height: 6),
              Row(
                children: [
                  Text(
                    kAchTierNames[tier].toUpperCase(),
                    style: _orb(9.5, color: tier == 0 ? _muted : accent, ls: 1.4),
                  ),
                  const Spacer(),
                  Text(
                    maxed ? '$value' : '${value.clamp(0, next)} / $next',
                    style: const TextStyle(color: _muted, fontSize: 11),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Sheet detail: emblem besar + keempat tier dan syaratnya.
Future<void> showAchievementDetail(BuildContext context, AchievementDef def) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: const Color(0xFF0A0F1C),
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (ctx) {
      final tr = AchievementTracker.instance;
      if (tr == null) return const SizedBox(height: 120);
      final tier = tr.tierOf(def);
      final value = tr.valueOf(def);
      return SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 36,
                height: 4,
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(2)),
              ),
              AchievementEmblem(shape: def.shape, icon: def.icon, tier: tier, size: 170),
              const SizedBox(height: 10),
              Text(def.title.toUpperCase(), style: _orb(18, w: FontWeight.w800, ls: 1.6)),
              const SizedBox(height: 4),
              Text(
                tier == 0 ? 'Belum terbuka' : 'Tier ${kAchTierNames[tier]}',
                style: TextStyle(color: tier == 0 ? _muted : achievementTierColor(tier), fontSize: 13),
              ),
              const SizedBox(height: 18),
              for (var i = 1; i <= kAchMaxTier; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Row(
                    children: [
                      AchievementEmblem(
                        shape: def.shape,
                        icon: def.icon,
                        tier: tier >= i ? i : 0,
                        size: 52,
                        animate: false,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              kAchTierNames[i].toUpperCase(),
                              style: _orb(11, color: tier >= i ? achievementTierColor(i) : _muted, ls: 1.4),
                            ),
                            const SizedBox(height: 3),
                            Text(def.describe(def.tiers[i - 1]), style: const TextStyle(color: Colors.white, fontSize: 13)),
                          ],
                        ),
                      ),
                      if (tier >= i)
                        Icon(Icons.check_circle_rounded, color: achievementTierColor(i), size: 22)
                      else
                        Text(
                          '${value.clamp(0, def.tiers[i - 1])}/${def.tiers[i - 1]}',
                          style: const TextStyle(color: _muted, fontSize: 12),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      );
    },
  );
}

// ------------------------------------------------------------------ toast

final List<(AchievementDef, int)> _toastQueue = [];
OverlayEntry? _toastEntry;

/// Dipasang di main(): tampilkan banner "Achievement terbuka!" di atas layar.
/// Beberapa sekaligus diantre satu per satu.
void showAchievementToast(AchievementDef def, int tier) {
  _toastQueue.add((def, tier));
  if (_toastEntry == null) _nextToast();
}

void _nextToast() {
  if (_toastQueue.isEmpty) return;
  final overlay = appNavigatorKey.currentState?.overlay;
  if (overlay == null) {
    _toastQueue.clear();
    return;
  }
  final (def, tier) = _toastQueue.removeAt(0);
  late final OverlayEntry entry;
  void close() {
    if (_toastEntry != entry) return;
    entry.remove();
    _toastEntry = null;
    _nextToast();
  }

  entry = OverlayEntry(
    builder: (_) => _AchToast(
      def: def,
      tier: tier,
      onDone: close,
      onTap: () {
        close();
        appNavigatorKey.currentState?.push(fadeRoute(const AchievementScreen()));
      },
    ),
  );
  _toastEntry = entry;
  overlay.insert(entry);
}

class _AchToast extends StatefulWidget {
  const _AchToast({required this.def, required this.tier, required this.onDone, required this.onTap});

  final AchievementDef def;
  final int tier;
  final VoidCallback onDone;
  final VoidCallback onTap;

  @override
  State<_AchToast> createState() => _AchToastState();
}

class _AchToastState extends State<_AchToast> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 320))
    ..forward();
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer(const Duration(milliseconds: 3800), _hide);
  }

  Future<void> _hide() async {
    _timer?.cancel();
    if (!mounted) return;
    await _c.reverse();
    if (mounted) widget.onDone();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final accent = achievementTierColor(widget.tier);
    final top = MediaQuery.viewPaddingOf(context).top + 8;
    final anim = CurvedAnimation(parent: _c, curve: Curves.easeOutBack, reverseCurve: Curves.easeIn);
    return Positioned(
      top: top,
      left: 12,
      right: 12,
      child: FadeTransition(
        opacity: _c,
        child: SlideTransition(
          position: Tween(begin: const Offset(0, -0.6), end: Offset.zero).animate(anim),
          child: Material(
            color: Colors.transparent,
            child: GestureDetector(
              onTap: widget.onTap,
              onVerticalDragEnd: (_) => _hide(),
              child: Container(
                padding: const EdgeInsets.fromLTRB(10, 10, 16, 10),
                decoration: BoxDecoration(
                  color: const Color(0xF20A0F1C),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: accent.withValues(alpha: 0.6)),
                  boxShadow: [BoxShadow(color: accent.withValues(alpha: 0.25), blurRadius: 24)],
                ),
                child: Row(
                  children: [
                    AchievementEmblem(shape: widget.def.shape, icon: widget.def.icon, tier: widget.tier, size: 58),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('ACHIEVEMENT TERBUKA', style: _orb(10, color: accent, ls: 2)),
                          const SizedBox(height: 4),
                          Text(
                            '${widget.def.title} • ${kAchTierNames[widget.tier]}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Colors.white, fontSize: 14.5, fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            widget.def.describe(widget.def.tiers[widget.tier - 1]),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: _muted, fontSize: 12),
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
      ),
    );
  }
}
