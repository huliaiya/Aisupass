/// 应用字体配置。
/// 应用字体。
///
/// 界面文字一律使用系统默认字体，不再打包内置字体文件：
/// 既省下数 MB 包体，也让中英文在不同机型上跟随系统字形与字重。
class AppFonts {
  AppFonts._();

  /// 代码字体（等宽字体），仍交给系统的 monospace。
  static const String code = 'monospace';
}
