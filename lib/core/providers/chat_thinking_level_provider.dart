import 'package:Aisupass/core/storage/preferences_store.dart';
import 'package:Aisupass/core/storage/storage_providers.dart';
import 'package:Aisupass/features/chat/domain/enums/chat_thinking_level.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 对话的深度思考强度，持久化在 [PreferencesStore] 里。
///
/// 默认 [ChatThinkingLevel.off]：不下发思考参数，行为与旧版本一致。
/// 用户显式选了等级才改变请求体。
class ChatThinkingLevelNotifier extends Notifier<ChatThinkingLevel> {
  static const String storageKey = 'chat_thinking_level';

  Future<void>? _loading;

  @override
  ChatThinkingLevel build() {
    _loading = _load();
    return ChatThinkingLevel.off;
  }

  PreferencesStore get _store => ref.read(preferencesStoreProvider);

  /// 等待持久化值读回后再返回当前等级。
  ///
  /// 发请求前用它取等级：直接读 `state` 可能还停在默认值上。
  Future<ChatThinkingLevel> resolve() async {
    await (_loading ??= _load());
    return state;
  }

  Future<void> _load() async {
    try {
      final String raw = await _store.read<String>(storageKey);
      final ChatThinkingLevel level = ChatThinkingLevel.fromName(raw);
      if (level != state) state = level;
    } catch (_) {
      // 存储不可用时保持默认：不下发思考参数。
    }
  }

  /// 切换等级并落盘。
  Future<void> setLevel(ChatThinkingLevel level) async {
    if (level == state) return;
    state = level;
    await _store.write<String>(storageKey, level.name);
  }
}

final chatThinkingLevelProvider =
    NotifierProvider<ChatThinkingLevelNotifier, ChatThinkingLevel>(
      ChatThinkingLevelNotifier.new,
    );
