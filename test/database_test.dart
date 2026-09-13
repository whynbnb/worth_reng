import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:worth_reng/data/database.dart';
import 'package:worth_reng/data/demo_data.dart';
import 'package:worth_reng/data/item_repository.dart';

void main() {
  late AppDatabase db;
  late ItemRepository repo;

  setUp(() {
    db = AppDatabase(executor: NativeDatabase.memory());
    repo = ItemRepository(db);
  });

  tearDown(() => db.close());

  /// 创建库。新版行为：新建库不含任何预置分类。
  /// [seedCategories] 供需要默认分类副本的测试使用。
  Future<int> addLib(String name, {bool seedCategories = false}) async {
    final id = await repo.createLibrary(name);
    if (seedCategories) {
      await repo.seedDefaultCategories(id);
    }
    return id;
  }

  Future<int> categoryByName(int libraryId, String name) async {
    final list = await repo.getCategories(libraryId);
    for (final c in list) {
      if (c.name == name) return c.id;
    }
    throw StateError('分类 $name 不存在于库 $libraryId');
  }

  Future<int> addItem(int libraryId,
      {String name = '测试手办', String category = '手办模型'}) async {
    return repo.insertItem(
      ItemsCompanion.insert(
        libraryId: libraryId,
        categoryId: Value(await categoryByName(libraryId, category)),
        name: name,
        price: const Value(199.9),
        purchaseDate: DateTime(2024, 1, 1),
      ),
    );
  }

  test('物品与图片可写入并读回', () async {
    final lib = await addLib('我的库', seedCategories: true);
    final id = await addItem(lib);
    await repo.insertImage(
      id,
      PendingImage(
        tag: '宣传图',
        bytes: Uint8List.fromList([1, 2, 3]),
        thumb: Uint8List.fromList([4]),
      ),
    );
    final wc = await repo.getItem(id);
    final item = wc.item;
    expect(item.name, '测试手办');
    expect(item.libraryId, lib);
    expect(item.categoryId, isNotNull);
    expect(wc.category?.name, '手办模型');
    expect(item.stillInUse, isTrue);
    expect(item.discardDate, isNull);

    final images = await repo.listImages(id);
    expect(images, hasLength(1));
    expect(images.single.tag, '宣传图');
    expect(images.single.bytes, [1, 2, 3]);
  });

  test('删除物品时图片级联删除', () async {
    final lib = await addLib('我的库', seedCategories: true);
    final id = await addItem(lib);
    await repo.insertImage(
      id,
      PendingImage(
        tag: '到手实拍',
        bytes: Uint8List.fromList([9]),
        thumb: Uint8List.fromList([8]),
      ),
    );
    await repo.deleteItem(id);
    expect(await repo.listImages(id), isEmpty);
  });

  test('标记丢弃后状态与时间正确', () async {
    final lib = await addLib('我的库', seedCategories: true);
    final id = await addItem(lib);
    final item = (await repo.getItem(id)).item;
    await repo.setDiscarded(item, true);
    final discarded = (await repo.getItem(id)).item;
    expect(discarded.stillInUse, isFalse);
    expect(discarded.discardDate, isNotNull);

    await repo.setDiscarded(discarded, false);
    final restored = (await repo.getItem(id)).item;
    expect(restored.stillInUse, isTrue);
    expect(restored.discardDate, isNull);
  });

  test('watchOverview 统计在用与已扔（仅当前库）', () async {
    final lib = await addLib('我的库', seedCategories: true);
    final other = await addLib('另一个库', seedCategories: true);
    final a = await addItem(lib, name: 'A');
    final b = await addItem(lib, name: 'B');
    await addItem(other, name: '干扰项');
    final itemB = (await repo.getItem(b)).item;
    await repo.setDiscarded(itemB, true);
    final itemA = (await repo.getItem(a)).item;
    await repo.setDiscarded(itemA, false);

    final o = await repo.watchOverview(lib).first;
    expect(o.total, 2);
    expect(o.inUse, 1);
    expect(o.discarded, 1);
    expect(o.totalSpent, closeTo(399.8, 0.001));
  });

  test('多个库之间物品数据完全隔离', () async {
    final libA = await addLib('库A', seedCategories: true);
    final libB = await addLib('库B', seedCategories: true);
    await addItem(libA, name: 'A的手办');
    await addItem(libB, name: 'B的书', category: '图书');

    final itemsA = await repo.watchItems(libraryId: libA).first;
    final itemsB = await repo.watchItems(libraryId: libB).first;
    expect(itemsA.map((e) => e.item.name), ['A的手办']);
    expect(itemsB.map((e) => e.item.name), ['B的书']);

    // 删除库 A，库 B 不受影响
    await repo.deleteLibrary(libA);
    expect((await repo.watchItems(libraryId: libB).first), hasLength(1));
    expect(await repo.getLibraries(), hasLength(1));
  });

  test('分类是每个库私有的，互不共享', () async {
    final libA = await addLib('库A', seedCategories: true);
    final libB = await addLib('库B', seedCategories: true);

    // 各库有自己的分类副本
    final catsA = await repo.getCategories(libA);
    final catsB = await repo.getCategories(libB);
    expect(catsA.map((c) => c.name), contains('图书'));
    expect(catsB.map((c) => c.name), contains('图书'));

    // 在 A 中重命名与新增，B 完全不受影响
    await repo.renameCategory(catsA.first.id, 'A 独有分类');
    await repo.insertCategory(libA, 'A 的新分类');
    final catsA2 = await repo.getCategories(libA);
    final catsB2 = await repo.getCategories(libB);
    expect(catsA2.map((c) => c.name), contains('A 独有分类'));
    expect(catsA2.map((c) => c.name), contains('A 的新分类'));
    expect(catsB2.map((c) => c.name), isNot(contains('A 独有分类')));
    expect(catsB2.map((c) => c.name), isNot(contains('A 的新分类')));
    expect(catsB2.map((c) => c.id), isNot(contains(catsA.first.id)));
  });

  test('新建库完全为空：零分类零物品，不与任何库共享', () async {
    final demoId = await createDemoLibrary(db);
    await seedDemoItems(db, demoId);
    final demoCats = await repo.getCategories(demoId);
    expect(demoCats, isNotEmpty);

    final fresh = await addLib('全新空库');
    expect(await repo.getCategories(fresh), isEmpty);
    expect(await repo.countItems(fresh), 0);

    // 在新库添加分类，演示库不受影响
    await repo.insertCategory(fresh, '我自己的分类');
    expect((await repo.getCategories(demoId)).map((c) => c.name),
        isNot(contains('我自己的分类')));
    expect((await repo.getCategories(fresh)).map((c) => c.name),
        contains('我自己的分类'));
  });

  test('被物品引用的分类不可删除', () async {
    final lib = await addLib('我的库', seedCategories: true);
    final catId = await categoryByName(lib, '图书');
    await addItem(lib, name: '一本书', category: '图书');

    expect(() => repo.deleteCategory(catId), throwsException);

    // 无引用的分类可删除
    final emptyCatId = await categoryByName(lib, '其他');
    await repo.deleteCategory(emptyCatId);
    expect((await repo.getCategories(lib)).map((c) => c.id),
        isNot(contains(emptyCatId)));
  });

  test('按分类与状态筛选', () async {
    final lib = await addLib('我的库', seedCategories: true);
    await addItem(lib, name: '手办1');
    final e = await addItem(lib, name: '耳机', category: '电子产品');
    await repo.setDiscarded((await repo.getItem(e)).item, true);

    final figureCat = await categoryByName(lib, '手办模型');
    final figures = await repo
        .watchItems(libraryId: lib, categoryId: figureCat)
        .first;
    expect(figures, hasLength(1));

    final bookCat = await categoryByName(lib, '图书');
    expect(
        (await repo.watchItems(libraryId: lib, categoryId: bookCat).first),
        isEmpty);

    final discarded =
        await repo.watchItems(libraryId: lib, stillInUse: false).first;
    expect(discarded.map((d) => d.item.name), contains('耳机'));
  });

  test('演示库：分类与物品均为本库私有，新建库为空', () async {
    final demoId = await createDemoLibrary(db);
    await seedDemoItems(db, demoId);

    final demoCount = await repo.countItems(demoId);
    expect(demoCount, greaterThanOrEqualTo(8));

    // 演示库有自己的分类
    final demoCats = await repo.getCategories(demoId);
    expect(demoCats.map((c) => c.name), contains('电子产品'));

    final lib = await addLib('全新空库');
    expect(await repo.countItems(lib), 0);
    expect(await repo.getCategories(lib), isEmpty);
    expect((await repo.watchItems(libraryId: lib).first), isEmpty);

    // 新建库中添加物品（需先建本库分类），演示库不受影响
    await repo.insertCategory(lib, '手办模型');
    await addItem(lib, name: '新库里的东西');
    expect(await repo.countItems(lib), 1);
    expect(await repo.countItems(demoId), demoCount);

    // 演示库物品的分类 id 均属于演示库自己的分类
    final demoCatIds = demoCats.map((c) => c.id).toSet();
    final demoItems = await repo.watchItems(libraryId: demoId).first;
    for (final wc in demoItems) {
      expect(demoCatIds, contains(wc.item.categoryId));
    }
  });

  test('库设置：默认分类与单一分类模式', () async {
    final lib = await addLib('设置库', seedCategories: true);
    final bookId = await categoryByName(lib, '图书');

    await repo.updateLibrarySettings(lib,
        defaultCategoryId: bookId, singleCategory: true);
    final stored = await repo.getLibrary(lib);
    expect(stored!.defaultCategoryId, bookId);
    expect(stored.singleCategory, isTrue);

    // 分类被删除后默认分类自动置空（FK setNull）
    await repo.deleteCategory(bookId);
    expect((await repo.getLibrary(lib))?.defaultCategoryId, isNull);
  });

  test('分类元类型绑定：图书/手办自动绑定，可手动设置/解除', () async {
    final lib = await addLib('元类型库', seedCategories: true);
    final cats = await repo.getCategories(lib);
    final book = cats.singleWhere((c) => c.name == '图书');
    // 名称恰好为「图书」的分类自动绑定图书元类型
    expect(book.metaType, bookMetaType);
    // 「手办模型」自动绑定手办元类型
    final figure = cats.singleWhere((c) => c.name == '手办模型');
    expect(figure.metaType, figureMetaType);
    // 其他分类默认不绑定
    final other = cats.singleWhere((c) => c.name == '电子产品');
    expect(other.metaType, isNull);

    // 手动绑定与解除
    await repo.setCategoryMeta(other.id, figureMetaType);
    expect(
        (await repo.getCategories(lib))
            .singleWhere((c) => c.id == other.id)
            .metaType,
        figureMetaType);
    await repo.setCategoryMeta(other.id, null);
    expect(
        (await repo.getCategories(lib))
            .singleWhere((c) => c.id == other.id)
            .metaType,
        isNull);
  });

  test('物品 extra 扩展字段（图书信息）可写入并读回', () async {
    final lib = await addLib('图书库', seedCategories: true);
    final id = await repo.insertItem(
      ItemsCompanion.insert(
        libraryId: lib,
        categoryId: Value(await categoryByName(lib, '图书')),
        name: '测试书',
        price: const Value(59),
        purchaseDate: DateTime(2024, 1, 1),
        extra: const Value({
          'author': '刘慈欣',
          'publisher': '重庆出版社',
          'isbn': '9787229123456',
        }),
      ),
    );
    final item = (await repo.getItem(id)).item;
    expect(item.extra?['author'], '刘慈欣');
    expect(item.extra?['publisher'], '重庆出版社');
    expect(item.extra?['isbn'], '9787229123456');

    // 更新后覆盖
    final updated =
        item.copyWith(extra: const Value({'author': '其他人'}));
    await repo.updateItem(updated);
    final after = (await repo.getItem(id)).item;
    expect(after.extra?['author'], '其他人');
    expect(after.extra?.containsKey('publisher'), isFalse);
  });

  test('手办物品 extra 扩展字段可写入并读回', () async {
    final lib = await addLib('手办库', seedCategories: true);
    final id = await repo.insertItem(
      ItemsCompanion.insert(
        libraryId: lib,
        categoryId: Value(await categoryByName(lib, '手办模型')),
        name: '测试手办',
        price: const Value(699),
        purchaseDate: DateTime(2024, 1, 1),
        extra: const Value({
          'ip': '初音未来',
          'character': '初音未来 雪未来',
          'type': '景品',
          'maker': 'SEGA',
        }),
      ),
    );
    final item = (await repo.getItem(id)).item;
    expect(item.extra?['ip'], '初音未来');
    expect(item.extra?['type'], '景品');
    expect(item.extra?['maker'], 'SEGA');
    expect(item.extra?['character'], '初音未来 雪未来');
  });
}
