import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:image/image.dart' as img;

import '../data/database.dart';

/// 图片识别结果（结构化）
class ScanResult {
  final String name;
  final String brand;
  final String category;
  final String summary;

  /// 图中可见的原价 / 定价（如有）
  final double? originalPrice;

  /// 图中可见的当前售价 / 标价（如有）
  final double? price;

  /// 其他结构化字段，如 {作者: ..., 出版社: ...}
  final Map<String, String> details;

  /// 模型原始回复（调试用）
  final String raw;

  const ScanResult({
    required this.name,
    required this.brand,
    required this.category,
    required this.summary,
    this.originalPrice,
    this.price,
    required this.details,
    required this.raw,
  });

  bool get isEmpty =>
      name.isEmpty &&
      brand.isEmpty &&
      category.isEmpty &&
      summary.isEmpty &&
      originalPrice == null &&
      price == null &&
      details.isEmpty;

  /// 拼接 details 为一行文本，用于写入备注
  String get detailsLine =>
      details.entries.map((e) => '${e.key}：${e.value}').join('；');
}

/// 视觉 LLM 服务：OpenAI 兼容的 /chat/completions 接口。
///
/// - [testConfig]：连通性/视觉自检，发送一张内置测试图并验证回复
/// - [scanImage]：识别物品图片，返回结构化信息
class LlmService {
  final http.Client client;

  LlmService({http.Client? client}) : client = client ?? http.Client();

  // ---------- URL ----------

  /// 由 baseUrl 推导 chat completions 地址。
  /// 兼容以下写法：
  /// - https://api.openai.com/v1
  /// - https://api.openai.com/v1/
  /// - https://api.openai.com/v1/chat/completions
  /// - https://host（无 /v1，自动补全）
  static String chatUrl(String baseUrl) {
    var url = baseUrl.trim().replaceAll(RegExp(r'/+$'), '');
    if (url.endsWith('/chat/completions')) return url;
    if (url.endsWith('/v1')) return '$url/chat/completions';
    return '$url/v1/chat/completions';
  }

  // ---------- 请求 ----------

  Map<String, dynamic> _payload(
    LlmConfig config,
    String prompt,
    List<Uint8List> images, {
    int maxTokens = 1024,
  }) {
    final content = <Map<String, dynamic>>[
      {'type': 'text', 'text': prompt},
      for (final bytes in images)
        {
          'type': 'image_url',
          'image_url': {
            'url': 'data:image/jpeg;base64,${base64Encode(bytes)}',
          },
        },
    ];
    return {
      'model': config.model,
      'max_tokens': maxTokens,
      'messages': [
        {'role': 'user', 'content': content},
      ],
    };
  }

