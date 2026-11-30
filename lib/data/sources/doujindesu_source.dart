import 'dart:convert';

import 'package:dio/dio.dart';

import '../../core/constants/app_info.dart';
import '../../core/errors/app_exception.dart';
import '../../core/network/dio_client.dart';
import '../../domain/entities/chapter.dart';
import '../../domain/entities/comic.dart';
import '../../domain/entities/source_results.dart';
import 'comic_source.dart';

const String doujindesuSourceId = 'doujindesu';

/// Sumber komik online untuk Doujindesu (`https://doujin.desu.xxx/api`).
class DoujindesuSource extends ComicSource {
  DoujindesuSource({DioClient? client})
    : _client = client ?? DioClient(baseUrl: _apiBaseUrl);

  static const String _siteBaseUrl = 'https://doujin.desu.xxx';
  static const String _apiBaseUrl = '$_siteBaseUrl/api';
  static const String _appSecret = 'dfdf72051dbfdc7d76889ebd31324e74';
  static const String _decryptSalt =
      'doujindesu-scrapers-cannot-read-this-super-secret-salt-2026-v2';
  static const int _hourMs = 3600000;
  static const int _pageSize = 24;

  /// Header yang dibutuhkan untuk memuat cover & panel dari CDN Doujindesu.
  static const Map<String, String> imageHeaders = {
    'Referer': '$_siteBaseUrl/',
    'Origin': _siteBaseUrl,
  };

  final DioClient _client;

  Options get _requestOptions => Options(
    headers: const {
      'Accept': 'application/json',
      'User-Agent': 'KleiHon/$appVersion',
      'Referer': '$_siteBaseUrl/',
      'Origin': _siteBaseUrl,
      'X-App-Secret': _appSecret,
    },
  );

  @override
  String get id => doujindesuSourceId;

  @override
  String get name => 'Doujindesu';

  @override
  Set<SourceCapability> get capabilities => const {
    SourceCapability.home,
    SourceCapability.latest,
    SourceCapability.popular,
    SourceCapability.search,
    SourceCapability.genres,
    SourceCapability.comicsByGenre,
  };

  @override
  Future<HomeData> getHome() async {
    final recommended = await _fetchMangaList(
      page: 1,
      limit: 12,
      sort: 'rating',
    );
    return HomeData(recommended: recommended.items);
  }

  @override
  Future<PagedResult<Comic>> getLatest(int page) => _fetchMangaList(
    page: page,
    sort: 'latest_chapter',
  );

  @override
  Future<PagedResult<Comic>> getPopular(int page) => _fetchMangaList(
    page: page,
    sort: 'rating',
  );

  @override
  Future<PagedResult<Comic>> search(String query, int page) => _fetchMangaList(
    page: page,
    search: query,
    sort: 'newest',
  );

  @override
  Future<List<Genre>> getGenres() async {
    final response = await _client.get<dynamic>(
      '/genres',
      options: _requestOptions,
    );
    final raw = _unwrapResponse(response.data);
    if (raw is! List) {
      throw const AppException(
        AppErrorType.parsing,
        debugMessage: 'Respons daftar genre Doujindesu tidak valid',
      );
    }

    final genres = <Genre>[];
    for (final entry in raw) {
      if (entry is! Map) continue;
      final slug = (entry['slug'] ?? '').toString().trim();
      final name = (entry['name'] ?? '').toString().trim();
      if (slug.isNotEmpty && name.isNotEmpty) {
        genres.add(Genre(id: slug, name: name));
      }
    }
    genres.sort((a, b) => a.name.compareTo(b.name));
    return genres;
  }

  @override
  Future<PagedResult<Comic>> getComicsByGenre(String genreId, int page) =>
      _fetchMangaList(
        page: page,
        genre: genreId,
        sort: 'latest_chapter',
      );

  @override
  Future<Comic> getComicDetail(String comicId) async {
    final data = await _fetchMangaDetailRaw(comicId);
    return _toComic(data);
  }

