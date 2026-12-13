/// AI 激活的三态判定。
///
/// 不能压成一个 bool：「未配置」该提示去填配置，「已配置但连不上」
/// 该把失败原因给用户看，否则 Key 无效、服务端故障、断网都会被误读成「配置丢了」。
enum AiActivationState {
  /// 未配置：apiUrl 或有效 Key 缺失。
  notConfigured,

  /// 已配置但连不上：fetchModels 失败，原因见 [AiActivationStatus.message]。
  unreachable,

  /// 已激活：fetchModels 成功，地址、Key、协议都可用。
  active,
}

/// [AiActivationState] 及其附带信息。
class AiActivationStatus {
  const AiActivationStatus({
    required this.state,
    this.message = '',
    this.builtinKeyMissing = false,
  });

  final AiActivationState state;

  /// [AiActivationState.unreachable] 时的失败原因，取自 `AiRequestException.message`。
  final String message;

  /// 未配置的具体原因是「内置渠道缺 API Key」：构建期未注入默认 Key 且用户未填。
  /// 只有界面知道该展示哪条文案，Provider 只陈述事实。
  final bool builtinKeyMissing;

  bool get isActive => state == AiActivationState.active;
}
