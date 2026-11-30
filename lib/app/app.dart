import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../features/reader/reader_settings_providers.dart';
import '../features/settings/app_settings_labels.dart';
import '../features/settings/app_settings_providers.dart';
import '../shared/providers/update_providers.dart';
import 'router.dart';
import 'theme/app_theme.dart';
import 'widgets/splash_overlay.dart';

class KleiHonApp extends ConsumerStatefulWidget {
  const KleiHonApp({super.key});

  @override
  ConsumerState<KleiHonApp> createState() => _KleiHonAppState();
}

class _KleiHonAppState extends ConsumerState<KleiHonApp> {
  @override
  void initState() {
    super.initState();
    unawaited(_initNotifications());
  }

  Future<void> _initNotifications() async {
    final notifications = ref.read(updateNotificationServiceProvider);
    final router = ref.read(routerProvider);
    await notifications.initialize(onTap: router.push);

    final pending = await notifications.launchRoute();
    if (pending != null && mounted) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) router.push(pending);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    // Memuat pengaturan reader sejak awal supaya reader tidak berkedip.
    ref.listen(readerSettingsProvider, (previous, next) {});

    final settings = ref.watch(appSettingsProvider);

    return MaterialApp.router(
      debugShowCheckedModeBanner: false,
      title: 'KleiHon',
      theme: AppTheme.lightFor(settings.palette),
      darkTheme: AppTheme.darkFor(settings.palette),
      themeMode: settings.themeMode.themeMode,
      routerConfig: ref.watch(routerProvider),
      builder: (context, child) =>
          SplashOverlay(child: child ?? const SizedBox.shrink()),
    );
  }
}
