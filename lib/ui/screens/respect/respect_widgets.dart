import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../data/repository/respect_repository.dart';
import '../../../providers.dart';
import '../../components/app_toast.dart';
import '../../components/friend_avatar.dart';
import '../../glass/glass.dart';
import '../profile/profile_hud.dart';
import '../profile/public_profile_screen.dart';

final respectRepositoryProvider = Provider<RespectRepository>(
  (ref) => RespectRepository(ref.watch(supabaseDioProvider)),
);

final respectSummaryProvider = FutureProvider.autoDispose.family<RespectSummary, String>(
  (ref, uid) => ref.watch(respectRepositoryProvider).summary(uid),
);

const Color _gold = Color(0xFFFFC53D);
const Color _ink = Color(0xFF3D2B3F);

String _ago(DateTime t) {
  final d = DateTime.now().difference(t);
  if (d.inMinutes < 1) return 'baru saja';
  if (d.inMinutes < 60) return '${d.inMinutes} mnt';
  if (d.inHours < 24) return '${d.inHours} jam';
  return '${d.inDays} hari';
}

// ================================================================== ikon

/// Stiker respek imut + kilau tier (Perunggu 1, Perak 2, Emas 3, Berlian 4 pelangi).
class RespectIcon extends StatelessWidget {
  const RespectIcon({super.key, required this.category, this.size = 48, this.tier = -1});

  final int category;
  final double size;
  final int tier;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: Image.asset(
              RespectCategory.of(category).asset,
              filterQuality: FilterQuality.medium,
              cacheWidth: (size * MediaQuery.devicePixelRatioOf(context)).round().clamp(24, 192),
            ),
          ),
          if (tier >= 0) Positioned.fill(child: IgnorePointer(child: CustomPaint(painter: _SparkPainter(tier)))),
        ],
      ),
    );
  }
}

class _SparkPainter extends CustomPainter {
  const _SparkPainter(this.tier);

  final int tier;

  static const _spots = [
    (0.88, 0.10, 1.5),
    (0.10, 0.16, 1.15),
    (0.92, 0.78, 1.05),
    (0.06, 0.84, 0.95),
  ];
  static const _cols = [Color(0xFFE0A070), Color(0xFFDFE6F0), Color(0xFFFFD34D)];

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 112 * 7; // jari-jari kilau dasar (sama dengan desain)
    for (var i = 0; i <= tier && i < _spots.length; i++) {
      final (fx, fy, k) = _spots[i];
      final c = Offset(fx * size.width, fy * size.height);
      final r = s * k;
      final p = Path()
        ..moveTo(c.dx, c.dy - r)
        ..cubicTo(c.dx + r * .14, c.dy - r * .28, c.dx + r * .28, c.dy - r * .14, c.dx + r, c.dy)
        ..cubicTo(c.dx + r * .28, c.dy + r * .14, c.dx + r * .14, c.dy + r * .28, c.dx, c.dy + r)
        ..cubicTo(c.dx - r * .14, c.dy + r * .28, c.dx - r * .28, c.dy + r * .14, c.dx - r, c.dy)
        ..cubicTo(c.dx - r * .28, c.dy - r * .14, c.dx - r * .14, c.dy - r * .28, c.dx, c.dy - r)
        ..close();
      final fill = Paint();
      if (tier >= 3) {
        fill.shader = const LinearGradient(colors: [Color(0xFFFF9EBD), Color(0xFF8CF0FF), Color(0xFFC8ADFF)])
            .createShader(Rect.fromCircle(center: c, radius: r));
      } else {
        fill.color = _cols[tier];
      }
      canvas.drawPath(p, fill);
      canvas.drawPath(
        p,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(0.8, size.width / 112 * 1.2)
          ..color = _ink,
      );
    }
  }

  @override
  bool shouldRepaint(_SparkPainter old) => old.tier != tier;
}

// ================================================================== kartu profil

/// Kartu "Respek" di profil (publik & sendiri).
class RespectCard extends ConsumerWidget {
  const RespectCard({super.key, required this.uid, required this.name, required this.isMe});

  final String uid;
  final String name;
  final bool isMe;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (uid.isEmpty) return const SizedBox.shrink();
    final myUid = ref.watch(authRepositoryProvider).currentUser?.uid ?? '';
    final async = ref.watch(respectSummaryProvider(uid));
    final s = async.valueOrNull;

