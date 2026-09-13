import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';

import '../data/database.dart';
import '../data/item_repository.dart';
import '../models/categories.dart';
import '../services/image_service.dart';
import '../services/llm_service.dart';
import '../utils/breakpoints.dart';
import '../utils/format.dart';
import '../widgets/category_manager.dart';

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
  final _price = TextEditingController();
  final _notes = TextEditingController();

  List<Category> _categories = [];
  int? _selectedCategoryId;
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
      _price.text = item.price.toStringAsFixed(2);
      _notes.text = item.notes ?? '';
      _selectedCategoryId = item.categoryId;
      _imagesLoading = true;
      _loadImages();
    }
    _loadCategories();
  }

  @override
  void dispose() {
    _name.dispose();
    _brand.dispose();
    _price.dispose();
    _notes.dispose();
    _llm.close();
    super.dispose();
  }

  // ---------- AI 识别 ----------

  /// 对图片运行视觉 LLM 识别，弹出结果对话框；
  /// 确认后回填表单（名称/品牌/分类/备注）。
  Future<void> _scanImage(PendingImage image) async {
    final config = await widget.repository.getActiveLlmConfig();
    if (!mounted) return;
    if (config == null) {
      _toast('尚未配置视觉模型，请先到「设置…」添加');
      return;
    }
    final result = await showDialog<ScanResult>(
      context: context,
      barrierDismissible: false,
      builder: (context) => _ScanDialog(
        llm: _llm,
        config: config,
        image: image,
      ),
    );
    if (result == null || result.isEmpty || !mounted) return;
    _applyScan(result);
  }

  void _applyScan(ScanResult result) {
    setState(() {
      // 名称：识别结果非空且当前为空/占位时直接填，否则询问覆盖
      if (result.name.isNotEmpty) _name.text = result.name;
      if (result.brand.isNotEmpty) _brand.text = result.brand;
      // 分类：匹配本库分类（精确名/包含关系）
      final matched = _matchCategory(result.category);
      if (matched != null) _selectedCategoryId = matched;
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

  Future<void> _loadCategories() async {
    final list = await widget.repository.getCategories(widget.libraryId);
    if (!mounted) return;
    setState(() {
      _categories = list;
      // 编辑时原分类可能已被删除；新物品时默认选第一个
      if (_selectedCategoryId == null ||
          !list.any((c) => c.id == _selectedCategoryId)) {
        _selectedCategoryId = list.isEmpty ? null : list.first.id;
      }
    });
  }

  Future<void> _loadImages() async {
    final rows = await widget.repository.listImages(widget.item!.id);
    if (!mounted) return;
    setState(() {
      _images = rows
          .map((r) => PendingImage(
                id: r.id,
                kind: r.kind,
                bytes: r.bytes,
                thumb: r.thumb,
                fileName: r.fileName,
                caption: r.caption,
                takenAt: r.takenAt,
                sortOrder: r.sortOrder,
              ))
          .toList();
      _imagesLoading = false;
    });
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
                    kind: ImageKind.promo,
                    images: _images,
                    onChanged: () => setState(() {}),
                    onScan: _scanImage,
                  ),
                  const SizedBox(height: 12),
                  ImageSection(
                    kind: ImageKind.arrival,
                    images: _images,
                    onChanged: () => setState(() {}),
                    onScan: _scanImage,
                  ),
                  const SizedBox(height: 12),
                  ImageSection(
                    kind: ImageKind.status,
                    images: _images,
                    onChanged: () => setState(() {}),
                    onScan: _scanImage,
                  ),
                ],
                const SizedBox(height: 96),
              ],
            ),
          ),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _saving ? null : _save,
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
                          ? '本库还没有分类，可点右侧设置添加'
                          : '仅显示当前库的分类',
                      suffixIcon: IconButton(
                        tooltip: '管理本库分类',
                        icon: const Icon(Icons.settings_outlined, size: 20),
                        onPressed: () async {
                          await CategoryManagerDialog.show(
                            context,
                            repository: widget.repository,
                            libraryId: widget.libraryId,
                          );
                          _loadCategories();
                        },
                      ),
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
            const SizedBox(height: 12),
            TextFormField(
              controller: _price,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                labelText: '价格（元）*',
                prefixText: '¥ ',
                border: OutlineInputBorder(),
              ),
              validator: (v) {
                final p = double.tryParse(v?.trim() ?? '');
                if (p == null || p < 0) return '请输入有效价格';
                return null;
              },
            ),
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
    if (!_formKey.currentState!.validate()) return;
    if (!_stillInUse && _discardDate == null) {
      _discardDate = DateTime.now();
    }
    setState(() => _saving = true);
    try {
      final price = double.tryParse(_price.text.trim()) ?? 0;
      if (widget.item == null) {
        final id = await widget.repository.insertItem(
          ItemsCompanion.insert(
          libraryId: widget.libraryId,
          categoryId: Value(_selectedCategoryId),
          name: _name.text.trim(),
          brand: Value(_brand.text.trim().isEmpty ? null : _brand.text.trim()),
          price: price,
          purchaseDate: _purchaseDate,
          discardDate: Value(_stillInUse ? null : _discardDate),
          stillInUse: Value(_stillInUse),
          notes: Value(_notes.text.trim().isEmpty ? null : _notes.text.trim()),
        ));
        await widget.repository.replaceImages(id, _images);
      } else {
        final updated = widget.item!.copyWith(
          name: _name.text.trim(),
          categoryId: Value(_selectedCategoryId),
          brand: Value(_brand.text.trim().isEmpty ? null : _brand.text.trim()),
          price: price,
          purchaseDate: _purchaseDate,
          discardDate: Value(_stillInUse ? null : _discardDate),
          stillInUse: _stillInUse,
          notes: Value(_notes.text.trim().isEmpty ? null : _notes.text.trim()),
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

class ImageSection extends StatelessWidget {
  final ImageKind kind;
  final List<PendingImage> images;
  final VoidCallback onChanged;
  final void Function(PendingImage image)? onScan;

  const ImageSection({
    super.key,
    required this.kind,
    required this.images,
    required this.onChanged,
    this.onScan,
  });

  List<PendingImage> get _list =>
      images.where((e) => e.kind == kind).toList(growable: false);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final list = _list;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(kind.label,
                    style: Theme.of(context)
                        .textTheme
                        .titleSmall
                        ?.copyWith(fontWeight: FontWeight.bold)),
                const SizedBox(width: 6),
                Text('${list.length} 张',
                    style: Theme.of(context)
                        .textTheme
                        .bodySmall
                        ?.copyWith(color: scheme.outline)),
                const Spacer(),
                TextButton.icon(
                  onPressed: () => _add(context),
                  icon: const Icon(Icons.add_a_photo_outlined, size: 18),
                  label: const Text('添加'),
                ),
              ],
            ),
            Text(kind.hint,
                style: Theme.of(context)
                    .textTheme
                    .bodySmall
                    ?.copyWith(color: scheme.outline)),
            const SizedBox(height: 8),
            if (list.isEmpty)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 20),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(8),
                  color: scheme.surfaceContainerHighest.withValues(alpha: 0.5),
                ),
                child: Text(
                  '还没有${kind.label}，点击「添加」选择图片',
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
                children: [for (final e in list) _thumb(context, e)],
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _add(BuildContext context) async {
    final picked = await ImageService().pickMultiple();
    if (picked.isEmpty) return;
    images.addAll(picked
        .map((p) => PendingImage(kind: kind, bytes: p.full, thumb: p.thumb, fileName: p.fileName)));
    onChanged();
  }

  Widget _thumb(BuildContext context, PendingImage image) {
    return SizedBox(
      width: 96,
      height: 96,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: Image.memory(image.thumb, fit: BoxFit.cover),
          ),
          Positioned(
            top: 2,
            right: 2,
            child: InkWell(
              onTap: () => _remove(image),
              child: CircleAvatar(
                radius: 11,
                backgroundColor: Colors.black54,
                child: Icon(Icons.close, size: 14, color: Colors.white),
              ),
            ),
          ),
          Positioned(
            bottom: 2,
            right: 2,
            child: InkWell(
              onTap: () => _editMeta(context, image),
              child: CircleAvatar(
                radius: 11,
                backgroundColor: Colors.black54,
                child: Icon(Icons.edit_outlined, size: 13, color: Colors.white),
              ),
            ),
          ),
          Positioned(
            bottom: 2,
            left: 2,
            child: InkWell(
              onTap: () => onScan?.call(image),
              child: CircleAvatar(
                radius: 11,
                backgroundColor: Colors.black54,
                child: Icon(Icons.auto_awesome, size: 13, color: Colors.white),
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

  Future<void> _editMeta(BuildContext context, PendingImage image) async {
    final controller = TextEditingController(text: image.caption ?? '');
    DateTime? takenAt = image.takenAt;
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('图片信息'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: controller,
                decoration: const InputDecoration(
                  labelText: '说明（可选）',
                  hintText: '如：屏幕起泡了 / 用了三年还很新',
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
    if (result != true) return;
    final idx = images.indexOf(image);
    if (idx >= 0) {
      images[idx] = image.copyWith(
        caption: controller.text.trim().isEmpty ? null : controller.text.trim(),
        takenAt: takenAt,
      );
      onChanged();
    }
  }
}


/// AI 识别对话框：调用视觉 LLM 扫描图片，展示结构化结果。
/// 返回 [ScanResult]（点「应用到表单」时）或 null（取消）。
class _ScanDialog extends StatelessWidget {
  final LlmService llm;
  final LlmConfig config;
  final PendingImage image;

  const _ScanDialog({
    required this.llm,
    required this.config,
    required this.image,
  });

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Row(
        children: [
          Icon(Icons.auto_awesome, size: 20),
          SizedBox(width: 8),
          Text('AI 识别'),
        ],
      ),
      content: SizedBox(
        width: 380,
        child: FutureBuilder<ScanResult>(
          future: llm.scanImage(config, image.bytes),
          builder: (context, snap) {
            if (snap.hasError) {
              return _errorView(context, snap.error.toString());
            }
            if (!snap.hasData) {
              return const Padding(
                padding: EdgeInsets.symmetric(vertical: 40),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircularProgressIndicator(),
                    SizedBox(height: 16),
                    Text('正在调用视觉模型识别图片…'),
                  ],
                ),
              );
            }
            return _resultView(context, snap.data!);
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, null),
          child: const Text('取消'),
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
                style: TextStyle(color: scheme.error, fontWeight: FontWeight.bold)),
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
      ...r.details.entries.map((e) => (e.key, e.value)),
      if (r.summary.isNotEmpty) ('摘要', r.summary),
    ];
    if (rows.isEmpty) {
      return Text('模型未能从图片中提取到有效信息。',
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
