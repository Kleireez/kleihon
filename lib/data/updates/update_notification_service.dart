import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../../app/routes.dart';
import '../../core/utils/app_logger.dart';
import 'chapter_update_checker.dart';

typedef NotificationTapHandler = void Function(String route);

/// Mengirim notifikasi lokal ke HP saat ada chapter baru.
class UpdateNotificationService {
  UpdateNotificationService({FlutterLocalNotificationsPlugin? plugin})
    : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  static const String channelId = 'chapter_updates';
  static const String channelName = 'Update Chapter';
  static const String channelDescription =
      'Pemberitahuan saat komik yang diikuti merilis chapter baru.';

  final FlutterLocalNotificationsPlugin _plugin;
  bool _initialized = false;
  NotificationTapHandler? _onTap;

  bool get _isMobile => !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  Future<void> initialize({NotificationTapHandler? onTap}) async {
    _onTap = onTap;
    if (_initialized || !_isMobile) return;

    const android = AndroidInitializationSettings('@mipmap/ic_launcher');
    const darwin = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    );

    await _plugin.initialize(
      settings: const InitializationSettings(android: android, iOS: darwin),
      onDidReceiveNotificationResponse: (response) {
        final route = parseNotificationRoute(response.payload);
        if (route != null) _onTap?.call(route);
      },
    );
    _initialized = true;
  }

  /// Jika aplikasi dibuka dengan mengetuk notifikasi saat sedang mati.
  Future<String?> launchRoute() async {
    if (!_isMobile) return null;
    try {
      final details = await _plugin.getNotificationAppLaunchDetails();
      if (details?.didNotificationLaunchApp != true) return null;
      return parseNotificationRoute(details?.notificationResponse?.payload);
    } catch (e, s) {
      appLogger.w('Gagal membaca detail peluncuran notifikasi', error: e, stackTrace: s);
      return null;
    }
  }

  /// Meminta izin notifikasi pada Android 13+ dan iOS.
  Future<bool> requestPermission() async {
    if (!_isMobile) return true;
    await initialize(onTap: _onTap);

    if (Platform.isAndroid) {
      final android = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      return await android?.requestNotificationsPermission() ?? true;
    }

    if (Platform.isIOS) {
      final ios = _plugin
          .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin
          >();
      return await ios?.requestPermissions(
            alert: true,
            badge: true,
            sound: true,
          ) ??
          true;
    }
    return true;
  }

  Future<void> showUpdates(List<ChapterUpdate> updates) async {
    if (updates.isEmpty || !_isMobile) return;
    await initialize(onTap: _onTap);

    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        channelId,
        channelName,
        channelDescription: channelDescription,
        importance: Importance.high,
        priority: Priority.high,
      ),
      iOS: DarwinNotificationDetails(),
    );

    for (final update in updates) {
      final payload = encodeNotificationPayload(
        sourceId: update.sourceId,
        comicRemoteId: update.comicRemoteId,
      );
      await _plugin.show(
        id: notificationIdFor(update.sourceId, update.comicRemoteId),
        title: update.comicTitle,
        body: chapterUpdateMessage(update),
        notificationDetails: details,
        payload: payload,
      );
    }
  }
}

/// ID stabil per komik supaya update berikutnya menimpa notifikasi lama.
int notificationIdFor(String sourceId, String comicRemoteId) {
  var hash = 0x811c9dc5;
  final key = '$sourceId:$comicRemoteId';
  for (final code in key.codeUnits) {
    hash ^= code;
    hash = (hash * 0x01000193) & 0x7fffffff;
  }
  return hash;
}

String encodeNotificationPayload({
  required String sourceId,
  required String comicRemoteId,
}) => jsonEncode({'sourceId': sourceId, 'comicId': comicRemoteId});

/// Mengubah payload notifikasi menjadi rute halaman detail komik.
String? parseNotificationRoute(String? payload) {
  if (payload == null || payload.isEmpty) return null;
  try {
    final decoded = jsonDecode(payload);
    if (decoded is! Map) return null;
    final sourceId = decoded['sourceId'];
    final comicId = decoded['comicId'];
    if (sourceId is! String || sourceId.isEmpty) return null;
    if (comicId is! String || comicId.isEmpty) return null;
    return AppRoutes.comic(sourceId, comicId);
  } catch (_) {
    return null;
  }
}
