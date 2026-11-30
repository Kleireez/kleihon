import 'package:material_ui/material_ui.dart';

import 'app_settings.dart';

extension AppThemeModeInfo on AppThemeMode {
  String get label => switch (this) {
    AppThemeMode.dark => 'Gelap',
    AppThemeMode.light => 'Terang',
    AppThemeMode.system => 'Sistem',
  };

  ThemeMode get themeMode => switch (this) {
    AppThemeMode.dark => ThemeMode.dark,
    AppThemeMode.light => ThemeMode.light,
    AppThemeMode.system => ThemeMode.system,
  };
}

extension AppColorPaletteInfo on AppColorPalette {
  String get label => switch (this) {
    AppColorPalette.brass => 'Antique Brass',
    AppColorPalette.periwinkle => 'Seoul Periwinkle',
    AppColorPalette.crimson => 'Crimson Hanko',
    AppColorPalette.jade => 'Jade Mist',
  };

  Color get previewColor => switch (this) {
    AppColorPalette.brass => const Color(0xFFD6AF66),
    AppColorPalette.periwinkle => const Color(0xFF8B9BFF),
    AppColorPalette.crimson => const Color(0xFFE06C75),
    AppColorPalette.jade => const Color(0xFF57B382),
  };
}

extension UpdateCheckIntervalInfo on UpdateCheckInterval {
  String get label => switch (this) {
    UpdateCheckInterval.every30m => 'Setiap 30 menit',
    UpdateCheckInterval.every1h => 'Setiap 1 jam',
    UpdateCheckInterval.every3h => 'Setiap 3 jam',
    UpdateCheckInterval.every6h => 'Setiap 6 jam',
    UpdateCheckInterval.every12h => 'Setiap 12 jam',
  };

  Duration get duration => switch (this) {
    UpdateCheckInterval.every30m => const Duration(minutes: 30),
    UpdateCheckInterval.every1h => const Duration(hours: 1),
    UpdateCheckInterval.every3h => const Duration(hours: 3),
    UpdateCheckInterval.every6h => const Duration(hours: 6),
    UpdateCheckInterval.every12h => const Duration(hours: 12),
  };
}