  Future<Map<String, dynamic>> _post(
    LlmConfig config,
    Map<String, dynamic> payload,
  ) async {
    final uri = Uri.parse(chatUrl(config.baseUrl));
    final resp = await client
        .post(
          uri,
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer ${config.apiKey}',
          },
          body: jsonEncode(payload),
        )
        .timeout(const Duration(seconds: 90));
    if (resp.statusCode != 200) {
      throw LlmException('HTTP ${resp.statusCode}：${_shortBody(resp.body)}');
    }
    final data = jsonDecode(utf8.decode(resp.bodyBytes)) as Map<String, dynamic>;
    if (data['error'] != null) {
      throw LlmException('接口返回错误：$data');
    }
    return data;
  }

  String _extractText(Map<String, dynamic> data) {
    final choices = data['choices'];
    if (choices is! List || choices.isEmpty) {
      throw LlmException('响应中没有 choices');
    }
    final message = (choices.first as Map)['message'] as Map;
    final content = message['content'];
    if (content is String && content.trim().isNotEmpty) return content.trim();
    throw LlmException('模型回复为空');
  }

  String _shortBody(String body) {
    final t = body.trim();
    return t.length > 200 ? '${t.substring(0, 200)}…' : t;
  }

  // ---------- 视觉自检 ----------

  /// 发送内置测试图并验证模型能否读出图中的文字。
  /// 成功时返回模型回复文本；失败时抛 [LlmException]。
  Future<String> testConfig(LlmConfig config, Uint8List testImage) async {
    const prompt = '这张测试图片上印着什么英文单词和数字？请只回答图中的内容。';
    final data = await _post(config, _payload(config, prompt, [testImage]));
    return _extractText(data);
  }

  // ---------- 物品识别 ----------

  /// 按元类型动态生成识别提示词，避免无关字段干扰模型输出。
  /// [metaType] 为绑定的元类型（图书/手办等）；null 时使用通用词表。
  static String buildScanPrompt({String? metaType}) {
    final buffer = StringBuffer('''
你是物品信息识别助手。用户会给你一张或多张同一实体物品的图片；
信息可能分布在不同的图中，请综合所有图片汇总提取。
请从图片中提取有价值的结构化信息，严格按以下 JSON 格式输出（不要输出其他任何文字）：
{
  "name": "物品名称",
  "brand": "品牌（没有则为空字符串）",
  "category": "分类关键词",
  "original_price": 图中原价/定价/建议零售价的数字（没有则为 null）,
  "price": 图中当前售价/标价的数字（没有则为 null）,
  "summary": "一句话描述物品内容",
  "details": ''');

    switch (metaType) {
      case bookMetaType:
        buffer.writeln('''{ "作者": "...", "出版社": "...", "ISBN": "..." }
规则：
- 重点提取图书专属信息：作者、出版社、ISBN、出版年份等
- ISBN 通常印在封底条形码附近，定价也常印在封底''');
      case figureMetaType:
        buffer.writeln('''{ "IP": "...", "角色": "...", "类型": "...", "厂商": "..." }
规则：
- 重点提取手办/周边专属信息：所属 IP 或作品、角色、类型（玩偶/徽章/景品/粘土人等）、厂商或出品方
- 厂商名（如 Good Smile、SEGA、Bandai）常印在包装或底座上''');
      default:
        buffer.writeln('''{ }
规则：
- details 的键不限于示例，提取图片上能看到的有价值字段（如图书的作者/出版社/ISBN、电子产品的型号等）''');
    }

    buffer.write('''
- 同一字段出现在多张图中时，取信息最完整（更长）的一个
- 价格只提取图中明确可见的数字（如 ¥49、定价：59.00 元），不要估算或换算
- 只填写图中确实可见或可推断的信息，没有的字段用空字符串、null 或空对象
- 始终输出合法 JSON''');
    return buffer.toString();
  }

  /// 从模型输出中宽松解析数字（容忍 "¥49"、"59.00元" 等写法）
  static double? _num(Object? v) {
    if (v is num) return v.toDouble();
    if (v is String) {
      final m = RegExp(r'\d+(?:\.\d+)?').firstMatch(v);
      if (m != null) return double.tryParse(m.group(0)!);
    }
    return null;
  }

  /// 识别物品图片（支持多张：同一物品的不同角度/部位，信息汇总）。
  /// [metaType] 用于按元类型定制提示词。
  Future<ScanResult> scanImages(
    LlmConfig config,
    List<Uint8List> images, {
    String? metaType,
  }) async {
    final data = await _post(
      config,
      _payload(config, buildScanPrompt(metaType: metaType), images),
    );
    final text = _extractText(data);
    return parseScanResult(text);
  }

  /// 宽松解析模型返回的 JSON（容忍 ```json 代码块包裹等）
  static ScanResult parseScanResult(String raw) {
    var text = raw.trim();
    // 去掉 markdown 代码围栏
    final fence = RegExp(r'```(?:json)?\s*([\s\S]*?)```');
    final m = fence.firstMatch(text);
    if (m != null) text = m.group(1)!.trim();
    // 截取第一个 { 到最后一个 }
    final start = text.indexOf('{');
    final end = text.lastIndexOf('}');
    if (start < 0 || end <= start) {
      return ScanResult(
          name: '',
          brand: '',
          category: '',
          summary: text,
          details: const {},
          raw: raw);
    }
    try {
      final json = jsonDecode(text.substring(start, end + 1));
      if (json is! Map) throw const FormatException('not a map');
      String str(Object? v) => v is String ? v.trim() : '';
      final details = <String, String>{};
      final rawDetails = json['details'];
      if (rawDetails is Map) {
        rawDetails.forEach((k, v) {
          final key = k.toString().trim();
          final val = v.toString().trim();
          if (key.isNotEmpty && val.isNotEmpty && val != 'null') {
            details[key] = val;
          }
        });
      }
      return ScanResult(
        name: str(json['name']),
        brand: str(json['brand']),
        category: str(json['category']),
        originalPrice: _num(json['original_price'] ?? json['originalPrice']),
        price: _num(json['price']),
        summary: str(json['summary']),
        details: details,
        raw: raw,
      );
    } catch (_) {
      // JSON 损坏：退化为纯文本摘要
      return ScanResult(
        name: '',
        brand: '',
        category: '',
        summary: text,
        details: const {},
        raw: raw,
      );
    }
  }

  void close() => client.close();
}

class LlmException implements Exception {
  final String message;
  const LlmException(this.message);

  @override
  String toString() => message;
}

/// 生成一张含文字「WORTH 2049」与色块的内置视觉测试图
Uint8List buildTestImage() {
  const w = 480, h = 320;
  final image = img.Image(width: w, height: h);
  img.fill(image, color: img.ColorRgb8(18, 32, 48));
  // 装饰色块
  img.fillRect(image,
      x1: 24, y1: 24, x2: 128, y2: 128, color: img.ColorRgb8(230, 126, 34));
  img.fillCircle(image,
      x: 400, y: 80, radius: 48, color: img.ColorRgb8(46, 204, 113));
  // 大字文字：验证模型 OCR 能力
  img.drawString(
    image,
    'WORTH 2049',
    font: img.arial24,
    x: 70,
    y: 190,
    color: img.ColorRgb8(255, 255, 255),
  );
  img.drawString(
    image,
    visionTestTag,
    font: img.arial14,
    x: 70,
    y: 232,
    color: img.ColorRgb8(241, 196, 15),
  );
  final rnd = math.Random(42);
  for (var i = 0; i < 60; i++) {
    image.setPixel(
        rnd.nextInt(w), rnd.nextInt(h), img.ColorRgb8(255, 255, 255));
  }
  return Uint8List.fromList(img.encodeJpg(image, quality: 90));
}

const String visionTestTag = 'LLM-VISION-TEST';
