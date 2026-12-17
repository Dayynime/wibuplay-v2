import 'dart:async';

import 'core/lite_mode.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:media_kit/media_kit.dart';

import 'core/wp_video.dart';
import 'core/achievements.dart';
import 'ui/screens/chat/chat_room.dart';
import 'ui/screens/achievement/achievement_screen.dart' show showAchievementToast;
import 'data/repository/achievement_repository.dart' show AchievementSync;
import 'core/firebase_config.dart';
import 'core/image_cache.dart';
import 'core/remote_config_manager.dart';
import 'core/theme/app_colors.dart';
import 'core/theme/app_theme.dart';
import 'data/local/local_store.dart';
import 'data/local/page_cache.dart';
import 'data/repository/anime_repository.dart';
import 'data/local/zenime_room_migration.dart';
import 'providers.dart';
import 'ui/app_routes.dart';
import 'ui/components/mini_player.dart';
import 'ui/route_observer.dart';
import 'ui/components/announcement_popup.dart';
import 'ui/screens/auth/auth_gate.dart';
import 'ui/screens/chat/chat_session_cache.dart';
import 'ui/screens/maintenance/maintenance_screen.dart';
import 'ui/screens/notifications/push_host.dart';
import 'ui/screens/security/ban_overlay.dart';
import 'ui/screens/onboarding/onboarding_gate.dart';
import 'ui/screens/security/integrity_gate.dart';
import 'ui/screens/update/update_gate.dart';
import 'ui/shell/app_shell.dart';
import 'ui/screens/whats_new/whats_new.dart';
import 'ui/glass/glass.dart';

/// Firebase (login Zenime) + Remote Config. Dipanggil [IntegrityGate] HANYA
/// setelah lolos cek keamanan, jadi tidak ada request jaringan sama sekali
/// kalau app terlarang terdeteksi. Kalau belum dikonfigurasi atau gagal init,
/// app tetap jalan normal; hanya login dan chat yang nonaktif.
Future<void> _initBackend() async {
  if (!FirebaseConfig.isConfigured) return;
  try {
    // Sejak push notif, nilai Firebase juga ditulis ke resource Android (CI)
    // supaya notif bisa diterima saat app ditutup; FirebaseApp default bisa
    // sudah dibuat native. Kalau begitu, pakai yang sudah ada.
    try {
      await Firebase.initializeApp(options: FirebaseConfig.options);
    } on FirebaseException catch (e) {
      if (e.code != 'duplicate-app') rethrow;
      Firebase.app();
    }
    // App Check: pastikan request ke Firebase/Edge Function datang dari APK
    // Zenime asli (Play Integrity). Best-effort: kalau aktivasi gagal (mis.
    // device tanpa Google Play), app tetap jalan — enforcement baru dinyalakan
    // di server setelah mayoritas pengguna update.
    try {
      await FirebaseAppCheck.instance.activate(
        androidProvider: AndroidProvider.playIntegrity,
      );
    } catch (_) {}
    FirebaseConfig.ready = true;
    // Base URL API dari Remote Config harus siap sebelum request pertama.
    // forceRefresh (bukan refresh) SENGAJA: app yang baru di-update mewarisi
    // cache Remote Config sesi lama dan bisa melewatkan fetch sampai 1 jam,
    // padahal maintenance_mode harus langsung kebaca saat app dibuka.
    await RemoteConfigManager.forceRefresh();
    // Pantau maintenance_* real-time selama app terbuka.
    RemoteConfigManager.watchMaintenance();
  } catch (_) {
    FirebaseConfig.ready = false;
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Semua salinan halaman (Beranda, leaderboard, jadwal, donghua, komik, chat)
  // dibaca ke memori SEBELUM runApp, supaya tiap halaman bisa langsung tampil
  // berisi di frame pertama (seperti ApiCache di app native). Filenya kecil;
  // dibatasi 600 ms biar HP lambat tidak tertahan di layar putih.
  await Future.wait([
    DiskCache.preload(),
    AnimeRepository.preloadHomeCache(),
  ]).timeout(const Duration(milliseconds: 600), onTimeout: () => const <void>[]);
  // Salinan Chat Global: sekarang tinggal ambil dari memori.
  unawaited(ChatSessionCache.restore());
  // Sekali setelah update: buang cache gambar bawaan lama (sudah diganti
  // AppImageCache), tanpa menunda start.
  unawaited(AppImageCache.migrateOnce());
  MediaKit.ensureInitialized();
  // Mode decoder yang pernah terbukti jalan di HP ini (anti layar hitam).
  await WpDecoder.load();
  // Mode Ringan (HP RAM kecil): cache & resolusi gambar lebih hemat.
  await LiteMode.load();

  // Port MainActivity: edge-to-edge, status/nav bar warna BackgroundDark, ikon terang.
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: AppColors.backgroundDark,
      systemNavigationBarColor: AppColors.backgroundDark,
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarIconBrightness: Brightness.light,
    ),
  );

  final store = await LocalStore.open();
  // Server Chat Global yang terakhir dipilih (1 / 2).
  await ChatRoom.load();
  final glass = await GlassSettings.open();
  // Impor sekali favorit/riwayat/download dari database Room Zenime lama
  // (applicationId sama), supaya data tidak hilang saat update ke Wibuplay.
  await ZenimeRoomMigration.run(store);
  // Achievement lokal: impor riwayat lama sekali, lalu toast saat tier baru terbuka.
  await AchievementTracker.init(store.history)
      .timeout(const Duration(seconds: 2), onTimeout: () {});
  AchievementTracker.instance?.onUnlock = (def, tier) {
    showAchievementToast(def, tier);
    AchievementSync.schedule();
  };
  // Kirim tier ke server sekali setelah app siap (login & Firebase sudah jalan).
  AchievementSync.schedule(const Duration(seconds: 20));

  runApp(
    ProviderScope(
      overrides: [
        localStoreProvider.overrideWith((ref) => store),
        glassSettingsProvider.overrideWith((ref) => glass),
      ],
      child: const ZenimeApp(),
    ),
  );
}

