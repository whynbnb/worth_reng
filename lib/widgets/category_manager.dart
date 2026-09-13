import 'package:flutter/material.dart';

import '../data/database.dart';
import '../data/item_repository.dart';
import '../models/categories.dart';

/// 分类管理对话框：每个库拥有独立分类，这里管理当前库的分类。
/// 支持新增、重命名、删除（被物品引用的分类不可删除）。
class CategoryManagerDialog extends StatefulWidget {
  final ItemRepository repository;
  final int libraryId;

  const CategoryManagerDialog({
    super.key,
    required this.repository,
    required this.libraryId,
  });

  static Future<void> show(
    BuildContext context, {
    required ItemRepository repository,
    required int libraryId,
  }) {
    return showDialog<void>(
      context: context,
      builder: (_) => CategoryManagerDialog(
        repository: repository,
        libraryId: libraryId,
      ),
    );
  }

  @override
  State<CategoryManagerDialog> createState() => _CategoryManagerDialogState();
}

class _CategoryManagerDialogState extends State<CategoryManagerDialog> {
  final _nameController = TextEditingController();

  ItemRepository get _repo => widget.repository;

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AlertDialog(
      title: const Text('管理分类'),
      content: SizedBox(
        width: 320,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _nameController,
                    decoration: const InputDecoration(
                      isDense: true,
                      hintText: '新分类名称',
                      border: OutlineInputBorder(),
                    ),
                    onSubmitted: (_) => _add(),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  tooltip: '添加分类',
                  icon: const Icon(Icons.add, size: 20),
                  onPressed: _add,
                ),
              ],
            ),
            const SizedBox(height: 8),
            Flexible(
              child: StreamBuilder<List<Category>>(
                stream: _repo.watchCategories(widget.libraryId),
                builder: (context, snap) {
                  final categories = snap.data ?? const <Category>[];
                  if (categories.isEmpty) {
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      child: Column(
                        children: [
                          Text('本库还没有分类',
                              style: Theme.of(context)
                                  .textTheme
                                  .bodySmall
                                  ?.copyWith(color: scheme.outline)),
                          const SizedBox(height: 8),
                          TextButton.icon(
                            onPressed: _addDefaults,
                            icon: const Icon(Icons.playlist_add, size: 18),
                            label: const Text('添加常用分类'),
                          ),
                        ],
                      ),
                    );
                  }
                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton.icon(
                          onPressed: _addDefaults,
                          icon: const Icon(Icons.playlist_add, size: 16),
                          label: const Text('补齐常用分类',
                              style: TextStyle(fontSize: 12)),
                        ),
                      ),
                      Flexible(
                        child: ListView.builder(
                          shrinkWrap: true,
                          itemCount: categories.length,
                          itemBuilder: (context, i) =>
                              _tile(context, categories[i]),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('完成')),
      ],
    );
  }

  void _toast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Widget _tile(BuildContext context, Category c) {
    final visual = ItemCategory.of(c.name);
    final scheme = Theme.of(context).colorScheme;
    final metaName =
        c.metaType == null ? null : kMetaTypeNames[c.metaType];
    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      leading: Icon(visual.icon, color: visual.color),
      title: Row(
        children: [
          Text(c.name),
          if (metaName != null) ...[
            const SizedBox(width: 6),
            Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
              decoration: BoxDecoration(
                color: scheme.tertiary.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text('$metaName元类型',
                  style:
                      TextStyle(fontSize: 10, color: scheme.tertiary)),
            ),
          ],
        ],
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: '绑定元类型',
            icon: Icon(
              c.metaType == null
                  ? Icons.link_off
                  : Icons.link,
              size: 18,
              color: c.metaType == null ? null : scheme.tertiary,
            ),
            onPressed: () => _bindMeta(c),
          ),
          IconButton(
            tooltip: '重命名',
            icon: const Icon(Icons.edit_outlined, size: 18),
            onPressed: () => _rename(c),
          ),
          IconButton(
            tooltip: '删除',
            icon: Icon(Icons.delete_outline, size: 18, color: scheme.error),
            onPressed: () => _delete(c),
          ),
        ],
      ),
    );
  }

  /// 绑定 / 解除元类型（如把「漫画」绑定为图书，即拥有图书专属字段）
  Future<void> _bindMeta(Category c) async {
    // '' 表示不绑定（RadioGroup 不便直接使用 null 值）
    String selected = c.metaType ?? '';
    final result = await showDialog<String>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text('「${c.name}」绑定元类型'),
          content: RadioGroup<String>(
            groupValue: selected,
            onChanged: (v) => setDialogState(() => selected = v ?? ''),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                RadioListTile<String>(
                  contentPadding: EdgeInsets.zero,
                  value: '',
                  title: const Text('不绑定'),
                  subtitle: const Text('普通分类，无专属字段'),
                ),
                RadioListTile<String>(
                  contentPadding: EdgeInsets.zero,
                  value: bookMetaType,
                  secondary: const Icon(Icons.menu_book_outlined),
                  title: const Text('图书'),
                  subtitle: const Text('拥有 ISBN、出版社、作者等专属信息'),
                ),
                RadioListTile<String>(
                  contentPadding: EdgeInsets.zero,
                  value: figureMetaType,
                  secondary: const Icon(Icons.toys_outlined),
                  title: const Text('手办'),
                  subtitle: const Text('拥有 IP、类型、厂商等专属信息'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context, c.metaType ?? ''),
                child: const Text('取消')),
            FilledButton(
                onPressed: () => Navigator.pop(context, selected),
                child: const Text('确定')),
          ],
        ),
      ),
    );
    if (result == null) return;
    final meta = result.isEmpty ? null : result;
    if (meta == c.metaType) return;
    await _repo.setCategoryMeta(c.id, meta);
  }

  /// 把还没添加的常用分类批量加入本库（已存在的跳过，不影响其他库）
  Future<void> _addDefaults() async {
    final existing = await _repo.getCategories(widget.libraryId);
    final names = existing.map((c) => c.name).toSet();
    for (final name in ItemCategory.defaultNames) {
      if (!names.contains(name)) {
        await _repo.insertCategory(widget.libraryId, name);
      }
    }
  }

  Future<void> _add() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) return;
    _nameController.clear();
    await _repo.insertCategory(widget.libraryId, name);
  }

  Future<void> _rename(Category c) async {
    final controller = TextEditingController(text: c.name);
    final name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('重命名分类'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration:
              const InputDecoration(border: OutlineInputBorder()),
          onSubmitted: (v) => Navigator.pop(context, v),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('取消')),
          FilledButton(
              onPressed: () => Navigator.pop(context, controller.text),
              child: const Text('确定')),
        ],
      ),
    );
    if (name == null || name.trim().isEmpty || name.trim() == c.name) return;
    await _repo.renameCategory(c.id, name);
  }

  Future<void> _delete(Category c) async {
    try {
      await _repo.deleteCategory(c.id);
    } catch (e) {
      _toast('$e'.replaceFirst('Exception: ', ''));
    }
  }
}
