import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/errors/app_exception.dart';
import '../../data/sources/shinigami_source.dart';
import '../../data/sources/source_providers.dart';
import '../../domain/entities/comic.dart';
import '../../domain/entities/source_capability.dart';
import '../../domain/entities/source_results.dart';
import '../../shared/providers/active_source_provider.dart';
import '../../shared/providers/comic_providers.dart';
import '../../shared/providers/library_revision_provider.dart';
import '../../shared/widgets/comic_grid_tile.dart';
import 'home_providers.dart';

/// Bagian katalog khusus yang dibuka dari Home tanpa berpindah ke Explore.
enum HomeFeedSection {
  latest('Terbaru', 'Update komik terbaru'),
  popular('Populer', 'Komik paling populer'),
  recommended('Rekomendasi', 'Pilihan rekomendasi');

  const HomeFeedSection(this.title, this.subtitle);

  final String title;
  final String subtitle;

  static HomeFeedSection fromParam(String? value) {
    for (final section in values) {
      if (section.name == value) return section;
    }
    return HomeFeedSection.latest;
  }
}

class HomeFeedState {
  const HomeFeedState({
    this.items = const [],
    this.page = 0,
    this.hasNext = false,
    this.loading = false,
    this.loadingMore = false,
    this.unsupported = false,
    this.error,
    this.moreError,
  });

  final List<Comic> items;
  final int page;
  final bool hasNext;
  final bool loading;
  final bool loadingMore;
  final bool unsupported;
  final AppException? error;
  final AppException? moreError;

  HomeFeedState copyWith({
    List<Comic>? items,
    int? page,
    bool? hasNext,
    bool? loading,
    bool? loadingMore,
    bool? unsupported,
    AppException? error,
    AppException? moreError,
    bool clearError = false,
    bool clearMoreError = false,
  }) {
    return HomeFeedState(
      items: items ?? this.items,
      page: page ?? this.page,
      hasNext: hasNext ?? this.hasNext,
      loading: loading ?? this.loading,
      loadingMore: loadingMore ?? this.loadingMore,
      unsupported: unsupported ?? this.unsupported,
      error: clearError ? null : (error ?? this.error),
      moreError: clearMoreError ? null : (moreError ?? this.moreError),
    );
  }
}

final homeFeedControllerProvider = NotifierProvider.autoDispose
    .family<HomeFeedController, HomeFeedState, HomeFeedSection>(
      HomeFeedController.new,
    );

class HomeFeedController extends Notifier<HomeFeedState> {
  HomeFeedController(this.section);

  final HomeFeedSection section;
  int _generation = 0;
  bool _disposed = false;

  @override
  HomeFeedState build() {
    ref.onDispose(() => _disposed = true);
    final sourceId = ref.watch(activeSourceIdProvider);
    if (section == HomeFeedSection.latest &&
        ref.watch(sourceRegistryProvider).byId(sourceId) is ShinigamiSource) {
      ref.watch(shinigamiUpdateTabProvider);
    }
    ref.listen<int>(libraryRevisionProvider, (previous, next) => refresh());
    scheduleMicrotask(_loadFirst);
    return const HomeFeedState(loading: true);
  }

  Future<void> refresh() => _loadFirst();

  Future<void> loadMore() async {
    final current = state;
    if (_disposed ||
        current.loading ||
        current.loadingMore ||
        current.unsupported ||
        !current.hasNext ||
        current.error != null ||
        current.moreError != null) {
      return;
    }

    final generation = _generation;
    state = current.copyWith(loadingMore: true, clearMoreError: true);
    try {
      final result = await _fetchPage(current.page + 1);
      if (_disposed || generation != _generation) return;

      final known = {for (final comic in state.items) comic.id};
      final fresh = [
        for (final comic in result.items)
          if (!known.contains(comic.id)) comic,
      ];
      state = state.copyWith(
        items: [...state.items, ...fresh],
        page: current.page + 1,
        hasNext: result.hasNext,
        loadingMore: false,
      );
    } catch (e) {
      if (_disposed || generation != _generation) return;
      state = state.copyWith(
        loadingMore: false,
        moreError: _asAppException(e),
      );
    }
  }

  Future<void> retryLoadMore() {
    state = state.copyWith(clearMoreError: true);
    return loadMore();
  }

  Future<void> _loadFirst() async {
    if (_disposed) return;
    final generation = ++_generation;
    final sourceId = ref.read(activeSourceIdProvider);
    final repository = ref.read(comicRepositoryProvider);

    final requiredCapability = switch (section) {
      HomeFeedSection.latest => SourceCapability.latest,
      HomeFeedSection.popular => SourceCapability.popular,
      HomeFeedSection.recommended => SourceCapability.home,
    };

    if (!repository.supports(sourceId, requiredCapability)) {
      state = const HomeFeedState(unsupported: true);
      return;
    }

    state = state.copyWith(
      loading: true,
      loadingMore: false,
      unsupported: false,
      clearError: true,
      clearMoreError: true,
    );

    try {
      final result = await _fetchPage(1);
      if (_disposed || generation != _generation) return;
      state = state.copyWith(
        items: result.items,
        page: 1,
        hasNext: result.hasNext,
        loading: false,
      );
    } catch (e) {
      if (_disposed || generation != _generation) return;
      state = state.copyWith(
        items: const <Comic>[],
        page: 0,
        hasNext: false,
        loading: false,
        error: _asAppException(e),
      );
    }
  }

