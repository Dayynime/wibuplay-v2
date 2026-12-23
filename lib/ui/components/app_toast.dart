import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';

/// Jenis toast: menentukan warna aksen & ikon bawaan.
enum ToastKind { success, info, warning, error }

extension on ToastKind {
  Color get color => switch (this) {
        ToastKind.success => AppColors.successGreen,
        ToastKind.info => const Color(0xFF60A5FA),
        ToastKind.warning => AppColors.warningAmber,
        ToastKind.error => AppColors.errorRed,
      };

  IconData get icon => switch (this) {
        ToastKind.success => Icons.check_circle_rounded,
        ToastKind.info => Icons.info_rounded,
        ToastKind.warning => Icons.error_rounded,
        ToastKind.error => Icons.error_rounded,
      };
}

/// Toast mengambang modern: kartu gelap kaca, ikon berwarna dalam lingkaran,
/// garis aksen tipis, teks putih jelas. Pengganti SnackBar polos.
void showAppToast(
  BuildContext context,
  String message, {
  ToastKind kind = ToastKind.info,
  IconData? icon,
  Duration duration = const Duration(milliseconds: 2600),
}) {
  final accent = kind.color;
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: Colors.transparent,
        elevation: 0,
        padding: EdgeInsets.zero,
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 18),
        duration: duration,
        dismissDirection: DismissDirection.horizontal,
        content: _ToastCard(message: message, accent: accent, icon: icon ?? kind.icon),
      ),
    );
}

class _ToastCard extends StatelessWidget {
  const _ToastCard({required this.message, required this.accent, required this.icon});

  final String message;
  final Color accent;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 11, 16, 11),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color.alphaBlend(accent.withValues(alpha: 0.14), const Color(0xF2202634)),
              const Color(0xF2171C27),
            ],
          ),
          border: Border.all(color: accent.withValues(alpha: 0.35)),
          boxShadow: [
            BoxShadow(color: Colors.black.withValues(alpha: 0.45), blurRadius: 24, offset: const Offset(0, 8)),
            BoxShadow(color: accent.withValues(alpha: 0.18), blurRadius: 18, spreadRadius: -6),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: accent.withValues(alpha: 0.18),
              ),
              alignment: Alignment.center,
              child: Icon(icon, color: accent, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                message,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: AppColors.textWhite,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  height: 1.3,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Toast ATAS: muncul dari atas layar (di bawah status bar), jadi tidak
// menutupi kolom ketik chat seperti SnackBar di bawah. Dipakai untuk notif
// klaim / kirim Premium dan sejenisnya. Tap atau geser ke atas = tutup.
// ---------------------------------------------------------------------------

OverlayEntry? _topToastEntry;

void showTopToast(
  BuildContext context,
  String message, {
  ToastKind kind = ToastKind.success,
  IconData? icon,
  Duration duration = const Duration(milliseconds: 2600),
}) {
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return;
  showTopToastOn(overlay, message, kind: kind, icon: icon, duration: duration);
}

/// Sama dengan [showTopToast], tapi dengan [OverlayState] yang sudah diambil
/// SEBELUM `await` -- aman dipakai walau widget pemanggil sudah hilang dari
/// layar (mis. kartu giveaway di daftar chat yang ikut di-rebuild).
void showTopToastOn(
  OverlayState overlay,
  String message, {
  ToastKind kind = ToastKind.success,
  IconData? icon,
  Duration duration = const Duration(milliseconds: 2600),
}) {
  if (!overlay.mounted) return;
  final old = _topToastEntry;
  _topToastEntry = null;
  if (old != null && old.mounted) old.remove();

  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => _TopToast(
      message: message,
      accent: kind.color,
      icon: icon ?? kind.icon,
      duration: duration,
      onDone: () {
        if (entry.mounted) entry.remove();
        if (identical(_topToastEntry, entry)) _topToastEntry = null;
      },
    ),
  );
  _topToastEntry = entry;
  overlay.insert(entry);
}

class _TopToast extends StatefulWidget {
  const _TopToast({
    required this.message,
    required this.accent,
    required this.icon,
    required this.duration,
    required this.onDone,
  });

  final String message;
  final Color accent;
  final IconData icon;
  final Duration duration;
  final VoidCallback onDone;

  @override
  State<_TopToast> createState() => _TopToastState();
}

class _TopToastState extends State<_TopToast> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 280),
    reverseDuration: const Duration(milliseconds: 200),
  );
  bool _closing = false;

  @override
  void initState() {
    super.initState();
    _c.forward();
    Future<void>.delayed(widget.duration, _close);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Reduce Motion: langsung tampil tanpa geser.
    if (MediaQuery.of(context).disableAnimations && !_closing) _c.value = 1;
  }

  Future<void> _close() async {
    if (_closing || !mounted) return;
    _closing = true;
    await _c.reverse();
    widget.onDone();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final curved = CurvedAnimation(parent: _c, curve: Curves.easeOutCubic, reverseCurve: Curves.easeIn);
    return Positioned(
      top: mq.padding.top + 8,
      left: 16,
      right: 16,
      child: SlideTransition(
        position: Tween(begin: const Offset(0, -1.4), end: Offset.zero).animate(curved),
        child: FadeTransition(
          opacity: curved,
          child: Material(
            type: MaterialType.transparency,
            child: GestureDetector(
              onTap: _close,
              onVerticalDragEnd: (d) {
                if ((d.primaryVelocity ?? 0) < 0) _close();
              },
              child: _ToastCard(message: widget.message, accent: widget.accent, icon: widget.icon),
            ),
          ),
        ),
      ),
    );
  }
}
