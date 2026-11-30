import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../features/comic_detail/comic_detail_page.dart';
import '../features/comic_detail/cover_picker_page.dart';
import '../features/explore/explore_page.dart';
import '../features/history/history_page.dart';
import '../features/home/home_feed_page.dart';
import '../features/home/home_page.dart';
import '../features/library/library_page.dart';
import '../features/reader/reader_page.dart';
import '../features/settings/settings_page.dart';
import 'routes.dart';
import 'shell/main_shell.dart';

final _rootNavigatorKey = GlobalKey<NavigatorState>();

final routerProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    navigatorKey: _rootNavigatorKey,
    initialLocation: AppRoutes.home,
    routes: [
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) =>
            MainShell(navigationShell: navigationShell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.home,
                builder: (c, s) => const HomePage(),
                routes: [
                  GoRoute(
                    path: 'feed/:section',
                    builder: (c, s) => HomeFeedPage(
                      section: HomeFeedSection.fromParam(
                        s.pathParameters['section'],
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.explore,
                builder: (c, s) => const ExplorePage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.library,
                builder: (c, s) => const LibraryPage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.history,
                builder: (c, s) => const HistoryPage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.settings,
                builder: (c, s) => const SettingsPage(),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: AppRoutes.comicPattern,
        parentNavigatorKey: _rootNavigatorKey,
        builder: (c, s) => ComicDetailPage(
          sourceId: s.pathParameters['sourceId']!,
          comicId: s.pathParameters['comicId']!,
        ),
      ),
      GoRoute(
        path: AppRoutes.coverPickerPattern,
        parentNavigatorKey: _rootNavigatorKey,
        builder: (c, s) => CoverPickerPage(
          sourceId: s.pathParameters['sourceId']!,
          comicId: s.pathParameters['comicId']!,
        ),
      ),
      GoRoute(
        path: AppRoutes.readerPattern,
        parentNavigatorKey: _rootNavigatorKey,
        builder: (c, s) => ReaderPage(
          sourceId: s.pathParameters['sourceId']!,
          comicId: s.pathParameters['comicId']!,
          chapterId: s.pathParameters['chapterId']!,
        ),
      ),
    ],
  );
});
