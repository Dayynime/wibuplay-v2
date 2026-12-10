import 'dart:io';

import 'package:dio/dio.dart';

import '../../core/supabase_config.dart';
import 'authed_function.dart';
import 'sticker_repository.dart';

/// Satu orang di baris lingkaran story (Chat Global).
class StoryUser {
  const StoryUser({
    required this.uid,
    required this.username,
    required this.avatarUrl,
    required this.userNumber,
    required this.count,
    required this.unseen,
  });

  final String uid;
  final String username;
  final String? avatarUrl;
  final int? userNumber;
  final int count;
  final bool unseen;

  static StoryUser? fromJson(dynamic j) {
    if (j is! Map) return null;
    final uid = j['uid'];
    if (uid is! String || uid.isEmpty) return null;
    return StoryUser(
      uid: uid,
      username: (j['username'] as String?)?.trim().isNotEmpty == true ? j['username'] as String : 'Pengguna',
      avatarUrl: j['avatar_url'] as String?,
      userNumber: (j['user_number'] as num?)?.toInt(),
      count: (j['count'] as num?)?.toInt() ?? 0,
      unseen: j['unseen'] == true,
    );
  }
}

enum StoryKind { photo, anime, rating }

class Story {
  Story({
    required this.id,
    required this.uid,
    required this.kind,
    required this.body,
    required this.bg,
    required this.imagePath,
    required this.imageW,
    required this.imageH,
    required this.animeId,
    required this.animeTitle,
    required this.animePoster,
    required this.animeEp,
    required this.rating,
    required this.createdAt,
    required this.seen,
    required this.myReaction,
    required this.viewCount,
    required this.reactCount,
  });

  final int id;
  final String uid;
  final StoryKind kind;
  final String body;
  final int bg;
  final String? imagePath;
  final int? imageW;
  final int? imageH;
  final String? animeId;
  final String? animeTitle;
  final String? animePoster;
  final String? animeEp;
  final int? rating;
  final DateTime createdAt;
  bool seen;
  String? myReaction;

  /// Hanya terisi untuk story milik sendiri.
  final int? viewCount;
  final int? reactCount;

  String? get imageUrl =>
      imagePath == null ? null : '${SupabaseConfig.url}/storage/v1/object/public/story/$imagePath';

  static Story? fromJson(dynamic j) {
    if (j is! Map) return null;
    final id = (j['id'] as num?)?.toInt();
    final uid = j['uid'];
    if (id == null || uid is! String) return null;
    final kind = switch (j['kind']) {
      'anime' => StoryKind.anime,
      'rating' => StoryKind.rating,
      _ => StoryKind.photo,
    };
    return Story(
      id: id,
      uid: uid,
      kind: kind,
      body: (j['body'] as String?) ?? '',
      bg: (j['bg'] as num?)?.toInt() ?? 0,
      imagePath: j['image_path'] as String?,
      imageW: (j['image_w'] as num?)?.toInt(),
      imageH: (j['image_h'] as num?)?.toInt(),
      animeId: j['anime_id'] as String?,
      animeTitle: j['anime_title'] as String?,
      animePoster: j['anime_poster'] as String?,
      animeEp: j['anime_ep'] as String?,
      rating: (j['rating'] as num?)?.toInt(),
      createdAt: DateTime.tryParse(j['created_at']?.toString() ?? '')?.toLocal() ?? DateTime.now(),
      seen: j['seen'] == true,
      myReaction: j['my_reaction'] as String?,
      viewCount: (j['view_count'] as num?)?.toInt(),
      reactCount: (j['react_count'] as num?)?.toInt(),
    );
  }
}

class StoryViewer {
  const StoryViewer({required this.uid, required this.username, required this.avatarUrl, required this.emoji, required this.at});

  final String uid;
  final String username;
  final String? avatarUrl;
  final String? emoji;
  final DateTime at;

  static StoryViewer? fromJson(dynamic j) {
    if (j is! Map || j['uid'] is! String) return null;
    return StoryViewer(
      uid: j['uid'] as String,
      username: (j['username'] as String?) ?? 'Pengguna',
      avatarUrl: j['avatar_url'] as String?,
      emoji: j['emoji'] as String?,
      at: DateTime.tryParse(j['at']?.toString() ?? '')?.toLocal() ?? DateTime.now(),
    );
  }
}

class StoryException implements Exception {
  const StoryException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Story 24 jam lewat Edge Function `story`. UID diambil server dari token.
class StoryRepository {
  StoryRepository(this._dio);

  final Dio _dio;

  static const int maxImageBytes = 2 * 1024 * 1024;
  static const List<String> reactions = ['❤️', '😂', '😮', '😢', '🔥', '👏'];
  static final RegExp _uuidRe = RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$');
  static final RegExp _pathRe = RegExp(r'^[0-9a-f-]{36}\.(png|webp|jpg)$');
  static final RegExp _tokenRe = RegExp(r'^[A-Za-z0-9._-]{20,2048}$');

