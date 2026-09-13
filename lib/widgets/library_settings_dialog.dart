import 'package:flutter/material.dart';

import '../data/database.dart';
import '../data/item_repository.dart';
import '../models/categories.dart';
import '../state/app_state.dart';
import 'category_manager.dart';

/// 库设置对话框：重命名、默认分类、单一分类模式，
/// 并可跳转管理该库的分类、删除库。
class LibrarySettingsDialog extends StatefulWidget {
  final AppState appState;
  final ItemRepository repository;
  final int libraryId;

  const LibrarySettingsDialog({
    super.key,
    required this.appState,
    required this.repository,
    required this.libraryId,
  });

  static Future<void> show(
    BuildContext context, {
    required AppState appState,
    required ItemRepository repository,
    required int libraryId,
  }) {
    return showDialog<void>(
      context: context,
      builder: (_) => LibrarySettingsDialog(
        appState: appState,
        repository: repository,
        libraryId: libraryId,
      ),
    );
  }

  @override
  State<LibrarySettingsDialog> createState() => _LibrarySettingsDialogState();
}

class _LibrarySettingsDialogState extends State<LibrarySettingsDialog> {
  TextEditingController? _name;
  int? _defaultCategoryId;
  bool _singleCategory = false;
  bool _saving = false;

  Library? _library;

  ItemRepository get _repo => widget.repository;
  AppState get _appState => widget.appState;

  @override
  void initState() {
    super.initState();
    _loadLibrary();
  }

  Future<void> _loadLibrary() async {
    final lib = await _repo.getLibrary(widget.libraryId);
    if (!mounted) return;
    setState(() {
      _library = lib;
      _name = TextEditingController(text: lib?.name ?? '');
      _defaultCategoryId = lib?.defaultCategoryId;
      _singleCategory = lib?.singleCategory ?? false;
    });
  }

  @override
  void dispose() {
    _name?.dispose();
    super.dispose();
  }

  void _toast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _save() async {
    if (_singleCategory && _defaultCategoryId == null) {
      _toast('单一分类模式需要先选择一个分类');
      return;
    }
    setState(() => _saving = true);
    try {
      final name = _name?.text.trim() ?? '';
      if (name.isNotEmpty && name != _library?.name) {
        await _appState.renameLibrary(widget.libraryId, name);
      }
      await _appState.updateLibrarySettings(
        widget.libraryId,
        defaultCategoryId: _defaultCategoryId,
        singleCategory: _singleCategory,
      );
      if (mounted) Navigator.pop(context);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_library == null) {
      return const AlertDialog(
        content: SizedBox(
          width: 320,
          child: Center(child: CircularProgressIndicator()),
        ),
      );
    }
    return AlertDialog(
      title: const Text('库设置'),
      content: SizedBox(
        width: 340,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _name!,
              decoration: const InputDecoration(
                labelText: '库名称',
                border: OutlineInputBorder(),
              ),
            ),            const SizedBox(height: 12),
            StreamBuilder<List<Category>>(
              stream: _repo.watchCategories(widget.libraryId),
              builder: (context, snap) {
                final categories = snap.data ?? const <Category>[];
                if (_defaultCategoryId != null &&
                    !categories.any((c) => c.id == _defaultCategoryId)) {
                  _defaultCategoryId = null;
                }
                return DropdownButtonFormField<int>(
                  initialValue: _defaultCategoryId,
                  decoration: const InputDecoration(
                    labelText: '默认分类（新建物品时自动选中）',
                    border: OutlineInputBorder(),
                  ),
                  items: [
                    for (final c in categories)
                      DropdownMenuItem(
                        value: c.id,
                        child: Row(
                          children: [
                            Icon(ItemCategory.of(c.name).icon, size: 18),
                            const SizedBox(width: 8),
                            Text(c.name),
                          ],
                        ),
                      ),
                  ],
                  onChanged: (v) => setState(() => _defaultCategoryId = v),
                );
              },
            ),
            const SizedBox(height: 4),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('单一分类模式'),
              subtitle: const Text('整个库共用一个分类，录入时不显示分类选择'),
              value: _singleCategory,
              onChanged: (v) {
                setState(() {
                  _singleCategory = v;
                  if (v && _defaultCategoryId == null) {
                    // 提示用户选择；默认分类为空时保存会被拦截
                  }
                });
              },
            ),
            const SizedBox(height: 4),
            OutlinedButton.icon(
              onPressed: () {
                CategoryManagerDialog.show(
                  context,
                  repository: _repo,
                  libraryId: widget.libraryId,
                );
              },
              icon: const Icon(Icons.category_outlined, size: 18),
              label: const Text('管理分类…'),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('取消'),
        ),
        FilledButton.icon(
          onPressed: _saving ? null : _save,
          icon: _saving
              ? const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.save_outlined, size: 18),
          label: const Text('保存'),
        ),
      ],
    );
  }
}
