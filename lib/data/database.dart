import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:worth_reng/models/categories.dart';

part 'database.g.dart';

/// 图片类别：
/// [promo] 宣传图、[arrival] 到手实拍图、[status] 各个时期的状态图。
enum ImageKind { promo, arrival, status }

extension ImageKindX on ImageKind {
  String get label => switch (this) {
        ImageKind.promo => '宣传图',
        ImageKind.arrival => '到手实拍',
        ImageKind.status => '状态图',
      };

  String get hint => switch (this) {
        ImageKind.promo => '商品详情页的宣传图',
        ImageKind.arrival => '刚到手时的实拍照片',
        ImageKind.status => '各个时期的使用状态照片',
      };
}

/// 物品所属的逻辑库。多个库之间互相隔离，互不影响。
/// 其中一个库为预置的「演示数据」库；用户新建的库为空。
class Libraries extends Table {
  IntColumn get id => integer().autoIncrement()();

  TextColumn get name => text()();

  /// 是否为演示库（仅用于标记展示）
  BoolColumn get isDemo => boolean().withDefault(const Constant(false))();

  DateTimeColumn get createdAt =>
      dateTime().withDefault(currentDateAndTime)();
}

/// 分类表：每个库拥有自己独立的分类，库与库之间零共享。
/// 删除库时随级联清除；被物品引用的分类禁止删除（RESTRICT）。
class Categories extends Table {
  IntColumn get id => integer().autoIncrement()();

  IntColumn get libraryId => integer().references(Libraries, #id,
      onDelete: KeyAction.cascade, onUpdate: KeyAction.cascade)();

  TextColumn get name => text()();

  IntColumn get sortOrder => integer().withDefault(const Constant(0))();

  DateTimeColumn get createdAt =>
      dateTime().withDefault(currentDateAndTime)();
}

/// 物品表：只记录实体物品（图书、电子产品、手办等），
/// 不包含数字订阅、游戏等虚拟商品。
class Items extends Table {
  IntColumn get id => integer().autoIncrement()();

  IntColumn get libraryId => integer().references(Libraries, #id,
      onDelete: KeyAction.cascade, onUpdate: KeyAction.cascade)();

  /// 所属分类（本库内的分类）
  IntColumn get categoryId => integer().nullable().references(Categories, #id,
      onDelete: KeyAction.restrict, onUpdate: KeyAction.cascade)();

  TextColumn get name => text()();

  TextColumn get brand => text().nullable()();

  /// 购入价格（人民币）
  RealColumn get price => real()();

  DateTimeColumn get purchaseDate => dateTime()();

  /// 丢弃时间；仍在使用时为 null
  DateTimeColumn get discardDate => dateTime().nullable()();

  /// 是否还在使用
  BoolColumn get stillInUse => boolean().withDefault(const Constant(true))();

  TextColumn get notes => text().nullable()();

  DateTimeColumn get createdAt =>
      dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt =>
      dateTime().withDefault(currentDateAndTime)();
}

/// 物品图片表，图片以 BLOB 形式结构化存储在数据库中，全平台可用。
class ItemImages extends Table {
  IntColumn get id => integer().autoIncrement()();

  IntColumn get itemId => integer().references(Items, #id,
      onDelete: KeyAction.cascade, onUpdate: KeyAction.cascade)();

  IntColumn get kind => intEnum<ImageKind>()();

  /// 原图（压缩后），最长边不超过 1600px
  BlobColumn get bytes => blob()();

  /// 列表缩略图，最长边不超过 320px
  BlobColumn get thumb => blob()();

  TextColumn get mimeType => text().withDefault(const Constant('image/jpeg'))();

  TextColumn get fileName => text().nullable()();

  TextColumn get caption => text().nullable()();

  /// 拍摄时间（可选）
  DateTimeColumn get takenAt => dateTime().nullable()();

  IntColumn get sortOrder => integer().withDefault(const Constant(0))();

  DateTimeColumn get createdAt =>
      dateTime().withDefault(currentDateAndTime)();
}

/// 简单键值设置表，例如记住当前选中的库
class AppSettings extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column> get primaryKey => {key};
}

@DriftDatabase(tables: [Libraries, Categories, Items, ItemImages, AppSettings])
class AppDatabase extends _$AppDatabase {
  /// [executor] 仅用于测试注入内存数据库，运行时保持为 null
  AppDatabase({QueryExecutor? executor}) : super(executor ?? _openConnection());

  @override
  int get schemaVersion => 3;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) => m.createAll(),
        onUpgrade: (m, from, to) async {
          // v1 -> v2：新增逻辑库；既有物品归入「默认库」
          if (from < 2) {
            await m.createTable(libraries);
            await m.createTable(appSettings);
            await m.addColumn(items, items.libraryId);
            final defaultLib = await into(libraries).insert(
              LibrariesCompanion.insert(name: '默认库'),
            );
            await (update(items)).write(
              ItemsCompanion(libraryId: Value(defaultLib)),
            );
          }
          // v2 -> v3：分类改为每个库私有
          if (from < 3) {
            await m.createTable(categories);
            await m.addColumn(items, items.categoryId);
            // 仅为存有物品的库补建分类（用于映射既有物品）；
            // 空库保持零分类，不预置任何共享内容。
            final libs = await select(libraries).get();
            for (final lib in libs) {
              final itemCount = await customSelect(
                'SELECT COUNT(*) AS c FROM items WHERE library_id = ?',
                variables: [Variable.withInt(lib.id)],
              ).map((row) => row.read<int>('c')).getSingle();
              if (itemCount == 0) continue;
              final catIds = <String, int>{};
              var order = 0;
              for (final name in ItemCategory.defaultNames) {
                catIds[name] = await into(categories).insert(
                  CategoriesCompanion.insert(
                    libraryId: lib.id,
                    name: name,
                    sortOrder: Value(order++),
                  ),
                );
              }
              // 旧文本分类映射为对应分类 id，未匹配的归入「其他」
              await customStatement(
                "UPDATE items SET category_id = COALESCE("
                "(SELECT c.id FROM categories c "
                " WHERE c.library_id = items.library_id AND c.name = items.category),"
                "${catIds[ItemCategory.other.name]})",
              );
            }
            await customStatement('ALTER TABLE items DROP COLUMN category');
          }
        },
        beforeOpen: (details) async {
          await customStatement('PRAGMA foreign_keys = ON');
        },
      );

  // ---------- 设置 ----------

  Future<String?> getSetting(String key) async {
    final row = await (select(appSettings)
          ..where((t) => t.key.equals(key)))
        .getSingleOrNull();
    return row?.value;
  }

  Future<void> setSetting(String key, String value) {
    return into(appSettings).insertOnConflictUpdate(
      AppSettingsCompanion.insert(key: key, value: value),
    );
  }
}

QueryExecutor _openConnection() {
  return driftDatabase(
    name: 'worth_reng',
    web: DriftWebOptions(
      sqlite3Wasm: Uri.parse('sqlite3.wasm'),
      driftWorker: Uri.parse('drift_worker.js'),
    ),
  );
}
