import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'app/app.dart';
import 'data/updates/update_background_scheduler.dart';
import 'features/settings/app_settings.dart';
import 'features/settings/app_settings_labels.dart';
import 'features/settings/app_settings_providers.dart';
import 'features/settings/app_settings_store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Tema dimuat sebelum aplikasi digambar, supaya tidak berkedip.
  AppSettings initial;
  try {
    initial = await PrefsAppSettingsStore().load();
  } catch (_) {
    initial = AppSettings.defaults;
  }

  const scheduler = UpdateBackgroundScheduler();
  await scheduler.initialize();
  await scheduler.sync(
    enabled: initial.updateNotificationsEnabled,
    interval: initial.updateCheckInterval.duration,
  );

  runApp(
    ProviderScope(
      // Kegagalan langsung ditampilkan. Pengguna yang memutuskan mencoba lagi.
      retry: (retryCount, error) => null,
      overrides: [initialAppSettingsProvider.overrideWithValue(initial)],
      child: const KleiHonApp(),
    ),
  );
}
