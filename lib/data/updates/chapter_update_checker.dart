import 'package:drift/drift.dart' show innerJoin;

import '../../core/utils/app_logger.dart';
import '../../domain/entities/chapter.dart';
import '../../domain/usecases/comic_usecases.dart';
import '../database/app_database.dart' as db;
import '../local/local_library_layout.dart';
import '../repositories/comic_repository_impl.dart';
import '../sources/source_registry.dart';

/// Chapter baru yang ditemukan pada satu komik.
class ChapterUpdate {
  const ChapterUpdate({
    required this.sourceId,
    required this.comicRemoteId,
    required this.comicTitle,
    required this.newChapters,
  });

  final String sourceId;
  final String comicRemoteId;
  final String comicTitle;

  /// Urutan baca (paling awal ke terbaru).
  final List<Chapter> newChapters;
}

/// Memeriksa komik di Library yang "Ikuti update"-nya aktif, lalu
/// membandingkan daftar chapter terbaru dengan yang sudah tersimpan.
///
/// Dipakai di aplikasi (tombol "Periksa sekarang") maupun di proses latar
/// belakang, jadi tidak bergantung pada Riverpod.
class ChapterUpdateChecker {
  ChapterUpdateChecker(this._db, SourceRegistry registry)
    : _getChapters = GetAllChapters(
        ComicRepositoryImpl(registry, database: _db),
      );

  final db.AppDatabase _db;
  final GetAllChapters _getChapters;

  Future<List<ChapterUpdate>> check() async {
    final query = _db.select(_db.bookmarks).join([
      innerJoin(_db.comics, _db.comics.id.equalsExp(_db.bookmarks.comicId)),
    ])..where(_db.bookmarks.followUpdates.equals(true));

    final rows = await query.get();
    final updates = <ChapterUpdate>[];

    for (final row in rows) {
      final comic = row.readTable(_db.comics);
      if (comic.sourceId == localSourceId) continue;

      try {
        final update = await _checkComic(comic);
        if (update != null) updates.add(update);
      } catch (e, s) {
        // Satu komik gagal tidak menghentikan pemeriksaan komik lain.
        appLogger.w(
          'Gagal memeriksa update ${comic.id}',
          error: e,
          stackTrace: s,
        );
      }
    }
    return updates;
  }

  Future<ChapterUpdate?> _checkComic(db.Comic comic) async {
    final known =
        await (_db.selectOnly(_db.chapters)
              ..addColumns([_db.chapters.id])
              ..where(_db.chapters.comicId.equals(comic.id)))
            .map((row) => row.read(_db.chapters.id)!)
            .get();
    final knownIds = known.toSet();

    // Repository otomatis menyimpan daftar chapter terbaru ke database,
    // jadi chapter yang sama tidak akan dilaporkan dua kali.
    final chapters = await _getChapters(
      sourceId: comic.sourceId,
      comicRemoteId: comic.remoteId,
    );

    // Belum pernah ada daftar chapter tersimpan: jadikan patokan saja,
    // supaya tidak mengirim notifikasi untuk semua chapter lama.
    if (knownIds.isEmpty) return null;

    final fresh = [
      for (final chapter in chapters)
        if (!knownIds.contains(chapter.id)) chapter,
    ];
    if (fresh.isEmpty) return null;

    return ChapterUpdate(
      sourceId: comic.sourceId,
      comicRemoteId: comic.remoteId,
      comicTitle: comic.title,
      newChapters: fresh,
    );
  }
}

/// Teks notifikasi untuk satu komik, misalnya "Chapter 120 sudah rilis"
/// atau "3 chapter baru • Chapter 118 – Chapter 120".
String chapterUpdateMessage(ChapterUpdate update) {
  final chapters = update.newChapters;
  if (chapters.length == 1) return '${chapters.first.title} sudah rilis';
  return '${chapters.length} chapter baru • '
      '${chapters.first.title} – ${chapters.last.title}';
}
