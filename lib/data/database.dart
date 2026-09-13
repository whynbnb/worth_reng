import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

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

/// 视觉 LLM 配置（应用级，与库无关）。
/// 多套配置可切换；[isActive] 标记当前使用的配置。
class LlmConfigs extends Table {
  IntColumn get id => integer().autoIncrement()();

  TextColumn get name => text()();

  /// OpenAI 兼容接口根地址，如 https://api.openai.com/v1
  TextColumn get baseUrl => text()();

  /// API Key，仅保存在本机数据库
  TextColumn get apiKey => text()();

  /// 视觉模型名，如 gpt-4o-mini、qwen-vl-max 等
  TextColumn get model => text()();

  BoolColumn get isActive => boolean().withDefault(const Constant(false))();

  DateTimeColumn get createdAt =>
      dateTime().withDefault(currentDateAndTime)();
}

@DriftDatabase(
    tables: [Libraries, Categories, Items, ItemImages, AppSettings, LlmConfigs])
class AppDatabase extends _$AppDatabase {
  /// [executor] 仅用于测试注入内存数据库，运行时保持为 null
  AppDatabase({QueryExecutor? executor}) : super(executor ?? _openConnection());

  @override
  int get schemaVersion => 4;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) => m.createAll(),
        onUpgrade: (m, from, to) => m.createAll(),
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
