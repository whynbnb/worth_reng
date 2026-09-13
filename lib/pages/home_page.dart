import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../data/database.dart';
import '../data/item_repository.dart';
import '../state/app_state.dart';
import '../utils/breakpoints.dart';
import '../widgets/item_card.dart';
import '../widgets/library_sidebar.dart';
import 'item_detail_page.dart';
import 'item_edit_page.dart';
import 'stats_page.dart';

enum StatusFilter { all, inUse, discarded }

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
  int? _categoryId;
  StatusFilter _status = StatusFilter.all;

  AppState get _app => widget.appState;
  ItemRepository get _repo => widget.repository;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _app,
      builder: (context, _) {
        final lib = _app.current;
        if (lib == null) {
          return const Scaffold(
              body: Center(child: CircularProgressIndicator()));
        }
        return LayoutBuilder(
          builder: (context, constraints) {
            final compact = Breakpoints.isCompact(constraints.maxWidth);
            return Scaffold(
              floatingActionButton: FloatingActionButton.extended(
                onPressed: () => _openEditor(null, lib.id),
                icon: const Icon(Icons.add),
                label: const Text('添加物品'),
              ),
              // 移动端（含桌面端窗口过窄时回退）：库切换收进左侧抽屉，
              // 平时主界面不显示，通过 AppBar 的菜单按钮或侧滑打开。
              drawer: compact
                  ? Drawer(
                      child: SafeArea(
                        child: LibrarySidebar(
                          appState: _app,
                          repository: _repo,
                          onLibrarySelected: () =>
                              Navigator.of(context).pop(),
                        ),
                      ),
                    )
                  : null,
              // 窄屏（含移动端）：AppBar 承载抽屉入口 + 应用名 +
              // 数据总览；宽屏：无 AppBar，侧栏直通窗口顶部，
              // 总览入口在内容区搜索框旁。窗口标题由系统标题栏展示。
              appBar: compact
                  ? AppBar(
                      title: kIsWebOrMobile
                          ? const Text('Worth Reng')
                          : null,
                      actions: [
                        IconButton(
                          tooltip: '数据总览',
                          icon: const Icon(Icons.insights_outlined),
                          onPressed: () =>
                              _openStats(lib.id, lib.name),
                        ),
                        const SizedBox(width: 4),
                      ],
                    )
                  : null,
              body: compact
                  ? _body(lib.id)
                  : Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SizedBox(
                          width: 272,
                          child: Material(
                            color: Theme.of(context)
                                .colorScheme
                                .surfaceContainerLow,
                            child: SafeArea(
                              right: false,
                              child: LibrarySidebar(
                                appState: _app,
                                repository: _repo,
                                header: _sidebarHeader(context, lib),
                              ),
                            ),
                          ),
                        ),
                        const VerticalDivider(width: 1, thickness: 1),
                        Expanded(child: _body(lib.id)),
                      ],
                    ),
            );
          },
        );
      },
    );
  }

  // ---------- 侧栏品牌头（宽屏桌面） ----------

  /// 侧栏顶部的品牌行：应用名。与系统标题栏衔接，
  /// 让侧栏直通窗口顶部形成整体。
  Widget _sidebarHeader(BuildContext context, Library lib) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
      child: Text('Worth Reng',
          style: Theme.of(context)
              .textTheme
              .labelLarge
              ?.copyWith(color: scheme.outline)),
    );
  }

  // ---------- 主内容区 ----------

  /// 窄屏时是否显示 AppBar 标题：移动端（无系统窗口标题栏）需要
  /// 应用名；桌面窄窗口的系统标题栏仍在，无需重复。
  bool get kIsWebOrMobile => kIsWeb || Platform.isAndroid || Platform.isIOS;

  String _libName(int libraryId) {
    for (final l in _app.libraries) {
      if (l.id == libraryId) return l.name;
    }
    return '';
  }

  Widget _body(int libraryId) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: Breakpoints.contentMax),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
              child: Row(
                children: [
                  Expanded(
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
                  const SizedBox(width: 8),
                  // 数据总览入口：仅宽屏显示（窄屏在 AppBar 上）
                  if (!Breakpoints.isCompact(
                      MediaQuery.sizeOf(context).width))
                    IconButton(
                      tooltip: '数据总览',
                      icon: const Icon(Icons.insights_outlined),
                      onPressed: () =>
                          _openStats(libraryId, _libName(libraryId)),
                    ),
                ],
              ),
            ),
            SizedBox(
              height: 44,
              child: StreamBuilder<List<Category>>(
                stream: _repo.watchCategories(libraryId),
                builder: (context, snap) {
                  final categories = snap.data ?? const <Category>[];
                  _resetStaleCategory(categories);
                  return ListView(
                    scrollDirection: Axis.horizontal,
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12),
                    children: [
                      _categoryChip(null, '全部'),
                      ...categories
                          .map((c) => _categoryChip(c.id, c.name)),
                    ],
                  );
                },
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
                onSelectionChanged: (s) => setState(() => _status = s.first),
                showSelectedIcon: false,
              ),
            ),
            Expanded(child: _buildList(libraryId)),
          ],
        ),
      ),
    );
  }

  /// 筛选的分类在切换库后可能不存在，自动复位
  void _resetStaleCategory(List<Category> categories) {
    if (_categoryId != null &&
        !categories.any((c) => c.id == _categoryId)) {
      _categoryId = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() {});
      });
    }
  }

  Widget _categoryChip(int? value, String label) {
    final selected = _categoryId == value;
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: ChoiceChip(
        label: Text(label),
        selected: selected,
        showCheckmark: false,
        onSelected: (_) => setState(() => _categoryId = value),
        visualDensity: VisualDensity.compact,
      ),
    );
  }

  Widget _buildList(int libraryId) {
    return StreamBuilder<List<ItemWithCategory>>(
      stream: _repo.watchItems(
        libraryId: libraryId,
        search: _search,
        categoryId: _categoryId,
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
            entry: items[i],
            repository: _repo,
            onTap: () => _openDetail(items[i].item),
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
            _search.isEmpty && _categoryId == null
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
            Text('演示数据仅供参考，可在左侧切换或新建自己的空库',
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

  Future<void> _openStats(int libraryId, String libraryName) async {
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => StatsPage(
        repository: _repo,
        libraryId: libraryId,
        libraryName: libraryName,
      ),
    ));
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
