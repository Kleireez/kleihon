import '../../core/utils/format_date.dart';
import '../../domain/entities/reading_progress.dart';

/// Chapter yang terbit dalam rentang ini diberi penanda "Baru".
const Duration newChapterWindow = Duration(days: 3);

/// "Selesai" atau "Halaman 4 / 10". Null jika tidak ada yang perlu ditampilkan.
String? progressLabel(ReadingProgress? progress) {
  if (progress == null) return null;
  if (progress.isCompleted) return 'Selesai';
  if (progress.pageCount <= 0) return null;
  return 'Halaman ${progress.pageIndex + 1} / ${progress.pageCount}';
}

/// True jika chapter baru saja terbit (lihat [newChapterWindow]).
bool isNewChapter(DateTime? published, {DateTime? now}) {
  if (published == null) return false;
  final current = now ?? DateTime.now();
  return current.difference(published) < newChapterWindow;
}

/// Teks kecil di bawah judul chapter: waktu terbit dan progres. Chapter yang
/// baru terbit memakai waktu relatif ("10 menit lalu", "1 jam lalu").
String? chapterSubtitle({
  DateTime? published,
  ReadingProgress? progress,
  DateTime? now,
}) {
  final parts = <String>[
    if (published != null) formatRelativeTime(published, now: now),
    ?progressLabel(progress),
  ];
  return parts.isEmpty ? null : parts.join(' • ');
}
