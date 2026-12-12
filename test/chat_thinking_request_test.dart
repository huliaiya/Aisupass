import 'dart:typed_data';

import 'package:Aisupass/features/ai/data/models/ai_config_dto.dart';
import 'package:Aisupass/features/ai/domain/enums/ai_api_type.dart';
import 'package:Aisupass/features/chat/data/datasources/chat_action_datasource.dart';
import 'package:Aisupass/features/chat/domain/enums/chat_notice.dart';
import 'package:Aisupass/features/chat/domain/enums/chat_role.dart';
import 'package:Aisupass/features/chat/domain/enums/chat_thinking_level.dart';
import 'package:Aisupass/features/chat/domain/models/chat_tool.dart';
import 'package:Aisupass/features/chat/domain/models/chat_tool_call.dart';
import 'package:Aisupass/features/chat/domain/models/chat_turn.dart';
import 'package:Aisupass/features/chat/domain/models/chat_usage.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

/// 深度思考等级落到三套协议请求体的字段，以及 Anthropic 的 budget 兜底。
///
/// 等级关闭时必须和旧版本完全一致：不下发任何思考字段，
/// Anthropic 也照常下发 temperature。
void main() {
  const String openAiSse =
      'data: {"choices":[{"delta":{"content":"hi"}}]}\n\n'
      'data: [DONE]\n\n';
  const String responsesSse =
      'data: {"type":"response.output_text.delta","delta":"hi"}\n\n'
      'data: [DONE]\n\n';
  const String anthropicSse =
      'event: content_block_delta\n'
      'data: {"type":"content_block_delta","delta":{"type":"text_delta","text":"hi"}}\n\n'
      'data: [DONE]\n\n';

  /// 抓下请求体，直接回一段最小可解析的 SSE。
  Future<Map<String, dynamic>> captureBody({
    required AiApiType apiType,
    required ChatThinkingLevel thinking,
    int maxToken = 4096,
  }) async {
    final String sse = switch (apiType) {
      AiApiType.openai => openAiSse,
      AiApiType.openaiResponses => responsesSse,
      AiApiType.anthropic => anthropicSse,
    };
    final _CapturingAdapter adapter = _CapturingAdapter(sse);
    final ChatActionDatasource datasource = ChatActionDatasource(
      dio: Dio()..httpClientAdapter = adapter,
    );

    await datasource
        .streamChat(
          config: AiConfigDto(
            apiUrl: 'https://example.com/v1',
            apiKey: 'sk-test',
            modelName: 'test-model',
            maxToken: maxToken,
            temperature: 0.7,
            apiType: apiType,
          ),
          history: <ChatTurn>[
            ChatTurn(
              id: 'turn-user',
              role: ChatRole.user,
              text: '在吗',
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
          tools: const <ChatToolDefinition>[],
          thinking: thinking,
        )
        .toList();

    final Map<String, dynamic>? body = adapter.captured;
    expect(body, isNotNull, reason: '没有抓到请求体');
    return body!;
  }

  test('关闭时 OpenAI 不下发 reasoning_effort', () async {
    final Map<String, dynamic> body = await captureBody(
      apiType: AiApiType.openai,
      thinking: ChatThinkingLevel.off,
    );
    expect(body.containsKey('reasoning_effort'), isFalse);
    expect(body['temperature'], 0.7);
  });

  test('OpenAI 按等级下发 reasoning_effort', () async {
    for (final ChatThinkingLevel level in <ChatThinkingLevel>[
      ChatThinkingLevel.low,
      ChatThinkingLevel.medium,
      ChatThinkingLevel.high,
    ]) {
      final Map<String, dynamic> body = await captureBody(
        apiType: AiApiType.openai,
        thinking: level,
      );
      expect(body['reasoning_effort'], level.reasoningEffort);
    }
  });

  test('Responses 下发 reasoning.effort 与 summary', () async {
    final Map<String, dynamic> body = await captureBody(
      apiType: AiApiType.openaiResponses,
      thinking: ChatThinkingLevel.medium,
    );
    expect(body['reasoning'], <String, dynamic>{
      'effort': 'medium',
      'summary': 'auto',
    });
  });

  test('Anthropic 开启思考时省略 temperature 并下发 budget', () async {
    final Map<String, dynamic> body = await captureBody(
      apiType: AiApiType.anthropic,
      thinking: ChatThinkingLevel.medium,
      maxToken: 32000,
    );
    expect(body.containsKey('temperature'), isFalse);
    expect(body['thinking'], <String, dynamic>{
      'type': 'enabled',
      'budget_tokens': 8192,
    });
    expect(body['max_tokens'], 32000);
  });

  test('Anthropic budget 装不下时退回 max_tokens 的一半', () async {
    final Map<String, dynamic> body = await captureBody(
      apiType: AiApiType.anthropic,
      thinking: ChatThinkingLevel.high,
      maxToken: 4096,
    );
    expect((body['thinking'] as Map<String, dynamic>)['budget_tokens'], 2048);
  });

  test('Anthropic 关闭时保留 temperature', () async {
    final Map<String, dynamic> body = await captureBody(
      apiType: AiApiType.anthropic,
      thinking: ChatThinkingLevel.off,
    );
    expect(body['temperature'], 0.7);
    expect(body.containsKey('thinking'), isFalse);
  });

  test('等级名与推理档位的映射稳定', () {
    expect(ChatThinkingLevel.off.enabled, isFalse);
    expect(ChatThinkingLevel.low.enabled, isTrue);
    expect(ChatThinkingLevel.off.reasoningEffort, isNull);
    expect(ChatThinkingLevel.low.reasoningEffort, 'low');
    expect(ChatThinkingLevel.medium.reasoningEffort, 'medium');
    expect(ChatThinkingLevel.high.reasoningEffort, 'high');
    expect(ChatThinkingLevel.off.budgetTokens, isNull);
    expect(ChatThinkingLevel.low.budgetTokens, 2048);
    expect(ChatThinkingLevel.medium.budgetTokens, 8192);
    expect(ChatThinkingLevel.high.budgetTokens, 16384);
    expect(ChatThinkingLevel.fromName('high'), ChatThinkingLevel.high);
    expect(ChatThinkingLevel.fromName('bogus'), ChatThinkingLevel.off);
    expect(ChatThinkingLevel.fromName(null), ChatThinkingLevel.off);
  });
}

class _CapturingAdapter implements HttpClientAdapter {
  _CapturingAdapter(this.sse);

  final String sse;
  Map<String, dynamic>? captured;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final Object? data = options.data;
    captured = data is Map ? Map<String, dynamic>.from(data) : null;
    return ResponseBody.fromString(
      sse,
      200,
      headers: <String, List<String>>{
        Headers.contentTypeHeader: <String>['text/event-stream'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}
