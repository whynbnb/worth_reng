/// 响应式断点
///
/// [compact] 以下使用移动端布局（含桌面端窗口过窄时的回退）；
/// [compact] 及以上使用桌面端布局（左侧常驻库栏 + 内容区）。
abstract final class Breakpoints {
  /// 移动端 / 桌面端布局分界（窗口宽度）
  static const double compact = 800;

  /// 内容区在桌面端的最大宽度，过宽时居中显示
  static const double contentMax = 860;

  /// 编辑页在桌面端的最大宽度
  static const double formMax = 1000;

  static bool isCompact(double width) => width < compact;
}
