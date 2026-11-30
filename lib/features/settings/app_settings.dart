import '../../data/local/local_library_layout.dart';

enum AppThemeMode { dark, light, system }

enum AppColorPalette { brass, periwinkle, crimson, jade }

/// Interval pemeriksaan chapter baru di latar belakang.
enum UpdateCheckInterval { every30m, every1h, every3h, every6h, every12h }

T _byName<T extends Enum>(List<T> values, Object? name, T fallback) {
  for (final value in values) {
    if (value.name == name) return value;
  }
  return fallback;
}

/// Pengaturan umum aplikasi (di luar pengaturan reader).
class AppSettings {
  const AppSettings({
    this.themeMode = AppThemeMode.dark,
    this.palette = AppColorPalette.brass,
    this.activeSourceId = localSourceId,
    this.updateNotificationsEnabled = true,
    this.updateCheckInterval = UpdateCheckInterval.every1h,
  });

  static const AppSettings defaults = AppSettings();

  final AppThemeMode themeMode;
  final AppColorPalette palette;
  final String activeSourceId;
  final bool updateNotificationsEnabled;
  final UpdateCheckInterval updateCheckInterval;

  AppSettings copyWith({
    AppThemeMode? themeMode,
    AppColorPalette? palette,
    String? activeSourceId,
    bool? updateNotificationsEnabled,
    UpdateCheckInterval? updateCheckInterval,
  }) {
    return AppSettings(
      themeMode: themeMode ?? this.themeMode,
      palette: palette ?? this.palette,
      activeSourceId: activeSourceId ?? this.activeSourceId,
      updateNotificationsEnabled:
          updateNotificationsEnabled ?? this.updateNotificationsEnabled,
      updateCheckInterval: updateCheckInterval ?? this.updateCheckInterval,
    );
  }

  Map<String, Object?> toJson() => {
    'themeMode': themeMode.name,
    'palette': palette.name,
    'activeSourceId': activeSourceId,
    'updateNotificationsEnabled': updateNotificationsEnabled,
    'updateCheckInterval': updateCheckInterval.name,
  };

  /// Toleran terhadap data rusak atau dari versi lain: bagian yang tidak
  /// dikenali memakai nilai bawaan.
  factory AppSettings.fromJson(Object? json) {
    if (json is! Map) return defaults;
    final rawSource = json['activeSourceId'];
    final sourceId = (rawSource is String && rawSource.isNotEmpty)
        ? rawSource
        : defaults.activeSourceId;
    final rawNotify = json['updateNotificationsEnabled'];
    return AppSettings(
      themeMode: _byName(
        AppThemeMode.values,
        json['themeMode'],
        defaults.themeMode,
      ),
      palette: _byName(
        AppColorPalette.values,
        json['palette'],
        defaults.palette,
      ),
      activeSourceId: sourceId,
      updateNotificationsEnabled: rawNotify is bool
          ? rawNotify
          : defaults.updateNotificationsEnabled,
      updateCheckInterval: _byName(
        UpdateCheckInterval.values,
        json['updateCheckInterval'],
        defaults.updateCheckInterval,
      ),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is AppSettings &&
      other.themeMode == themeMode &&
      other.palette == palette &&
      other.activeSourceId == activeSourceId &&
      other.updateNotificationsEnabled == updateNotificationsEnabled &&
      other.updateCheckInterval == updateCheckInterval;

  @override
  int get hashCode => Object.hash(
    themeMode,
    palette,
    activeSourceId,
    updateNotificationsEnabled,
    updateCheckInterval,
  );
}
