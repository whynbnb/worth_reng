import 'package:flutter/material.dart';

import '../data/database.dart';
import '../data/item_repository.dart';
import '../state/app_state.dart';
import '../pages/settings_page.dart';
import 'category_manager.dart';

/// 库侧栏：桌面端常驻左侧面板 / 移动端抽屉（Drawer）共用。
/// 专门用于库的切换与管理，主内容区不重复展示。
class LibrarySidebar extends StatelessWidget {
  final AppState appState;
  final ItemRepository repository;

  /// 移动端：选中库后关闭抽屉
  final VoidCallback? onLibrarySelected;

  /// 顶部品牌区（宽屏桌面布局使用）；为空则不显示
  final Widget? header;

  const LibrarySidebar({
    super.key,
    required this.appState,
    required this.repository,
    this.onLibrarySelected,
    this.header,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListenableBuilder(
      listenable: appState,
      builder: (context, _) {
        final current = appState.current;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (header != null) header!,
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 12, 4),
              child: Row(
                children: [
                  Icon(Icons.folder_outlined,
                      size: 18, color: scheme.primary),
                  const SizedBox(width: 6),
                  Text('库',
                      style: Theme.of(context)
                          .textTheme
                          .titleSmall
                          ?.copyWith(fontWeight: FontWeight.bold)),
                  const Spacer(),
                  Text('${appState.libraries.length} 个',
                      style: Theme.of(context)
                          .textTheme
                          .labelSmall
                          ?.copyWith(color: scheme.outline)),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.only(left: 8, right: 4),
                children: [
                  for (final l in appState.libraries)
                    _LibraryTile(
                      library: l,
                      repository: repository,
                      selected: l.id == current?.id,
                      onTap: () async {
                        await appState.switchTo(l);
                        onLibrarySelected?.call();
                      },
                      onRename: () async {
                        final name = await _promptText(
                            context, '重命名库', l.name);
                        if (name != null) {
                          await appState.renameLibrary(l.id, name);
                        }
                      },
                      onDelete: () => _confirmDeleteLibrary(context, l),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  FilledButton.tonalIcon(
                    onPressed: () async {
                      final name = await _showCreateDialog(context);
                      if (name != null) {
                        final lib = await appState.createLibrary(name);
                        onLibrarySelected?.call();
                        if (context.mounted && lib != null) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                                content:
                                    Text('已创建空库「${lib.name}」，与其他库互不影响')),
                          );
                        }
                      }
                    },
                    icon: const Icon(Icons.create_new_folder_outlined,
                        size: 18),
                    label: const Text('新建库'),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: () => _showManageDialog(context),
                    icon: const Icon(Icons.folder_copy_outlined, size: 18),
                    label: const Text('管理库…'),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: () {
                      CategoryManagerDialog.show(
                        context,
                        repository: repository,
                        libraryId: appState.current!.id,
                      );
                    },
                    icon: const Icon(Icons.category_outlined, size: 18),
                    label: const Text('管理分类…'),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: () {
                      Navigator.of(context).push(MaterialPageRoute(
                        builder: (_) =>
                            SettingsPage(repository: repository),
                      ));
                    },
                    icon: const Icon(Icons.settings_outlined, size: 18),
                    label: const Text('设置…'),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  // ---------- 对话框 ----------

  Future<String?> _showCreateDialog(BuildContext context) async {
    final controller = TextEditingController();
    return showDialog<String>(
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
  }

  Future<void> _showManageDialog(BuildContext context) async {
    await showDialog<void>(
      context: context,
      builder: (context) => ListenableBuilder(
        listenable: appState,
        builder: (context, _) => AlertDialog(
          title: const Text('管理库'),
          contentPadding: const EdgeInsets.fromLTRB(0, 12, 0, 0),
          content: SizedBox(
            width: 320,
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final l in appState.libraries)
                  ListTile(
                    leading: Icon(
                      l.isDemo
                          ? Icons.auto_stories_outlined
                          : Icons.folder_outlined,
                    ),
                    title: Text(l.name),
                    subtitle: FutureBuilder<int>(
                      future: repository.countItems(l.id),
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
                            final name =
                                await _promptText(context, '重命名库', l.name);
                            if (name != null) {
                              await appState.renameLibrary(l.id, name);
                            }
                          },
                        ),
                        IconButton(
                          tooltip: '删除',
                          icon: Icon(Icons.delete_outline,
                              size: 20,
                              color: Theme.of(context).colorScheme.error),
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
              await appState.deleteLibrary(lib.id);
              if (dialogContext.mounted) Navigator.pop(dialogContext);
            },
            child: const Text('删除'),
          ),
        ],
      ),
    );
  }

  Future<String?> _promptText(
      BuildContext context, String title, String initial) {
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
}

class _LibraryTile extends StatelessWidget {
  final Library library;
  final ItemRepository repository;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback onRename;
  final VoidCallback onDelete;

  const _LibraryTile({
    required this.library,
    required this.repository,
    required this.selected,
    required this.onTap,
    required this.onRename,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isCurrent = selected;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Material(
        color: isCurrent
            ? scheme.secondaryContainer
            : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            child: Row(
              children: [
                Icon(
                  library.isDemo
                      ? Icons.auto_stories_outlined
                      : Icons.folder_outlined,
                  size: 20,
                  color: isCurrent ? scheme.primary : scheme.outline,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              library.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context)
                                  .textTheme
                                  .bodyMedium
                                  ?.copyWith(
                                    fontWeight: isCurrent
                                        ? FontWeight.bold
                                        : null,
                                    color: isCurrent
                                        ? scheme.primary
                                        : null,
                                  ),
                            ),
                          ),
                          if (library.isDemo) ...[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 5, vertical: 1),
                              decoration: BoxDecoration(
                                color: scheme.primary
                                    .withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text('演示',
                                  style: TextStyle(
                                      fontSize: 10,
                                      color: scheme.primary)),
                            ),
                          ],
                        ],
                      ),
                      FutureBuilder<int>(
                        future: repository.countItems(library.id),
                        builder: (context, snap) => Text(
                          '${snap.data ?? 0} 件物品',
                          style: Theme.of(context)
                              .textTheme
                              .labelSmall
                              ?.copyWith(color: scheme.outline),
                        ),
                      ),
                    ],
                  ),
                ),
                PopupMenuButton<String>(
                  tooltip: '库操作',
                  icon: Icon(Icons.more_vert,
                      size: 18, color: scheme.outline),
                  onSelected: (v) {
                    if (v == 'rename') onRename();
                    if (v == 'delete') onDelete();
                  },
                  itemBuilder: (context) => const [
                    PopupMenuItem(
                        value: 'rename',
                        child: ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(Icons.edit_outlined, size: 18),
                          title: Text('重命名'),
                        )),
                    PopupMenuItem(
                        value: 'delete',
                        child: ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading:
                              Icon(Icons.delete_outline, size: 18),
                          title: Text('删除'),
                        )),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
