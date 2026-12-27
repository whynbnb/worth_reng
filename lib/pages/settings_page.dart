import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../data/database.dart';
import '../data/item_repository.dart';
import '../services/llm_service.dart';

/// 设置页：视觉 LLM 配置管理（多配置切换 + 连通性测试）。
class SettingsPage extends StatefulWidget {
  final ItemRepository repository;

  const SettingsPage({super.key, required this.repository});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  final LlmService _llm = LlmService();
  Uint8List? _testImage;

  ItemRepository get _repo => widget.repository;

  @override
  void dispose() {
    _llm.close();
    super.dispose();
  }

  Future<Uint8List> _getTestImage() async {
    return _testImage ??= buildTestImage();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('设置')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: const EdgeInsets.all(12),
            children: [
              _llmSection(context),
              const SizedBox(height: 12),
              _privacyNote(context),
            ],
          ),
        ),
      ),
    );
  }

  // ---------- LLM 配置区 ----------

  Widget _llmSection(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.psychology_outlined, color: scheme.primary),
                const SizedBox(width: 8),
                Text('视觉模型（AI 识别）',
                    style: Theme.of(context)
                        .textTheme
                        .titleSmall
                        ?.copyWith(fontWeight: FontWeight.bold)),
                const Spacer(),
                FilledButton.tonalIcon(
                  onPressed: _showEditDialog,
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('添加配置'),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              '配置任意 OpenAI 兼容的视觉模型接口，用于扫描物品图片并自动提取信息（如图书的书名/作者/出版社）。',
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(color: scheme.outline),
            ),
            const SizedBox(height: 8),
            StreamBuilder<List<LlmConfig>>(
              stream: _repo.watchLlmConfigs(),
              builder: (context, snap) {
                final configs = snap.data ?? const <LlmConfig>[];
                if (configs.isEmpty) {
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 20),
                    child: Center(
                      child: Text('还没有配置，点击右上角「添加配置」开始',
                          style: Theme.of(context)
                              .textTheme
                              .bodySmall
                              ?.copyWith(color: scheme.outline)),
                    ),
                  );
                }
                return Column(
                  children: [
                    for (final c in configs)
                      _configTile(context, c, isActive(c, configs)),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  /// 激活状态：显式 isActive，或唯一配置
  bool isActive(LlmConfig c, List<LlmConfig> all) =>
      c.isActive || all.length == 1;

  Widget _configTile(BuildContext context, LlmConfig c, bool active) {
    final scheme = Theme.of(context).colorScheme;
    return ListTile(
      leading: active
          ? Icon(Icons.radio_button_checked,
              color: scheme.primary, size: 20)
          : Icon(Icons.radio_button_unchecked,
              color: scheme.outline, size: 20),
      title: Row(
        children: [
          Flexible(
            child: Text(c.name,
                maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
          if (active) ...[
            const SizedBox(width: 6),
            Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
              decoration: BoxDecoration(
                color: scheme.primary.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text('使用中',
                  style:
                      TextStyle(fontSize: 10, color: scheme.primary)),
            ),
          ],
        ],
      ),
      subtitle: Text(
        '${c.model} · ${c.baseUrl}',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: Theme.of(context)
            .textTheme
            .bodySmall
            ?.copyWith(color: scheme.outline),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: '视觉测试',
            icon: const Icon(Icons.science_outlined, size: 20),
            onPressed: () => _runTest(c),
          ),
          IconButton(
            tooltip: '编辑',
            icon: const Icon(Icons.edit_outlined, size: 20),
            onPressed: () => _showEditDialog(existing: c),
          ),
          IconButton(
            tooltip: '删除',
            icon: Icon(Icons.delete_outline,
                size: 20, color: scheme.error),
            onPressed: () => _confirmDelete(c),
          ),
        ],
      ),
      onTap: () => _repo.setActiveLlmConfig(c.id),
    );
  }

  // ---------- 配置编辑对话框 ----------

  Future<void> _showEditDialog({LlmConfig? existing}) async {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final urlCtrl = TextEditingController(
        text: existing?.baseUrl ?? 'https://api.openai.com/v1');
    final keyCtrl = TextEditingController(text: existing?.apiKey ?? '');
    final modelCtrl = TextEditingController(
        text: existing?.model ?? 'gpt-4o-mini');
    final formKey = GlobalKey<FormState>();

    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(existing == null ? '添加 LLM 配置' : '编辑配置'),
        content: Form(
          key: formKey,
          child: SizedBox(
            width: 400,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(
                    labelText: '配置名称',
                    hintText: '如：OpenAI / 硅基流动 / 本地 Ollama',
                    border: OutlineInputBorder(),
                  ),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? '请填写名称' : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: urlCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Base URL',
                    hintText: 'https://api.openai.com/v1',
                    helperText: 'OpenAI 兼容接口；/v1 可省略，自动补全',
                    border: OutlineInputBorder(),
                  ),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? '请填写 Base URL' : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: keyCtrl,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: 'API Key',
                    helperText: '仅保存在本机数据库',
                    border: OutlineInputBorder(),
                  ),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? '请填写 API Key' : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: modelCtrl,
                  decoration: const InputDecoration(
                    labelText: '模型',
                    hintText: '如：gpt-4o-mini / qwen-vl-max',
                    helperText: '必须支持图片输入（视觉模型）',
                    border: OutlineInputBorder(),
                  ),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? '请填写模型名' : null,
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('取消')),
          FilledButton(
              onPressed: () {
                if (formKey.currentState!.validate()) {
                  Navigator.pop(context, true);
                }
              },
              child: const Text('保存')),
        ],
      ),
    );
    final name = nameCtrl.text.trim();
    final baseUrl = urlCtrl.text.trim();
    final apiKey = keyCtrl.text.trim();
    final model = modelCtrl.text.trim();
    nameCtrl.dispose();
    urlCtrl.dispose();
    keyCtrl.dispose();
    modelCtrl.dispose();
    if (ok != true) return;
    await _repo.saveLlmConfig(
      id: existing?.id,
      name: name,
      baseUrl: baseUrl,
      apiKey: apiKey,
      model: model,
    );
  }

  Future<void> _confirmDelete(LlmConfig c) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('删除配置'),
        content: Text('确定删除「${c.name}」吗？'),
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
    if (ok == true) await _repo.deleteLlmConfig(c.id);
  }

  // ---------- 视觉测试 ----------

  Future<void> _runTest(LlmConfig config) async {
    // 在弹窗之外创建 Future，避免弹窗因屏幕旋转等原因重建时重复发送请求
    final future = _getTestImage()
        .then((image) => _llm.testConfig(config, image))
        .then((reply) => _TestOutcome.ok(reply))
        .catchError((e) => _TestOutcome.fail(e.toString()));
    // 显示加载中的对话框，测试完成后替换内容
    final result = await showDialog<_TestOutcome>(
      context: context,
      barrierDismissible: false,
      builder: (context) {
        return FutureBuilder<_TestOutcome>(
          future: future,
          builder: (context, snap) {
            final reply = snap.data;
            return AlertDialog(
              title: Row(
                children: [
                  Icon(
                    reply == null
                        ? Icons.hourglass_top
                        : (reply.success
                            ? Icons.check_circle
                            : Icons.error_outline),
                    color: reply == null
                        ? null
                        : (reply.success ? Colors.green : null),
                    size: 22,
                  ),
                  const SizedBox(width: 8),
                  Text(reply == null ? '正在测试…' : (reply.success ? '测试成功' : '测试失败')),
                ],
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '测试图含文字「WORTH 2049」与 $visionTestTag，若模型回复正确即视觉链路正常。',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 12),
                  if (reply == null)
                    const Center(
                        child: CircularProgressIndicator())
                  else
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Theme.of(context)
                            .colorScheme
                            .surfaceContainerHighest
                            .withValues(alpha: 0.5),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        reply.success ? reply.text : reply.text,
                        maxLines: 8,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                ],
              ),
              actions: [
                if (reply != null)
                  TextButton(
                      onPressed: () =>
                          Navigator.pop(context, reply),
                      child: const Text('关闭')),
              ],
            );
          },
        );
      },
    );
    if (result?.success ?? false) {
      _toast('「${config.name}」视觉测试通过');
    }
  }

  void _toast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  // ---------- 隐私说明 ----------

  Widget _privacyNote(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.shield_outlined, size: 20, color: scheme.outline),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'API Key 仅保存在本机 SQLite 数据库中，调用时直接发送到你配置的接口地址，'
                '本应用不会经过任何第三方服务器。',
                style: Theme.of(context)
                    .textTheme
                    .bodySmall
                    ?.copyWith(color: scheme.outline),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TestOutcome {
  final bool success;
  final String text;

  const _TestOutcome.ok(this.text) : success = true;
  const _TestOutcome.fail(this.text) : success = false;
}
