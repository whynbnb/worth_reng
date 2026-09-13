import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:worth_reng/data/database.dart';
import 'package:worth_reng/data/item_repository.dart';
import 'package:worth_reng/services/llm_service.dart';

void main() {
  group('LlmService.chatUrl', () {
    test('补全 /v1/chat/completions', () {
      expect(
        LlmService.chatUrl('https://api.openai.com'),
        'https://api.openai.com/v1/chat/completions',      );
    });

    test('已有 /v1 只补 chat/completions', () {
      expect(
        LlmService.chatUrl('https://api.openai.com/v1/'),
        'https://api.openai.com/v1/chat/completions',
      );
    });

    test('完整地址原样保留', () {
      expect(
        LlmService.chatUrl('https://api.openai.com/v1/chat/completions'),
        'https://api.openai.com/v1/chat/completions',
      );
    });
  });

  group('识别提示词按元类型生成', () {
    test('图书元类型只提图书字段', () {
      final p = LlmService.buildScanPrompt(metaType: bookMetaType);
      expect(p, contains('ISBN'));
      expect(p, contains('出版社'));
      expect(p, isNot(contains('厂商')));
      expect(p, isNot(contains('手办')));
    });

    test('手办元类型只提手办字段', () {
      final p = LlmService.buildScanPrompt(metaType: figureMetaType);
      expect(p, contains('IP'));
      expect(p, contains('厂商'));
      expect(p, contains('景品'));
      expect(p, isNot(contains('ISBN')));
      expect(p, isNot(contains('出版社')));
    });

    test('未绑定元类型使用通用词表', () {
      final p = LlmService.buildScanPrompt();
      expect(p, contains('作者'));
      expect(p, contains('ISBN'));
      expect(p, contains('型号'));
      expect(p, isNot(contains('重点提取')));
    });
  });

  group('ScanResult 解析', () {
    test('裸 JSON', () {
      final r = LlmService.parseScanResult(
        '{"name":"三体","brand":"重庆出版社","category":"图书",'
        '"summary":"一本科幻小说","details":{"作者":"刘慈欣","出版社":"重庆出版社"}}',
      );
      expect(r.name, '三体');
      expect(r.brand, '重庆出版社');
      expect(r.category, '图书');
      expect(r.details['作者'], '刘慈欣');
      expect(r.details['出版社'], '重庆出版社');
      expect(r.isEmpty, isFalse);
    });

    test('带 ```json 围栏', () {
      final r = LlmService.parseScanResult(
        '好的，识别结果如下：\n```json\n'
        '{"name":"Kindle","brand":"Amazon","category":"电子产品",'
        '"summary":"电子书阅读器","details":{"型号":"Paperwhite 5"}}\n```',
      );
      expect(r.name, 'Kindle');
      expect(r.details['型号'], 'Paperwhite 5');
    });

    test('前后有多余文本时截取 JSON', () {
      final r = LlmService.parseScanResult(
        '识别结果 {"name":"X","brand":"","category":"","summary":"ok","details":{}} 完毕',
      );
      expect(r.name, 'X');
      expect(r.summary, 'ok');
      expect(r.detailsLine, isEmpty);
    });

    test('非法 JSON 退化为纯文本摘要', () {
      final r = LlmService.parseScanResult('这不是 JSON');
      expect(r.name, isEmpty);
      expect(r.summary, '这不是 JSON');
      // 纯摘要也会被「填入表单」应用到备注，因此不算空结果
      expect(r.isEmpty, isFalse);
    });
  });

  group('LLM 配置存储', () {
    late AppDatabase db;
    late ItemRepository repo;

    setUp(() {
      db = AppDatabase(executor: NativeDatabase.memory());
      repo = ItemRepository(db);
    });

    tearDown(() => db.close());

    test('首套配置自动激活，新增不改变激活', () async {
      final a = await repo.saveLlmConfig(
        name: 'A', baseUrl: 'https://a.example.com', apiKey: 'k', model: 'm1');
      expect((await repo.getActiveLlmConfig())?.id, a);

      await repo.saveLlmConfig(
          name: 'B', baseUrl: 'https://b.example.com', apiKey: 'k', model: 'm2');
      expect((await repo.getActiveLlmConfig())?.id, a);
      expect(await repo.getLlmConfigs(), hasLength(2));
    });

    test('手动切换激活配置', () async {
      final a = await repo.saveLlmConfig(
          name: 'A', baseUrl: 'https://a.example.com', apiKey: 'k', model: 'm1');
      final b = await repo.saveLlmConfig(
          name: 'B', baseUrl: 'https://b.example.com', apiKey: 'k', model: 'm2');
      await repo.setActiveLlmConfig(b);
      expect((await repo.getActiveLlmConfig())?.id, b);
      await repo.setActiveLlmConfig(a);
      expect((await repo.getActiveLlmConfig())?.id, a);
    });

    test('编辑配置保留激活状态', () async {
      final a = await repo.saveLlmConfig(
          name: 'A', baseUrl: 'https://a.example.com', apiKey: 'k', model: 'm1');
      await repo.saveLlmConfig(
          id: a,
          name: 'A2',
          baseUrl: 'https://a2.example.com',
          apiKey: 'k2',
          model: 'm2');
      final active = await repo.getActiveLlmConfig();
      expect(active?.name, 'A2');
      expect(active?.baseUrl, 'https://a2.example.com');
      expect(active?.model, 'm2');
    });

    test('删除激活配置后回退到剩余配置', () async {
      final a = await repo.saveLlmConfig(
          name: 'A', baseUrl: 'https://a.example.com', apiKey: 'k', model: 'm1');
      final b = await repo.saveLlmConfig(
          name: 'B', baseUrl: 'https://b.example.com', apiKey: 'k', model: 'm2');
      await repo.setActiveLlmConfig(b);
      await repo.deleteLlmConfig(b);
      expect((await repo.getActiveLlmConfig())?.id, a);
    });
  });
}
