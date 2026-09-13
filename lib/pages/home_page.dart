import 'package:flutter/material.dart';

import '../data/database.dart';
import '../data/item_repository.dart';
import '../models/categories.dart';
import '../state/app_state.dart';
import '../widgets/item_card.dart';
import '../widgets/stats_bar.dart';
import 'item_detail_page.dart';
import 'item_edit_page.dart';

enum StatusFilter { all, inUse, discarded }

enum _LibraryMenuAction { create, manage }

class HomePage extends StatefulWidget {
  final ItemRepository repository;
  final AppState appState;

  const HomePage({
    super.key,
    required this.repository,
    required this.appState,
  });

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  String _search = '';
  String? _category;
  StatusFilter _status = StatusFilter.all;

  AppState get _app => widget.appState;
  ItemRepository get _repo => widget.repository;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListenableBuilder(
      listenable: _app,
      builder: (context, _) {
        final lib = _app.current;
        if (lib == null) {
          return const Scaffold(
              body: Center(child: CircularProgressIndicator()));
        }
        return Scaffold(
          appBar: AppBar(
            title: const Text('什么值得扔'),
            centerTitle: false,
            actions: [
              _libraryPicker(),
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Center(
                  child: Text('Worth Reng',
                      style: Theme.of(context)
                          .textTheme
                          .labelMedium
                          ?.copyWith(color: scheme.outline)),
                ),
              ),
            ],
          ),
          floatingActionButton: FloatingActionButton.extended(
            onPressed: () => _openEditor(null, lib.id),
            icon: const Icon(Icons.add),
            label: const Text('添加物品'),
          ),
          body: Column(
            children: [
              StatsBar(repository: _repo, libraryId: lib.id),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                child: TextField(
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: '搜索名称 / 品牌 / 备注',
                    prefixIcon: const Icon(Icons.search),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    contentPadding:
                        const EdgeInsets.symmetric(vertical: 8),
                  ),
                  onChanged: (v) => setState(() => _search = v),
                ),
              ),
              SizedBox(
                height: 44,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  children: [
                    _categoryChip(null, '全部'),
                    ...ItemCategory.all
                        .map((c) => _categoryChip(c.name, c.name)),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
                child: SegmentedButton<StatusFilter>(
                  segments: const [
                    ButtonSegment(value: StatusFilter.all, label: Text('全部')),
                    ButtonSegment(
                        value: StatusFilter.inUse,
                        label: Text('在用'),
                        icon: Icon(Icons.check_circle_outline, size: 16)),
                    ButtonSegment(
                        value: StatusFilter.discarded,
                        label: Text('已扔'),
                        icon: Icon(Icons.delete_outline, size: 16)),
                  ],
                  selected: {_status},
                  onSelectionChanged: (s) =>
                      setState(() => _status = s.first),
                  showSelectedIcon: false,
                ),
              ),
              Expanded(child: _buildList(lib.id)),
            ],
          ),
        );
      },
    );
  }

  // ---------- 库切换与管理 ----------

  Widget _libraryPicker() {
    final lib = _app.current!;
    return Padding(
      padding: const EdgeInsets.only(right: 4),
      child: PopupMenuButton<Object>(
        tooltip: '切换 / 管理库',
        onSelected: (value) async {
          if (value is Library) {
            await _app.switchTo(value);
          } else if (value == _LibraryMenuAction.create) {
            await _showCreateDialog();
          } else if (value == _LibraryMenuAction.manage) {
            await _showManageDialog();
          }
        },
        itemBuilder: (context) => [
          const PopupMenuItem(
            enabled: false,
            child: Text('选择库', style: TextStyle(fontSize: 12)),
          ),
          for (final l in _app.libraries)
            CheckedPopupMenuItem<Library>(
              value: l,
              checked: l.id == lib.id,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(child: Text(l.name, maxLines: 1)),
                  if (l.isDemo) ...[
                    const SizedBox(width: 6),
                    Text('演示',
                        style: TextStyle(
                            fontSize: 10,
                            color: Theme.of(context).colorScheme.primary)),
                  ],
                ],
              ),
            ),
          const PopupMenuDivider(),
          const PopupMenuItem(
            value: _LibraryMenuAction.create,
            child: ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.create_new_folder_outlined),
              title: Text('新建库…'),
            ),
          ),
          const PopupMenuItem(
            value: _LibraryMenuAction.manage,
            child: ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.folder_copy_outlined),
              title: Text('管理库…'),
            ),
          ),
        ],
        child: Chip(
          avatar: Icon(Icons.folder_outlined,
              size: 16, color: Theme.of(context).colorScheme.primary),
          label: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(lib.name,
                    maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
              const Icon(Icons.arrow_drop_down, size: 18),
            ],
          ),
          visualDensity: VisualDensity.compact,
        ),
      ),
    );
  }

  Future<void> _showCreateDialog() async {
    final controller = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('新建库'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: '库名称',
            hintText: '如：搬家清理 / 客厅 / 阳台',
            border: OutlineInputBorder(),
          ),
          onSubmitted: (v) => Navigator.pop(context, v),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('取消')),
          FilledButton(
              onPressed: () => Navigator.pop(context, controller.text),
              child: const Text('创建')),
        ],
      ),
    );
    if (name == null) return;
    final lib = await _app.createLibrary(name);
    if (mounted && lib != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('已创建空库「${lib.name}」，与新数据互不影响')),
      );
    }
  }

  Future<void> _showManageDialog() async {
    await showDialog<void>(
      context: context,
      builder: (context) => ListenableBuilder(
        listenable: _app,
        builder: (context, _) => AlertDialog(
          title: const Text('管理库'),
          contentPadding: const EdgeInsets.fromLTRB(0, 12, 0, 0),
          content: SizedBox(
            width: 320,
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final l in _app.libraries)
                  ListTile(
                    leading: Icon(
                      l.isDemo
                          ? Icons.auto_stories_outlined
                          : Icons.folder_outlined,
                    ),
                    title: Text(l.name),
                    subtitle: FutureBuilder<int>(
                      future: _repo.countItems(l.id),
                      initialData: 0,
                      builder: (context, snap) =>
                          Text('${snap.data ?? 0} 件物品'),
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: '重命名',
                          icon: const Icon(Icons.edit_outlined, size: 20),
                          onPressed: () async {
                            final name = await _promptText(
                                '重命名库', l.name);
                            if (name != null) {
                              await _app.renameLibrary(l.id, name);
                            }
                          },
                        ),
                        IconButton(
                          tooltip: '删除',
                          icon: Icon(Icons.delete_outline,
                              size: 20,
                              color:
                                  Theme.of(context).colorScheme.error),
                          onPressed: () => _confirmDeleteLibrary(context, l),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('关闭')),
          ],
        ),
      ),
    );
  }

  void _confirmDeleteLibrary(BuildContext dialogContext, Library lib) {
    showDialog<void>(
      context: dialogContext,
      builder: (context) => AlertDialog(
        title: const Text('删除库'),
        content: Text(
            '确定删除「${lib.name}」吗？\n该库下的所有物品与图片都会一并删除，其他库不受影响。'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('取消')),
          FilledButton(
            style: FilledButton.styleFrom(
                backgroundColor: Theme.of(context).colorScheme.error),
            onPressed: () async {
              await _app.deleteLibrary(lib.id);
              if (dialogContext.mounted) Navigator.pop(dialogContext);
            },
            child: const Text('删除'),
          ),
        ],
      ),
    );
  }

  Future<String?> _promptText(String title, String initial) {
    final controller = TextEditingController(text: initial);
    return showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(border: OutlineInputBorder()),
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
  }

  // ---------- 列表与筛选 ----------

  Widget _categoryChip(String? value, String label) {
    final selected = _category == value;
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: ChoiceChip(
        label: Text(label),
        selected: selected,
        showCheckmark: false,
        onSelected: (_) => setState(() => _category = value),
        visualDensity: VisualDensity.compact,
      ),
    );
  }

  Widget _buildList(int libraryId) {
    return StreamBuilder<List<Item>>(
      stream: _repo.watchItems(
        libraryId: libraryId,
        search: _search,
        category: _category,
        stillInUse: _status == StatusFilter.all
            ? null
            : _status == StatusFilter.inUse,
      ),
      builder: (context, snap) {
        if (snap.hasError) {
          return Center(child: Text('加载失败：${snap.error}'));
        }
        if (!snap.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final items = snap.data!;
        if (items.isEmpty) {
          return _empty();
        }
        return ListView.builder(
          padding: const EdgeInsets.only(bottom: 88),
          itemCount: items.length,
          itemBuilder: (context, i) => ItemCard(
            item: items[i],
            repository: _repo,
            onTap: () => _openDetail(items[i]),
          ),
        );
      },
    );
  }

  Widget _empty() {
    final scheme = Theme.of(context).colorScheme;
    final isDemoLib = _app.current?.isDemo ?? false;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.inventory_2_outlined, size: 64, color: scheme.outline),
          const SizedBox(height: 12),
          Text(
            _search.isEmpty && _category == null
                ? '「${_app.current?.name ?? ''}」还没有记录\n买过的实体物品，都可以记在这里'
                : '没有符合条件的物品',
            textAlign: TextAlign.center,
            style: Theme.of(context)
                .textTheme
                .bodyMedium
                ?.copyWith(color: scheme.outline),
          ),
          if (isDemoLib) ...[
            const SizedBox(height: 6),
            Text('演示数据仅供参考，可随时新建自己的空库',
                style: Theme.of(context)
                    .textTheme
                    .bodySmall
                    ?.copyWith(color: scheme.outline)),
          ],
        ],
      ),
    );
  }

  Future<void> _openDetail(Item item) async {
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => ItemDetailPage(item: item, repository: _repo),
    ));
    setState(() {}); // 刷新筛选结果
  }

  Future<void> _openEditor(Item? item, int libraryId) async {
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => ItemEditPage(
        item: item,
        repository: _repo,
        libraryId: libraryId,
      ),
    ));
    setState(() {});
  }
}
