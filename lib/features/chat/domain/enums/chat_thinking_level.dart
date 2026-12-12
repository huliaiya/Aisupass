/// 深度思考强度。
///
/// 模型对同一问题的推理深度差异很大：简单问答用低强度省钱且快，
/// 复杂的逆向往回推理才需要高强度。`off` 表示不下发任何思考参数，
/// 完全交由服务端默认行为决定。
enum ChatThinkingLevel {
  off,
  low,
  medium,
  high;

  /// 是否下发思考参数。
  bool get enabled => this != ChatThinkingLevel.off;

  /// OpenAI Chat Completions 与 Responses 的 `reasoning_effort` 取值。
  ///
  /// [off] 不下发，因此没有对应值。
  String? get reasoningEffort => switch (this) {
    ChatThinkingLevel.off => null,
    ChatThinkingLevel.low => 'low',
    ChatThinkingLevel.medium => 'medium',
    ChatThinkingLevel.high => 'high',
  };

  /// Anthropic 的 `thinking.budget_tokens`。
  ///
  /// Anthropic 要求预算至少 1024，且必须小于 `max_tokens`；
  /// [off] 不下发。
  int? get budgetTokens => switch (this) {
    ChatThinkingLevel.off => null,
    ChatThinkingLevel.low => 2048,
    ChatThinkingLevel.medium => 8192,
    ChatThinkingLevel.high => 16384,
  };

  /// 名称解析；非法值回落到 [ChatThinkingLevel.off]。
  static ChatThinkingLevel fromName(String? value) {
    for (final ChatThinkingLevel item in ChatThinkingLevel.values) {
      if (item.name == value) return item;
    }
    return ChatThinkingLevel.off;
  }
}
