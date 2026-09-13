import 'package:flutter/material.dart';

import '../data/item_repository.dart';
import '../utils/format.dart';

class StatsBar extends StatelessWidget {
  final ItemRepository repository;
  final int libraryId;

  const StatsBar({
    super.key,
    required this.repository,
    required this.libraryId,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      margin: const EdgeInsets.fromLTRB(12, 12, 12, 4),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: StreamBuilder<Overview>(
          stream: repository.watchOverview(libraryId),
          builder: (context, snap) {
            final o = snap.data ?? Overview.empty;
            return Column(
              children: [
                Row(
                  children: [
                    _cell(context, '累计购买', '${o.total} 件', scheme.primary),
                    _cell(context, '在用', '${o.inUse} 件', Colors.green),
                    _cell(context, '已扔', '${o.discarded} 件', scheme.outline),
                    _cell(
                        context, '累计花费', formatMoney(o.totalSpent), scheme.primary),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  o.discardedSpent > 0
                      ? '已扔部分合计 ${formatMoney(o.discardedSpent)}，还持有的价值 ${formatMoney(o.inUseSpent)}'
                      : '扔掉的每一件，都值得记录',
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
}
