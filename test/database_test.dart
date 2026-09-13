import 'dart:typed_data';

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

  Future<int> addLib(String name) => repo.createLibrary(name);

  Future<int> addItem(int libraryId, {String name = '测试手办'}) {
    return repo.insertItem(
      ItemsCompanion.insert(
        libraryId: libraryId,
        name: name,
        category: '手办模型',
        price: 199.9,
        purchaseDate: DateTime(2024, 1, 1),
      ),
    );
  }

  test('物品与图片可写入并读回', () async {
    final lib = await addLib('我的库');
    final id = await addItem(lib);
    await repo.insertImage(
      id,
      PendingImage(
        kind: ImageKind.promo,
        bytes: Uint8List.fromList([1, 2, 3]),
        thumb: Uint8List.fromList([4]),
      ),
    );
    final item = await repo.getItem(id);
    expect(item.name, '测试手办');
    expect(item.libraryId, lib);
    expect(item.stillInUse, isTrue);
    expect(item.discardDate, isNull);

    final images = await repo.listImages(id);
    expect(images, hasLength(1));
    expect(images.single.kind, ImageKind.promo);
    expect(images.single.bytes, [1, 2, 3]);
  });

  test('删除物品时图片级联删除', () async {
    final lib = await addLib('我的库');
    final id = await addItem(lib);
    await repo.insertImage(
      id,
      PendingImage(
        kind: ImageKind.arrival,
        bytes: Uint8List.fromList([9]),
        thumb: Uint8List.fromList([8]),
      ),
    );
    await repo.deleteItem(id);
    expect(await repo.listImages(id), isEmpty);
  });

  test('标记丢弃后状态与时间正确', () async {
    final lib = await addLib('我的库');
    final id = await addItem(lib);
    final item = await repo.getItem(id);
    await repo.setDiscarded(item, true);
    final discarded = await repo.getItem(id);
    expect(discarded.stillInUse, isFalse);
    expect(discarded.discardDate, isNotNull);

    await repo.setDiscarded(discarded, false);
    final restored = await repo.getItem(id);
    expect(restored.stillInUse, isTrue);
    expect(restored.discardDate, isNull);
  });

  test('watchOverview 统计在用与已扔（仅当前库）', () async {
    final lib = await addLib('我的库');
    final other = await addLib('另一个库');
    final a = await addItem(lib, name: 'A');
    final b = await addItem(lib, name: 'B');
    await addItem(other, name: '干扰项');
    final itemB = await repo.getItem(b);
    await repo.setDiscarded(itemB, true);
    final itemA = await repo.getItem(a);
    await repo.setDiscarded(itemA, false);

    final o = await repo.watchOverview(lib).first;
    expect(o.total, 2);
    expect(o.inUse, 1);
    expect(o.discarded, 1);
    expect(o.totalSpent, closeTo(399.8, 0.001));
  });

  test('多个库之间数据完全隔离', () async {
    final libA = await addLib('库A');
    final libB = await addLib('库B');
    await addItem(libA, name: 'A的手办');
    await addItem(libB, name: 'B的书');

    final itemsA = await repo.watchItems(libraryId: libA).first;
    final itemsB = await repo.watchItems(libraryId: libB).first;
    expect(itemsA.map((e) => e.name), ['A的手办']);
    expect(itemsB.map((e) => e.name), ['B的书']);

    // 删除库 A，库 B 不受影响
    await repo.deleteLibrary(libA);
    expect((await repo.watchItems(libraryId: libB).first), hasLength(1));
    expect(await repo.getLibraries(), hasLength(1));
  });

  test('按分类与状态筛选', () async {
    final lib = await addLib('我的库');
    await repo.insertItem(
      ItemsCompanion.insert(
        libraryId: lib,
        name: '书1',
        category: '手办模型',
        price: 1,
        purchaseDate: DateTime(2020, 1, 1),
      ),
    );
    final e = await repo.insertItem(
      ItemsCompanion.insert(
        libraryId: lib,
        name: '耳机',
        category: '电子产品',
        price: 59,
        purchaseDate: DateTime(2025, 6, 1),
      ),
    );
    await repo.setDiscarded(await repo.getItem(e), true);

    final figures = await repo.watchItems(
      libraryId: lib,
      category: '手办模型',
    ).first;
    expect(figures, hasLength(1));
    expect(
        (await repo.watchItems(libraryId: lib, category: '图书').first),
        isEmpty);

    final discarded =
        await repo.watchItems(libraryId: lib, stillInUse: false).first;
    expect(discarded.map((d) => d.name), contains('耳机'));
  });

  test('演示库：新建库与演示库互不影响', () async {
    final demoId = await createDemoLibrary(db);
    await seedDemoItems(db, demoId);

    final demoCount = await repo.countItems(demoId);
    expect(demoCount, greaterThanOrEqualTo(8));

    final lib = await addLib('全新空库');
    expect(await repo.countItems(lib), 0);
    expect(
        (await repo.watchItems(libraryId: lib).first), isEmpty);

    // 新建库中添加物品，演示库不受影响
    await addItem(lib, name: '新库里的东西');
    expect(await repo.countItems(lib), 1);
    expect(await repo.countItems(demoId), demoCount);
  });
}
