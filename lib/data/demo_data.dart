import 'dart:math' as math;

import 'package:drift/drift.dart';
import 'package:image/image.dart' as img;

import 'database.dart';
import 'item_repository.dart';
import 'package:worth_reng/models/categories.dart';

/// 演示数据：预置在「演示数据」库中。
/// 用户新建的库不会包含任何演示数据。
Future<int> createDemoLibrary(AppDatabase db) async {
  return db.into(db.libraries).insert(
        LibrariesCompanion.insert(name: '演示数据', isDemo: const Value(true)),
      );
}

/// 向指定库写入一组示例物品（含程序生成的占位图）
Future<void> seedDemoItems(AppDatabase db, int libraryId) async {
  final now = DateTime.now();
  // 分类：每个库私有，演示库写入自己的分类副本；图书自动绑定元类型
  final catMap = <String, int>{};
  var order = 0;
  for (final name in ItemCategory.defaultNames) {
    catMap[name] = await db.into(db.categories).insert(
          CategoriesCompanion.insert(
            libraryId: libraryId,
            name: name,
            metaType: Value(ItemRepository.metaTypeForName(name)),
            sortOrder: Value(order++),
          ),
        );
  }
  final demoItems = <ItemsCompanion>[
    ItemsCompanion.insert(
      libraryId: libraryId,
      name: '《三体（全集）》',
      categoryId: Value(catMap['图书']!),
      brand: const Value('重庆出版社'),
      price: const Value(168),
      purchaseDate: DateTime(2022, 3, 15),
      notes: const Value('看完一遍，还会再读'),
    ),
    ItemsCompanion.insert(
      libraryId: libraryId,
      name: 'Kindle Paperwhite 5',
      categoryId: Value(catMap['电子产品']!),
      brand: const Value('Amazon'),
      price: const Value(998),
      purchaseDate: DateTime(2021, 6, 1),
      discardDate: Value(DateTime(2025, 8, 20)),
      stillInUse: const Value(false),
      notes: const Value('屏幕起泡了，修不如换'),
    ),
    ItemsCompanion.insert(
      libraryId: libraryId,
      name: '初音未来 1/7 手办',
      categoryId: Value(catMap['手办模型']!),
      brand: const Value('Good Smile'),
      price: const Value(699),
      purchaseDate: DateTime(2023, 2, 14),
      notes: const Value('绝版了，值得收藏'),
    ),
    ItemsCompanion.insert(
      libraryId: libraryId,
      name: 'Keychron K2 机械键盘',
      categoryId: Value(catMap['电子产品']!),
      brand: const Value('Keychron'),
      price: const Value(499),
      purchaseDate: DateTime(2022, 11, 1),
      notes: const Value('茶轴，手感很好'),
    ),
    ItemsCompanion.insert(
      libraryId: libraryId,
      name: '跑鞋 Gel-Kayano 28',
      categoryId: Value(catMap['运动户外']!),
      brand: const Value('ASICS'),
      price: const Value(649),
      purchaseDate: DateTime(2024, 4, 1),
      discardDate: Value(DateTime(2025, 6, 1)),
      stillInUse: const Value(false),
      notes: const Value('跑了 800km，缓震磨没了'),
    ),
    ItemsCompanion.insert(
      libraryId: libraryId,
      name: '漫画《20世纪少年》全套',
      categoryId: Value(catMap['图书']!),
      brand: const Value('东立'),
      price: const Value(560),
      purchaseDate: DateTime(2021, 1, 1),
      discardDate: Value(DateTime(2023, 1, 1)),
      stillInUse: const Value(false),
      notes: const Value('送给了朋友'),
    ),
    ItemsCompanion.insert(
      libraryId: libraryId,
      name: '保温杯',
      categoryId: Value(catMap['厨房用品']!),
      brand: const Value('膳魔师'),
      price: const Value(159),
      purchaseDate: DateTime(2025, 10, 1),
    ),
    ItemsCompanion.insert(
      libraryId: libraryId,
      name: '头戴式降噪耳机',
      categoryId: Value(catMap['电子产品']!),
      brand: const Value('Sony'),
      price: const Value(2399),
      purchaseDate: DateTime(2024, 11, 11),
      notes: const Value('通勤神器'),
    ),
  ];

  for (var i = 0; i < demoItems.length; i++) {
    final itemId = await db.into(db.items).insert(
          demoItems[i].copyWith(
            createdAt: Value(now),
            updatedAt: Value(now),
          ),
        );

    // 每件物品：1 张宣传图 + 1 张到手实拍；部分再加 1 张状态图
    final hue = (i * 47) % 360.0;
    await _insertGenerated(db, itemId, '宣传图', null, hue, 0.45, 0.62);
    await _insertGenerated(db, itemId, '到手实拍', null, hue, 0.35, 0.42);
    if (i % 3 == 0) {
      await _insertGenerated(
          db, itemId, '状态图', '使用一年后', hue, 0.25, 0.55);
    }
  }
}

Future<void> _insertGenerated(AppDatabase db, int itemId, String? tag,
    String? caption, double hue, double sat, double light) async {
  final full = _generatePlaceholder(800, 600, hue, sat, light);
  final thumb = _generatePlaceholder(320, 240, hue, sat, light);
  await db.into(db.itemImages).insert(ItemImagesCompanion.insert(
        itemId: itemId,
        bytes: Uint8List.fromList(img.encodeJpg(full, quality: 85)),
        thumb: Uint8List.fromList(img.encodeJpg(thumb, quality: 70)),
        tag: Value(tag),
        caption: Value(caption),
        sortOrder: const Value(0),
      ));
}

img.Image _generatePlaceholder(
    int w, int h, double hue, double sat, double light) {
  final rgb = List<int>.filled(3, 0);
  img.hslToRgb(hue, sat, light, rgb);
  final image = img.Image(width: w, height: h);
  img.fill(image,
      color: img.ColorRgb8(rgb[0], rgb[1], rgb[2]));
  final rnd = math.Random((w * h + (hue * 10).round()) & 0x7fffffff);
  final accent = img.ColorRgb8(
    math.min(255, rgb[0] + 60),
    math.min(255, rgb[1] + 60),
    math.min(255, rgb[2] + 60),
  );
  for (var k = 0; k < 5; k++) {
    final rw = 40 + rnd.nextInt(math.max(1, w ~/ 3));
    final rh = 40 + rnd.nextInt(math.max(1, h ~/ 3));
    final rx = rnd.nextInt(math.max(1, w - rw));
    final ry = rnd.nextInt(math.max(1, h - rh));
    img.fillRect(image,
        x1: rx, y1: ry, x2: rx + rw, y2: ry + rh, color: accent);
  }
  // 顶部色条
  img.fillRect(image,
      x1: 0, y1: 0, x2: w, y2: (h * 0.08).round(), color: accent);
  return image;
}

/// 供测试使用：生成一张占位图 JPEG 字节
Uint8List placeholderJpeg({
  int w = 320,
  int h = 240,
  double hue = 180,
}) {
  final image = _generatePlaceholder(w, h, hue, 0.4, 0.5);
  return Uint8List.fromList(img.encodeJpg(image, quality: 85));
}
