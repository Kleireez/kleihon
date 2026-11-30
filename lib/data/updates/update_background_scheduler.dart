import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/widgets.dart';
import 'package:workmanager/workmanager.dart';

import '../../core/utils/app_logger.dart';
import '../database/app_database.dart';
import '../sources/mangadex_source.dart';
import '../sources/shinigami_source.dart';
import '../sources/source_registry.dart';
import 'chapter_update_checker.dart';
import 'update_notification_service.dart';

/// Identifier tugas berkala. Harus cocok dengan BGTaskSchedulerPermittedIdentifiers
/// di Info.plist untuk iOS.
const String chapterUpdateTaskId = 'com.example.kleihon.chapterUpdateCheck';

/// Titik masuk proses latar belakang Workmanager (harus top-level).
@pragma('vm:entry-point')
void chapterUpdateCallbackDispatcher() {
  Workmanager().executeTask((taskName, inputData) async {
    WidgetsFlutterBinding.ensureInitialized();
    final db = AppDatabase();
    try {
      final registry = SourceRegistry([MangaDexSource(), ShinigamiSource()]);
      final updates = await ChapterUpdateChecker(db, registry).check();
      if (updates.isNotEmpty) {
        final notifications = UpdateNotificationService();
        await notifications.initialize();
        await notifications.showUpdates(updates);
      }
      return true;
    } catch (e, s) {
      appLogger.e('Tugas cek update latar belakang gagal', error: e, stackTrace: s);
      return false;
    } finally {
      await db.close();
    }
  });
}

/// Mengatur jadwal pemeriksaan update di latar belakang.
class UpdateBackgroundScheduler {
  const UpdateBackgroundScheduler();

  bool get isSupported => !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  Future<void> initialize() async {
    if (!isSupported) return;
    try {
      await Workmanager().initialize(chapterUpdateCallbackDispatcher);
    } catch (e, s) {
      appLogger.w('Gagal inisialisasi Workmanager', error: e, stackTrace: s);
    }
  }

  Future<void> sync({
    required bool enabled,
    required Duration interval,
  }) async {
    if (!isSupported) return;
    try {
      if (!enabled) {
        await Workmanager().cancelByUniqueName(chapterUpdateTaskId);
        return;
      }

      // Batas minimum WorkManager Android adalah 15 menit.
      final effective = interval < const Duration(minutes: 15)
          ? const Duration(minutes: 15)
          : interval;

      await Workmanager().registerPeriodicTask(
        chapterUpdateTaskId,
        chapterUpdateTaskId,
        frequency: effective,
        initialDelay: effective,
        existingWorkPolicy: ExistingPeriodicWorkPolicy.update,
        constraints: Constraints(networkType: NetworkType.connected),
      );
    } catch (e, s) {
      appLogger.w('Gagal menyinkronkan jadwal cek update', error: e, stackTrace: s);
    }
  }
}
