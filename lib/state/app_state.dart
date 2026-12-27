import 'package:flutter/foundation.dart';

import '../data/database.dart';
import '../data/demo_data.dart';
import '../data/item_repository.dart';

/// 应用全局状态：逻辑库的加载、切换、新建、重命名、删除。
/// 各库数据完全隔离，互不影响；「演示数据」为预置库，
/// 用户新建的库没有任何演示数据。
class AppState extends ChangeNotifier {
  AppState(this.repository);

  final ItemRepository repository;
  AppDatabase get _db => repository.db;

  List<Library> libraries = [];
  Library? current;
  bool ready = false;

  Future<void> init() async {
    // 首次启动：创建预置演示库并写入演示数据（同一事务，避免中途失败留下半成品）
    if (!await repository.libraryExists()) {
      await _db.transaction(() async {
        final demoId = await createDemoLibrary(_db);
        await seedDemoItems(_db, demoId);
      });
    }
    await _refreshLibraries();
    if (libraries.isEmpty) {
      // 演示库被删除过：补一个空库，不含任何演示数据与预置分类
      final id = await repository.createLibrary('我的库');
      await _refreshLibraries();
      current = _byId(id);
    } else {
      final saved = await repository.loadCurrentLibraryId();
      current = _byId(saved) ?? libraries.first;
    }
    ready = true;
    notifyListeners();
  }

  Library? _byId(int? id) {
    for (final l in libraries) {
      if (l.id == id) return l;
    }
    return null;
  }

  Future<void> _refreshLibraries() async {
    libraries = await repository.getLibraries();
  }

  /// 切换到指定库
  Future<void> switchTo(Library library) async {
    if (current?.id == library.id) return;
    current = library;
    await repository.saveCurrentLibraryId(library.id);
    notifyListeners();
  }

  /// 新建一个空库：不含演示数据，也不预置任何分类，
  /// 分类由用户在该库内自行创建（与其他库零共享）。
  Future<Library?> createLibrary(String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return null;
    final id = await repository.createLibrary(trimmed);
    await _refreshLibraries();
    final lib = _byId(id);
    if (lib != null) await switchTo(lib);
    return lib;
  }

  Future<void> renameLibrary(int id, String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return;
    await repository.renameLibrary(id, trimmed);
    await _refreshLibraries();
    current = _byId(current?.id);
    notifyListeners();
  }

  /// 更新库设置（默认分类 / 单一分类模式）
  Future<void> updateLibrarySettings(
    int id, {
    required int? defaultCategoryId,
    required bool singleCategory,
  }) async {
    await repository.updateLibrarySettings(
      id,
      defaultCategoryId: defaultCategoryId,
      singleCategory: singleCategory,
    );
    await _refreshLibraries();
    current = _byId(current?.id);
    notifyListeners();
  }

  /// 删除库及其全部物品与图片；随后切到剩余的库（若无则补一个空库）
  Future<void> deleteLibrary(int id) async {
    await repository.deleteLibrary(id);
    await _refreshLibraries();
    if (libraries.isEmpty) {
      final newId = await repository.createLibrary('我的库');
      await _refreshLibraries();
      current = _byId(newId);
    } else if (current == null || current!.id == id) {
      current = libraries.first;
    }
    if (current != null) {
      await repository.saveCurrentLibraryId(current!.id);
    }
    notifyListeners();
  }
}