  @override
  Future<PagedResult<Chapter>> getChapters(String comicId, int page) async {
    final safePage = page < 1 ? 1 : page;
    if (safePage > 1) {
      return PagedResult(items: const [], page: safePage, hasNext: false);
    }

    final data = await _fetchMangaDetailRaw(comicId);
    final rawChapters = data['chapters'];
    if (rawChapters is! List) {
      return const PagedResult(items: [], page: 1, hasNext: false);
    }

    final chapters = <Chapter>[];
    for (final entry in rawChapters) {
      if (entry is! Map) continue;
      // Buang chapter jebakan anti-scraper (honeypot).
      if (entry['is_honeypot'] == true) continue;
      final chapter = _toChapter(comicId, Map<String, dynamic>.from(entry));
      if (chapter != null) chapters.add(chapter);
    }

    // Sesuai kontrak ComicSource: urutkan dari chapter paling awal ke terbaru.
    chapters.sort((a, b) {
      final numA = a.chapterNumber;
      final numB = b.chapterNumber;
      if (numA != null && numB != null && numA != numB) {
        return numA.compareTo(numB);
      }
      final dateA = a.publishedAt?.millisecondsSinceEpoch ?? 0;
      final dateB = b.publishedAt?.millisecondsSinceEpoch ?? 0;
      return dateA.compareTo(dateB);
    });

    return PagedResult(items: chapters, page: 1, hasNext: false);
  }

  @override
  Future<List<ChapterPage>> getChapterPages(String chapterId) async {
    final response = await _client.get<dynamic>(
      '/chapters/$chapterId',
      options: _requestOptions,
    );
    final data = _unwrapResponse(response.data);
    if (data is! Map) {
      throw const AppException(
        AppErrorType.parsing,
        debugMessage: 'Respons detail chapter Doujindesu tidak valid',
      );
    }

    final rawUrls = data['content_urls'];
    if (rawUrls is! List) {
      throw const AppException(
        AppErrorType.parsing,
        debugMessage: 'Daftar halaman chapter Doujindesu tidak valid',
      );
    }

    final pages = <ChapterPage>[];
    for (final entry in rawUrls) {
      final normalized = _normalizeImageUrl(entry?.toString() ?? '');
      if (normalized == null) continue;
      pages.add(
        ChapterPage(
          index: pages.length,
          imageUrl: normalized,
          headers: imageHeaders,
        ),
      );
    }
    return pages;
  }

  // ---------------------------------------------------------------------------
  // Internal fetchers
  // ---------------------------------------------------------------------------

  Future<PagedResult<Comic>> _fetchMangaList({
    int page = 1,
    int limit = _pageSize,
    String? search,
    String? genre,
    String? type,
    String sort = 'latest_chapter',
  }) async {
    final safePage = page < 1 ? 1 : page;
    final offset = (safePage - 1) * limit;
    final params = <String, dynamic>{
      'limit': limit,
      'offset': offset,
      'sort': sort,
    };
    if (search != null && search.trim().isNotEmpty) {
      params['search'] = search.trim();
    }
    if (genre != null && genre.trim().isNotEmpty) {
      params['genre'] = genre.trim();
    }
    if (type != null && type.trim().isNotEmpty) {
      params['type'] = type.trim();
    }

    final response = await _client.get<dynamic>(
      '/manga',
      queryParameters: params,
      options: _requestOptions,
    );
    final raw = _unwrapResponse(response.data);
    if (raw is! List) {
      throw const AppException(
        AppErrorType.parsing,
        debugMessage: 'Respons daftar manga Doujindesu tidak valid',
      );
    }

    final items = [
      for (final entry in raw)
        if (entry is Map) _toComic(Map<String, dynamic>.from(entry)),
    ];

    final totalHeader = response.headers.value('x-total-count');
    final total = int.tryParse(totalHeader ?? '');
    final hasNext = total != null
        ? (offset + items.length) < total
        : items.length >= limit;

    return PagedResult(items: items, page: safePage, hasNext: hasNext);
  }

  Future<Map<String, dynamic>> _fetchMangaDetailRaw(String slug) async {
    final response = await _client.get<dynamic>(
      '/manga/$slug',
      options: _requestOptions,
    );
    final raw = _unwrapResponse(response.data);
    if (raw is! Map) {
      throw const AppException(
        AppErrorType.parsing,
        debugMessage: 'Respons detail manga Doujindesu tidak valid',
      );
    }
    return Map<String, dynamic>.from(raw);
  }

  // ---------------------------------------------------------------------------
  // Mappers
  // ---------------------------------------------------------------------------