    final counts = s?.counts ?? List<int>.filled(6, 0);
    var top = -1;
    for (var i = 0; i < 6; i++) {
      if (counts[i] > 0 && (top < 0 || counts[i] > counts[top])) top = i;
    }

    final canGive = !isMe && myUid.isNotEmpty;
    final given = s?.givenToday;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: HudCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Respek', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w800)),
                      Text(
                        s == null
                            ? (async.hasError ? 'Gagal memuat' : 'Memuat...')
                            : '${s.total} respek dari ${s.givers} orang',
                        style: const TextStyle(color: AppColors.textSecondary, fontSize: 11.5),
                      ),
                    ],
                  ),
                ),
                if (canGive)
                  _GiveButton(
                    given: given,
                    onTap: s == null
                        ? null
                        : () => showGiveRespectSheet(context, ref, uid: uid, name: name, summary: s),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            GridView.count(
              crossAxisCount: 3,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              childAspectRatio: 0.92,
              children: [
                for (final c in RespectCategory.all)
                  _CatTile(
                    cat: c,
                    count: counts[c.id],
                    top: c.id == top,
                    onTap: () => _showCatInfo(context, c, counts[c.id], isMe ? 'Kamu' : name),
                  ),
              ],
            ),
            if (s != null && s.total == 0)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(
                  isMe
                      ? 'Belum ada respek. Bersikap baik di chat biar teman-teman kasih respek!'
                      : 'Belum ada yang kasih respek. Jadilah yang pertama!',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AppColors.textMuted, fontSize: 12),
                ),
              ),
            if (s != null && s.recent.isNotEmpty) ...[
              const SizedBox(height: 12),
              const Text(
                'TERBARU',
                style: TextStyle(color: AppColors.textMuted, fontSize: 10.5, fontWeight: FontWeight.w800, letterSpacing: 1.4),
              ),
              const SizedBox(height: 6),
              for (final r in s.recent.take(3))
                InkWell(
                  onTap: () => openPublicProfile(context, r.uid),
                  borderRadius: BorderRadius.circular(10),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      children: [
                        FriendAvatar(url: r.avatarUrl, seed: r.uid, label: r.username, size: 26, framed: false),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text.rich(
                            TextSpan(children: [
                              TextSpan(text: r.username, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                              const TextSpan(text: ' memberi '),
                              TextSpan(
                                text: RespectCategory.of(r.category).name,
                                style: TextStyle(color: Color(RespectCategory.of(r.category).color), fontWeight: FontWeight.w700),
                              ),
                            ]),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: AppColors.textSecondary, fontSize: 12.5),
                          ),
                        ),
                        const SizedBox(width: 6),
                        RespectIcon(category: r.category, size: 20),
                        const SizedBox(width: 6),
                        Text(_ago(r.at), style: const TextStyle(color: AppColors.textMuted, fontSize: 11)),
                      ],
                    ),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }

  void _showCatInfo(BuildContext context, RespectCategory c, int n, String who) {
    final tier = respectTier(n);
    final next = tier + 1 < kRespectTierAt.length ? kRespectTierAt[tier + 1] : null;
    showGlassSheet<void>(
      context: context,
      backgroundColor: AppColors.surfaceDark,
      builder: (_) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 22, 24, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              RespectIcon(category: c.id, size: 96, tier: tier),
              const SizedBox(height: 10),
              Text(c.name, style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800)),
              Text(c.desc, style: const TextStyle(color: AppColors.textSecondary, fontSize: 12.5)),
              const SizedBox(height: 14),
              Text(
                '$who punya $n respek ${c.name}'
                '${tier >= 0 ? ' · Lencana ${kRespectTierNames[tier]}' : ''}',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.w600),
              ),
              if (next != null) ...[
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: (n / next).clamp(0, 1).toDouble(),
                    minHeight: 8,
                    backgroundColor: const Color(0x1FFFFFFF),
                    valueColor: AlwaysStoppedAnimation(Color(c.color)),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '${next - n} lagi ke lencana ${kRespectTierNames[tier + 1]}',
                  style: const TextStyle(color: AppColors.textMuted, fontSize: 11.5),
                ),
              ],
              const SizedBox(height: 14),
              const Text(
                'Lencana: Perunggu 10 · Perak 50 · Emas 200 · Berlian 1.000',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.textMuted, fontSize: 11),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GiveButton extends StatelessWidget {
  const _GiveButton({required this.given, required this.onTap});

  final int? given;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    if (given != null) {
      return Container(
        padding: const EdgeInsets.fromLTRB(6, 4, 10, 4),
        decoration: BoxDecoration(color: const Color(0x14FFFFFF), borderRadius: BorderRadius.circular(999)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            RespectIcon(category: given!, size: 22),
            const SizedBox(width: 4),
            const Text('Sudah kamu beri', style: TextStyle(color: AppColors.textSecondary, fontSize: 11.5, fontWeight: FontWeight.w600)),
          ],
        ),
      );
    }
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          gradient: const LinearGradient(colors: [_gold, Color(0xFFFF9A3C)]),
          borderRadius: BorderRadius.circular(999),
          boxShadow: const [BoxShadow(color: Color(0x40FFB020), blurRadius: 10, offset: Offset(0, 3))],
        ),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.auto_awesome_rounded, size: 15, color: Color(0xFF2A1500)),
            SizedBox(width: 5),
            Text('Beri Respek', style: TextStyle(color: Color(0xFF2A1500), fontSize: 12.5, fontWeight: FontWeight.w800)),
          ],
        ),
      ),
    );
  }
}

