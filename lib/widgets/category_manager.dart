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
    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      leading: Icon(visual.icon, color: visual.color),
      title: Text(c.name),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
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
