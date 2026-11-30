import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:kleihon/app/routes.dart';
import 'package:kleihon/core/errors/app_exception.dart';
import 'package:kleihon/domain/entities/source_capability.dart';
import 'package:kleihon/domain/entities/source_results.dart';
import 'package:kleihon/features/home/home_feed_page.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/fake_comic_source.dart';
import '../helpers/test_app.dart';

GoRouter _feedRouter(HomeFeedSection section) => GoRouter(
  initialLocation: AppRoutes.homeFeed(section.name),
  routes: [
    GoRoute(
      path: AppRoutes.homeFeedPattern,
      builder: (c, s) => HomeFeedPage(
        section: HomeFeedSection.fromParam(s.pathParameters['section']),
      ),
    ),
    GoRoute(
      path: AppRoutes.comicPattern,
      builder: (c, s) => marker(
        'DETAIL ${s.pathParameters['sourceId']}/${s.pathParameters['comicId']}',
      ),
    ),
  ],
);

void main() {
  testWidgets('halaman Terbaru memuat daftar khusus terbaru dan paginasi halaman berikutnya', (
    tester,
  ) async {
    useTallScreen(tester);
    final requestedPages = <int>[];
    final source = FakeComicSource(
      'shinigami',
      capabilities: {SourceCapability.latest},
      onLatest: (page) async {
        requestedPages.add(page);
        if (page == 1) {
          return PagedResult(
            items: [
              for (var i = 1; i <= 15; i++) testComic('shinigami', 'l$i'),
            ],
            page: 1,
            hasNext: true,
          );
        }
        return PagedResult(
          items: [testComic('shinigami', 'l16')],
          page: 2,
          hasNext: false,
        );
      },
    );

    await tester.pumpWidget(
      testApp(
        source: source,
        router: _feedRouter(HomeFeedSection.latest),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Terbaru'), findsOneWidget);
    expect(find.text('Judul l1'), findsOneWidget);
    expect(requestedPages, [1]);

    // Gulir ke bawah untuk memuat halaman 2.
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -1600));
    await tester.pumpAndSettle();

    expect(requestedPages, [1, 2]);
    expect(find.text('Judul l16'), findsOneWidget);

    await tester.tap(find.text('Judul l16'));
    await tester.pumpAndSettle();
    expect(find.text('DETAIL shinigami/l16'), findsOneWidget);
  });

  testWidgets('halaman Populer memuat daftar populer dan bisa coba lagi saat error', (
    tester,
  ) async {
    useTallScreen(tester);
    var fail = true;
    final source = FakeComicSource(
      'shinigami',
      capabilities: {SourceCapability.popular},
      onPopular: (page) async {
        if (fail) throw const AppException(AppErrorType.server);
        return PagedResult(
          items: [testComic('shinigami', 'p1', 'Nano Machine')],
          page: page,
          hasNext: false,
        );
      },
    );

    await tester.pumpWidget(
      testApp(
        source: source,
        router: _feedRouter(HomeFeedSection.popular),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.text(const AppException(AppErrorType.server).userMessage),
      findsOneWidget,
    );

    fail = false;
    await tester.tap(find.text('Coba lagi'));
    await tester.pumpAndSettle();

    expect(find.text('Populer'), findsOneWidget);
    expect(find.text('Nano Machine'), findsOneWidget);
  });
}
