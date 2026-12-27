import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../data/database.dart';
import '../data/item_repository.dart';
import '../models/book_info.dart';
import '../models/categories.dart';
import '../models/figure_info.dart';
import '../utils/breakpoints.dart';
import '../utils/format.dart';
import '../widgets/image_viewer.dart';
import 'item_edit_page.dart';

class ItemDetailPage extends StatefulWidget {
  final Item item;
  final ItemRepository repository;

  const ItemDetailPage({super.key, required this.item, required this.repository});

  @override
  State<ItemDetailPage> createState() => _ItemDetailPageState();
}

class _ItemDetailPageState extends State<ItemDetailPage> {
  late Item _item;
  Category? _category;

  @override
  void initState() {
    super.initState();
    _item = widget.item;
    _loadCategory();
  }

  ItemRepository get _repo => widget.repository;

  Future<void> _loadCategory() async {
    final catId = _item.categoryId;
    if (catId == null) return;
    final c = await _repo.getCategoryById(catId);
    if (mounted) setState(() => _category = c);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final category = ItemCategory.of(_category?.name ?? '其他');
    return Scaffold(
      // 物品名在正文中已大字展示，顶栏只留操作
      appBar: AppBar(
        actions: [
          IconButton(
            tooltip: '编辑',
            icon: const Icon(Icons.edit_outlined),
            onPressed: _edit,
          ),
          IconButton(
            tooltip: '删除',
            icon: const Icon(Icons.delete_outline),
            onPressed: _delete,
          ),
        ],
      ),
      body: StreamBuilder<List<ItemImage>>(
        stream: _repo.watchImages(_item.id),
        builder: (context, snap) {
          final images = snap.data ?? const <ItemImage>[];
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                  maxWidth: Breakpoints.contentMax),
              child: ListView(
                padding: const EdgeInsets.all(12),
                children: [
                  _header(category, scheme),
                  const SizedBox(height: 12),
                  _infoCard(),
                  const SizedBox(height: 12),
                  _actionBar(scheme),
                  const SizedBox(height: 12),
                  _imagesSection(images),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  // ---------- 头部 ----------

  Widget _header(ItemCategory category, ColorScheme scheme) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            CircleAvatar(
              radius: 26,
              backgroundColor: category.color.withValues(alpha: 0.15),
              child: Icon(category.icon, color: category.color, size: 28),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _priceDisplay(),
                    style: Theme.of(context)
                        .textTheme
                        .headlineSmall
                        ?.copyWith(
                            color: scheme.primary,
                            fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${category.name} · 已陪伴 ${daysWith(_item.purchaseDate, _item.stillInUse ? null : _item.discardDate)} 天',
                    style: Theme.of(context)
                        .textTheme
                        .bodySmall
                        ?.copyWith(color: scheme.outline),
                  ),
                ],
              ),
            ),
            _statusChip(),
          ],
        ),
      ),
    );
  }

  /// 头部大字价格：买入价优先，其次原价、最低价
  String _priceDisplay() {
    final p = _item.price ?? _item.originalPrice ?? _item.lowestPrice;
    return p == null ? '未记录价格' : formatMoney(p);
  }

  Widget _statusChip() {
    final color = _item.stillInUse ? Colors.green : Colors.grey;
    return Chip(
      avatar: Icon(_item.stillInUse ? Icons.check_circle : Icons.delete,
          size: 16, color: color),
      label: Text(
        _item.stillInUse ? '在用' : '已扔',
        style: TextStyle(color: color, fontWeight: FontWeight.bold),
      ),
      backgroundColor: color.withValues(alpha: 0.1),
      side: BorderSide.none,
      padding: EdgeInsets.zero,
      labelPadding: const EdgeInsets.only(right: 4),
    );
  }

  // ---------- 信息 ----------

  Widget _infoCard() {
    final book = BookInfo.fromMap(_item.extra ?? const {});
    final figure = FigureInfo.fromMap(_item.extra ?? const {});
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        child: Column(
          children: [
            _row('购入时间', formatDate(_item.purchaseDate)),
            _row('丢弃时间', formatDate(_item.discardDate)),
            if (_item.originalPrice != null)
              _row('原价', formatMoney(_item.originalPrice!)),
            if (_item.price != null) _row('买入价', formatMoney(_item.price!)),
            if (_item.lowestPrice != null)
              _row('最低价', formatMoney(_item.lowestPrice!)),
            if (_category != null) _row('分类', _category!.name),
            if (_item.brand != null && _item.brand!.trim().isNotEmpty)
              _row('品牌', _item.brand!),
            if (book.author.isNotEmpty) _row('作者', book.author),
            if (book.publisher.isNotEmpty) _row('出版社', book.publisher),
            if (book.isbn.isNotEmpty) _row('ISBN', book.isbn),
            if (book.pubYear.isNotEmpty) _row('出版年份', book.pubYear),
            if (figure.ip.isNotEmpty) _row('IP', figure.ip),
            if (figure.character.isNotEmpty) _row('角色', figure.character),
            if (figure.type.isNotEmpty) _row('类型', figure.type),
            if (figure.maker.isNotEmpty) _row('厂商', figure.maker),
            if (_item.notes != null && _item.notes!.trim().isNotEmpty)
              _row('备注', _item.notes!, maxLines: 5),
          ],
        ),
      ),
    );
  }

  Widget _row(String label, String value, {int maxLines = 1}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 72,
            child: Text(
              label,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.outline),
            ),
          ),
          Expanded(
            child: Text(value,
                style: Theme.of(context).textTheme.bodyMedium,
                maxLines: maxLines,
                overflow: TextOverflow.ellipsis),
          ),
        ],
      ),
    );
  }

  // ---------- 操作 ----------

  Widget _actionBar(ColorScheme scheme) {
    return Row(
      children: [
        Expanded(
          child: FilledButton.tonalIcon(
            // 已扔状态下禁用，避免重复点击覆盖原有丢弃时间
            onPressed: _item.stillInUse
                ? () async {
                    await _repo.setDiscarded(_item, true);
                    _reload();
                  }
                : null,
            icon: const Icon(Icons.delete_outline, size: 18),
            label: const Text('标记为已扔'),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: FilledButton.tonalIcon(
            onPressed: _item.stillInUse
                ? null
                : () async {
                    await _repo.setDiscarded(_item, false);
                    _reload();
                  },
            icon: const Icon(Icons.replay, size: 18),
            label: const Text('仍在使用'),
          ),
        ),
      ],
    );
  }

  // ---------- 图片 ----------

  Widget _imagesSection(List<ItemImage> all) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text('图片',
                    style: Theme.of(context)
                        .textTheme
                        .titleSmall
                        ?.copyWith(fontWeight: FontWeight.bold)),
                const SizedBox(width: 6),
                Text('${all.length} 张',
                    style: Theme.of(context)
                        .textTheme
                        .bodySmall
                        ?.copyWith(
                            color: Theme.of(context).colorScheme.outline)),
              ],
            ),
            const SizedBox(height: 8),
            if (all.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  '暂无图片，可在编辑页添加',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              )
            else
              _gallery(all),
          ],
        ),
      ),
    );
  }

  /// 窄屏：横向滚动条带；宽屏：自动换行的网格
  Widget _gallery(List<ItemImage> list) {
    const tile = 116.0;
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact =
            Breakpoints.isCompact(constraints.maxWidth);
        if (compact) {
          return SizedBox(
            height: tile,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: list.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (context, i) =>
                  _thumbTile(list[i], list, size: tile),
            ),
          );
        }
        return Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final image in list) _thumbTile(image, list, size: tile * 1.4),
          ],
        );
      },
    );
  }

  Widget _thumbTile(ItemImage image, List<ItemImage> list,
      {double size = 116}) {
    return GestureDetector(
      onTap: () => _openViewer(list, image),
      onLongPress: () => _openViewer(list, image),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: SizedBox(
          width: size,
          height: size,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Image.memory(image.thumb, fit: BoxFit.cover, gaplessPlayback: true),
              if (image.tag != null && image.tag!.isNotEmpty)
                Positioned(
                  top: 0,
                  left: 0,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 5, vertical: 2),
                    decoration: const BoxDecoration(
                      color: Colors.black54,
                      borderRadius: BorderRadius.only(
                        topLeft: Radius.circular(8),
                        bottomRight: Radius.circular(8),
                      ),
                    ),
                    child: Text(
                      image.tag!,
                      style: const TextStyle(
                          color: Colors.white, fontSize: 10),
                    ),
                  ),
                ),
              if (image.caption != null && image.caption!.isNotEmpty)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: Container(
                    color: Colors.black54,
                    padding:
                        const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                    child: Text(
                      image.caption!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          color: Colors.white, fontSize: 10),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  void _openViewer(List<ItemImage> list, ItemImage current) {
    final images =
        list.map<Uint8List>((e) => e.bytes).toList(growable: false);
    String annotation(ItemImage e) {
      final parts = <String>[
        if (e.tag != null && e.tag!.isNotEmpty) '#${e.tag}',
        if (e.caption != null && e.caption!.isNotEmpty) e.caption!,
      ];
      return parts.join('  ');
    }

    final captions =
        list.map((e) => annotation(e)).toList(growable: false);
    ImageViewer.show(
      context,
      images: images,
      captions: captions,
      initialIndex: list.indexOf(current).clamp(0, list.length - 1),
    );
  }

  // ---------- 动作 ----------

  void _reload() {
    _repo.getItem(_item.id).then((fresh) {
      if (mounted) {
        setState(() {
          _item = fresh.item;
        });
        _loadCategory();
      }
    });
  }

  Future<void> _edit() async {
    final changed = await Navigator.of(context).push<bool>(MaterialPageRoute(
      builder: (_) => ItemEditPage(
        item: _item,
        repository: _repo,
        libraryId: _item.libraryId,
      ),
    ));
    if (changed == true) _reload();
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('删除物品'),
        content: Text('确定删除「${_item.name}」及其全部图片吗？此操作不可恢复。'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('取消')),
          FilledButton(
              style: FilledButton.styleFrom(
                  backgroundColor: Theme.of(context).colorScheme.error),
              onPressed: () => Navigator.pop(context, true),
              child: const Text('删除')),
        ],
      ),
    );
    if (ok == true && mounted) {
      await _repo.deleteItem(_item.id);
      if (mounted) Navigator.of(context).pop();
    }
  }
}
