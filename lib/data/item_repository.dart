import 'package:drift/drift.dart';
import 'package:worth_reng/data/database.dart';
import 'package:worth_reng/models/categories.dart';

/// AppSettings 中记录「当前选中的库」的键名
const String kCurrentLibraryKey = 'current_library_id';

/// 物品 + 所属分类（分类为本库私有）
class ItemWithCategory {
  final Item item;
  final Category? category;

  const ItemWithCategory({required this.item, this.category});

  String get categoryName => category?.name ?? '未分类';
}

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

/// 分类分布统计（数据总览页）
class CategoryStat {
  final String name;
  final int count;
  final double total;

  const CategoryStat({
    required this.name,
    required this.count,
    required this.total,
  });
}

/// 待入库的图片（编辑页内存态）
class PendingImage {
  final int? id; // 已存在于数据库中的图片
  final Uint8List bytes;
  final Uint8List thumb;
  final String? fileName;

  /// 可选标签（如「宣传图」「到手实拍」「状态图」）
  final String? tag;

  /// 备注
  final String? caption;
  final DateTime? takenAt;
  final int sortOrder;

  const PendingImage({
    required this.bytes,
    required this.thumb,
    this.id,
    this.fileName,
    this.tag,
    this.caption,
    this.takenAt,
    this.sortOrder = 0,
  });

