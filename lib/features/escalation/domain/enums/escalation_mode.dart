/// 提权模式：一次提权用哪条路线上 root。
///
/// 顺序即选择面板的展示顺序，与月虹提权助手的模式表一致。`id` 是跨版本、
/// 跨应用稳定的标识，成功表按它记账，所以**不要改**；显示名可以改。
enum EscalationMode {
  stellar('stellar', 'Stellar'),
  dirtyFragVr('dirtyfrag_vr', 'DirtyFrag VR'),
  ghostLock('ghostlock', 'GhostLock'),
  ghostKey('ghostkey', 'GhostKey'),
  vivoWired('vivo_iqoo_wired', 'vivo / iQOO 有线'),
  uhidRoot('uhidroot', 'UHIDRoot'),
  sharkMoto('shark_moto', 'Shark-Moto');

  const EscalationMode(this.id, this.displayName);

  /// 成功表与日志里用的稳定标识。
  final String id;

  /// 选择面板上显示的文本。
  final String displayName;

  /// 这条路线在本应用里是否已经接好。
  ///
  /// 未接好的照样列出来：用户需要知道有哪些路线、以及为什么还不能选。
  bool get available => switch (this) {
    EscalationMode.stellar => true,
    EscalationMode.dirtyFragVr => true,
    EscalationMode.ghostLock => true,
    EscalationMode.ghostKey => true,
    EscalationMode.vivoWired => false,
    EscalationMode.uhidRoot => false,
    EscalationMode.sharkMoto => false,
  };

  /// 需要的最低 API 等级。
  ///
  /// DirtyFrag VR 依赖 31 才有的内核特性，低于它的设备上这条路线不存在，
  /// 不是「跑失败」而是「压根没有」。
  int get minSdk => switch (this) {
    EscalationMode.dirtyFragVr => 31,
    _ => 0,
  };

  /// 按 `id` 解析；无法识别返回 `null`。
  ///
  /// 成功表里可能留着已下线模式的记录，读不出来的那条按未知处理，
  /// 不要退回某个默认值，否则会把证据记到错的模式上。
  static EscalationMode? fromId(String? id) {
    if (id == null || id.isEmpty) return null;
    for (final EscalationMode mode in EscalationMode.values) {
      if (mode.id == id) return mode;
    }
    return null;
  }

  /// 本机能否选这条路线：已接好，且 API 等级够。
  bool selectableOn(int sdkInt) => available && sdkInt >= minSdk;
}
