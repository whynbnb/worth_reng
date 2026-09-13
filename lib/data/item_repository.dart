import 'package:drift/drift.dart';
import 'package:worth_reng/data/database.dart';

/// AppSettings 中记录「当前选中的库」的键名
const String kCurrentLibraryKey = 'current_library_id';

/// 首页统计数据
class Overview {
  final int total;
  final int inUse;
  final int discarded;
  final double totalSpent;
  final double inUseSpent;
  final double discardedSpent;

  const Overview({
    required this.total,
    required this.inUse,
    required this.discarded,
    required this.totalSpent,
    required this.inUseSpent,
    required this.discardedSpent,
  });

  static const empty = Overview(
    total: 0,
    inUse: 0,
    discarded: 0,
    totalSpent: 0,
    inUseSpent: 0,
    discardedSpent: 0,
  );
}

/// 待入库的图片（编辑页内存态）
class PendingImage {
  final int? id; // 已存在于数据库中的图片
  final ImageKind kind;
  final Uint8List bytes;
  final Uint8List thumb;
  final String? fileName;
  final String? caption;
  final DateTime? takenAt;
  final int sortOrder;

  const PendingImage({
    required this.kind,
    required this.bytes,
    required this.thumb,
    this.id,
    this.fileName,
    this.caption,
    this.takenAt,
    this.sortOrder = 0,
  });

  PendingImage copyWith({String? caption, DateTime? takenAt}) => PendingImage(
        id: id,
        kind: kind,
        bytes: bytes,
        thumb: thumb,
        fileName: fileName,
        caption: caption ?? this.caption,
        takenAt: takenAt ?? this.takenAt,
        sortOrder: sortOrder,
      );
}

class ItemRepository {
  final AppDatabase db;

  const ItemRepository(this.db);

  // ---------- 逻辑库 ----------

  Stream<List<Library>> watchLibraries() =>
      (db.select(db.libraries)..orderBy([(t) => OrderingTerm.asc(t.id)]))
          .watch();

  Future<List<Library>> getLibraries() =>
      (db.select(db.libraries)..orderBy([(t) => OrderingTerm.asc(t.id)]))
          .get();

  Future<int> createLibrary(String name, {bool isDemo = false}) {
    return db.into(db.libraries).insert(
          LibrariesCompanion.insert(name: name, isDemo: Value(isDemo)),
        );
  }

  Future<void> renameLibrary(int id, String name) {
    return (db.update(db.libraries)..where((t) => t.id.equals(id)))
        .write(LibrariesCompanion(name: Value(name)));
  }

  /// 删除库；物品与图片随外键级联清除
  Future<int> deleteLibrary(int id) =>
      (db.delete(db.libraries)..where((t) => t.id.equals(id))).go();

  Future<bool> libraryExists() async {
    final rows = await db.select(db.libraries).get();
    return rows.isNotEmpty;
  }

  Future<int> countItems(int libraryId) {
    final query = db.selectOnly(db.items)
      ..addColumns([db.items.id.count()])
      ..where(db.items.libraryId.equals(libraryId));
    return query.map((row) => row.read(db.items.id.count()) ?? 0).getSingle();
  }

  // ---------- 设置 ----------

  Future<int?> loadCurrentLibraryId() async {
    final v = await db.getSetting(kCurrentLibraryKey);
    return v == null ? null : int.tryParse(v);
  }

  Future<void> saveCurrentLibraryId(int id) =>
      db.setSetting(kCurrentLibraryKey, id.toString());

  // ---------- 物品 ----------

  Stream<List<Item>> watchItems({
    required int libraryId,
    String search = '',
    String? category,
    bool? stillInUse,
  }) {
    final query = db.select(db.items);
    query.where((t) {
      Expression<bool> expr = t.libraryId.equals(libraryId);
      if (search.trim().isNotEmpty) {
        final p = '%${search.trim()}%';
        expr = expr &
            (t.name.like(p) |
                (t.brand.isNotNull() & t.brand.like(p)) |
                (t.notes.isNotNull() & t.notes.like(p)));
      }
      if (category != null) {
        expr = expr & t.category.equals(category);
      }
      if (stillInUse != null) {
        expr = expr & t.stillInUse.equals(stillInUse);
      }
      return expr;
    });
    query.orderBy([
      (t) => OrderingTerm.desc(t.stillInUse),
      (t) => OrderingTerm.desc(t.purchaseDate),
      (t) => OrderingTerm.desc(t.id),
    ]);
    return query.watch();
  }

  Future<Item> getItem(int id) => (db.select(db.items)
        ..where((t) => t.id.equals(id)))
      .getSingle();

  /// [entry.libraryId] 必须指定；createdAt/updatedAt 在此统一盖章
  Future<int> insertItem(ItemsCompanion entry) => db.into(db.items).insert(
        entry.copyWith(
          createdAt: Value(DateTime.now()),
          updatedAt: Value(DateTime.now()),
        ),
      );

