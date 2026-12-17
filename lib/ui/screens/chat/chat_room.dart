import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Server Chat Global yang sedang dipilih: 1 atau 2 (kolom `room` di
/// global_chat_messages). Dipilih bebas oleh user dan diingat di HP ini.
///
/// Server 1 = chat global lama (pin & badge belum dibaca hanya di sini).
/// Server 2 = isi terpisah; react, mention, giveaway & gift tetap jalan.
class ChatRoom {
  ChatRoom._();

  static const String _key = 'chat_global_room';

  static final ValueNotifier<int> notifier = ValueNotifier<int>(1);

  static int get current => notifier.value;

  /// Dipanggil sekali di main() sebelum runApp.
  static Future<void> load() async {
    try {
      final p = await SharedPreferences.getInstance();
      notifier.value = p.getInt(_key) == 2 ? 2 : 1;
    } catch (_) {}
  }

  static Future<void> set(int room) async {
    final r = room == 2 ? 2 : 1;
    notifier.value = r;
    try {
      final p = await SharedPreferences.getInstance();
      await p.setInt(_key, r);
    } catch (_) {}
  }
}