class _CatTile extends StatelessWidget {
  const _CatTile({required this.cat, required this.count, required this.top, required this.onTap});

  final RespectCategory cat;
  final int count;
  final bool top;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: top ? const Color(0x1AFFC53D) : const Color(0x0DFFFFFF),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: top ? _gold : Colors.transparent, width: 1.5),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Opacity(
              opacity: count > 0 ? 1 : 0.35,
              child: RespectIcon(category: cat.id, size: 46, tier: respectTier(count)),
            ),
            const SizedBox(height: 3),
            Text('$count', style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w800, height: 1.1)),
            Text(
              cat.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: AppColors.textSecondary, fontSize: 10.5),
            ),
            if (top)
              Container(
                margin: const EdgeInsets.only(top: 2),
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                decoration: BoxDecoration(color: _gold, borderRadius: BorderRadius.circular(5)),
                child: const Text(
                  'PALING DIKENAL',
                  style: TextStyle(color: Color(0xFF2A1500), fontSize: 7.5, fontWeight: FontWeight.w900),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// ================================================================== beri respek

Future<void> showGiveRespectSheet(
  BuildContext context,
  WidgetRef ref, {
  required String uid,
  required String name,
  required RespectSummary summary,
}) async {
  if (summary.leftToday <= 0) {
    showAppToast(context, 'Jatah respek hari ini sudah habis. Besok bisa lagi', kind: ToastKind.warning);
    return;
  }
  final res = await showGlassSheet<RespectResult>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.surfaceDark,
    builder: (_) => _GiveSheet(uid: uid, name: name, left: summary.leftToday),
  );
  ref.invalidate(respectSummaryProvider(uid));
  if (res == null || !context.mounted) return;
  HapticFeedback.mediumImpact();
  await showDialog<void>(
    context: context,
    barrierColor: const Color(0xB3000000),
    builder: (_) => _SentDialog(result: res, name: name),
  );
}

class _GiveSheet extends ConsumerStatefulWidget {
  const _GiveSheet({required this.uid, required this.name, required this.left});

  final String uid;
  final String name;
  final int left;

  @override
  ConsumerState<_GiveSheet> createState() => _GiveSheetState();
}

class _GiveSheetState extends ConsumerState<_GiveSheet> {
  int _pick = 0;
  bool _busy = false;

  Future<void> _send() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final r = await ref.read(respectRepositoryProvider).give(widget.uid, _pick);
      if (mounted) Navigator.of(context).pop(r);
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      showAppToast(context, e.toString(), kind: ToastKind.error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cat = RespectCategory.of(_pick);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Beri respek ke ${widget.name}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w800),
            ),
            const Text('Pilih satu yang paling cocok', style: TextStyle(color: AppColors.textSecondary, fontSize: 12)),
            const SizedBox(height: 12),
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              childAspectRatio: 2.55,
              children: [
                for (final c in RespectCategory.all)
                  GestureDetector(
                    onTap: _busy
                        ? null
                        : () {
                            HapticFeedback.selectionClick();
                            setState(() => _pick = c.id);
                          },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      decoration: BoxDecoration(
                        color: _pick == c.id ? const Color(0x1FFFC53D) : const Color(0x0DFFFFFF),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: _pick == c.id ? _gold : const Color(0x1AFFFFFF), width: 1.5),
                      ),
                      child: Row(
                        children: [
                          AnimatedScale(
                            scale: _pick == c.id ? 1.12 : 1,
                            duration: const Duration(milliseconds: 160),
                            child: RespectIcon(category: c.id, size: 40),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(c.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w800)),
                                Text(c.desc,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(color: AppColors.textMuted, fontSize: 10, height: 1.2)),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(color: const Color(0x0DFFFFFF), borderRadius: BorderRadius.circular(12)),
              child: Row(
                children: [
                  const Text('Sisa respek hari ini', style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5)),
                  const Spacer(),
                  for (var i = 0; i < 3; i++)
                    Container(
                      width: 20,
                      height: 7,
                      margin: const EdgeInsets.only(left: 4),
                      decoration: BoxDecoration(
                        color: i < widget.left ? _gold : const Color(0x24FFFFFF),
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  const SizedBox(width: 8),
                  Text('${widget.left}/3', style: const TextStyle(color: _gold, fontWeight: FontWeight.w800)),
                ],
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 48,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: const LinearGradient(colors: [_gold, Color(0xFFFF9A3C)]),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: TextButton(
                  onPressed: _busy ? null : _send,
                  child: _busy
                      ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.4, color: Color(0xFF2A1500)))
                      : Text('Kirim respek ${cat.name}',
                          style: const TextStyle(color: Color(0xFF2A1500), fontSize: 14.5, fontWeight: FontWeight.w800)),
                ),
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Ke orang yang sama maks 1 respek per hari. Respek tidak bisa ditarik.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.textMuted, fontSize: 11),
            ),
          ],
        ),
      ),
    );
  }
}

