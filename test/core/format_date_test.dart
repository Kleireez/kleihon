import 'package:flutter_test/flutter_test.dart';
import 'package:kleihon/core/utils/format_date.dart';

void main() {
  test('format dd/MM/yyyy dengan nol di depan', () {
    expect(formatShortDate(DateTime(2026, 11, 5)), '05/11/2026');
    expect(formatShortDate(DateTime(2027, 1, 20)), '20/01/2027');
  });

  test('jam HH:mm dengan nol di depan', () {
    expect(formatTimeOfDay(DateTime(2026, 11, 5, 9, 7)), '09:07');
    expect(formatTimeOfDay(DateTime(2026, 11, 5, 23, 45)), '23:45');
  });

  group('formatRelativeTime', () {
    final now = DateTime(2026, 11, 30, 12, 0);

    test('kurang dari 1 menit atau di masa depan menampilkan Baru saja', () {
      expect(
        formatRelativeTime(now.subtract(const Duration(seconds: 30)), now: now),
        'Baru saja',
      );
      expect(
        formatRelativeTime(now.add(const Duration(minutes: 2)), now: now),
        'Baru saja',
      );
    });

    test('menit, jam, dan hari lalu', () {
      expect(
        formatRelativeTime(now.subtract(const Duration(minutes: 10)), now: now),
        '10 menit lalu',
      );
      expect(
        formatRelativeTime(now.subtract(const Duration(hours: 1)), now: now),
        '1 jam lalu',
      );
      expect(
        formatRelativeTime(now.subtract(const Duration(days: 3)), now: now),
        '3 hari lalu',
      );
    });

    test('7 hari atau lebih kembali ke tanggal singkat', () {
      expect(
        formatRelativeTime(now.subtract(const Duration(days: 7)), now: now),
        '23/11/2026',
      );
      expect(formatRelativeTime(DateTime(2026, 11, 5), now: now), '05/11/2026');
    });
  });
}
