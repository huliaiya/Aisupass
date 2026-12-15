import 'package:Aisupass/core/providers/auto_retry_provider.dart';
import 'package:Aisupass/core/storage/preferences_store.dart';
import 'package:Aisupass/features/ai/domain/enums/ai_api_type.dart';
import 'package:Aisupass/features/ai/domain/models/ai_config.dart';
import 'package:Aisupass/features/chat/data/datasources/chat_keepalive_channel.dart';
import 'package:Aisupass/features/chat/domain/enums/chat_notice.dart';
import 'package:Aisupass/features/chat/domain/enums/chat_role.dart';
import 'package:Aisupass/features/chat/domain/enums/chat_thinking_level.dart';
import 'package:Aisupass/features/chat/domain/models/chat_stream_event.dart';
import 'package:Aisupass/features/chat/domain/models/chat_tool.dart';
import 'package:Aisupass/features/chat/domain/models/chat_tool_call.dart';
import 'package:Aisupass/features/chat/domain/models/chat_turn.dart';
import 'package:Aisupass/features/chat/domain/models/chat_usage.dart';
import 'package:Aisupass/features/chat/domain/repositories/chat_action_repository.dart';
import 'package:Aisupass/features/chat/presentation/controllers/chat_stream_session.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

/// 覆盖自动重试的两层：开关的持久化，以及流式会话的重试判定。
///
/// 重试的关键不是「失败就再来一次」，而是「只在没吐过内容时再来一次」：
/// 已经收到正文再重发，新内容会拼在旧内容后面，变成重复正文。
void main() {
  group('AutoRetryNotifier', () {
    setUp(() {
      SharedPreferencesAsyncPlatform.instance =
          InMemorySharedPreferencesAsync.empty();
    });

    test('默认开启', () async {
      final ProviderContainer container = ProviderContainer();
      addTearDown(container.dispose);

      expect(
        await container.read(autoRetryProvider.notifier).resolve(),
        isTrue,
      );
      expect(container.read(autoRetryProvider), isTrue);
    });

    test('关闭后落盘，新实例读回关闭', () async {
      final ProviderContainer first = ProviderContainer();
      addTearDown(first.dispose);
      await first.read(autoRetryProvider.notifier).resolve();

      await first.read(autoRetryProvider.notifier).setEnabled(false);
      expect(first.read(autoRetryProvider), isFalse);

      // 用同一个键新建容器，模拟重启后读回。
      final ProviderContainer second = ProviderContainer();
      addTearDown(second.dispose);
      expect(await second.read(autoRetryProvider.notifier).resolve(), isFalse);
    });

    test('重新开启后同样落盘', () async {
      final ProviderContainer container = ProviderContainer();
      addTearDown(container.dispose);
      await container.read(autoRetryProvider.notifier).resolve();

      await container.read(autoRetryProvider.notifier).setEnabled(false);
      await container.read(autoRetryProvider.notifier).setEnabled(true);

      final PreferencesStore store = PreferencesStore();
      expect(
        await store.read<bool>(
          AutoRetryNotifier.storageKey,
          defaultValue: false,
        ),
        isTrue,
      );
    });
  });

  group('ChatStreamSession 自动重试', () {
    test('开关关闭时失败不重试', () async {
      final _FakeRepository repository = _FakeRepository(
        <Stream<ChatStreamEvent> Function()>[() => _failing()],
      );
      final ChatStreamSession session = _session();

      await session.run(
        repository: repository,
        config: _config(),
        tools: const <ChatToolDefinition>[],
      );

      expect(repository.calls, 1);
      expect(_assistantTurn(session).hasError, isTrue);
    });

    test('干净失败后重试一次并成功', () async {
      final _FakeRepository repository = _FakeRepository(
        <Stream<ChatStreamEvent> Function()>[
          () => _failing(),
          () => Stream<ChatStreamEvent>.fromIterable(const <ChatStreamEvent>[
            ChatTextDelta('重试成功'),
          ]),
        ],
      );
      final ChatStreamSession session = _session();

      await session.run(
        repository: repository,
        config: _config(),
        tools: const <ChatToolDefinition>[],
        autoRetry: true,
      );

      expect(repository.calls, 2);
      final ChatTurn turn = _assistantTurn(session);
      expect(turn.hasError, isFalse);
      expect(turn.text, '重试成功');
    });

    test('已经收到正文后失败不重试，保留已收到的内容', () async {
      final _FakeRepository repository = _FakeRepository(
        <Stream<ChatStreamEvent> Function()>[() => _partiallyFailing('已收到的内容')],
      );
      final ChatStreamSession session = _session();

      await session.run(
        repository: repository,
        config: _config(),
        tools: const <ChatToolDefinition>[],
        autoRetry: true,
      );

      expect(repository.calls, 1);
      final ChatTurn turn = _assistantTurn(session);
      expect(turn.hasError, isTrue);
      expect(turn.text, '已收到的内容');
    });

    test('只收到思考内容后失败同样不重试', () async {
      final _FakeRepository repository = _FakeRepository(
        <Stream<ChatStreamEvent> Function()>[() => _reasoningThenFailing()],
      );
      final ChatStreamSession session = _session();

      await session.run(
        repository: repository,
        config: _config(),
        tools: const <ChatToolDefinition>[],
        autoRetry: true,
      );

      expect(repository.calls, 1);
      expect(_assistantTurn(session).reasoning, '先想了想');
    });

    test('连续失败时重试次数有上限', () async {
      final _FakeRepository repository = _FakeRepository(
        <Stream<ChatStreamEvent> Function()>[() => _failing()],
      );
      final ChatStreamSession session = _session();

      await session.run(
        repository: repository,
        config: _config(),
        tools: const <ChatToolDefinition>[],
        autoRetry: true,
      );

      expect(repository.calls, 1 + ChatStreamSession.maxAutoRetries);
      expect(_assistantTurn(session).hasError, isTrue);
    });
  });
}

