import 'dart:typed_data';

import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';

import '../data/database.dart';
import '../data/item_repository.dart';
import '../models/book_info.dart';
import '../models/categories.dart';
import '../models/figure_info.dart';
import '../services/image_service.dart';
import '../services/llm_service.dart';
import '../utils/breakpoints.dart';
import '../utils/format.dart';
import '../widgets/image_viewer.dart';

class ItemEditPage extends StatefulWidget {
  final Item? item; // null 表示新增
  final ItemRepository repository;

  /// 新增物品时所属的库
  final int libraryId;

  const ItemEditPage({
    super.key,
    required this.item,
    required this.repository,
    required this.libraryId,
  });

  @override
  State<ItemEditPage> createState() => _ItemEditPageState();
}

class _ItemEditPageState extends State<ItemEditPage> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _brand = TextEditingController();
  final _originalPrice = TextEditingController();
  final _price = TextEditingController();
  final _lowestPrice = TextEditingController();
  final _notes = TextEditingController();
  final _author = TextEditingController();
  final _publisher = TextEditingController();
  final _isbn = TextEditingController();
  final _pubYear = TextEditingController();
  final _figureIp = TextEditingController();
  final _figureCharacter = TextEditingController();
  final _figureType = TextEditingController();
  final _figureMaker = TextEditingController();

  List<Category> _categories = [];
  int? _selectedCategoryId;
  Library? _library;
  late DateTime _purchaseDate;
  bool _stillInUse = true;
  DateTime? _discardDate;

  List<PendingImage> _images = [];
  bool _imagesLoading = false;
  bool _saving = false;
  final LlmService _llm = LlmService();

  @override
  void initState() {
    super.initState();
    final item = widget.item;
    _purchaseDate = item?.purchaseDate ?? DateTime.now();
    _stillInUse = item?.stillInUse ?? true;
    _discardDate = item?.discardDate;
    if (item != null) {
      _name.text = item.name;
      _brand.text = item.brand ?? '';
      _originalPrice.text = _fmtPrice(item.originalPrice);
      _price.text = _fmtPrice(item.price);
      _lowestPrice.text = _fmtPrice(item.lowestPrice);
      _notes.text = item.notes ?? '';
      _selectedCategoryId = item.categoryId;
      final book = BookInfo.fromMap(item.extra ?? const {});
      _author.text = book.author;
      _publisher.text = book.publisher;
      _isbn.text = book.isbn;
      _pubYear.text = book.pubYear;
      final figure = FigureInfo.fromMap(item.extra ?? const {});
      _figureIp.text = figure.ip;
      _figureCharacter.text = figure.character;
      _figureType.text = figure.type;
      _figureMaker.text = figure.maker;
      _imagesLoading = true;
      _loadImages();
    }
    _initLibrary().then((_) => _loadCategories());
  }

  @override
  void dispose() {
    _name.dispose();
    _brand.dispose();
    _originalPrice.dispose();
    _price.dispose();
    _lowestPrice.dispose();
    _notes.dispose();
    _author.dispose();
    _publisher.dispose();
    _isbn.dispose();
    _pubYear.dispose();
    _figureIp.dispose();
    _figureCharacter.dispose();
    _figureType.dispose();
    _figureMaker.dispose();
    _llm.close();
    super.dispose();
  }

  /// 金额转文本：整数值不带小数，null 为空
  static String _fmtPrice(double? v) {
    if (v == null) return '';
    return v == v.roundToDouble() ? v.toInt().toString() : v.toString();
  }

  // ---------- AI 快速录入 ----------

  /// 拍照 / 选图可连续添加多张（同一物品的不同角度/部位，
  /// 如图书的封面、版权页、封底），打包成一批交给视觉 LLM 一次性识别。
  /// 照片会先加入图片列表（拍摄的照片可存为图片之一）。
  Future<void> _quickScan({required bool fromCamera}) async {
    final queue = <PendingImage>[];
    while (true) {
      if (fromCamera) {
        final p = await ImageService().capture();
        if (p != null) {
          _stageImage(queue, p);
        } else if (queue.isEmpty) {
          _toast('当前平台不支持拍照，可改用「选图识别」');
        }
      } else {
        final picked = await ImageService().pickMultiple();
        for (final p in picked) {
          _stageImage(queue, p);
        }
      }
      if (queue.isEmpty || !mounted) return;
      final action = await showDialog<String>(
        context: context,
        builder: (_) => _ScanStagingDialog(
          images: queue,
          fromCamera: fromCamera,
        ),
      );
      if (action == 'add') continue; // 继续拍摄 / 继续选图
      if (action == 'scan') break; // 开始识别
      return; // 取消（照片保留在图片列表中）
    }
    await _runScan(List.of(queue));
  }

  void _stageImage(List<PendingImage> queue, PickedImage p) {
    final image = PendingImage(
      bytes: p.full,
      thumb: p.thumb,
      fileName: p.fileName,
      takenAt: DateTime.now(),
    );
    setState(() => _images.add(image));
    queue.add(image);
  }

  Future<void> _runScan(List<PendingImage> batch) async {
    final config = await widget.repository.getActiveLlmConfig();
    if (!mounted) return;
    if (config == null) {
      _toast('已添加 ${batch.length} 张照片；尚未配置视觉模型，可到「设置…」添加后重试');
      return;
    }
    final result = await showDialog<ScanResult>(
      context: context,
      barrierDismissible: false,
      builder: (context) => _ScanDialog(
        llm: _llm,
        config: config,
        images: batch,
        metaType: _metaTypeOfSelected,
      ),
    );
    if (result == null || result.isEmpty || !mounted) return;
    _applyScan(result);
  }

  /// 「AI 快速录入」入口卡片
  Widget _quickEntryCard() {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          children: [
            Icon(Icons.auto_awesome, size: 20, color: scheme.primary),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('AI 快速录入',
                      style: Theme.of(context).textTheme.titleSmall
                          ?.copyWith(fontWeight: FontWeight.bold)),
                  Text('拍照/选图可连续多张打包识别，自动填写名称、品牌等',
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(color: scheme.outline)),
                ],
              ),
            ),
            TextButton.icon(
              onPressed: () => _quickScan(fromCamera: true),
              icon: const Icon(Icons.photo_camera_outlined, size: 18),
              label: const Text('拍照'),
            ),
            const SizedBox(width: 4),
            TextButton.icon(
              onPressed: () => _quickScan(fromCamera: false),
              icon: const Icon(Icons.image_outlined, size: 18),
              label: const Text('选图'),
            ),
          ],
        ),
      ),
    );
  }

  void _applyScan(ScanResult result) {
    setState(() {
      // 名称：识别结果非空且当前为空/占位时直接填，否则询问覆盖
      if (result.name.isNotEmpty) _name.text = result.name;
      if (result.brand.isNotEmpty) _brand.text = result.brand;
      // 价格：图中可见的原价/定价
      if (result.originalPrice != null) {
        _originalPrice.text = _fmtPrice(result.originalPrice);
      }
      if (result.price != null) {
        _price.text = _fmtPrice(result.price);
      }
      // 图书元类型：识别详情中的图书专属字段
      if (_bookActive) {
        void fill(TextEditingController c, List<String> hints) {
          for (final e in result.details.entries) {
            if (hints.any((h) => e.key.contains(h))) {
              c.text = e.value;
              return;
            }
          }
        }

        fill(_author, ['作者', '著者', '编者']);
        fill(_publisher, ['出版社']);
        fill(_isbn, ['ISBN', '书号']);
        fill(_pubYear, ['出版年', '出版时间', '出版日期']);
      }
      if (_figureActive) {
        void fill(TextEditingController c, List<String> hints) {
          for (final e in result.details.entries) {
            if (hints.any((h) => e.key.contains(h))) {
              c.text = e.value;
              return;
            }
          }
        }

        fill(_figureIp, ['IP', '作品', 'IP名']);
        fill(_figureCharacter, ['角色']);
        fill(_figureType, ['类型', '种类', '品类']);
        fill(_figureMaker, ['厂商', '制造商', '出品方', '品牌']);
      }
      // 分类：匹配本库分类（精确名/包含关系）；
      // 单一分类模式下分类固定为库的默认分类，AI 结果不应覆盖
      if (!(_library?.singleCategory ?? false)) {
        final matched = _matchCategory(result.category);
        if (matched != null) _selectedCategoryId = matched;
      }
      // 备注：details + summary 追加（不覆盖已有内容）
      final buf = StringBuffer();
      if (result.detailsLine.isNotEmpty) buf.write(result.detailsLine);
      if (result.summary.isNotEmpty) {
        if (buf.isNotEmpty) buf.write('；');
        buf.write(result.summary);
      }
      if (buf.isNotEmpty) {
        _notes.text = _notes.text.trim().isEmpty
            ? buf.toString()
            : '${_notes.text.trim()}；AI：${buf.toString()}';
      }
    });
  }

  int? _matchCategory(String hint) {
    if (hint.isEmpty) return null;
    for (final c in _categories) {
      if (c.name == hint || c.name.contains(hint) || hint.contains(c.name)) {
        return c.id;
      }
    }
    return null;
  }

  void _toast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  /// 价格字段校验：可留空，填了必须是合法非负数字
  static String? _optionalPrice(String? v) {
    final t = v?.trim() ?? '';
    if (t.isEmpty) return null;
    final p = double.tryParse(t);
    if (p == null || !p.isFinite || p < 0) return '请输入有效价格';
    return null;
  }

  Future<void> _initLibrary() async {
    final lib = await widget.repository.getLibrary(widget.libraryId);
    if (!mounted) return;
    setState(() => _library = lib);
  }

  Future<void> _loadCategories() async {
    final list = await widget.repository.getCategories(widget.libraryId);
    if (!mounted) return;
    final single = _library?.singleCategory ?? false;
    final defaultId = _library?.defaultCategoryId;
    bool valid(int? id) => id != null && list.any((c) => c.id == id);
    setState(() {
      _categories = list;
      // 单一分类模式：强制使用库的默认分类
      if (single && valid(defaultId)) {
        _selectedCategoryId = defaultId;
      } else if (!valid(_selectedCategoryId)) {
        // 新物品 / 原分类已删除：优先默认分类，其次第一个
        _selectedCategoryId = valid(defaultId)
            ? defaultId
            : (list.isEmpty ? null : list.first.id);
      }
    });
  }

  /// 当前选中的分类是否绑定了图书元类型（或物品本身已有图书信息）
  bool get _bookActive {
    if (_metaTypeOfSelected == bookMetaType) return true;
    return widget.item != null && BookInfo.inExtra(widget.item!.extra);
  }

  /// 当前选中的分类是否绑定了手办元类型（或物品本身已有手办信息）
  bool get _figureActive {
    if (_metaTypeOfSelected == figureMetaType) return true;
    return widget.item != null && FigureInfo.inExtra(widget.item!.extra);
  }

  String? get _metaTypeOfSelected {
    for (final c in _categories) {
      if (c.id == _selectedCategoryId) return c.metaType;
    }
    return null;
  }

  /// 组装物品扩展字段（各元类型信息写入，原有其他键保留）
  Map<String, String> _buildExtra() {
    final base = Map<String, String>.from(widget.item?.extra ?? const {});
    for (final k in [
      BookInfo.kAuthor,
      BookInfo.kPublisher,
      BookInfo.kIsbn,
      BookInfo.kPubYear,
      FigureInfo.kIp,
      FigureInfo.kCharacter,
      FigureInfo.kType,
      FigureInfo.kMaker,
    ]) {
      base.remove(k);
    }
    if (_bookActive) {
      base.addAll(BookInfo(
        author: _author.text,
        publisher: _publisher.text,
        isbn: _isbn.text,
        pubYear: _pubYear.text,
      ).toMap());
    }
    if (_figureActive) {
      base.addAll(FigureInfo(
        ip: _figureIp.text,
        character: _figureCharacter.text,
        type: _figureType.text,
        maker: _figureMaker.text,
      ).toMap());
    }
    return base;
  }

  Future<void> _loadImages() async {
    try {
      final rows = await widget.repository.listImages(widget.item!.id);
      if (!mounted) return;
      setState(() {
        _images = rows
            .map((r) => PendingImage(
                  id: r.id,
                  bytes: r.bytes,
                  thumb: r.thumb,
                  fileName: r.fileName,
                  tag: r.tag,
                  caption: r.caption,
                  takenAt: r.takenAt,
                  sortOrder: r.sortOrder,
                ))
            .toList();
        _imagesLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _imagesLoading = false);
      _toast('加载图片失败：$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.item == null ? '添加物品' : '编辑物品'),
      ),
      body: Form(
        key: _formKey,
        child: Center(
          child: ConstrainedBox(
            constraints:
                const BoxConstraints(maxWidth: Breakpoints.formMax),
            child: ListView(
              padding: const EdgeInsets.all(12),
              children: [
                _quickEntryCard(),
                const SizedBox(height: 12),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final compact =
                        Breakpoints.isCompact(constraints.maxWidth);
                    final basics = _basics();
                    final dates = _dates();
                    if (compact) {
                      return Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          basics,
                          const SizedBox(height: 12),
                          dates,
                        ],
                      );
                    }
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: basics),
                        const SizedBox(width: 12),
                        Expanded(child: dates),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 12),
                if (_imagesLoading)
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else ...[
                  ImageSection(
                    images: _images,
                    onChanged: () => setState(() {}),
                  ),
                ],
                const SizedBox(height: 96),
              ],
            ),
          ),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: (_saving || _imagesLoading) ? null : _save,
        icon: _saving
            ? const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2))
            : const Icon(Icons.save_outlined),
        label: Text(_saving ? '保存中…' : '保存'),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
    );
  }

  // ---------- 基本信息 ----------

  Widget _basics() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('基本信息',
                style: Theme.of(context)
                    .textTheme
                    .titleSmall
                    ?.copyWith(fontWeight: FontWeight.bold)),
            const SizedBox(height: 12),
            TextFormField(
              controller: _name,
              decoration: const InputDecoration(
                labelText: '物品名称 *',
                hintText: '如：Kindle Paperwhite',
                border: OutlineInputBorder(),
              ),
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? '请填写名称' : null,
            ),
            if (!(_library?.singleCategory ?? false)) ...[
              const SizedBox(height: 12),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: DropdownButtonFormField<int>(
                      initialValue: _selectedCategoryId,
                      decoration: InputDecoration(
                        labelText: '分类（本库独立，可选）',
                        border: const OutlineInputBorder(),
                        helperText: _categories.isEmpty
                            ? '本库还没有分类，可在「库设置」中添加'
                            : '仅显示当前库的分类',
                      ),
                      items: _categories
                          .map((c) {
                            final visual = ItemCategory.of(c.name);
                            return DropdownMenuItem(
                              value: c.id,
                              child: Row(
                                children: [
                                  Icon(visual.icon,
                                      size: 18, color: visual.color),
                                  const SizedBox(width: 8),
                                  Text(c.name),
                                ],
                              ),
                            );
                          })
                          .toList(),
                      onChanged: (v) =>
                          setState(() => _selectedCategoryId = v),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextFormField(
                      controller: _brand,
                      decoration: const InputDecoration(
                        labelText: '品牌（可选）',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                ],
              ),
            ] else ...[
              const SizedBox(height: 12),
              TextFormField(
                controller: _brand,
                decoration: const InputDecoration(
                  labelText: '品牌（可选）',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _originalPrice,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(
                      labelText: '原价',
                      prefixText: '¥ ',
                      border: OutlineInputBorder(),
                    ),
                    validator: _optionalPrice,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextFormField(
                    controller: _price,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(
                      labelText: '买入价',
                      prefixText: '¥ ',
                      border: OutlineInputBorder(),
                    ),
                    validator: _optionalPrice,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextFormField(
                    controller: _lowestPrice,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(
                      labelText: '最低价',
                      prefixText: '¥ ',
                      border: OutlineInputBorder(),
                    ),
                    validator: _optionalPrice,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text('价格均可选填：原价 / 买入价 / 最低价',
                style: Theme.of(context)
                    .textTheme
                    .bodySmall
                    ?.copyWith(color: Theme.of(context).colorScheme.outline)),
            if (_bookActive) ...[
              const SizedBox(height: 12),
              Text('图书信息',
                  style: Theme.of(context)
                      .textTheme
                      .titleSmall
                      ?.copyWith(fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _author,
                      decoration: const InputDecoration(
                        labelText: '作者',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextFormField(
                      controller: _pubYear,
                      decoration: const InputDecoration(
                        labelText: '出版年份',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _publisher,
                      decoration: const InputDecoration(
                        labelText: '出版社',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextFormField(
                      controller: _isbn,
                      decoration: const InputDecoration(
                        labelText: 'ISBN',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                ],
              ),
            ],
            if (_figureActive) ...[
              const SizedBox(height: 12),
              Text('手办信息',
                  style: Theme.of(context)
                      .textTheme
                      .titleSmall
                      ?.copyWith(fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _figureIp,
                      decoration: const InputDecoration(
                        labelText: 'IP / 作品',
                        hintText: '如：初音未来',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextFormField(
                      controller: _figureCharacter,
                      decoration: const InputDecoration(
                        labelText: '角色（可选）',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _figureType,
                      decoration: const InputDecoration(
                        labelText: '类型',
                        hintText: '如：玩偶 / 徽章 / 景品',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextFormField(
                      controller: _figureMaker,
                      decoration: const InputDecoration(
                        labelText: '厂商',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 12),
            TextFormField(
              controller: _notes,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: '备注（可选）',
                hintText: '为什么买 / 为什么扔……',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ---------- 时间与状态 ----------

  Widget _dates() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('时间与状态',
                style: Theme.of(context)
                    .textTheme
                    .titleSmall
                    ?.copyWith(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            _dateTile(
              icon: Icons.shopping_bag_outlined,
              label: '买入时间',
              date: _purchaseDate,
              onTap: () => _pickDate(isPurchase: true),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('还在使用'),
              subtitle: Text(_stillInUse ? '该物品仍在服役中' : '已丢弃或已扔掉'),
              value: _stillInUse,
              onChanged: (v) => setState(() {
                _stillInUse = v;
                if (v) _discardDate = null;
              }),
            ),
            if (!_stillInUse)
              _dateTile(
                icon: Icons.delete_outline,
                label: '丢弃时间',
                date: _discardDate,
                onTap: () => _pickDate(isPurchase: false),
              ),
          ],
        ),
      ),
    );
  }

  Widget _dateTile({
    required IconData icon,
    required String label,
    required DateTime? date,
    required VoidCallback onTap,
  }) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(icon),
      title: Text(label),
      subtitle: Text(formatDate(date)),
      trailing: const Icon(Icons.calendar_month_outlined),
      onTap: onTap,
    );
  }

  Future<void> _pickDate({required bool isPurchase}) async {
    final initial = isPurchase
        ? _purchaseDate
        : (_discardDate ?? DateTime.now());
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(1950),
      lastDate: DateTime.now().add(const Duration(days: 1)),
    );
    if (picked == null) return;
    setState(() {
      if (isPurchase) {
        _purchaseDate = picked;
        if (_discardDate != null && _discardDate!.isBefore(picked)) {
          _discardDate = picked;
        }
      } else {
        _discardDate = picked.isAfter(DateTime.now())
            ? DateTime.now()
            : picked;
      }
    });
  }

  // ---------- 保存 ----------

  Future<void> _save() async {
    // 编辑已有物品时图片异步加载；未加载完成就保存会清空原有图片
    if (_imagesLoading) return;
    if (!_formKey.currentState!.validate()) return;
    if (!_stillInUse && _discardDate == null) {
      _discardDate = DateTime.now();
    }
    setState(() => _saving = true);
    try {
      double? parsePrice(TextEditingController c) {
        final t = c.text.trim();
        return t.isEmpty ? null : double.tryParse(t);
      }

      final originalPrice = parsePrice(_originalPrice);
      final price = parsePrice(_price);
      final lowestPrice = parsePrice(_lowestPrice);
      if (widget.item == null) {
        final id = await widget.repository.insertItem(
          ItemsCompanion.insert(
          libraryId: widget.libraryId,
          categoryId: Value(_selectedCategoryId),
          name: _name.text.trim(),
          brand: Value(_brand.text.trim().isEmpty ? null : _brand.text.trim()),
          originalPrice: Value(originalPrice),
          price: Value(price),
          lowestPrice: Value(lowestPrice),
          purchaseDate: _purchaseDate,
          discardDate: Value(_stillInUse ? null : _discardDate),
          stillInUse: Value(_stillInUse),
          notes: Value(_notes.text.trim().isEmpty ? null : _notes.text.trim()),
          extra: Value(_buildExtra()),
        ));
        await widget.repository.replaceImages(id, _images);
      } else {
        final updated = widget.item!.copyWith(
          name: _name.text.trim(),
          categoryId: Value(_selectedCategoryId),
          brand: Value(_brand.text.trim().isEmpty ? null : _brand.text.trim()),
          originalPrice: Value(originalPrice),
          price: Value(price),
          lowestPrice: Value(lowestPrice),
          purchaseDate: _purchaseDate,
          discardDate: Value(_stillInUse ? null : _discardDate),
          stillInUse: _stillInUse,
          notes: Value(_notes.text.trim().isEmpty ? null : _notes.text.trim()),
          extra: Value(_buildExtra()),
          updatedAt: DateTime.now(),
        );
        await widget.repository.updateItem(updated);
        await widget.repository.replaceImages(widget.item!.id, _images);
      }
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('保存失败：$e')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }
}

// ---------- 图片编辑区 ----------

/// 任意数量的图片平铺展示；
/// 每张图可设置可选标签（tag）与备注（caption）。
class ImageSection extends StatelessWidget {
  final List<PendingImage> images;
  final VoidCallback onChanged;

  const ImageSection({
    super.key,
    required this.images,
    required this.onChanged,
  });

  Future<void> _addFromCamera(BuildContext context) async {
    final p = await ImageService().capture();
    if (p == null) return;
    images.add(PendingImage(
      bytes: p.full,
      thumb: p.thumb,
      fileName: p.fileName,
      takenAt: DateTime.now(),
    ));
    onChanged();
  }

  Future<void> _addFromGallery(BuildContext context) async {
    final picked = await ImageService().pickMultiple();
    if (picked.isEmpty) return;
    images.addAll(picked
        .map((p) => PendingImage(
              bytes: p.full,
              thumb: p.thumb,
              fileName: p.fileName,
            )));
    onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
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
                Text('${images.length} 张',
                    style: Theme.of(context)
                        .textTheme
                        .bodySmall
                        ?.copyWith(color: scheme.outline)),
                const Spacer(),
                TextButton.icon(
                  onPressed: () => _addFromCamera(context),
                  icon: const Icon(Icons.photo_camera_outlined, size: 18),
                  label: const Text('拍照'),
                ),
                const SizedBox(width: 4),
                TextButton.icon(
                  onPressed: () => _addFromGallery(context),
                  icon: const Icon(Icons.add_photo_alternate_outlined,
                      size: 18),
                  label: const Text('选图'),
                ),
              ],
            ),
            Text('点击照片可添加标签与备注；长按预览大图',
                style: Theme.of(context)
                    .textTheme
                    .bodySmall
                    ?.copyWith(color: scheme.outline)),
            const SizedBox(height: 8),
            if (images.isEmpty)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 20),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(8),
                  color: scheme.surfaceContainerHighest.withValues(alpha: 0.5),
                ),
                child: Text(
                  '还没有图片，点击「拍照」或「选图」添加',
                  textAlign: TextAlign.center,
                  style: Theme.of(context)
                      .textTheme
                      .bodySmall
                      ?.copyWith(color: scheme.outline),
                ),
              )
            else
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final (i, e) in images.indexed) _thumb(context, i, e),
                ],
              ),
          ],
        ),
      ),
    );
  }

  /// 图片标注文本：#标签 + 备注
  static String _annotation(PendingImage e) {
    final parts = <String>[
      if (e.tag != null && e.tag!.isNotEmpty) '#${e.tag}',
      if (e.caption != null && e.caption!.isNotEmpty) e.caption!,
    ];
    return parts.join('  ');
  }

  /// 点击缩略图预览大图（带标注）
  void _preview(BuildContext context, int index) {
    ImageViewer.show(
      context,
      images:
          images.map<Uint8List>((e) => e.bytes).toList(growable: false),
      captions:
          images.map((e) => _annotation(e)).toList(growable: false),
      initialIndex: index.clamp(0, images.length - 1),
    );
  }

  Widget _thumb(BuildContext context, int index, PendingImage image) {
    return SizedBox(
      width: 96,
      height: 96,
      child: Stack(
        fit: StackFit.expand,
        children: [
          // 点击：编辑图片标注；长按：预览大图
          GestureDetector(
            onTap: () => _editMeta(context, image),
            onLongPress: () => _preview(context, index),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.memory(image.thumb, fit: BoxFit.cover),
            ),
          ),
          // 图片标签（左上角）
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
                  style:
                      const TextStyle(color: Colors.white, fontSize: 10),
                ),
              ),
            ),
          // 图片备注（底部文字条）
          if (image.caption != null && image.caption!.isNotEmpty)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Container(
                color: Colors.black54,
                padding: const EdgeInsets.fromLTRB(4, 2, 4, 2),
                child: Text(
                  image.caption!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      color: Colors.white, fontSize: 10),
                ),
              ),
            ),
          // 移除（右上角，带足够的触控热区）
          Positioned(
            top: 0,
            right: 0,
            child: InkWell(
              onTap: () => _remove(image),
              customBorder: const CircleBorder(),
              child: const Padding(
                padding: EdgeInsets.all(4),
                child: CircleAvatar(
                  radius: 11,
                  backgroundColor: Colors.black54,
                  child: Icon(Icons.close, size: 14, color: Colors.white),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _remove(PendingImage image) {
    images.remove(image);
    onChanged();
  }

  /// 编辑单张图片的标签 / 备注 / 拍摄时间
  Future<void> _editMeta(BuildContext context, PendingImage image) async {
    final tagController = TextEditingController(text: image.tag ?? '');
    final captionController =
        TextEditingController(text: image.caption ?? '');
    DateTime? takenAt = image.takenAt;
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('图片标注'),
          content: SizedBox(
            width: 320,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: tagController,
                  decoration: const InputDecoration(
                    labelText: '图片标签（可选）',
                    hintText: '如：宣传图 / 到手实拍 / 状态图',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  children: [
                    for (final t in kImageTagSuggestions)
                      ActionChip(
                        label: Text(t, style: const TextStyle(fontSize: 12)),
                        onPressed: () => tagController.text = t,
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: captionController,
                  decoration: const InputDecoration(
                    labelText: '图片备注（可选）',
                    hintText: '只描述这张照片，如：屏幕起泡了',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.photo_camera_outlined),
                  title: const Text('拍摄时间'),
                  subtitle: Text(formatDate(takenAt)),
                  trailing: IconButton(
                    icon: const Icon(Icons.clear),
                    onPressed: () => setDialogState(() => takenAt = null),
                  ),
                  onTap: () async {
                    final d = await showDatePicker(
                      context: context,
                      initialDate: takenAt ?? DateTime.now(),
                      firstDate: DateTime(1950),
                      lastDate: DateTime.now().add(const Duration(days: 1)),
                    );
                    if (d != null) setDialogState(() => takenAt = d);
                  },
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('取消')),
            FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('确定')),
          ],
        ),
      ),
    );
    final tagText = tagController.text.trim();
    final captionText = captionController.text.trim();
    tagController.dispose();
    captionController.dispose();
    if (result != true) return;
    final idx = images.indexOf(image);
    if (idx >= 0) {
      images[idx] = PendingImage(
        id: image.id,
        bytes: image.bytes,
        thumb: image.thumb,
        fileName: image.fileName,
        tag: tagText.isEmpty ? null : tagText,
        caption: captionText.isEmpty ? null : captionText,
        takenAt: takenAt,
        sortOrder: image.sortOrder,
      );
      onChanged();
    }
  }
}

/// 识别批次预览：展示已打包的图片，
/// 返回 'add'（继续添加）、'scan'（开始识别）或 null（取消）。
class _ScanStagingDialog extends StatelessWidget {
  final List<PendingImage> images;
  final bool fromCamera;

  const _ScanStagingDialog({
    required this.images,
    required this.fromCamera,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AlertDialog(
      title: Text('已打包 ${images.length} 张图片'),
      content: SizedBox(
        width: 320,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final e in images)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: Image.memory(e.thumb,
                        width: 56, height: 56, fit: BoxFit.cover),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Text('这些图片将作为一批同时识别；图书信息分布在不同页面时，可继续添加',
                style: Theme.of(context)
                    .textTheme
                    .bodySmall
                    ?.copyWith(color: scheme.outline)),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, null),
          child: const Text('取消'),
        ),
        TextButton.icon(
          onPressed: () => Navigator.pop(context, 'add'),
          icon: Icon(
              fromCamera
                  ? Icons.photo_camera_outlined
                  : Icons.add_photo_alternate_outlined,
              size: 18),
          label: Text(fromCamera ? '继续拍摄' : '继续添加'),
        ),
        FilledButton.icon(
          onPressed: () => Navigator.pop(context, 'scan'),
          icon: const Icon(Icons.auto_awesome, size: 18),
          label: const Text('开始识别'),
        ),
      ],
    );
  }
}

/// AI 识别对话框：调用视觉 LLM 扫描一批图片，展示结构化结果。
/// 点「填入表单」返回 [ScanResult]；点「取消」返回 null；
/// 失败或对结果不满意时均可点「重试」。
class _ScanDialog extends StatefulWidget {
  final LlmService llm;
  final LlmConfig config;
  final List<PendingImage> images;

  /// 当前分类绑定的元类型，用于定制识别提示词
  final String? metaType;

  const _ScanDialog({
    required this.llm,
    required this.config,
    required this.images,
    this.metaType,
  });

  @override
  State<_ScanDialog> createState() => _ScanDialogState();
}

class _ScanDialogState extends State<_ScanDialog> {
  ScanResult? _result;
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _scan();
  }

  Future<void> _scan() async {
    setState(() {
      _loading = true;
      _error = null;
      _result = null;
    });
    try {
      final r = await widget.llm.scanImages(
        widget.config,
        widget.images.map((e) => e.bytes).toList(growable: false),
        metaType: widget.metaType,
      );
      if (!mounted) return;
      setState(() {
        _result = r;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    Widget body;
    if (_loading) {
      body = Padding(
        padding: const EdgeInsets.symmetric(vertical: 40),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(),
            const SizedBox(height: 16),
            Text(widget.images.length > 1
                ? '正在综合 ${widget.images.length} 张图片识别…'
                : '正在调用视觉模型识别图片…'),
          ],
        ),
      );
    } else if (_error != null) {
      body = _errorView(context, _error!);
    } else {
      body = _resultView(context, _result!);
    }

    final result = _result;
    final canApply = !_loading && result != null && !result.isEmpty;

    return AlertDialog(
      title: Row(
        children: [
          const Icon(Icons.auto_awesome, size: 20),
          const SizedBox(width: 8),
          Text(widget.images.length > 1
              ? 'AI 识别（${widget.images.length} 张）'
              : 'AI 识别'),
        ],
      ),
      content: SizedBox(
        width: double.maxFinite,
        child: SingleChildScrollView(child: body),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, null),
          child: const Text('取消'),
        ),
        if (!_loading)
          TextButton.icon(
            onPressed: _scan,
            icon: const Icon(Icons.refresh, size: 18),
            label: const Text('重试'),
          ),
        FilledButton.icon(
          onPressed:
              canApply ? () => Navigator.pop(context, result) : null,
          icon: const Icon(Icons.check, size: 18),
          label: const Text('填入表单'),
        ),
      ],
    );
  }

  Widget _errorView(BuildContext context, String message) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Icons.error_outline, color: scheme.error, size: 20),
            const SizedBox(width: 8),
            Text('识别失败',
                style: TextStyle(
                    color: scheme.error, fontWeight: FontWeight.bold)),
          ],
        ),
        const SizedBox(height: 8),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: scheme.errorContainer.withValues(alpha: 0.4),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            message,
            maxLines: 8,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
      ],
    );
  }

  Widget _resultView(BuildContext context, ScanResult r) {
    final rows = <(String, String)>[
      if (r.name.isNotEmpty) ('名称', r.name),
      if (r.brand.isNotEmpty) ('品牌', r.brand),
      if (r.category.isNotEmpty) ('分类', r.category),
      if (r.originalPrice != null) ('原价', formatMoney(r.originalPrice!)),
      if (r.price != null) ('售价', formatMoney(r.price!)),
      ...r.details.entries.map((e) => (e.key, e.value)),
      if (r.summary.isNotEmpty) ('摘要', r.summary),
    ];
    if (rows.isEmpty) {
      return Text('模型未能从图片中提取到有效信息，可点「重试」再试一次。',
          style: Theme.of(context).textTheme.bodySmall);
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (k, v) in rows)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 64,
                  child: Text(k,
                      style: Theme.of(context)
                          .textTheme
                          .bodySmall
                          ?.copyWith(
                              color:
                                  Theme.of(context).colorScheme.outline)),
                ),
                Expanded(
                  child: Text(v,
                      style: Theme.of(context).textTheme.bodyMedium),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
