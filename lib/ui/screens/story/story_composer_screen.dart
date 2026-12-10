import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/theme/app_colors.dart';
import '../../../data/local/entities.dart';
import '../../../data/models/moviebox_models.dart' show kMbEpisodePrefix;
import '../../../data/repository/story_repository.dart';
import '../../components/app_toast.dart';
import '../../components/net_image.dart';
import '../profile/profile_controller.dart' show profileHistoryProvider;
import 'story_widgets.dart';

/// Anime dari riwayat tonton (satu per judul, terbaru dulu).
class _AnimePick {
  const _AnimePick(this.h);
  final WatchHistoryEntity h;

  /// Hanya anime biasa yang bisa dibuka dari story (donghua & film tidak).
  String? get openId =>
      h.episodeId.startsWith('donghua:') || h.episodeId.startsWith(kMbEpisodePrefix) || h.movieId.isEmpty
          ? null
          : h.movieId;

  String get epLabel {
    final t = h.episodeTitle.trim();
    final lower = t.toLowerCase();
    if (t.isNotEmpty && (lower.startsWith('episode') || lower.startsWith('eps') || lower.startsWith('ep '))) {
      return t.length > 24 ? t.substring(0, 24) : t;
    }
    final idx = h.episodeIndex.trim();
    return idx.isEmpty ? '' : 'Episode $idx';
  }
}

/// Bikin story: Foto (gambar + teks / teks saja), Anime (lagi nonton / baru tamat), Rating.
class StoryComposerScreen extends ConsumerStatefulWidget {
  const StoryComposerScreen({super.key});

  @override
  ConsumerState<StoryComposerScreen> createState() => _StoryComposerScreenState();
}

class _StoryComposerScreenState extends ConsumerState<StoryComposerScreen> {
  final _text = TextEditingController();
  final _picker = ImagePicker();
  StoryKind _kind = StoryKind.photo;
  String? _imagePath;
  int? _w, _h;
  int _bg = 0;
  _AnimePick? _anime;
  bool _finished = false;
  int _rating = 0;
  bool _posting = false;
  double _progress = 0;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  List<_AnimePick> _animeList() {
    final seen = <String>{};
    final out = <_AnimePick>[];
    for (final h in ref.read(profileHistoryProvider)) {
      final key = h.movieId.isNotEmpty ? h.movieId : h.movieTitle;
      if (h.movieTitle.trim().isEmpty || !seen.add(key)) continue;
      out.add(_AnimePick(h));
      if (out.length >= 40) break;
    }
    return out;
  }

