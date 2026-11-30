import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/database/database_providers.dart';
import '../../data/sources/source_providers.dart';
import '../../data/updates/chapter_update_checker.dart';
import '../../data/updates/update_background_scheduler.dart';
import '../../data/updates/update_notification_service.dart';

final updateNotificationServiceProvider = Provider<UpdateNotificationService>(
  (ref) => UpdateNotificationService(),
);

final updateBackgroundSchedulerProvider = Provider<UpdateBackgroundScheduler>(
  (ref) => const UpdateBackgroundScheduler(),
);

final chapterUpdateCheckerProvider = Provider<ChapterUpdateChecker>(
  (ref) => ChapterUpdateChecker(
    ref.watch(appDatabaseProvider),
    ref.watch(sourceRegistryProvider),
  ),
);
