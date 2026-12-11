import 'package:Aisupass/core/storage/preferences_store.dart';
import 'package:Aisupass/core/storage/storage_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 对话自动重试开关，持久化在 [PreferencesStore] 里。
///
/// 默认开启：模型请求偶发超时、网关 5xx、SSE 半途断开时自动补发一次，
/// 用户不用手动点「重新生成」。关掉后失败即停，与旧版本行为一致。
///
/// 只重试「还没吐任何内容」的轮次：已经收到正文或工具调用的轮次重发，
/// 会把新内容拼在旧内容后面，变成重复的正文。
class AutoRetryNotifier extends Notifier<bool> {
  static const String storageKey = 'chat_auto_retry';

  Future<void>? _loading;

  @override
  bool build() {
    _loading = _load();
    return true;
  }

  PreferencesStore get _store => ref.read(preferencesStoreProvider);

  /// 等待持久化值读回后再返回当前开关。
  ///
  /// 真正要发请求的一方用它取开关：直接读 `state` 可能还停在默认值上。
  Future<bool> resolve() async {
    await (_loading ??= _load());
    return state;
  }

  Future<void> _load() async {
    try {
      final bool enabled = await _store.read<bool>(
        storageKey,
        defaultValue: true,
      );
      if (enabled != state) state = enabled;
    } catch (_) {
      // 存储不可用时保持默认：开启。
    }
  }

  /// 切换开关并落盘。
  Future<void> setEnabled(bool enabled) async {
    if (enabled == state) return;
    state = enabled;
    await _store.write<bool>(storageKey, enabled);
  }
}

final autoRetryProvider = NotifierProvider<AutoRetryNotifier, bool>(
  AutoRetryNotifier.new,
);
