import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/app_colors.dart';

/// Satu baris di menu tekan-tahan pesan.
class ChatMenuAction {
  const ChatMenuAction({required this.icon, required this.label, required this.onTap, this.danger = false});

  final IconData icon;
  final String label;

  /// Dipanggil SETELAH menu ditutup.
  final VoidCallback onTap;

  /// Warna merah (Laporkan, Blokir, dll).
  final bool danger;
}

/// Menu tekan-tahan pesan gaya "fokus": layar di belakang digelapkan & diburamkan,
/// gelembung pesan yang ditekan tetap di posisinya (menonjol), baris reaksi di
/// atasnya dan menu kecil mengambang di bawahnya. [more] tampil lewat "More ›".
///
/// [anchor] = context gelembung yang ditekan (untuk posisi), [preview] = salinan
/// gelembungnya (tanpa aksi tekan). [reactionsBuilder] menerima fungsi `close`
/// untuk menutup menu sebelum mengirim reaksi.
Future<void> showChatMessageMenu(
  BuildContext context, {
  required BuildContext anchor,
  required Widget preview,
  required List<ChatMenuAction> actions,
  List<ChatMenuAction> more = const [],
  Widget Function(VoidCallback close)? reactionsBuilder,
}) {
  final box = anchor.findRenderObject() as RenderBox?;
  if (box == null || !box.hasSize) return Future.value();
  final rect = box.localToGlobal(Offset.zero) & box.size;
  HapticFeedback.selectionClick();
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Tutup',
    barrierColor: Colors.transparent,
    transitionDuration: const Duration(milliseconds: 180),
    pageBuilder: (ctx, _, __) => _ChatMessageMenu(
      rect: rect,
      preview: preview,
      actions: actions,
      more: more,
      reactionsBuilder: reactionsBuilder,
    ),
    transitionBuilder: (ctx, anim, _, child) => FadeTransition(
      opacity: CurvedAnimation(parent: anim, curve: Curves.easeOut),
      child: child,
    ),
  );
}

class _ChatMessageMenu extends StatefulWidget {
  const _ChatMessageMenu({
    required this.rect,
    required this.preview,
    required this.actions,
    required this.more,
    required this.reactionsBuilder,
  });

  final Rect rect;
  final Widget preview;
  final List<ChatMenuAction> actions;
  final List<ChatMenuAction> more;
  final Widget Function(VoidCallback close)? reactionsBuilder;

  @override
  State<_ChatMessageMenu> createState() => _ChatMessageMenuState();
}

const _rowH = 48.0;
const _menuW = 232.0;
const _reactH = 64.0;
const _gap = 8.0;

class _ChatMessageMenuState extends State<_ChatMessageMenu> {
  bool _showMore = false;

  void _close() => Navigator.of(context).pop();