  Comic _toComic(Map<String, dynamic> item) {
    final slug = (item['slug'] ?? item['id'] ?? '').toString().trim();
    final rawTitle = (item['title'] ?? '').toString().trim();
    final title = rawTitle.isEmpty ? 'Tanpa Judul' : rawTitle;
    final coverUrl = _normalizeImageUrl((item['cover_url'] ?? '').toString());

    final altTitles = _parseAltTitles(
      item['alt_titles']?.toString(),
      title: title,
    );

    final terms = _parseTermList(item['term_list']?.toString());
    final authors = terms['author'] ?? const <String>[];
    final genres = terms['genre'] ?? const <String>[];

    final fallbackAuthor = (item['author'] ?? '').toString().trim();
    final author = authors.isNotEmpty
        ? authors.join(', ')
        : (fallbackAuthor.isNotEmpty && fallbackAuthor != '-'
              ? fallbackAuthor
              : null);

    final rawArtist = (item['artist'] ?? '').toString().trim();
    final artist = (rawArtist.isNotEmpty && rawArtist != '-')
        ? rawArtist
        : null;

    final rawDesc = (item['description'] ?? '').toString();
    final synopsis = _stripHtml(rawDesc);

    final ratingNum = item['rating'] is num
        ? (item['rating'] as num).toDouble()
        : double.tryParse(item['rating']?.toString() ?? '');
    final rating = (ratingNum != null && ratingNum > 0) ? ratingNum : null;

    final rawType = (item['type'] ?? '').toString().trim();
    final type = rawType.isEmpty ? null : _capitalize(rawType);

    final updatedRaw = (item['updated_at'] ?? item['created_at'] ?? '')
        .toString();

    return Comic(
      sourceId: id,
      remoteId: slug,
      title: title,
      alternativeTitles: altTitles,
      sourceUrl: '$_siteBaseUrl/manga/$slug',
      coverUrl: coverUrl,
      synopsis: synopsis.isEmpty ? null : synopsis,
      author: author,
      artist: artist,
      status: _mapStatus(item['status']?.toString()),
      type: type,
      genres: genres,
      rating: rating,
      updatedAt: DateTime.tryParse(updatedRaw),
    );
  }

  Chapter? _toChapter(String comicId, Map<String, dynamic> item) {
    final remoteId = (item['id'] ?? '').toString().trim();
    if (remoteId.isEmpty) return null;

    final rawNum = item['chapter_number'];
    final chapterNumber = rawNum is num
        ? rawNum.toDouble()
        : double.tryParse(rawNum?.toString() ?? '');
    final rawTitle = (item['title'] ?? '').toString().trim();

    final buffer = StringBuffer();
    if (chapterNumber != null) {
      buffer.write('Ch. ${_formatChapterNumber(chapterNumber)}');
    } else {
      buffer.write('Chapter');
    }
    if (rawTitle.isNotEmpty &&
        !rawTitle.toLowerCase().startsWith('chapter ')) {
      buffer.write(' - $rawTitle');
    }

    final publishedRaw = (item['created_at'] ?? item['updated_at'] ?? '')
        .toString();

    return Chapter(
      sourceId: id,
      comicRemoteId: comicId,
      remoteId: remoteId,
      title: buffer.toString(),
      chapterUrl: '$_siteBaseUrl/reader/$remoteId',
      chapterNumber: chapterNumber,
      publishedAt: DateTime.tryParse(publishedRaw),
    );
  }

  // ---------------------------------------------------------------------------
  // Decryption & Helpers
  // ---------------------------------------------------------------------------

  static dynamic _unwrapResponse(dynamic data) {
    if (data is Map && data['_enc_resp_'] is String) {
      return _decryptEncResp(data['_enc_resp_'] as String);
    }
    return data;
  }

  static dynamic _decryptEncResp(String encHex) {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final slot = nowMs ~/ _hourMs;
    final candidateKeys = [
      _generateKey(slot),
      _generateKey(slot - 1),
      _generateKey(slot + 1),
    ];

    for (final key in candidateKeys) {
      try {
        final raw = _xorDecrypt(encHex, key);
        final decoded = Uri.decodeComponent(raw);
        return jsonDecode(decoded);
      } catch (_) {
        // Coba slot jam berikutnya.
      }
    }
    throw const AppException(
      AppErrorType.parsing,
      debugMessage: 'Gagal mendekripsi respons Doujindesu (_enc_resp_)',
    );
  }

