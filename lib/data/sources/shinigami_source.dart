import 'package:dio/dio.dart';

import '../../core/constants/app_info.dart';
import '../../core/errors/app_exception.dart';
import '../../core/network/dio_client.dart';
import '../../domain/entities/chapter.dart';
import '../../domain/entities/comic.dart';
import '../../domain/entities/source_results.dart';
import 'comic_source.dart';

const String shinigamiSourceId = 'shinigami';

/// Tab update terbaru pada beranda web Shinigami (`s1.shinigami.mx`).
enum ShinigamiUpdateTab {
  project('Project'),
  manhwa('Manhwa'),
  manhua('Manhua'),
  manga('Manga'),
  all('Semua');

  const ShinigamiUpdateTab(this.label);

  final String label;
}

/// Detail chapter Shinigami beserta daftar panel (termasuk dimensi asli `dims`)
/// dan ID chapter sebelumnya/berikutnya.
class ShinigamiChapterDetail {
  const ShinigamiChapterDetail({
    required this.chapterId,
    required this.mangaId,
    required this.chapterNumber,
    required this.chapterTitle,
    this.prevChapterId,
    this.prevChapterNumber,
    this.nextChapterId,
    this.nextChapterNumber,
    required this.pages,
  });

  final String chapterId;
  final String mangaId;
  final num chapterNumber;
  final String chapterTitle;
  final String? prevChapterId;
  final num? prevChapterNumber;
  final String? nextChapterId;
  final num? nextChapterNumber;
  final List<ChapterPage> pages;

  factory ShinigamiChapterDetail.fromJson(Map<String, dynamic> json) {
    final rawBaseUrl = (json['base_url'] ?? '').toString().trim();
    final chapter = json['chapter'];
    if (rawBaseUrl.isEmpty || chapter is! Map<String, dynamic>) {
      throw const AppException(
        AppErrorType.parsing,
        debugMessage: 'Respons detail chapter Shinigami tidak valid',
      );
    }

    final rawPath = (chapter['path'] ?? '').toString().trim();
    final files = chapter['data'];
    if (files is! List) {
      throw const AppException(
        AppErrorType.parsing,
        debugMessage: 'Daftar halaman chapter Shinigami tidak valid',
      );
    }
    final dims = chapter['dims'] is List ? chapter['dims'] as List : const [];

    final cleanBase = rawBaseUrl.endsWith('/')
        ? rawBaseUrl.substring(0, rawBaseUrl.length - 1)
        : rawBaseUrl;
    var cleanPath = rawPath;
    if (cleanPath.isNotEmpty && !cleanPath.startsWith('/')) {
      cleanPath = '/$cleanPath';
    }
    if (cleanPath.isNotEmpty && !cleanPath.endsWith('/')) {
      cleanPath = '$cleanPath/';
    }

    final pages = <ChapterPage>[];
    for (var i = 0; i < files.length; i++) {
      final fileName = files[i]?.toString().trim() ?? '';
      if (fileName.isEmpty) continue;
      final cleanFile = fileName.startsWith('/')
          ? fileName.substring(1)
          : fileName;
      final url = cleanPath.isEmpty
          ? '$cleanBase/$cleanFile'
          : '$cleanBase$cleanPath$cleanFile';

      int? width;
      int? height;
      if (i < dims.length && dims[i] is List) {
        final pair = dims[i] as List;
        if (pair.length >= 2) {
          final rawW = pair[0];
          final rawH = pair[1];
          if (rawW is num && rawH is num && rawW > 0 && rawH > 0) {
            width = rawW.toInt();
            height = rawH.toInt();
          }
        }
      }

      pages.add(
        ChapterPage(
          index: pages.length,
          imageUrl: url,
          width: width,
          height: height,
          headers: ShinigamiSource.imageHeaders,
        ),
      );
    }

    final prevId = json['prev_chapter_id']?.toString().trim();
    final nextId = json['next_chapter_id']?.toString().trim();

    return ShinigamiChapterDetail(
      chapterId: (json['chapter_id'] ?? '').toString(),
      mangaId: (json['manga_id'] ?? '').toString(),
      chapterNumber: (json['chapter_number'] as num?) ?? 0,
      chapterTitle: (json['chapter_title'] ?? '').toString().trim(),
      prevChapterId: (prevId == null || prevId.isEmpty) ? null : prevId,
      prevChapterNumber: json['prev_chapter_number'] as num?,
      nextChapterId: (nextId == null || nextId.isEmpty) ? null : nextId,
      nextChapterNumber: json['next_chapter_number'] as num?,
      pages: pages,
    );
  }
}

