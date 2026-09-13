import '../data/database.dart';

/// 图书元类型的专属字段。
/// 分类绑定 [bookMetaType] 后，该分类下的物品可填写这些信息，
/// 以 [BookInfo] 约定的键存放在物品的 extra 扩展中。
class BookInfo {
  static const String metaType = bookMetaType;

  static const String kAuthor = 'author';
  static const String kPublisher = 'publisher';
  static const String kIsbn = 'isbn';
  static const String kPubYear = 'pubYear';

  final String author; // 作者
  final String publisher; // 出版社
  final String isbn; // ISBN
  final String pubYear; // 出版年份

  const BookInfo({
    this.author = '',
    this.publisher = '',
    this.isbn = '',
    this.pubYear = '',
  });

  BookInfo.fromMap(Map<String, String> map)
      : author = map[kAuthor] ?? '',
        publisher = map[kPublisher] ?? '',
        isbn = map[kIsbn] ?? '',
        pubYear = map[kPubYear] ?? '';

  /// 只保留非空字段，避免空值污染 extra
  Map<String, String> toMap() => {
        if (author.trim().isNotEmpty) kAuthor: author.trim(),
        if (publisher.trim().isNotEmpty) kPublisher: publisher.trim(),
        if (isbn.trim().isNotEmpty) kIsbn: isbn.trim(),
        if (pubYear.trim().isNotEmpty) kPubYear: pubYear.trim(),
      };

  bool get isEmpty => toMap().isEmpty;

  /// 是否包含任一非空图书字段
  static bool inExtra(Map<String, String>? extra) {
    if (extra == null) return false;
    return extra.containsKey(kAuthor) ||
        extra.containsKey(kPublisher) ||
        extra.containsKey(kIsbn) ||
        extra.containsKey(kPubYear);
  }
}
