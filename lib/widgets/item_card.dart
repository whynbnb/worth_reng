import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../models/categories.dart';
import '../data/database.dart';
import '../data/item_repository.dart';
import '../utils/format.dart';

class ItemCard extends StatefulWidget {
  final ItemWithCategory entry;
  final ItemRepository repository;
  final VoidCallback onTap;

  const ItemCard({
    super.key,
    required this.entry,
    required this.repository,
    required this.onTap,
  });

  @override
  State<ItemCard> createState() => _ItemCardState();
}

class _ItemCardState extends State<ItemCard> {
  late Future<Uint8List?> _thumbFuture;

  @override
  void initState() {
    super.initState();
    _thumbFuture = widget.repository.firstThumb(widget.entry.item.id);
  }

  @override
  void didUpdateWidget(covariant ItemCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 物品或图片更新后重新读取缩略图，其余重建复用已有 Future
    if (oldWidget.repository != widget.repository ||
        oldWidget.entry.item.id != widget.entry.item.id ||
        oldWidget.entry.item.updatedAt != widget.entry.item.updatedAt) {
      _thumbFuture = widget.repository.firstThumb(widget.entry.item.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final entry = widget.entry;
    final item = entry.item;
    final scheme = Theme.of(context).colorScheme;
    final category = ItemCategory.of(entry.categoryName);
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: widget.onTap,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: SizedBox(
                  width: 56,
                  height: 56,
                  child: FutureBuilder<Uint8List?>(
                    future: _thumbFuture,
                    builder: (context, snap) {
                      if (snap.hasData) {
                        return Image.memory(snap.data!,
                            fit: BoxFit.cover,
                            gaplessPlayback: true);
                      }
                      return Container(
                        color: category.color.withValues(alpha: 0.15),
                        child: Icon(category.icon, color: category.color),
                      );
                    },
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            item.name,
                            style: Theme.of(context)
                                .textTheme
                                .titleMedium
                                ?.copyWith(fontWeight: FontWeight.w600),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        _statusBadge(context),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Icon(category.icon, size: 14, color: category.color),
                        const SizedBox(width: 3),
                        Text(entry.categoryName,
                            style: Theme.of(context)
                                .textTheme
                                .bodySmall
                                ?.copyWith(color: category.color)),
                        const SizedBox(width: 8),
                        Text(
                          '购入 ${formatDate(item.purchaseDate)}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                    if (item.brand != null && item.brand!.isNotEmpty)
                      Text(item.brand!,
                          style: Theme.of(context)
                              .textTheme
                              .bodySmall
                              ?.copyWith(color: scheme.outline)),
                    Text(
                      item.stillInUse
                          ? '已陪伴 ${daysWith(item.purchaseDate, null)} 天'
                          : '丢弃于 ${formatDate(item.discardDate)}，使用 ${daysWith(item.purchaseDate, item.discardDate)} 天',
                      style: Theme.of(context)
                          .textTheme
                          .bodySmall
                          ?.copyWith(color: scheme.outline),
                    ),
                  ],
                ),
              ),
              Text(
                _priceText(item),
                style: Theme.of(context)
                    .textTheme
                    .titleSmall
                    ?.copyWith(color: scheme.primary, fontWeight: FontWeight.bold),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// 展示价格：优先买入价，其次原价、最低价；均未填则显示「未记录」
  static String _priceText(Item item) {
    final p = item.price ?? item.originalPrice ?? item.lowestPrice;
    return p == null ? '未记录' : formatMoney(p);
  }

  Widget _statusBadge(BuildContext context) {
    final item = widget.entry.item;
    final color = item.stillInUse ? Colors.green : Colors.grey;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        item.stillInUse ? '在用' : '已扔',
        style: TextStyle(
            color: color, fontSize: 11, fontWeight: FontWeight.bold),
      ),
    );
  }
}