class ZenimeApp extends ConsumerWidget {
  const ZenimeApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Urutan buka app: IntegrityGate -> splash (UpdateGate) -> intro
    // (OnboardingGate, sekali saja) -> login (AuthGate) -> app. Splash ditahan
    // minimal 1,8 detik hanya saat intro belum pernah dilihat, supaya buka app
    // berikutnya tetap cepat.
    final introSeen = ref.read(localStoreProvider).onboardingSeen;
    final glassOn = ref.watch(glassSettingsProvider.select((s) => s.enabled));
    return MaterialApp(
      title: 'Zenime',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(glass: glassOn),
      navigatorKey: appNavigatorKey,
      navigatorObservers: [routeObserver],
      // Mini player ngambang di atas semua layar (di luar Navigator).
      // Mode Ringan = "kurangi animasi" untuk seluruh app: semua widget yang
      // membaca MediaQuery.disableAnimations langsung berhenti beranimasi.
      builder: (context, child) => ValueListenableBuilder<bool>(
        valueListenable: LiteMode.notifier,
        builder: (context, lite, _) {
          final mq = MediaQuery.of(context);
          return MediaQuery(
            data: lite ? mq.copyWith(disableAnimations: true) : mq,
            child: Stack(
              children: [
                Positioned.fill(child: child ?? const SizedBox.shrink()),
                const MiniPlayerOverlay(),
                // Paling atas: menutup semua halaman (juga yang di-push) saat maintenance.
                const MaintenanceOverlay(),
                // Muncul real-time saat admin ban user yang lagi buka app.
                const BanOverlay(),
              ],
            ),
          );
        },
      ),
      home: IntegrityGate(
        onClear: _initBackend,
        child: UpdateGate(
          minSplash: introSeen ? Duration.zero : const Duration(milliseconds: 1800),
          child: const OnboardingGate(
            child: AuthGate(
              child: AnnouncementHost(child: PushHost(child: WhatsNewHost(child: AppShell()))),
            ),
          ),
        ),
      ),
    );
  }
}