class _SentDialog extends StatefulWidget {
  const _SentDialog({required this.result, required this.name});

  final RespectResult result;
  final String name;

  @override
  State<_SentDialog> createState() => _SentDialogState();
}

class _SentDialogState extends State<_SentDialog> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..forward();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cat = RespectCategory.of(widget.result.category);
    final pop = CurvedAnimation(parent: _c, curve: Curves.elasticOut);
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 36),
      child: Container(
        padding: const EdgeInsets.fromLTRB(20, 22, 20, 18),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF261A2E), Color(0xFF17181F)]),
          border: Border.all(color: const Color(0x66FFC53D)),
          boxShadow: [BoxShadow(color: Color(cat.color).withValues(alpha: 0.25), blurRadius: 40)],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              height: 130,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  AnimatedBuilder(
                    animation: _c,
                    builder: (_, __) => Transform.rotate(
                      angle: _c.value * 0.6,
                      child: CustomPaint(size: const Size(200, 200), painter: _RaysPainter(Color(cat.color), _c.value)),
                    ),
                  ),
                  ScaleTransition(scale: pop, child: RespectIcon(category: cat.id, size: 108)),
                ],
              ),
            ),
            const SizedBox(height: 6),
            const Text('Respek terkirim!', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text.rich(
              TextSpan(children: [
                const TextSpan(text: 'Kamu memberi '),
                TextSpan(text: cat.name, style: TextStyle(color: Color(cat.color), fontWeight: FontWeight.w800)),
                TextSpan(text: ' ke ${widget.name}.\nSisa respek hari ini: ${widget.result.leftToday}'),
              ]),
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.textSecondary, fontSize: 12.5, height: 1.4),
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              height: 44,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: const LinearGradient(colors: [_gold, Color(0xFFFF9A3C)]),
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

class _RaysPainter extends CustomPainter {
  const _RaysPainter(this.color, this.t);

  final Color color;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2;
    final p = Paint()
      ..shader = RadialGradient(colors: [color.withValues(alpha: 0.45 * t.clamp(0, 1)), color.withValues(alpha: 0)])
          .createShader(Rect.fromCircle(center: c, radius: r));
    for (var i = 0; i < 12; i++) {
      final a = i * math.pi / 6;
      final path = Path()
        ..moveTo(c.dx, c.dy)
        ..lineTo(c.dx + math.cos(a - 0.12) * r, c.dy + math.sin(a - 0.12) * r)
        ..lineTo(c.dx + math.cos(a + 0.12) * r, c.dy + math.sin(a + 0.12) * r)
        ..close();
      canvas.drawPath(path, p);
    }
  }

  @override
  bool shouldRepaint(_RaysPainter old) => old.t != t;
}