  Future<Map<String, dynamic>> _call(Map<String, dynamic> body, String fallback) async {
    try {
      final d = await callAuthedFunction(_dio, 'story', body);
      return d is Map ? Map<String, dynamic>.from(d) : <String, dynamic>{};
    } on DioException catch (_) {
      throw const StoryException('Koneksi bermasalah, coba lagi');
    } catch (e) {
      final m = e.toString().replaceFirst('Exception: ', '').trim();
      throw StoryException(m.isEmpty || m.length > 200 ? fallback : m);
    }
  }

  Future<List<StoryUser>> feed() async {
    final d = await _call({'action': 'feed'}, 'Gagal memuat story');
    final l = d['users'];
    return l is List ? l.map(StoryUser.fromJson).whereType<StoryUser>().toList() : const [];
  }

  Future<List<Story>> ofUser(String uid) async {
    final d = await _call({'action': 'user', 'uid': uid}, 'Gagal memuat story');
    final l = d['stories'];
    return l is List ? l.map(Story.fromJson).whereType<Story>().toList() : const [];
  }

  Future<Story> create({
    required StoryKind kind,
    String body = '',
    int bg = 0,
    String? imagePath,
    int? width,
    int? height,
    String? animeId,
    String? animeTitle,
    String? animePoster,
    String? animeEp,
    int? rating,
    void Function(double progress)? onProgress,
  }) async {
    String? uploadId;
    if (kind == StoryKind.photo && imagePath != null) {
      final file = File(imagePath);
      final size = await file.length();
      if (size <= 0 || size > maxImageBytes) throw const StoryException('Ukuran gambar maksimal 2 MB');
      final mime = await StickerRepository.detectMime(imagePath);
      if (mime == null || mime == 'image/gif') throw const StoryException('Gambar harus JPG, PNG, atau WebP');

      final signed = await _call({'action': 'upload_sign', 'mime': mime}, 'Gagal menyiapkan upload');
      final id = signed['id'];
      final path = signed['path'];
      final token = signed['token'];
      if (id is! String ||
          !_uuidRe.hasMatch(id) ||
          path is! String ||
          !_pathRe.hasMatch(path) ||
          token is! String ||
          !_tokenRe.hasMatch(token)) {
        throw const StoryException('Respons server tidak valid');
      }
      final uploader = Dio(BaseOptions(
        connectTimeout: const Duration(seconds: 30),
        sendTimeout: const Duration(minutes: 2),
        receiveTimeout: const Duration(seconds: 60),
      ));
      try {
        await uploader.put<dynamic>(
          '${SupabaseConfig.url}/storage/v1/object/upload/sign/story-staging/$path',
          queryParameters: {'token': token},
          data: file.openRead(),
          options: Options(headers: {
            'apikey': SupabaseConfig.anonKey,
            Headers.contentTypeHeader: mime,
            Headers.contentLengthHeader: size,
            'x-upsert': 'false',
          }),
          onSendProgress: (sent, total) {
            if (onProgress != null && total > 0) onProgress(sent / total);
          },
        );
      } catch (_) {
        throw const StoryException('Upload gambar gagal, coba lagi');
      } finally {
        uploader.close();
      }
      uploadId = id;
    }

    final d = await _call({
      'action': 'create',
      'kind': kind.name,
      'body': body,
      'bg': bg,
      if (uploadId != null) 'upload_id': uploadId,
      if (width != null) 'width': width,
      if (height != null) 'height': height,
      if (animeId != null) 'anime_id': animeId,
      if (animeTitle != null) 'anime_title': animeTitle,
      if (animePoster != null) 'anime_poster': animePoster,
      if (animeEp != null) 'anime_ep': animeEp,
      if (rating != null) 'rating': rating,
    }, 'Gagal membuat story');
    final s = Story.fromJson(d['story']);
    if (s == null) throw const StoryException('Gagal membuat story');
    return s;
  }

  /// Tandai sudah dilihat (diam-diam, tidak melempar error).
  Future<void> view(int id) async {
    try {
      await _call({'action': 'view', 'id': id}, '');
    } catch (_) {}
  }

  Future<List<StoryViewer>> viewers(int id) async {
    final d = await _call({'action': 'viewers', 'id': id}, 'Gagal memuat yang melihat');
    final l = d['viewers'];
    return l is List ? l.map(StoryViewer.fromJson).whereType<StoryViewer>().toList() : const [];
  }

  Future<void> react(int id, String emoji) => _call({'action': 'react', 'id': id, 'emoji': emoji}, 'Gagal mengirim reaksi');

  Future<void> delete(int id) => _call({'action': 'delete', 'id': id}, 'Gagal menghapus story');
}
