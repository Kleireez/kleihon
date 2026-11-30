import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kleihon/data/database/app_database.dart' as db;
import 'package:kleihon/data/repositories/bookmark_repository_impl.dart';
import 'package:kleihon/data/repositories/comic_repository_impl.dart';
import 'package:kleihon/data/sources/source_registry.dart';
import 'package:kleihon/data/updates/chapter_update_checker.dart';
import 'package:kleihon/data/updates/update_notification_service.dart';
import 'package:kleihon/domain/entities/chapter.dart';
import 'package:kleihon/domain/entities/source_results.dart';

import '../helpers/fake_comic_source.dart';

void main() {
  late db.AppDatabase database;
  late List<Chapter> remoteChapters;
  late SourceRegistry registry;
  late ComicRepositoryImpl comics;
  late BookmarkRepositoryImpl bookmarks;

  Chapter makeChapter(String id, String title, double num) => Chapter(
    sourceId: 'online',
    comicRemoteId: 'k1',
    remoteId: id,
    title: title,
    chapterNumber: num,
    chapterUrl: 'https://example.test/k1/$id',
  );

  setUp(() {
    database = db.AppDatabase.forTesting(NativeDatabase.memory());
    remoteChapters = [];
    final source = FakeComicSource(
      'online',
      onChapters: (_, page) async =>
          PagedResult(items: remoteChapters, page: page, hasNext: false),
    );
    registry = SourceRegistry([source]);
    comics = ComicRepositoryImpl(registry, database: database);
    bookmarks = BookmarkRepositoryImpl(database, (_, _) async => null);
  });

  tearDown(() => database.close());

  test('melaporkan chapter baru hanya untuk komik yang diikuti', () async {
    remoteChapters = [makeChapter('c1', 'Chapter 1', 1)];

    // Simpan cache awal komik + chapter 1, lalu aktifkan Ikuti update.
    await comics.getComicDetail(sourceId: 'online', comicRemoteId: 'k1');
    await comics.getChapters(sourceId: 'online', comicRemoteId: 'k1', page: 1);
    await bookmarks.addBookmark(sourceId: 'online', comicRemoteId: 'k1');
    await bookmarks.setFollowUpdates(
      sourceId: 'online',
      comicRemoteId: 'k1',
      follow: true,
    );

    // Chapter 2 dan 3 terbit.
    remoteChapters = [
      makeChapter('c1', 'Chapter 1', 1),
      makeChapter('c2', 'Chapter 2', 2),
      makeChapter('c3', 'Chapter 3', 3),
    ];

    final checker = ChapterUpdateChecker(database, registry);
    final first = await checker.check();
    expect(first, hasLength(1));
    expect(first.single.comicTitle, 'Judul k1');
    expect(first.single.newChapters.map((c) => c.remoteId), ['c2', 'c3']);
    expect(
      chapterUpdateMessage(first.single),
      '2 chapter baru • Chapter 2 – Chapter 3',
    );

    // Pengecekan kedua tidak mengulang notifikasi chapter yang sama.
    final second = await checker.check();
    expect(second, isEmpty);
  });

  test('tanpa cache chapter sebelumnya: jadikan patokan tanpa notif', () async {
    remoteChapters = [makeChapter('c1', 'Chapter 1', 1)];

    await comics.getComicDetail(sourceId: 'online', comicRemoteId: 'k1');
    await bookmarks.addBookmark(sourceId: 'online', comicRemoteId: 'k1');
    await bookmarks.setFollowUpdates(
      sourceId: 'online',
      comicRemoteId: 'k1',
      follow: true,
    );

    final checker = ChapterUpdateChecker(database, registry);
    expect(await checker.check(), isEmpty);

    // Berikutnya baru terdeteksi saat chapter 2 masuk.
    remoteChapters = [
      makeChapter('c1', 'Chapter 1', 1),
      makeChapter('c2', 'Chapter 2', 2),
    ];

    final next = await checker.check();
    expect(next, hasLength(1));
    expect(chapterUpdateMessage(next.single), 'Chapter 2 sudah rilis');
  });

  test('komik yang tidak mengaktifkan Ikuti update dilewati', () async {
    remoteChapters = [makeChapter('c1', 'Chapter 1', 1)];

    await comics.getComicDetail(sourceId: 'online', comicRemoteId: 'k1');
    await comics.getChapters(sourceId: 'online', comicRemoteId: 'k1', page: 1);
    await bookmarks.addBookmark(sourceId: 'online', comicRemoteId: 'k1');

    remoteChapters = [
      makeChapter('c1', 'Chapter 1', 1),
      makeChapter('c2', 'Chapter 2', 2),
    ];

    expect(await ChapterUpdateChecker(database, registry).check(), isEmpty);
  });

  test('payload notifikasi bolak-balik ke rute detail komik', () {
    final payload = encodeNotificationPayload(
      sourceId: 'mangadex',
      comicRemoteId: 'abc-123',
    );
    expect(parseNotificationRoute(payload), '/comic/mangadex/abc-123');
    expect(parseNotificationRoute(null), isNull);
    expect(parseNotificationRoute('rusak'), isNull);
    expect(
      notificationIdFor('mangadex', 'abc-123'),
      notificationIdFor('mangadex', 'abc-123'),
    );
  });
}
