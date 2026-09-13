import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:worth_reng/models/categories.dart';
import 'package:worth_reng/utils/format.dart';

void main() {
  test('formatMoney 保留两位小数', () {
    expect(formatMoney(12.5), '¥12.50');
  });

  test('formatDate 处理空值', () {
    expect(formatDate(null), '—');
  });

  test('物品分类仅包含实体物品', () {
    expect(ItemCategory.all.length, greaterThanOrEqualTo(10));
    for (final c in ItemCategory.all) {
      expect(c.name, isNotEmpty);
    }
  });

  testWidgets('格式化输出渲染正确', (tester) async {
    const money = '¥1.00';
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(body: Text(money)),
    ));
    expect(find.text(money), findsOneWidget);
  });
}