  Future<void> _pick() async {
    try {
      final x = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1280,
        maxHeight: 1280,
        imageQuality: 80,
        requestFullMetadata: false,
      );
      if (x == null || !mounted) return;
      final bytes = await File(x.path).readAsBytes();
      if (bytes.length > StoryRepository.maxImageBytes) {
        if (mounted) showAppToast(context, 'Ukuran gambar maksimal 2 MB', kind: ToastKind.warning);
        return;
      }
      final img = await decodeImageFromList(bytes);
      final w = img.width, h = img.height;
      img.dispose();
      if (!mounted) return;
      setState(() {
        _imagePath = x.path;
        _w = w;
        _h = h;
      });
    } catch (_) {
      if (mounted) showAppToast(context, 'Gambar tidak bisa dibuka', kind: ToastKind.error);
    }
  }

  Future<void> _post() async {
    if (_posting) return;
    final text = _text.text.trim();
    final a = _anime;
    if (_kind == StoryKind.photo && _imagePath == null && text.isEmpty) {
      showAppToast(context, 'Pilih gambar atau tulis sesuatu dulu', kind: ToastKind.warning);
      return;
    }
    if (_kind != StoryKind.photo && a == null) {
      showAppToast(context, 'Pilih anime dulu', kind: ToastKind.warning);
      return;
    }
    if (_kind == StoryKind.rating && _rating == 0) {
      showAppToast(context, 'Pilih bintang dulu', kind: ToastKind.warning);
      return;
    }
    setState(() {
      _posting = true;
      _progress = 0;
    });
    try {
      String? status;
      if (_kind == StoryKind.anime && a != null) {
        status = _finished ? 'Baru tamat' : (a.epLabel.isEmpty ? 'Lagi nonton' : 'Lagi nonton · ${a.epLabel}');
      }
      final poster = a?.h.moviePoster.trim() ?? '';
      await ref.read(storyRepositoryProvider).create(
            kind: _kind,
            body: text,
            bg: _bg,
            imagePath: _kind == StoryKind.photo ? _imagePath : null,
            width: _kind == StoryKind.photo ? _w : null,
            height: _kind == StoryKind.photo ? _h : null,
            animeId: _kind == StoryKind.photo ? null : a?.openId,
            animeTitle: _kind == StoryKind.photo ? null : a?.h.movieTitle.trim(),
            animePoster: _kind == StoryKind.photo || !poster.startsWith('https://') ? null : poster,
            animeEp: status,
            rating: _kind == StoryKind.rating ? _rating : null,
            onProgress: (p) {
              if (mounted) setState(() => _progress = p);
            },
          );
      if (!mounted) return;
      showAppToast(context, 'Story terkirim. Hilang otomatis dalam 24 jam', kind: ToastKind.success);
      Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) showAppToast(context, e.toString(), kind: ToastKind.error);
    } finally {
      if (mounted) setState(() => _posting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.backgroundDark,
      appBar: AppBar(
        backgroundColor: AppColors.backgroundDark,
        foregroundColor: Colors.white,
        title: const Text('Bikin Story', style: TextStyle(fontWeight: FontWeight.w800)),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 10),
            child: FilledButton(
              onPressed: _posting ? null : _post,
              style: FilledButton.styleFrom(backgroundColor: AppColors.accentViolet),
              child: _posting
                  ? SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                        value: _progress > 0 && _progress < 1 ? _progress : null,
                      ),
                    )
                  : const Text('Kirim', style: TextStyle(fontWeight: FontWeight.w800)),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          _kindTabs(),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
              children: [
                _preview(),
                const SizedBox(height: 14),
                if (_kind == StoryKind.photo) ..._photoControls() else ..._animeControls(),
                const SizedBox(height: 12),
                TextField(
                  controller: _text,
                  maxLength: 200,
                  minLines: 1,
                  maxLines: 4,
                  onChanged: (_) => setState(() {}),
                  style: const TextStyle(color: Colors.white),
                  decoration: InputDecoration(
                    hintText: _kind == StoryKind.rating ? 'Pendapat singkatmu (opsional)' : 'Tulis sesuatu...',
                    hintStyle: const TextStyle(color: AppColors.textMuted),
                    filled: true,
                    fillColor: AppColors.surfaceDark,
                    counterStyle: const TextStyle(color: AppColors.textMuted),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                  ),
                ),
                const Text(
                  'Story bisa dilihat semua user Zenime dan hilang otomatis setelah 24 jam.',
                  style: TextStyle(color: AppColors.textMuted, fontSize: 12),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _kindTabs() {
    const items = [
      (StoryKind.photo, Icons.image_rounded, 'Foto'),
      (StoryKind.anime, Icons.live_tv_rounded, 'Anime'),
      (StoryKind.rating, Icons.star_rounded, 'Rating'),
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
      child: Row(
        children: [
          for (final (k, ic, label) in items) ...[
            if (k != StoryKind.photo) const SizedBox(width: 8),
            Expanded(
              child: GestureDetector(
                onTap: () => setState(() => _kind = k),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  height: 40,
                  decoration: BoxDecoration(
                    color: _kind == k ? AppColors.accentViolet : AppColors.surfaceDark,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(ic, size: 17, color: Colors.white),
                      const SizedBox(width: 6),
                      Text(label, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// Pratinjau kecil (rasio layar HP) persis seperti yang dilihat orang lain.
  Widget _preview() {
    final a = _anime;
    final text = _text.text.trim();
    Widget child;
    if (_kind == StoryKind.photo) {
      if (_imagePath != null) {
        child = Stack(
          fit: StackFit.expand,
          children: [
            const ColoredBox(color: Colors.black),
            Image.file(File(_imagePath!), fit: BoxFit.contain),
            if (text.isNotEmpty)
              Positioned(
                left: 10,
                right: 10,
                bottom: 24,
                child: Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(color: const Color(0xA6000000), borderRadius: BorderRadius.circular(8)),
                  child: Text(text, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 11)),
                ),
              ),
          ],
        );
      } else {
        child = FittedBox(
          fit: BoxFit.cover,
          child: SizedBox(width: 360, height: 640, child: StoryTextCard(text: text.isEmpty ? 'Tulis sesuatu...' : text, bg: _bg)),
        );
      }
    } else if (a == null) {
      child = const ColoredBox(
        color: AppColors.surfaceDark,
        child: Center(
          child: Padding(
            padding: EdgeInsets.all(16),
            child: Text('Pilih anime dari riwayat tontonmu di bawah',
                textAlign: TextAlign.center, style: TextStyle(color: AppColors.textSecondary)),
          ),
        ),
      );
    } else {
      child = FittedBox(
        fit: BoxFit.cover,
        child: SizedBox(
          width: 360,
          height: 640,
          child: MediaQuery(
            data: MediaQuery.of(context).copyWith(size: const Size(360, 640), padding: EdgeInsets.zero),
            child: StoryAnimeCard(
              title: a.h.movieTitle,
              poster: a.h.moviePoster.startsWith('https://') ? a.h.moviePoster : null,
              status: _kind == StoryKind.anime
                  ? (_finished ? 'Baru tamat' : (a.epLabel.isEmpty ? 'Lagi nonton' : 'Lagi nonton · ${a.epLabel}'))
                  : null,
              rating: _kind == StoryKind.rating ? (_rating == 0 ? null : _rating) : null,
              body: text,
              bg: _bg,
            ),
          ),
        ),
      );
    }
    return Center(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: SizedBox(width: 170, height: 302, child: child),
      ),
    );
  }

  Widget _bgPicker() {
    return SizedBox(
      height: 38,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          for (var i = 0; i < kStoryBackgrounds.length; i++)
            GestureDetector(
              onTap: () => setState(() => _bg = i),
              child: Container(
                width: 32,
                height: 32,
                margin: const EdgeInsets.only(right: 8),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(colors: kStoryBackgrounds[i]),
                  border: Border.all(color: _bg == i ? Colors.white : Colors.transparent, width: 2.5),
                ),
              ),
            ),
        ],
      ),
    );
  }

  List<Widget> _photoControls() => [
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _posting ? null : _pick,
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.white,
                  side: const BorderSide(color: Color(0x33FFFFFF)),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
                icon: const Icon(Icons.photo_library_rounded),
                label: Text(_imagePath == null ? 'Pilih gambar' : 'Ganti gambar'),
              ),
            ),
            if (_imagePath != null) ...[
              const SizedBox(width: 8),
              IconButton(
                onPressed: _posting ? null : () => setState(() => _imagePath = null),
                icon: const Icon(Icons.close_rounded, color: AppColors.textSecondary),
                tooltip: 'Hapus gambar',
              ),
            ],
          ],
        ),
        if (_imagePath == null) ...[
          const SizedBox(height: 12),
          const Text('Warna latar', style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5)),
          const SizedBox(height: 6),
          _bgPicker(),
        ],
      ];

  List<Widget> _animeControls() {
    final list = _animeList();
    return [
      if (_kind == StoryKind.anime)
        Row(
          children: [
            for (final (fin, label) in const [(false, 'Lagi nonton'), (true, 'Baru tamat')]) ...[
              if (fin) const SizedBox(width: 8),
              ChoiceChip(
                label: Text(label),
                selected: _finished == fin,
                onSelected: (_) => setState(() => _finished = fin),
                selectedColor: AppColors.accentViolet,
                backgroundColor: AppColors.surfaceDark,
                labelStyle: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
                showCheckmark: false,
              ),
            ],
          ],
        )
      else
        Center(child: StoryStars(value: _rating, size: 36, onChanged: (v) => setState(() => _rating = v))),
      const SizedBox(height: 12),
      const Text('Warna latar', style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5)),
      const SizedBox(height: 6),
      _bgPicker(),
      const SizedBox(height: 12),
      const Text('Pilih anime dari riwayat tonton', style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5)),
      const SizedBox(height: 8),
      if (list.isEmpty)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 16),
          child: Text('Riwayat tontonmu masih kosong. Nonton dulu, nanti animenya muncul di sini.',
              textAlign: TextAlign.center, style: TextStyle(color: AppColors.textMuted)),
        )
      else
        SizedBox(
          height: 168,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: list.length,
            separatorBuilder: (_, __) => const SizedBox(width: 10),
            itemBuilder: (context, i) {
              final p = list[i];
              final on = _anime?.h.movieId == p.h.movieId && _anime?.h.movieTitle == p.h.movieTitle;
              return GestureDetector(
                onTap: () => setState(() => _anime = p),
                child: SizedBox(
                  width: 92,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 160),
                        width: 92,
                        height: 128,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: on ? AppColors.accentViolet : Colors.transparent, width: 2.5),
                          color: AppColors.surfaceVariantDark,
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: p.h.moviePoster.isEmpty
                            ? const Icon(Icons.movie_rounded, color: AppColors.textMuted)
                            : NetImage(p.h.moviePoster),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        p.h.movieTitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: on ? Colors.white : AppColors.textSecondary,
                          fontSize: 11,
                          fontWeight: on ? FontWeight.w700 : FontWeight.w500,
                          height: 1.2,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
    ];
  }
}
