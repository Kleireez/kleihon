import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../local/local_providers.dart';
import 'doujindesu_source.dart';
import 'mangadex_source.dart';
import 'shinigami_source.dart';
import 'source_registry.dart';

final mangaDexSourceProvider = Provider<MangaDexSource>(
  (ref) => MangaDexSource(),
);

final shinigamiSourceProvider = Provider<ShinigamiSource>(
  (ref) => ShinigamiSource(),
);

final doujindesuSourceProvider = Provider<DoujindesuSource>(
  (ref) => DoujindesuSource(),
);

/// Sumber yang terdaftar (lokal dan sumber online yang dapat diakses).
final sourceRegistryProvider = Provider<SourceRegistry>((ref) {
  return SourceRegistry([
    ref.watch(localComicSourceProvider),
    ref.watch(mangaDexSourceProvider),
    ref.watch(shinigamiSourceProvider),
    ref.watch(doujindesuSourceProvider),
  ]);
});