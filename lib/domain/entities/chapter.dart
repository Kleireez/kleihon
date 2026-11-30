import 'entity_id.dart';

class Chapter {
  const Chapter({
    required this.sourceId,
    required this.comicRemoteId,
    required this.remoteId,
    required this.title,
    required this.chapterUrl,
    this.chapterNumber,
    this.publishedAt,
  });

  final String sourceId;
  final String comicRemoteId;
  final String remoteId;
  final String title;
  final String chapterUrl;
  final double? chapterNumber;
  final DateTime? publishedAt;

  String get id => makeEntityId(sourceId, remoteId);
  String get comicId => makeEntityId(sourceId, comicRemoteId);
}

class ChapterPage {
  const ChapterPage({
    required this.index,
    required this.imageUrl,
    this.width,
    this.height,
    this.headers,
  });

  final int index;
  final String imageUrl;

  /// Lebar dan tinggi asli panel (jika disediakan oleh sumber).
  final int? width;
  final int? height;

  /// Header HTTP tambahan untuk memuat gambar (misalnya Referer/Origin).
  final Map<String, String>? headers;

  /// Rasio lebar / tinggi (cocok untuk widget `AspectRatio`).
  double? get aspectRatio {
    final w = width;
    final h = height;
    if (w == null || h == null || w <= 0 || h <= 0) return null;
    return w / h;
  }

  /// Rasio tinggi / lebar yang dipakai reader vertikal agar placeholder
  /// anti-lompat sebelum gambar selesai dimuat.
  double? get heightRatio {
    final w = width;
    final h = height;
    if (w == null || h == null || w <= 0 || h <= 0) return null;
    return h / w;
  }
}