  void _run(ChatMenuAction a) {
    _close();
    a.onTap();
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final size = mq.size;
    final topSafe = mq.padding.top + 8;
    final bottomSafe = size.height - mq.padding.bottom - 12;

    final rows = widget.actions.length + (widget.more.isNotEmpty ? 1 : 0);
    final moreRows = widget.more.length + 1;
    final menuH = (_showMore ? moreRows : rows) * _rowH + 12;
    final hasReact = widget.reactionsBuilder != null;
    final reactSpace = hasReact ? _reactH + _gap : 0.0;

    // Geser gelembung ke atas kalau menu tidak muat di bawahnya, tapi jangan
    // sampai baris reaksi keluar dari atas layar.
    var top = widget.rect.top;
    final needBottom = top + widget.rect.height + _gap + menuH;
    if (needBottom > bottomSafe) top -= needBottom - bottomSafe;
    if (top - reactSpace < topSafe) top = topSafe + reactSpace;
    final bubbleBottom = top + widget.rect.height;
    // Gelembung sangat tinggi: menu menimpa bagian bawah gelembung.
    final menuTop = (bubbleBottom + _gap + menuH > bottomSafe) ? bottomSafe - menuH : bubbleBottom + _gap;

    final menuLeft = (widget.rect.left + 16).clamp(12.0, size.width - _menuW - 12).toDouble();
    final reactW = (size.width - 24).clamp(0.0, 340.0).toDouble();
    final reactLeft = widget.rect.left.clamp(12.0, size.width - reactW - 12).toDouble();

    return Material(
      type: MaterialType.transparency,
      child: Stack(
        children: [
          // Latar diburamkan + digelapkan; ketuk untuk menutup.
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _close,
              child: BackdropFilter(
                filter: ui.ImageFilter.blur(sigmaX: 6, sigmaY: 6),
                child: const ColoredBox(color: Color(0xB3070910)),
              ),
            ),
          ),
          // Gelembung yang dipilih.
          AnimatedPositioned(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
            left: widget.rect.left,
            top: top,
            width: widget.rect.width,
            child: IgnorePointer(child: widget.preview),
          ),
          if (hasReact)
            Positioned(
              left: reactLeft,
              top: top - _reactH - _gap,
              width: reactW,
              height: _reactH,
              child: _Pop(
                child: Container(
                  decoration: BoxDecoration(
                    color: const Color(0xF21A1F2A),
                    borderRadius: BorderRadius.circular(30),
                    border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
                  ),
                  alignment: Alignment.center,
                  child: widget.reactionsBuilder!(_close),
                ),
              ),
            ),
          Positioned(
            left: menuLeft,
            top: menuTop,
            width: _menuW,
            child: _Pop(
              alignment: Alignment.topLeft,
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 6),
                decoration: BoxDecoration(
                  color: const Color(0xF2141820),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
                ),
                child: AnimatedSize(
                  duration: const Duration(milliseconds: 160),
                  curve: Curves.easeOut,
                  alignment: Alignment.topCenter,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: _showMore
                        ? [
                            _Row(
                              icon: Icons.chevron_left_rounded,
                              label: 'Kembali',
                              muted: true,
                              onTap: () => setState(() => _showMore = false),
                            ),
                            for (final a in widget.more)
                              _Row(icon: a.icon, label: a.label, danger: a.danger, onTap: () => _run(a)),
                          ]
                        : [
                            for (final a in widget.actions)
                              _Row(icon: a.icon, label: a.label, danger: a.danger, onTap: () => _run(a)),
                            if (widget.more.isNotEmpty)
                              _Row(
                                label: 'More',
                                trailing: Icons.chevron_right_rounded,
                                onTap: () => setState(() => _showMore = true),
                              ),
                          ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    required this.label,
    required this.onTap,
    this.icon,
    this.trailing,
    this.danger = false,
    this.muted = false,
  });

  final IconData? icon;
  final IconData? trailing;
  final String label;
  final VoidCallback onTap;
  final bool danger;
  final bool muted;

  @override
  Widget build(BuildContext context) {
    final color = danger
        ? AppColors.accentViolet
        : muted
            ? AppColors.textSecondary
            : AppColors.textWhite;
    return InkWell(
      onTap: onTap,
      child: SizedBox(
        height: _rowH,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              if (icon != null) ...[
                Icon(icon, size: 20, color: danger ? AppColors.accentViolet : AppColors.textSecondary),
                const SizedBox(width: 14),
              ],
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: color, fontSize: 14.5, fontWeight: FontWeight.w600),
                ),
              ),
              if (trailing != null) Icon(trailing, size: 22, color: AppColors.textSecondary),
            ],
          ),
        ),
      ),
    );
  }
}

/// Muncul dengan sedikit membesar (skala 0.92 -> 1).
class _Pop extends StatelessWidget {
  const _Pop({required this.child, this.alignment = Alignment.center});

  final Widget child;
  final Alignment alignment;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.92, end: 1),
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOutBack,
      builder: (_, v, child) => Transform.scale(scale: v, alignment: alignment, child: child),
      child: child,
    );
  }
}