  static String _generateKey(int hourSlot) {
    final s = '${_decryptSalt}_$hourSlot';
    var r = 0;
    for (var i = 0; i < s.length; i++) {
      r = ((r << 5) - r + s.codeUnitAt(i)).toSigned(32);
    }

    var c = r.abs();
    if (c == 0) c = 123456789;

    final buffer = StringBuffer();
    for (var i = 0; i < 32; i++) {
      c = (c * 1664525 + 1013904223) % 4294967296;
      buffer.writeCharCode(33 + (c % 93));
    }
    return buffer.toString();
  }

  static String _xorDecrypt(String hexStr, String key) {
    final bytes = <int>[];
    for (var i = 0; i + 1 < hexStr.length; i += 2) {
      bytes.add(int.parse(hexStr.substring(i, i + 2), radix: 16));
    }

    final keyLen = key.length;
    final outCodes = <int>[];
    var rolling = 42;

    for (var i = 0; i < bytes.length; i++) {
      final b = bytes[i];
      final k = key.codeUnitAt(i % keyLen);
      final decrypted = (b ^ k ^ (i * 13) ^ rolling) & 255;
      outCodes.add(decrypted);
      rolling = (rolling + b) % 256;
    }
    return String.fromCharCodes(outCodes);
  }

  static String? _normalizeImageUrl(String raw) {
    var url = raw.trim();
    if (url.isEmpty) return null;
    if (url.startsWith('http://') || url.startsWith('https://')) {
      return url;
    }
    if (url.contains('/uploads/') &&
        !url.contains('/storage/uploads/') &&
        !url.contains('/storage2/uploads/')) {
      url = url.replaceFirst('/uploads/', '/storage/uploads/');
    } else if (url.contains('/upload/') &&
        !url.contains('/storage/upload/') &&
        !url.contains('/storage2/upload/')) {
      url = url.replaceFirst('/upload/', '/storage/upload/');
    }
    if (!url.startsWith('/')) url = '/$url';
    return '$_siteBaseUrl$url';
  }

  static Map<String, List<String>> _parseTermList(String? raw) {
    if (raw == null || raw.trim().isEmpty) return const {};
    final map = <String, List<String>>{};
    for (final part in raw.split('|')) {
      final segments = part.split(':');
      if (segments.length < 2) continue;
      final name = segments[0].trim();
      final type = segments[1].trim().toLowerCase();
      if (name.isEmpty || type.isEmpty) continue;
      final list = map.putIfAbsent(type, () => []);
      if (!list.contains(name)) list.add(name);
    }
    return map;
  }

  static List<String> _parseAltTitles(String? raw, {required String title}) {
    if (raw == null || raw.trim().isEmpty) return const [];
    final seen = <String>{title.toLowerCase()};
    final results = <String>[];
    for (final part in raw.split('|')) {
      final trimmed = part.trim();
      if (trimmed.isEmpty) continue;
      if (seen.add(trimmed.toLowerCase())) results.add(trimmed);
    }
    return results;
  }

  static String? _mapStatus(String? raw) {
    switch (raw?.trim().toLowerCase()) {
      case 'ongoing':
      case 'publishing':
      case 'berjalan':
        return 'Berjalan';
      case 'completed':
      case 'finished':
      case 'selesai':
      case 'tamat':
        return 'Tamat';
      case 'hiatus':
        return 'Hiatus';
      default:
        return null;
    }
  }

  static String _stripHtml(String raw) {
    if (raw.trim().isEmpty) return '';
    return raw
        .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
        .replaceAll(RegExp(r'</p>', caseSensitive: false), '\n\n')
        .replaceAll(RegExp(r'<[^>]*>'), '')
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('&#039;', "'")
        .replaceAll('&nbsp;', ' ')
        .replaceAll(RegExp(r'\n{3,}'), '\n\n')
        .trim();
  }

  static String _capitalize(String value) {
    if (value.isEmpty) return value;
    return value[0].toUpperCase() + value.substring(1).toLowerCase();
  }

  static String _formatChapterNumber(double number) {
    if (number == number.truncateToDouble()) {
      return number.toInt().toString();
    }
    return number.toString();
  }
}