  Future<PagedResult<Comic>> _fetchPage(int page) async {
    final sourceId = ref.read(activeSourceIdProvider);
    switch (section) {
      case HomeFeedSection.latest:
        final source = ref.read(sourceRegistryProvider).byId(sourceId);
        if (source is ShinigamiSource) {
          final tab = ref.read(shinigamiUpdateTabProvider);
          return source.getLatestUpdates(page: page, tab: tab);
        }
        return ref.read(getLatestComicsProvider)(
          sourceId: sourceId,
          page: page,
        );
      case HomeFeedSection.popular:
        return ref.read(getPopularComicsProvider)(
          sourceId: sourceId,
          page: page,
        );
      case HomeFeedSection.recommended:
        final data = await ref.read(getHomeDataProvider)(sourceId: sourceId);
        return PagedResult(
          items: data.recommended ?? const <Comic>[],
          page: 1,
          hasNext: false,
        );
    }
  }

  AppException _asAppException(Object e) => e is AppException
      ? e
      : AppException(AppErrorType.unknown, debugMessage: e.toString());
}

/// Halaman daftar khusus (Terbaru / Populer / Rekomendasi) yang dibuka dari Home.
class HomeFeedPage extends ConsumerWidget {
  const HomeFeedPage({super.key, required this.section});

  final HomeFeedSection section;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(homeFeedControllerProvider(section));
    final controller = ref.read(homeFeedControllerProvider(section).notifier);
    final sourceId = ref.watch(activeSourceIdProvider);
    final source = ref.watch(sourceRegistryProvider).byId(sourceId);
    final sourceName = source?.name ?? sourceId;
    final showShinigamiTabs =
        section == HomeFeedSection.latest && source is ShinigamiSource;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 4,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(section.title, style: theme.textTheme.titleLarge),
            Text(
              '${section.subtitle} • $sourceName',
              style: theme.textTheme.labelSmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        bottom: showShinigamiTabs
            ? PreferredSize(
                preferredSize: const Size.fromHeight(48),
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: ShinigamiUpdateTabBar(
                    selected: ref.watch(shinigamiUpdateTabProvider),
                    onSelect: (tab) => ref
                        .read(shinigamiUpdateTabProvider.notifier)
                        .select(tab),
                  ),
                ),
              )
            : null,
      ),
      body: _buildBody(context, state, controller),
    );
  }

  Widget _buildBody(
    BuildContext context,
    HomeFeedState state,
    HomeFeedController controller,
  ) {
    if (state.unsupported) {
      return const _FeedMessage(
        icon: Icons.cloud_off_outlined,
        text: 'Tidak tersedia di sumber ini.',
      );
    }

    if (state.loading && state.items.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    final error = state.error;
    if (error != null && state.items.isEmpty) {
      return _FeedMessage(
        icon: Icons.error_outline_rounded,
        text: error.userMessage,
        actionLabel: 'Coba lagi',
        onAction: controller.refresh,
      );
    }

    if (state.items.isEmpty) {
      return const _FeedMessage(
        icon: Icons.auto_stories_outlined,
        text: 'Belum ada komik.',
      );
    }

    return RefreshIndicator(
      onRefresh: controller.refresh,
      child: NotificationListener<ScrollNotification>(
        onNotification: (notification) {
          if (notification.metrics.extentAfter < 600) controller.loadMore();
          return false;
        },
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              sliver: SliverGrid.builder(
                gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 140,
                  mainAxisSpacing: 14,
                  crossAxisSpacing: 10,
                  childAspectRatio: 0.54,
                ),
                itemCount: state.items.length,
                itemBuilder: (context, index) {
                  final comic = state.items[index];
                  return ComicGridTile(
                    comic: comic,
                    onTap: () => context.push(
                      AppRoutes.comic(comic.sourceId, comic.remoteId),
                    ),
                  );
                },
              ),
            ),
            SliverToBoxAdapter(
              child: _FeedFooter(state: state, controller: controller),
            ),
          ],
        ),
      ),
    );
  }
}

class ShinigamiUpdateTabBar extends StatelessWidget {
  const ShinigamiUpdateTabBar({
    super.key,
    required this.selected,
    required this.onSelect,
  });

  final ShinigamiUpdateTab selected;
  final ValueChanged<ShinigamiUpdateTab> onSelect;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 40,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: ShinigamiUpdateTab.values.length,
        separatorBuilder: (context, index) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final tab = ShinigamiUpdateTab.values[index];
          return ChoiceChip(
            showCheckmark: false,
            label: Text(tab.label),
            selected: tab == selected,
            onSelected: (_) => onSelect(tab),
          );
        },
      ),
    );
  }
}

class _FeedFooter extends StatelessWidget {
  const _FeedFooter({required this.state, required this.controller});

  final HomeFeedState state;
  final HomeFeedController controller;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (state.loadingMore) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 20),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    final moreError = state.moreError;
    if (moreError != null) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        child: Column(
          children: [
            Text(
              moreError.userMessage,
              textAlign: TextAlign.center,
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 6),
            TextButton(
              onPressed: controller.retryLoadMore,
              child: const Text('Coba lagi'),
            ),
          ],
        ),
      );
    }
    return const SizedBox(height: 24);
  }
}

class _FeedMessage extends StatelessWidget {
  const _FeedMessage({
    required this.icon,
    required this.text,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String text;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 40, color: scheme.onSurfaceVariant),
            const SizedBox(height: 12),
            Text(
              text,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            if (actionLabel != null) ...[
              const SizedBox(height: 12),
              FilledButton.tonal(
                onPressed: onAction,
                child: Text(actionLabel!),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
