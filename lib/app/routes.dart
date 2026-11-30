/// Semua alamat rute di satu tempat, supaya tidak ada string yang tersebar.
abstract final class AppRoutes {
  static const home = '/home';
  static const homeFeedPattern = '/home/feed/:section';
  static const explore = '/explore';
  static const library = '/library';
  static const history = '/history';
  static const settings = '/settings';

  static const comicPattern = '/comic/:sourceId/:comicId';
  static const coverPickerPattern = '/comic/:sourceId/:comicId/cover';
  static const readerPattern = '/reader/:sourceId/:comicId/:chapterId';

  static String homeFeed(String section) =>
      '/home/feed/${Uri.encodeComponent(section)}';

  static String comic(String sourceId, String comicId) =>
      '/comic/${Uri.encodeComponent(sourceId)}/${Uri.encodeComponent(comicId)}';

  static String coverPicker(String sourceId, String comicId) =>
      '${comic(sourceId, comicId)}/cover';

  static String reader(String sourceId, String comicId, String chapterId) =>
      '/reader/${Uri.encodeComponent(sourceId)}'
      '/${Uri.encodeComponent(comicId)}'
      '/${Uri.encodeComponent(chapterId)}';
}