AiConfig _config() => const AiConfig(
  id: 'test',
  name: 'test',
  apiUrl: 'https://example.com/v1',
  apiKey: 'test-key',
  modelName: 'test-model',
  maxToken: 0,
  temperature: -1,
  apiType: AiApiType.openai,
);

ChatStreamSession _session() => ChatStreamSession(
  sessionId: 'session-1',
  keepalive: const ChatKeepaliveChannel.silent(),
  initialTurns: <ChatTurn>[
    ChatTurn(
      id: 'turn-user',
      role: ChatRole.user,
      text: '你好',
      reasoning: '',
      toolCalls: const <ChatToolCall>[],
      streaming: false,
      error: '',
      notice: ChatNotice.none,
      createdAt: DateTime.now(),
      duration: Duration.zero,
      usage: ChatUsage.empty,
    ),
  ],
);

ChatTurn _assistantTurn(ChatStreamSession session) =>
    session.turns.firstWhere((ChatTurn turn) => !turn.isUser);

/// 还没吐出任何内容就失败：可重试的「干净失败」。
Stream<ChatStreamEvent> _failing() async* {
  throw Exception('boom');
}

/// 吐过正文再失败：不可重试。
Stream<ChatStreamEvent> _partiallyFailing(String text) async* {
  yield ChatTextDelta(text);
  throw Exception('boom');
}

/// 只吐过思考内容再失败：同样不可重试。
Stream<ChatStreamEvent> _reasoningThenFailing() async* {
  yield const ChatReasoningDelta('先想了想');
  throw Exception('boom');
}

/// 按调用次序返回预设流的假仓储；次数超出后一直返回最后一个。
class _FakeRepository implements ChatActionRepository {
  _FakeRepository(this._builders);

  final List<Stream<ChatStreamEvent> Function()> _builders;

  int calls = 0;

  @override
  Stream<ChatStreamEvent> streamChat({
    required AiConfig config,
    required List<ChatTurn> history,
    required List<ChatToolDefinition> tools,
    ChatThinkingLevel thinking = ChatThinkingLevel.off,
  }) {
    final int index = calls < _builders.length ? calls : _builders.length - 1;
    calls += 1;
    return _builders[index]();
  }
}