  Future<int> updateItem(Item item) =>
      (db.update(db.items)..where((t) => t.id.equals(item.id)))
          .write(item.copyWith(updatedAt: DateTime.now()));

  Future<int> deleteItem(int id) =>
      (db.delete(db.items)..where((t) => t.id.equals(id))).go();

  /// 标记丢弃 / 恢复使用
  Future<void> setDiscarded(Item item, bool discarded) {
    return (db.update(db.items)..where((t) => t.id.equals(item.id))).write(
      ItemsCompanion(
        stillInUse: Value(!discarded),
        discardDate: Value(discarded ? DateTime.now() : null),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  // ---------- 图片 ----------

  Stream<List<ItemImage>> watchImages(int itemId) {
    return (db.select(db.itemImages)
          ..where((t) => t.itemId.equals(itemId))
          ..orderBy([
            (t) => OrderingTerm.asc(t.kind),
            (t) => OrderingTerm.asc(t.sortOrder),
            (t) => OrderingTerm.asc(t.id),
          ]))
        .watch();
  }

  /// 编辑页读取全部图片（一次性）
  Future<List<ItemImage>> listImages(int itemId) {
    return (db.select(db.itemImages)
          ..where((t) => t.itemId.equals(itemId))
          ..orderBy([
            (t) => OrderingTerm.asc(t.kind),
            (t) => OrderingTerm.asc(t.sortOrder),
            (t) => OrderingTerm.asc(t.id),
          ]))
        .get();
  }

  /// 列表卡片首图缩略图
  Future<Uint8List?> firstThumb(int itemId) {
    return (db.select(db.itemImages)
          ..where((t) => t.itemId.equals(itemId))
          ..orderBy([
            (t) => OrderingTerm.asc(t.kind),
            (t) => OrderingTerm.asc(t.sortOrder),
            (t) => OrderingTerm.asc(t.id),
          ])
          ..limit(1))
        .map((row) => row.thumb)
        .getSingleOrNull();
  }

  Future<int> insertImage(int itemId, PendingImage p) {
    return db.into(db.itemImages).insert(ItemImagesCompanion.insert(
          itemId: itemId,
          kind: p.kind,
          bytes: p.bytes,
          thumb: p.thumb,
          fileName: Value(p.fileName),
          caption: Value(p.caption),
          takenAt: Value(p.takenAt),
          sortOrder: Value(p.sortOrder),
        ));
  }

  Future<void> deleteImage(int imageId) =>
      (db.delete(db.itemImages)..where((t) => t.id.equals(imageId))).go();

  Future<void> updateImageMeta(int imageId,
      {String? caption, DateTime? takenAt}) {
    return (db.update(db.itemImages)..where((t) => t.id.equals(imageId)))
        .write(ItemImagesCompanion(
      caption: caption == null ? const Value.absent() : Value(caption),
      takenAt: takenAt == null ? const Value.absent() : Value(takenAt),
    ));
  }

  /// 保存编辑页中的全部图片：先清空该物品的图片，再整体写入。
  Future<void> replaceImages(int itemId, List<PendingImage> images) async {
    await (db.delete(db.itemImages)..where((t) => t.itemId.equals(itemId)))
        .go();
    var i = 0;
    for (final p in images) {
      await insertImage(
        itemId,
        PendingImage(
          kind: p.kind,
          bytes: p.bytes,
          thumb: p.thumb,
          fileName: p.fileName,
          caption: p.caption,
          takenAt: p.takenAt,
          sortOrder: i++,
        ),
      );
    }
  }

  // ---------- 统计 ----------

  Stream<Overview> watchOverview(int libraryId) {
    final query = db.selectOnly(db.items)
      ..addColumns([
        db.items.id.count(),
        db.items.price.sum(),
        db.items.stillInUse,
      ])
      ..where(db.items.libraryId.equals(libraryId))
      ..groupBy([db.items.stillInUse]);
    return query.watch().map((rows) {
      var total = 0, inUse = 0, discarded = 0;
      var totalSpent = 0.0, inUseSpent = 0.0, discardedSpent = 0.0;
      for (final row in rows) {
        final n = row.read(db.items.id.count()) ?? 0;
        final s = row.read(db.items.price.sum()) ?? 0.0;
        final active = row.read(db.items.stillInUse) ?? true;
        total += n;
        totalSpent += s;
        if (active) {
          inUse += n;
          inUseSpent += s;
        } else {
          discarded += n;
          discardedSpent += s;
        }
      }
      return Overview(
        total: total,
        inUse: inUse,
        discarded: discarded,
        totalSpent: totalSpent,
        inUseSpent: inUseSpent,
        discardedSpent: discardedSpent,
      );
    });
  }
}