/// Sumber komik online menggunakan Shinigami API v1 (`https://api.shinigami.io/v1`).
class ShinigamiSource extends ComicSource {
  ShinigamiSource({DioClient? client})
    : _client = client ?? DioClient(baseUrl: _apiBaseUrl);

  static const String _apiBaseUrl = 'https://api.shinigami.io/v1';
  static const String _siteBaseUrl = 'https://s1.shinigami.mx';
  static const int _comicPageSize = 20;
  static const int _chapterPageSize = 100;

  /// Header yang dibutuhkan untuk memuat panel/gambar dari CDN Shinigami.
  static const Map<String, String> imageHeaders = {
    'Referer': 'https://s1.shinigami.mx/',
    'Origin': 'https://s1.shinigami.mx',
  };

  final DioClient _client;

  /// Menyimpan `next_cursor` untuk paginasi daftar chapter berurutan per komik.
  final Map<String, ({int page, String cursor})> _chapterCursors = {};

  Options get _requestOptions => Options(
    headers: const {
      'Accept': 'application/json',
      'User-Agent': 'KleiHon/$appVersion',
      'Referer': 'https://s1.shinigami.mx/',
      'Origin': 'https://s1.shinigami.mx',
    },
  );

  @override
  String get id => shinigamiSourceId;

