import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kleihon/core/errors/app_exception.dart';
import 'package:kleihon/core/network/dio_client.dart';
import 'package:kleihon/data/sources/comic_source.dart';
import 'package:kleihon/data/sources/shinigami_source.dart';

typedef _Responder = ResponseBody Function(RequestOptions options);

class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this.handler);

  final _Responder handler;
  final List<RequestOptions> requests = [];

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return handler(options);
  }
}

ResponseBody _json(Object body, {int status = 200}) {
  return ResponseBody.fromString(
    jsonEncode(body),
    status,
    headers: {
      Headers.contentTypeHeader: ['application/json'],
    },
  );
}

void main() {
  test(
    'kapabilitas Shinigami mencakup home, latest, popular, search, genres, dan comicsByGenre',
    () {
      final source = ShinigamiSource();
      expect(source.id, shinigamiSourceId);
      expect(source.name, 'Shinigami');
      expect(source.supports(SourceCapability.home), isTrue);
      expect(source.supports(SourceCapability.latest), isTrue);
      expect(source.supports(SourceCapability.popular), isTrue);
      expect(source.supports(SourceCapability.search), isTrue);
      expect(source.supports(SourceCapability.genres), isTrue);
      expect(source.supports(SourceCapability.comicsByGenre), isTrue);
    },
  );

  test(
    'getPopular, getLatest, dan search memetakan cover terbaru, status, taxonomy, dan has_next',
    () async {
      final client = DioClient(baseUrl: 'https://api.shinigami.io/v1');
      final adapter = _FakeAdapter((options) {
        return _json({
          'retcode': 0,
          'meta': {'has_next': true, 'limit': 20, 'offset': 0},
          'data': [
            {
              'manga_id': 'm1',
              'title': 'Demonic Emperor',
              'alternative_title': 'Magic Emperor | Demonic Emperor | Mo Huang',
              'description': 'Sinopsis Demonic Emperor.',
              'status': 1,
              'cover_image_url': 'https://cdn.shinigami.gg/latest-cover.jpg',
              'cover_portrait_url': 'https://cdn.shinigami.gg/old-portrait.jpg',
              'user_rate': 8.6,
              'country_id': 'CN',
              'latest_chapter_time': '2026-11-29T00:16:56Z',
              'taxonomy': {
                'Author': [
                  {'name': 'Wuer Manhua', 'slug': 'wuer-manhua'},
                ],
                'Artist': [
                  {'name': 'Ye Xiao', 'slug': 'ye-xiao'},
                ],
                'Format': [
                  {'name': 'Manhua', 'slug': 'manhua'},
                ],
                'Genre': [
                  {'name': 'Action', 'slug': 'action'},
                  {'name': 'Fantasy', 'slug': 'fantasy'},
                ],
              },
            },
            {
              'manga_id': 'm2',
              'title': 'The Greatest Estate Developer',
              'status': 2,
              'cover_image_url': '',
              'cover_portrait_url': 'https://cdn.shinigami.gg/fallback-portrait.jpg',
              'country_id': 'KR',
            },
            {
              'manga_id': 'm3',
              'title': 'Mercenary Enrollment',
              'status': 3,
              'country_id': 'KR',
            },
          ],
        });
      });
      client.dio.httpClientAdapter = adapter;

      final source = ShinigamiSource(client: client);
      final popular = await source.getPopular(1);
      expect(popular.hasNext, isTrue);
      expect(popular.items, hasLength(3));

      final first = popular.items[0];
      expect(first.remoteId, 'm1');
      expect(first.title, 'Demonic Emperor');
      expect(first.coverUrl, 'https://cdn.shinigami.gg/latest-cover.jpg');
      expect(first.status, 'Berjalan');
      expect(first.type, 'Manhua');
      expect(first.author, 'Wuer Manhua');
      expect(first.artist, 'Ye Xiao');
      expect(first.genres, ['Action', 'Fantasy']);
      expect(first.alternativeTitles, ['Magic Emperor', 'Mo Huang']);
      expect(first.rating, 8.6);
      expect(first.sourceUrl, 'https://s1.shinigami.mx/series/m1');

      // Fallback ke cover_portrait_url saat cover_image_url kosong.
      expect(
        popular.items[1].coverUrl,
        'https://cdn.shinigami.gg/fallback-portrait.jpg',
      );
      expect(popular.items[1].status, 'Tamat');
      expect(popular.items[1].type, 'Manhwa');

      expect(popular.items[2].status, 'Hiatus');

      expect(adapter.requests.first.queryParameters['sort'], 'popularity');
      expect(adapter.requests.first.queryParameters['limit'], 20);
      expect(adapter.requests.first.queryParameters['offset'], 0);
      expect(
        adapter.requests.first.headers['Referer'],
        'https://s1.shinigami.mx/',
      );

      await source.getLatest(2);
      expect(adapter.requests.last.queryParameters['sort'], 'latest');
      expect(adapter.requests.last.queryParameters['sort_order'], 'desc');
      expect(adapter.requests.last.queryParameters['is_update'], true);
      expect(adapter.requests.last.queryParameters['offset'], 20);
      expect(adapter.requests.last.queryParameters['page'], 2);

      await source.getLatestUpdates(tab: ShinigamiUpdateTab.project);
      expect(adapter.requests.last.queryParameters['type'], 'project');
      expect(adapter.requests.last.queryParameters['is_update'], true);
      expect(adapter.requests.last.queryParameters['sort'], 'latest');
      expect(adapter.requests.last.queryParameters['sort_order'], 'desc');
      expect(adapter.requests.last.queryParameters.containsKey('format'), isFalse);

      await source.getLatestUpdates(tab: ShinigamiUpdateTab.manhwa);
      expect(adapter.requests.last.queryParameters['type'], 'mirror');
      expect(adapter.requests.last.queryParameters['format'], 'manhwa');
      expect(adapter.requests.last.queryParameters['is_update'], true);

      await source.getLatestUpdates(tab: ShinigamiUpdateTab.all);
      expect(adapter.requests.last.queryParameters.containsKey('type'), isFalse);
      expect(adapter.requests.last.queryParameters['is_update'], true);

      await source.search('nano machine', 1);
      expect(adapter.requests.last.queryParameters['q'], 'nano machine');
    },
  );

  test(
    'getGenres, getComicsByGenre, getHome, dan getComicDetail bekerja sesuai endpoint',
    () async {
      final client = DioClient(baseUrl: 'https://api.shinigami.io/v1');
      final adapter = _FakeAdapter((options) {
        if (options.path == '/taxonomy/list') {
          return _json({
            'retcode': 0,
            'data': [
              {'taxonomy_id': 16, 'slug': 'romance', 'name': 'Romance'},
              {'taxonomy_id': 25, 'slug': 'action', 'name': 'Action'},
            ],
          });
        }
        if (options.path == '/manga/detail/m1') {
          return _json({
            'retcode': 0,
            'data': {
              'manga_id': 'm1',
              'title': 'Eleceed',
              'status': 1,
              'cover_portrait_url': 'https://cdn.shinigami.gg/eleceed.jpg',
            },
          });
        }
        return _json({
          'retcode': 0,
          'meta': {'has_next': false},
          'data': [
            {
              'manga_id': 'm1',
              'title': 'Eleceed',
              'status': 1,
            },
          ],
        });
      });
      client.dio.httpClientAdapter = adapter;

      final source = ShinigamiSource(client: client);
      final genres = await source.getGenres();
      expect(genres.map((g) => g.id), ['action', 'romance']);
      expect(genres.map((g) => g.name), ['Action', 'Romance']);

      final byGenre = await source.getComicsByGenre('action', 1);
      expect(byGenre.items.single.title, 'Eleceed');
      expect(adapter.requests.last.queryParameters['genre'], 'action');

      final home = await source.getHome();
      expect(home.recommended?.single.title, 'Eleceed');
      expect(adapter.requests.last.queryParameters['sort'], 'rating');

      final detail = await source.getComicDetail('m1');
      expect(detail.title, 'Eleceed');
      expect(detail.coverUrl, 'https://cdn.shinigami.gg/eleceed.jpg');
    },
  );

  test('getChapters mendukung cursor pagination berurutan', () async {
    final client = DioClient(baseUrl: 'https://api.shinigami.io/v1');
    final adapter = _FakeAdapter((options) {
      final cursor = options.queryParameters['cursor'];
      if (cursor == null) {
        return _json({
          'retcode': 0,
          'meta': {'has_next': true, 'next_cursor': 'cur_page_2'},
          'data': [
            {
              'chapter_id': 'c1',
              'chapter_number': 1,
              'chapter_title': '',
              'release_date': '2026-11-01T00:00:00Z',
            },
            {
              'chapter_id': 'c2',
              'chapter_number': 2.5,
              'chapter_title': 'Bonus',
              'release_date': '2026-11-02T00:00:00Z',
            },
          ],
        });
      }
      if (cursor == 'cur_page_2') {
        return _json({
          'retcode': 0,
          'meta': {'has_next': false, 'next_cursor': null},
          'data': [
            {
              'chapter_id': 'c3',
              'chapter_number': 3,
              'chapter_title': 'Lanjutan',
              'release_date': '2026-11-03T00:00:00Z',
            },
          ],
        });
      }
      return _json({'retcode': 0, 'meta': {'has_next': false}, 'data': []});
    });
    client.dio.httpClientAdapter = adapter;

    final source = ShinigamiSource(client: client);
    final page1 = await source.getChapters('m1', 1);
    expect(page1.hasNext, isTrue);
    expect(page1.items.map((c) => c.title), ['Ch. 1', 'Ch. 2.5 - Bonus']);
    expect(page1.items.first.chapterUrl, 'https://s1.shinigami.mx/chapter/c1');

    final page2 = await source.getChapters('m1', 2);
    expect(page2.hasNext, isFalse);
    expect(page2.items.single.remoteId, 'c3');
    expect(page2.items.single.title, 'Ch. 3 - Lanjutan');
    expect(adapter.requests.last.queryParameters['cursor'], 'cur_page_2');
    expect(adapter.requests.last.queryParameters['sort_order'], 'asc');
  });

  test(
    'getChapterDetail dan getChapterPages memetakan dims, prev/next chapter, dan imageHeaders',
    () async {
      final client = DioClient(baseUrl: 'https://api.shinigami.io/v1');
      client.dio.httpClientAdapter = _FakeAdapter((options) {
        return _json({
          'retcode': 0,
          'data': {
            'chapter_id': 'ch942',
            'manga_id': 'm1',
            'chapter_number': 942,
            'chapter_title': 'Pertarungan',
            'prev_chapter_id': 'ch941',
            'prev_chapter_number': 941,
            'next_chapter_id': null,
            'next_chapter_number': null,
            'base_url': 'https://cdn.shinigami.gg',
            'chapter': {
              'path': '/chapter/manga_m1/chapter_ch942/',
              'data': ['page-1.jpg', 'page-2.jpg', 'page-3.png'],
              'dims': [
                [800, 1200],
                [800, 10000],
              ],
            },
          },
        });
      });

      final source = ShinigamiSource(client: client);
      final detail = await source.getChapterDetail('ch942');
      expect(detail.chapterId, 'ch942');
      expect(detail.mangaId, 'm1');
      expect(detail.chapterNumber, 942);
      expect(detail.chapterTitle, 'Pertarungan');
      expect(detail.prevChapterId, 'ch941');
      expect(detail.prevChapterNumber, 941);
      expect(detail.nextChapterId, isNull);

      expect(detail.pages, hasLength(3));
      expect(
        detail.pages[0].imageUrl,
        'https://cdn.shinigami.gg/chapter/manga_m1/chapter_ch942/page-1.jpg',
      );
      expect(detail.pages[0].width, 800);
      expect(detail.pages[0].height, 1200);
      expect(detail.pages[0].aspectRatio, closeTo(800 / 1200, 0.0001));
      expect(detail.pages[0].heightRatio, closeTo(1.5, 0.0001));
      expect(detail.pages[0].headers, ShinigamiSource.imageHeaders);

      expect(detail.pages[1].heightRatio, closeTo(12.5, 0.0001));

      // Halaman ke-3 tidak memiliki entry di dims: width/height tetap null.
      expect(detail.pages[2].width, isNull);
      expect(detail.pages[2].height, isNull);
      expect(detail.pages[2].heightRatio, isNull);

      final pages = await source.getChapterPages('ch942');
      expect(pages, hasLength(3));
      expect(pages.first.imageUrl, detail.pages.first.imageUrl);
    },
  );

  test('respons 403 dipetakan ke accessDenied dan respons rusak ke parsing', () async {
    final client = DioClient(baseUrl: 'https://api.shinigami.io/v1');
    var returnBroken = false;
    client.dio.httpClientAdapter = _FakeAdapter((options) {
      if (returnBroken) {
        return _json({'retcode': 0, 'data': 'not-a-list'});
      }
      return _json({'message': 'forbidden'}, status: 403);
    });

    final source = ShinigamiSource(client: client);
    await expectLater(
      source.getLatest(1),
      throwsA(
        isA<AppException>().having(
          (e) => e.type,
          'type',
          AppErrorType.accessDenied,
        ),
      ),
    );

    returnBroken = true;
    await expectLater(
      source.getLatest(1),
      throwsA(
        isA<AppException>().having(
          (e) => e.type,
          'type',
          AppErrorType.parsing,
        ),
      ),
    );
  });
}
