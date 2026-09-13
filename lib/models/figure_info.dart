import '../data/database.dart';

/// 手办元类型的专属字段。
/// 分类绑定 [figureMetaType] 后，该分类下的物品可填写这些信息，
/// 以 [FigureInfo] 约定的键存放在物品的 extra 扩展中。
class FigureInfo {
  static const String metaType = figureMetaType;

  static const String kIp = 'ip'; // 所属 IP / 作品
  static const String kCharacter = 'character'; // 角色
  static const String kType = 'type'; // 类型（玩偶、徽章、景品…）
  static const String kMaker = 'maker'; // 厂商

  final String ip;
  final String character;
  final String type;
  final String maker;

  const FigureInfo({
    this.ip = '',
    this.character = '',
    this.type = '',
    this.maker = '',
  });

  FigureInfo.fromMap(Map<String, String> map)
      : ip = map[kIp] ?? '',
        character = map[kCharacter] ?? '',
        type = map[kType] ?? '',
        maker = map[kMaker] ?? '';

  /// 只保留非空字段，避免空值污染 extra
  Map<String, String> toMap() => {
        if (ip.trim().isNotEmpty) kIp: ip.trim(),
        if (character.trim().isNotEmpty) kCharacter: character.trim(),
        if (type.trim().isNotEmpty) kType: type.trim(),
        if (maker.trim().isNotEmpty) kMaker: maker.trim(),
      };

  bool get isEmpty => toMap().isEmpty;

  /// 是否包含任一非空手办字段
  static bool inExtra(Map<String, String>? extra) {
    if (extra == null) return false;
    return extra.containsKey(kIp) ||
        extra.containsKey(kCharacter) ||
        extra.containsKey(kType) ||
        extra.containsKey(kMaker);
  }
}