  @override
  String get name => 'Shinigami';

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
    final recommended = await getMangaList(
      page: 1,
      limit: 12,
      sort: 'rating',
      sortOrder: 'desc',
    );
    return HomeData(recommended: recommended.items);
  }

  @override
  Future<PagedResult<Comic>> getLatest(int page) => getMangaList(
    page: page,
    sort: 'latest',
    sortOrder: 'desc',
    isUpdate: true,
  );

  /// Mengambil daftar update terbaru sesuai tab beranda web `s1.shinigami.mx`:
  /// - `project`: `type=project&is_update=true&sort=latest&sort_order=desc`
  /// - `manhwa`/`manhua`/`manga`: `type=mirror&format=<tab>&is_update=true&sort=latest&sort_order=desc`
  /// - `all`: `is_update=true&sort=latest&sort_order=desc`
  Future<PagedResult<Comic>> getLatestUpdates({
    int page = 1,
    int limit = _comicPageSize,
    ShinigamiUpdateTab tab = ShinigamiUpdateTab.project,
  }) {
    switch (tab) {
      case ShinigamiUpdateTab.project:
        return getMangaList(
          page: page,
          limit: limit,
          type: 'project',
          isUpdate: true,
          sort: 'latest',
          sortOrder: 'desc',
        );
      case ShinigamiUpdateTab.manhwa:
      case ShinigamiUpdateTab.manhua:
      case ShinigamiUpdateTab.manga:
        return getMangaList(
          page: page,
          limit: limit,
          type: 'mirror',
          format: tab.name,
          isUpdate: true,
          sort: 'latest',
          sortOrder: 'desc',
        );
      case ShinigamiUpdateTab.all:
        return getMangaList(
          page: page,
          limit: limit,
          isUpdate: true,
          sort: 'latest',
          sortOrder: 'desc',
        );
    }
  }

  @override
  Future<PagedResult<Comic>> getPopular(int page) => getMangaList(
    page: page,
    sort: 'popularity',
    sortOrder: 'desc',
  );

  @override
  Future<PagedResult<Comic>> search(String query, int page) =>
      getMangaList(page: page, query: query);

  @override
  Future<List<Genre>> getGenres() async {
    final response = await _client.get<Map<String, dynamic>>(
      '/taxonomy/list',
      queryParameters: const {
        'type': 'genre',
        'limit': 100,
        'offset': 0,
      },
      options: _requestOptions,
    );
    final body = response.data;
    final rawList = body?['data'];
    if (body == null || rawList is! List) {
      throw const AppException(
        AppErrorType.parsing,
        debugMessage: 'Respons daftar genre Shinigami tidak valid',
      );
    }

    final genres = <Genre>[];
    for (final entry in rawList) {
      if (entry is! Map<String, dynamic>) continue;
      final slug = (entry['slug'] as String?)?.trim();
      final name = (entry['name'] as String?)?.trim();
      if (slug != null && slug.isNotEmpty && name != null && name.isNotEmpty) {
        genres.add(Genre(id: slug, name: name));
      }
    }
    genres.sort((a, b) => a.name.compareTo(b.name));
    return genres;
  }

  @override
  Future<PagedResult<Comic>> getComicsByGenre(String genreId, int page) =>
      getMangaList(page: page, genre: genreId, sort: 'popularity');

  /// Mengambil katalog Shinigami dengan paginasi `limit` & `offset` serta
  /// dukungan sort (`latest`, `popularity`, `rating`), arah sort (`desc`/`asc`),
  /// filter update (`is_update`), tipe (`project`/`mirror`), pencarian (`q`),
  /// format (`manga`, `manhwa`, `manhua`), dan filter genre.
  Future<PagedResult<Comic>> getMangaList({
    int page = 1,
    int limit = _comicPageSize,
    String? sort,
    String? sortOrder,
    String? query,
    String? type,
    String? format,
    String? genre,
    bool? isUpdate,
  }) async {
    final safePage = page < 1 ? 1 : page;
    final params = <String, dynamic>{
      'page': safePage,
      'page_size': limit,
      'limit': limit,
      'offset': (safePage - 1) * limit,
    };
    if (sort != null && sort.isNotEmpty) params['sort'] = sort;
    if (sortOrder != null && sortOrder.isNotEmpty) {
      params['sort_order'] = sortOrder;
    }
    if (query != null && query.isNotEmpty) params['q'] = query;
    if (type != null && type.isNotEmpty) params['type'] = type;
    if (format != null && format.isNotEmpty) params['format'] = format;
    if (genre != null && genre.isNotEmpty) params['genre'] = genre;
    if (isUpdate != null) params['is_update'] = isUpdate;

    final response = await _client.get<Map<String, dynamic>>(
      '/manga/list',
      queryParameters: params,
      options: _requestOptions,
    );
    final body = response.data;
    final rawList = body?['data'];
    if (body == null || rawList is! List) {
      throw const AppException(
        AppErrorType.parsing,
        debugMessage: 'Respons daftar manga Shinigami tidak valid',
      );
    }

    final items = [
      for (final entry in rawList)
        if (entry is Map<String, dynamic>) _toComic(entry),
    ];
    final meta = body['meta'];
    final hasNext = meta is Map<String, dynamic> && meta['has_next'] == true;

    return PagedResult(
      items: items,
      page: safePage,
      hasNext: hasNext,
    );
  }

  @override
  Future<Comic> getComicDetail(String comicId) async {
    final response = await _client.get<Map<String, dynamic>>(
      '/manga/detail/$comicId',
      options: _requestOptions,
    );
    final body = response.data;
    final data = body?['data'];
    if (data is! Map<String, dynamic>) {
      throw const AppException(
        AppErrorType.parsing,
        debugMessage: 'Respons detail manga Shinigami tidak valid',
      );
    }
    return _toComic(data);
  }

  @override
  Future<PagedResult<Chapter>> getChapters(String comicId, int page) async {
    final safePage = page < 1 ? 1 : page;
    if (safePage == 1) {
      _chapterCursors.remove(comicId);
      return _fetchChapterPage(comicId: comicId, page: 1, cursor: null);
    }

    final cached = _chapterCursors[comicId];
    if (cached != null && cached.page == safePage) {
      return _fetchChapterPage(
        comicId: comicId,
        page: safePage,
        cursor: cached.cursor,
      );
    }

    // Jika halaman > 1 diminta langsung tanpa cursor sebelumnya, telusuri
    // dari halaman pertama karena endpoint Shinigami memakai cursor pagination.
    _chapterCursors.remove(comicId);
    String? cursor;
    for (var current = 1; current <= safePage; current++) {
      final result = await _fetchChapterPage(
        comicId: comicId,
        page: current,
        cursor: cursor,
      );
      if (current == safePage) return result;
      if (!result.hasNext) {
        return PagedResult(items: const [], page: safePage, hasNext: false);
      }
      cursor = _chapterCursors[comicId]?.cursor;
      if (cursor == null) {
        return PagedResult(items: const [], page: safePage, hasNext: false);
      }
    }
    return PagedResult(items: const [], page: safePage, hasNext: false);
  }

  /// Mengambil detail chapter lengkap (`dims`, `prev_chapter_id`, `next_chapter_id`).
  Future<ShinigamiChapterDetail> getChapterDetail(String chapterId) async {
    final response = await _client.get<Map<String, dynamic>>(
      '/chapter/detail/$chapterId',
      options: _requestOptions,
    );
    final body = response.data;
    final data = body?['data'];
    if (data is! Map<String, dynamic>) {
      throw const AppException(
        AppErrorType.parsing,
        debugMessage: 'Respons detail chapter Shinigami tidak valid',
      );
    }
    return ShinigamiChapterDetail.fromJson(data);
  }

  @override
  Future<List<ChapterPage>> getChapterPages(String chapterId) async {
    final detail = await getChapterDetail(chapterId);
    return detail.pages;
  }

  Future<PagedResult<Chapter>> _fetchChapterPage({
    required String comicId,
    required int page,
    required String? cursor,
  }) async {
    final params = <String, dynamic>{
      'limit': _chapterPageSize,
      'sort_order': 'asc',
    };
    if (cursor != null && cursor.isNotEmpty) {
      params['cursor'] = cursor;
    }

    final response = await _client.get<Map<String, dynamic>>(
      '/chapter/$comicId/list',
      queryParameters: params,
      options: _requestOptions,
    );
    final body = response.data;
    final rawList = body?['data'];
    if (body == null || rawList is! List) {
      throw const AppException(
        AppErrorType.parsing,
        debugMessage: 'Respons daftar chapter Shinigami tidak valid',
      );
    }

    final items = <Chapter>[];
    for (final entry in rawList) {
      if (entry is! Map<String, dynamic>) continue;
      final chapter = _toChapter(comicId, entry);
      if (chapter != null) items.add(chapter);
    }

    final meta = body['meta'];
    final nextCursor = meta is Map<String, dynamic>
        ? (meta['next_cursor'] as String?)?.trim()
        : null;
    final hasNext =
        meta is Map<String, dynamic> &&
        meta['has_next'] == true &&
        nextCursor != null &&
        nextCursor.isNotEmpty;

    if (hasNext) {
      _chapterCursors[comicId] = (page: page + 1, cursor: nextCursor);
    } else {
      _chapterCursors.remove(comicId);
    }

    return PagedResult(
      items: items,
      page: page,
      hasNext: hasNext,
    );
  }

  Comic _toComic(Map<String, dynamic> item) {
    final remoteId = (item['manga_id'] ?? '').toString().trim();
    final rawTitle = (item['title'] as String?)?.trim();
    final title = (rawTitle == null || rawTitle.isEmpty)
        ? 'Tanpa Judul'
        : rawTitle;

    // Utamakan cover_image_url agar sampul komik selalu sama dengan sampul
    // terbaru di web Shinigami (fallback ke cover_portrait_url jika kosong).
    final primaryCover = (item['cover_image_url'] as String?)?.trim();
    final portrait = (item['cover_portrait_url'] as String?)?.trim();
    final coverUrl = (primaryCover != null && primaryCover.isNotEmpty)
        ? primaryCover
        : ((portrait != null && portrait.isNotEmpty) ? portrait : null);

    final altTitles = _parseAlternativeTitles(
      item['alternative_title'] as String?,
      title: title,
    );

    final taxonomy = item['taxonomy'] as Map<String, dynamic>? ?? const {};
    final authors = _taxonomyNames(taxonomy['Author']);
    final artists = _taxonomyNames(taxonomy['Artist']);
    final formats = _taxonomyNames(taxonomy['Format']);
    final genres = _taxonomyNames(taxonomy['Genre']);

    final rawDescription = (item['description'] as String?)?.trim();
    final synopsis = (rawDescription == null || rawDescription.isEmpty)
        ? null
        : rawDescription;

    final userRate = (item['user_rate'] as num?)?.toDouble();
    final weightedScore = (item['weighted_score'] as num?)?.toDouble();
    final double? rating;
    if (userRate != null && userRate > 0) {
      rating = userRate;
    } else if (weightedScore != null && weightedScore > 0) {
      rating = double.parse(weightedScore.toStringAsFixed(1));
    } else {
      rating = null;
    }

    final updatedRaw =
        (item['latest_chapter_time'] ?? item['updated_at'] ?? '').toString();

    return Comic(
      sourceId: id,
      remoteId: remoteId,
      title: title,
      alternativeTitles: altTitles,
      sourceUrl: '$_siteBaseUrl/series/$remoteId',
      coverUrl: coverUrl,
      synopsis: synopsis,
      author: authors.isEmpty ? null : authors.join(', '),
      artist: artists.isEmpty ? null : artists.join(', '),
      status: mapStatus(item['status']),
      type: formats.isNotEmpty
          ? formats.first
          : _mapCountryToType(item['country_id'] as String?),
      genres: genres,
      rating: rating,
      updatedAt: DateTime.tryParse(updatedRaw),
    );
  }

  Chapter? _toChapter(String comicId, Map<String, dynamic> item) {
    final remoteId = (item['chapter_id'] as String?)?.trim();
    if (remoteId == null || remoteId.isEmpty) return null;

    final rawNum = item['chapter_number'];
    final chapterNumber = rawNum is num
        ? rawNum.toDouble()
        : double.tryParse(rawNum?.toString() ?? '');
    final chapterTitle = (item['chapter_title'] as String?)?.trim();

    final buffer = StringBuffer();
    if (chapterNumber != null) {
      buffer.write('Ch. ${_formatChapterNumber(chapterNumber)}');
    } else {
      buffer.write('Chapter');
    }
    if (chapterTitle != null && chapterTitle.isNotEmpty) {
      buffer.write(' - $chapterTitle');
    }

    final publishedRaw = (item['release_date'] ?? item['created_at'] ?? '')
        .toString();

    return Chapter(
      sourceId: id,
      comicRemoteId: comicId,
      remoteId: remoteId,
      title: buffer.toString(),
      chapterUrl: '$_siteBaseUrl/chapter/$remoteId',
      chapterNumber: chapterNumber,
      publishedAt: DateTime.tryParse(publishedRaw),
    );
  }

  /// Memetakan kode status Shinigami (`1`: Ongoing, `2`: Completed, `3`: Hiatus)
  /// ke label status KleiHon (`Berjalan`, `Tamat`, `Hiatus`).
  static String? mapStatus(Object? raw) {
    final code = raw is num
        ? raw.toInt()
        : int.tryParse(raw?.toString().trim() ?? '');
    switch (code) {
      case 1:
        return 'Berjalan';
      case 2:
        return 'Tamat';
      case 3:
        return 'Hiatus';
    }
    switch (raw?.toString().trim().toLowerCase()) {
      case 'ongoing':
      case 'berjalan':
        return 'Berjalan';
      case 'completed':
      case 'tamat':
        return 'Tamat';
      case 'hiatus':
        return 'Hiatus';
      default:
        return null;
    }
  }

  static String? _mapCountryToType(String? countryId) {
    switch (countryId?.trim().toUpperCase()) {
      case 'KR':
        return 'Manhwa';
      case 'CN':
        return 'Manhua';
      case 'JP':
        return 'Manga';
      default:
        return null;
    }
  }

  static List<String> _taxonomyNames(Object? raw) {
    if (raw is! List) return const [];
    final names = <String>[];
    for (final entry in raw) {
      if (entry is! Map) continue;
      final name = (entry['name'] as String?)?.trim();
      if (name != null && name.isNotEmpty && !names.contains(name)) {
        names.add(name);
      }
    }
    return names;
  }

  static List<String> _parseAlternativeTitles(
    String? raw, {
    required String title,
  }) {
    if (raw == null || raw.trim().isEmpty) return const [];
    final seen = <String>{title.toLowerCase()};
    final results = <String>[];
    for (final part in raw.split('|')) {
      final trimmed = part.trim();
      if (trimmed.isEmpty) continue;
      final key = trimmed.toLowerCase();
      if (seen.add(key)) results.add(trimmed);
    }
    return results;
  }

  static String _formatChapterNumber(double number) {
    if (number == number.truncateToDouble()) {
      return number.toInt().toString();
    }
    return number.toString();
  }
}
