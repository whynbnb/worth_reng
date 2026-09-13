import 'package:flutter/material.dart';

import '../data/item_repository.dart';
import '../models/categories.dart';
import '../utils/breakpoints.dart';
import '../utils/format.dart';

/// 数据状态总览页：由主页 AppBar 右上角按钮进入，不再占据主页空间。
class StatsPage extends StatelessWidget {
  final ItemRepository repository;
  final int libraryId;
  final String libraryName;

  const StatsPage({
    super.key,
    required this.repository,
    required this.libraryId,
    required this.libraryName,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('数据总览 · $libraryName'),
        centerTitle: false,
      ),
      body: Center(
        child: ConstrainedBox(
          constraints:
              const BoxConstraints(maxWidth: Breakpoints.contentMax),
          child: ListView(
            padding: const EdgeInsets.all(12),
            children: [
              _overviewCard(context),
              const SizedBox(height: 12),
              _categoryCard(context),
            ],
          ),
        ),
      ),
    );
  }

  // ---------- 总览 ----------

  Widget _overviewCard(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: StreamBuilder<Overview>(
          stream: repository.watchOverview(libraryId),
          builder: (context, snap) {
            final o = snap.data ?? Overview.empty;
            return Column(
              children: [
                Row(
                  children: [
                    _cell(
                        context, '累计购买', '${o.total} 件', scheme.primary),
                    _cell(context, '在用', '${o.inUse} 件', Colors.green),
                    _cell(
                        context, '已扔', '${o.discarded} 件', scheme.outline),
                    _cell(context, '累计花费', formatMoney(o.totalSpent),
                        scheme.primary),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  o.total == 0
                      ? '还没有记录，扔掉的每一件，都值得记录'
                      : '已扔部分合计 ${formatMoney(o.discardedSpent)}，还持有的价值 ${formatMoney(o.inUseSpent)}',
                  style: Theme.of(context)
                      .textTheme
                      .bodySmall
                      ?.copyWith(color: scheme.outline),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _cell(BuildContext context, String label, String value, Color color) {
    return Expanded(
      child: Column(
        children: [
          Text(value,
              style: Theme.of(context)
                  .textTheme
                  .titleMedium
                  ?.copyWith(color: color, fontWeight: FontWeight.bold),
              maxLines: 1,
              overflow: TextOverflow.ellipsis),
          const SizedBox(height: 2),
          Text(label,
              style: Theme.of(context)
                  .textTheme
                  .labelSmall
                  ?.copyWith(color: Theme.of(context).colorScheme.outline)),
        ],
      ),
    );
  }

  // ---------- 分类分布 ----------

  Widget _categoryCard(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('分类分布',
                style: Theme.of(context)
                    .textTheme
                    .titleSmall
                    ?.copyWith(fontWeight: FontWeight.bold)),
            const SizedBox(height: 4),
            Text('当前库内各分类的物品数与花费',
                style: Theme.of(context)
                    .textTheme
                    .bodySmall
                    ?.copyWith(color: scheme.outline)),
            const SizedBox(height: 8),
            StreamBuilder<List<CategoryStat>>(
              stream: repository.watchCategoryBreakdown(libraryId),
              builder: (context, snap) {
                if (!snap.hasData) {
                  return const Padding(
                    padding: EdgeInsets.all(16),
                    child: Center(child: CircularProgressIndicator()),
                  );
                }
                final stats = snap.data!;
                if (stats.isEmpty) {
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    child: Center(
                      child: Text('暂无数据',
                          style: Theme.of(context)
                              .textTheme
                              .bodySmall
                              ?.copyWith(color: scheme.outline)),
                    ),
                  );
                }
                final maxCount =
                    stats.map((s) => s.count).reduce((a, b) => a > b ? a : b);
                return Column(
                  children: [
                    for (final s in stats) _row(context, s, maxCount),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _row(BuildContext context, CategoryStat s, int maxCount) {
    final visual = ItemCategory.of(s.name);
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Icon(visual.icon, size: 18, color: visual.color),
          const SizedBox(width: 8),
          SizedBox(
            width: 72,
            child: Text(s.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodyMedium),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: maxCount == 0 ? 0 : s.count / maxCount,
                minHeight: 8,
                backgroundColor: scheme.surfaceContainerHighest,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Text('${s.count} 件',
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(fontWeight: FontWeight.bold)),
          const SizedBox(width: 10),
          SizedBox(
            width: 84,
            child: Text(formatMoney(s.total),
                textAlign: TextAlign.end,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context)
                    .textTheme
                    .bodySmall
                    ?.copyWith(color: scheme.outline)),
          ),
        ],
      ),
    );
  }
}