  PendingImage copyWith({String? tag, String? caption, DateTime? takenAt}) =>
      PendingImage(
        id: id,
        bytes: bytes,
        thumb: thumb,
        fileName: fileName,
        tag: tag ?? this.tag,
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

  Future<Library?> getLibrary(int id) =>
      (db.select(db.libraries)..where((t) => t.id.equals(id)))
          .getSingleOrNull();

  /// 更新库设置：默认分类与单一分类模式
  Future<void> updateLibrarySettings(
    int id, {
    int? defaultCategoryId,
    required bool singleCategory,
  }) {
    return (db.update(db.libraries)..where((t) => t.id.equals(id))).write(
      LibrariesCompanion(
        defaultCategoryId: Value(defaultCategoryId),
        singleCategory: Value(singleCategory),
      ),
    );
  }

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

  // ---------- 分类（每个库独立） ----------

  /// 新建库时写入一份默认分类（每库一份独立副本，不共享）；
  /// 名称匹配元类型的分类自动绑定
  Future<void> seedDefaultCategories(int libraryId) async {
    final existing = await countCategories(libraryId);
    if (existing > 0) return;
    var order = 0;
    for (final name in ItemCategory.defaultNames) {
      await db.into(db.categories).insert(
            CategoriesCompanion.insert(
              libraryId: libraryId,
              name: name,
              metaType: Value(metaTypeForName(name)),
              sortOrder: Value(order++),
            ),
          );
    }
  }

  /// 按名称推断元类型绑定（「图书」→ 图书，「手办模型/手办」→ 手办）
  static String? metaTypeForName(String name) {
    final n = name.trim();
    if (n == '图书') return bookMetaType;
    if (n == '手办模型' || n == '手办') return figureMetaType;
    return null;
  }

  Future<int> countCategories(int libraryId) {
    final query = db.selectOnly(db.categories)
      ..addColumns([db.categories.id.count()])
      ..where(db.categories.libraryId.equals(libraryId));
    return query
        .map((row) => row.read(db.categories.id.count()) ?? 0)
        .getSingle();
  }

  Stream<List<Category>> watchCategories(int libraryId) =>
      (db.select(db.categories)
            ..where((t) => t.libraryId.equals(libraryId))
            ..orderBy([
              (t) => OrderingTerm.asc(t.sortOrder),
              (t) => OrderingTerm.asc(t.id),
            ]))
          .watch();

  Future<List<Category>> getCategories(int libraryId) =>
      (db.select(db.categories)
            ..where((t) => t.libraryId.equals(libraryId))
            ..orderBy([
              (t) => OrderingTerm.asc(t.sortOrder),
              (t) => OrderingTerm.asc(t.id),
            ]))
          .get();

  Future<Category?> getCategoryById(int id) =>
      (db.select(db.categories)..where((t) => t.id.equals(id)))
          .getSingleOrNull();

  Future<int> insertCategory(int libraryId, String name,
      {String? metaType}) {
    return db.into(db.categories).insert(
          CategoriesCompanion.insert(
            libraryId: libraryId,
            name: name.trim(),
            metaType: Value(metaType ?? ItemRepository.metaTypeForName(name)),
            sortOrder: Value(999),
          ),
        );
  }

  /// 设置分类绑定的元类型（null 解除绑定）
  Future<void> setCategoryMeta(int categoryId, String? metaType) {
    return (db.update(db.categories)..where((t) => t.id.equals(categoryId)))
        .write(CategoriesCompanion(metaType: Value(metaType)));
  }

  Future<void> renameCategory(int id, String name) {
    return (db.update(db.categories)..where((t) => t.id.equals(id)))
        .write(CategoriesCompanion(name: Value(name.trim())));
  }

  Future<int> countItemsInCategory(int categoryId) {
    final query = db.selectOnly(db.items)
      ..addColumns([db.items.id.count()])
      ..where(db.items.categoryId.equals(categoryId));
    return query.map((row) => row.read(db.items.id.count()) ?? 0).getSingle();
  }

  /// 删除分类；被物品引用时抛出异常（DB 层亦有 RESTRICT 保护）
  Future<void> deleteCategory(int id) async {
    final count = await countItemsInCategory(id);
    if (count > 0) {
      throw Exception('该分类下仍有 $count 件物品，无法删除');
    }
    await (db.delete(db.categories)..where((t) => t.id.equals(id))).go();
  }

  // ---------- 设置 ----------

  Future<int?> loadCurrentLibraryId() async {
    final v = await db.getSetting(kCurrentLibraryKey);
    return v == null ? null : int.tryParse(v);
  }

  Future<void> saveCurrentLibraryId(int id) =>
      db.setSetting(kCurrentLibraryKey, id.toString());

  // ---------- 物品 ----------

  Stream<List<ItemWithCategory>> watchItems({
    required int libraryId,
    String search = '',
    int? categoryId,
    bool? stillInUse,
  }) {
    Expression<bool> buildFilter() {
      Expression<bool> expr = db.items.libraryId.equals(libraryId);
      if (search.trim().isNotEmpty) {
        final p = '%${search.trim()}%';
        expr = expr &
            (db.items.name.like(p) |
                (db.items.brand.isNotNull() & db.items.brand.like(p)) |
                (db.items.notes.isNotNull() & db.items.notes.like(p)));
      }
      if (categoryId != null) {
        expr = expr & db.items.categoryId.equals(categoryId);
      }
      if (stillInUse != null) {
        expr = expr & db.items.stillInUse.equals(stillInUse);
      }
      return expr;
    }

    final query = db.select(db.items).join([
      leftOuterJoin(db.categories,
          db.categories.id.equalsExp(db.items.categoryId)),
    ]);
    query.where(buildFilter());
    query.orderBy([
      OrderingTerm.desc(db.items.stillInUse),
      OrderingTerm.desc(db.items.purchaseDate),
      OrderingTerm.desc(db.items.id),
    ]);
    return query.watch().map((rows) => rows
        .map((row) => ItemWithCategory(
              item: row.readTable(db.items),
              category: row.readTableOrNull(db.categories),
            ))
        .toList());
  }

  Future<ItemWithCategory> getItem(int id) async {
    final query = db.select(db.items).join([
      leftOuterJoin(db.categories,
          db.categories.id.equalsExp(db.items.categoryId)),
    ]);
    query.where(db.items.id.equals(id));
    final row = await query.getSingle();
    return ItemWithCategory(
      item: row.readTable(db.items),
      category: row.readTableOrNull(db.categories),
    );
  }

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
          bytes: p.bytes,
          thumb: p.thumb,
          fileName: Value(p.fileName),
          tag: Value(p.tag),
          caption: Value(p.caption),
          takenAt: Value(p.takenAt),
          sortOrder: Value(p.sortOrder),
        ));
  }

  Future<void> deleteImage(int imageId) =>
      (db.delete(db.itemImages)..where((t) => t.id.equals(imageId))).go();

  Future<void> updateImageMeta(int imageId,
      {String? tag, String? caption, DateTime? takenAt}) {
    return (db.update(db.itemImages)..where((t) => t.id.equals(imageId)))
        .write(ItemImagesCompanion(
      tag: tag == null ? const Value.absent() : Value(tag),
      caption: caption == null ? const Value.absent() : Value(caption),
      takenAt: takenAt == null ? const Value.absent() : Value(takenAt),
    ));
  }

  /// 保存编辑页中的全部图片：先清空该物品的图片，再整体写入。
  /// 放在事务中，任何一步失败都会回滚，避免丢失原有图片。
  Future<void> replaceImages(int itemId, List<PendingImage> images) {
    return db.transaction(() async {
      await (db.delete(db.itemImages)..where((t) => t.itemId.equals(itemId)))
          .go();
      var i = 0;
      for (final p in images) {
        await insertImage(
          itemId,
          PendingImage(
            bytes: p.bytes,
            thumb: p.thumb,
            fileName: p.fileName,
            tag: p.tag,
            caption: p.caption,
            takenAt: p.takenAt,
            sortOrder: i++,
          ),
        );
      }
    });
  }

  // ---------- LLM 配置（应用级） ----------

  Stream<List<LlmConfig>> watchLlmConfigs() =>
      (db.select(db.llmConfigs)..orderBy([(t) => OrderingTerm.desc(t.id)]))
          .watch();

  Future<List<LlmConfig>> getLlmConfigs() =>
      (db.select(db.llmConfigs)..orderBy([(t) => OrderingTerm.desc(t.id)]))
          .get();

  Future<LlmConfig?> getActiveLlmConfig() async {
    final rows = await (db.select(db.llmConfigs)
          ..where((t) => t.isActive.equals(true)))
        .get();
    if (rows.isNotEmpty) return rows.first;
    // 没有显式激活的配置时回退到第一套
    final all = await getLlmConfigs();
    return all.isEmpty ? null : all.first;
  }

  Future<int> saveLlmConfig({
    int? id,
    required String name,
    required String baseUrl,
    required String apiKey,
    required String model,
  }) async {
    if (id == null) {
      final configs = await getLlmConfigs();
      final newId = await db.into(db.llmConfigs).insert(
            LlmConfigsCompanion.insert(
              name: name,
              baseUrl: baseUrl,
              apiKey: apiKey,
              model: model,
              // 首套配置自动激活
              isActive: Value(configs.isEmpty),
            ),
          );
      if (configs.isEmpty) await _unsetOtherActive(exclude: newId);
      return newId;
    }
    await (db.update(db.llmConfigs)..where((t) => t.id.equals(id))).write(
      LlmConfigsCompanion(
        name: Value(name),
        baseUrl: Value(baseUrl),
        apiKey: Value(apiKey),
        model: Value(model),
      ),
    );
    return id;
  }

  Future<void> setActiveLlmConfig(int id) async {
    await (db.update(db.llmConfigs)).write(
      const LlmConfigsCompanion(isActive: Value(false)),
    );
    await (db.update(db.llmConfigs)..where((t) => t.id.equals(id))).write(
      const LlmConfigsCompanion(isActive: Value(true)),
    );
  }

  Future<void> _unsetOtherActive({required int exclude}) async {
    await (db.update(db.llmConfigs)
          ..where((t) => t.isActive.equals(true) & t.id.equals(exclude).not()))
        .write(const LlmConfigsCompanion(isActive: Value(false)));
  }

  Future<void> deleteLlmConfig(int id) async {
    final target = await (db.select(db.llmConfigs)
          ..where((t) => t.id.equals(id)))
        .getSingleOrNull();
    await (db.delete(db.llmConfigs)..where((t) => t.id.equals(id))).go();
    // 删除的是激活配置时，把剩余的第一套设为激活
    if (target?.isActive ?? false) {
      final rest = await getLlmConfigs();
      if (rest.isNotEmpty) {
        await setActiveLlmConfig(rest.first.id);
      }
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

  /// 分类分布：每个分类的物品数与花费合计（含“未分类”），按数量降序
  Stream<List<CategoryStat>> watchCategoryBreakdown(int libraryId) {
    final query = db.select(db.items).join([
      leftOuterJoin(
          db.categories, db.categories.id.equalsExp(db.items.categoryId)),
    ]);
    query.addColumns([
      db.items.id.count(),
      db.items.price.sum(),
      db.categories.name,
    ]);
    query.where(db.items.libraryId.equals(libraryId));
    query.groupBy([db.items.categoryId]);
    return query.watch().map((rows) {
      final stats = <CategoryStat>[];
      for (final row in rows) {
        stats.add(CategoryStat(
          name: row.read(db.categories.name) ?? '未分类',
          count: row.read(db.items.id.count()) ?? 0,
          total: row.read(db.items.price.sum()) ?? 0.0,
        ));
      }
      stats.sort((a, b) => b.count.compareTo(a.count));
      return stats;
    });
  }
}
