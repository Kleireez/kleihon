import 'package:flutter_test/flutter_test.dart';
import 'package:kleihon/domain/entities/reading_progress.dart';
import 'package:kleihon/features/comic_detail/progress_labels.dart';

ReadingProgress progress({required int page, required int count}) =>
    ReadingProgress(
      sourceId: 's',
      comicRemoteId: 'k',
      chapterRemoteId: 'c',
      pageIndex: page,
      pageCount: count,
      scrollOffset: 0,
      aspects: const [],
      updatedAt: DateTime(2026, 11, 21),
    );

void main() {
  group('progressLabel', () {
    test('tanpa progres tidak ada label', () {
      expect(progressLabel(null), isNull);
    });

    test('sedang dibaca menampilkan halaman mulai dari 1', () {
      expect(progressLabel(progress(page: 3, count: 10)), 'Halaman 4 / 10');
    });

    test('halaman terakhir berarti selesai', () {
      expect(progressLabel(progress(page: 9, count: 10)), 'Selesai');
    });

    test('jumlah halaman tidak diketahui tidak ada label', () {
      expect(progressLabel(progress(page: 3, count: 0)), isNull);
    });
  });

  group('isNewChapter', () {
    final now = DateTime(2026, 11, 30, 12, 0);

    test('true dalam rentang 3 hari terakhir', () {
      expect(
        isNewChapter(now.subtract(const Duration(minutes: 10)), now: now),
        isTrue,
      );
      expect(
        isNewChapter(now.subtract(const Duration(days: 2)), now: now),
        isTrue,
      );
    });

    test('false untuk chapter lama atau tanpa tanggal', () {
      expect(
        isNewChapter(now.subtract(const Duration(days: 3)), now: now),
        isFalse,
      );
      expect(isNewChapter(null, now: now), isFalse);
    });
  });

  group('chapterSubtitle', () {
    final now = DateTime(2026, 11, 30, 12, 0);

    test('menggabungkan tanggal lama dan progres', () {
      expect(
        chapterSubtitle(
          published: DateTime(2026, 11, 5),
          progress: progress(page: 3, count: 10),
          now: now,
        ),
        '05/11/2026 • Halaman 4 / 10',
      );
    });

    test('chapter baru memakai waktu relatif', () {
      expect(
        chapterSubtitle(
          published: now.subtract(const Duration(minutes: 10)),
          now: now,
        ),
        '10 menit lalu',
      );
      expect(
        chapterSubtitle(
          published: now.subtract(const Duration(hours: 1)),
          progress: progress(page: 3, count: 10),
          now: now,
        ),
        '1 jam lalu • Halaman 4 / 10',
      );
    });

    test('hanya tanggal, hanya progres, atau tidak ada', () {
      expect(
        chapterSubtitle(published: DateTime(2026, 11, 5), now: now),
        '05/11/2026',
      );
      expect(
        chapterSubtitle(progress: progress(page: 9, count: 10), now: now),
        'Selesai',
      );
      expect(chapterSubtitle(now: now), isNull);
    });
  });
}
