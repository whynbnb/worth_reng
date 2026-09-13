import 'package:flutter/material.dart';

/// 物品分类：仅限实体物品。
/// 注意：数字订阅、游戏等虚拟商品不属于本应用记录范围。
class ItemCategory {
  final String name;
  final IconData icon;
  final Color color;

  const ItemCategory(this.name, this.icon, this.color);

  static const book =
      ItemCategory('图书', Icons.menu_book_outlined, Color(0xFF8D6E63));
  static const electronics =
      ItemCategory('电子产品', Icons.devices_other_outlined, Color(0xFF3949AB));
  static const figure =
      ItemCategory('手办模型', Icons.toys_outlined, Color(0xFFD81B60));
  static const clothing =
      ItemCategory('服饰鞋包', Icons.checkroom_outlined, Color(0xFF00897B));
  static const home =
      ItemCategory('家具家居', Icons.chair_outlined, Color(0xFF6D4C41));
  static const kitchen =
      ItemCategory('厨房用品', Icons.kitchen_outlined, Color(0xFFF4511E));
  static const sports =
      ItemCategory('运动户外', Icons.directions_bike_outlined, Color(0xFF43A047));
  static const stationery =
      ItemCategory('文具办公', Icons.edit_note_outlined, Color(0xFF5E35B1));
  static const beauty =
      ItemCategory('美妆个护', Icons.spa_outlined, Color(0xFFEC407A));
  static const tool =
      ItemCategory('工具五金', Icons.handyman_outlined, Color(0xFF546E7A));
  static const collectible =
      ItemCategory('收藏周边', Icons.auto_awesome_outlined, Color(0xFFF9A825));
  static const other =
      ItemCategory('其他', Icons.category_outlined, Color(0xFF78909C));

  static const List<ItemCategory> all = [
    book,
    electronics,
    figure,
    clothing,
    home,
    kitchen,
    sports,
    stationery,
    beauty,
    tool,
    collectible,
    other,
  ];

  static ItemCategory of(String name) {
    for (final c in all) {
      if (c.name == name) return c;
    }
    // 每个库可自定义分类：未知名称按名称哈希取配色
    const palette = [
      Color(0xFF5C6BC0), Color(0xFF26A69A), Color(0xFFEF5350),
      Color(0xFFAB47BC), Color(0xFFFF7043), Color(0xFF66BB6A),
      Color(0xFFFFCA28), Color(0xFF42A5F5), Color(0xFF8D6E63),
      Color(0xFF78909C),
    ];
    final h = name.hashCode.abs();
    return ItemCategory(
      name,
      Icons.label_outline,
      palette[h % palette.length],
    );
  }

  /// 新库 / 迁移时的默认分类名单（每库一份独立副本）
  static List<String> get defaultNames =>
      all.map((c) => c.name).toList(growable: false);
}
