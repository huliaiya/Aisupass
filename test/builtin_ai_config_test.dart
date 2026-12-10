import 'package:Aisupass/features/ai/domain/constants/builtin_ai_config.dart';
import 'package:Aisupass/features/ai/domain/enums/ai_api_type.dart';
import 'package:Aisupass/features/ai/domain/models/ai_config.dart';
import 'package:flutter_test/flutter_test.dart';

/// 本文件覆盖内置渠道的 Key 合并规则。
///
/// `builtinApiKey` 是构建期常量（`String.fromEnvironment`），测试进程里是否
/// 注入决定了 [builtinApiKeyAvailable]。因此断言按可用性分支写，
/// 这样无论带不带 `--dart-define=BUILTIN_API_KEY=...` 跑都能通过，
/// CI 也可以两种模式各跑一遍来覆盖两条分支。
void main() {
  group('resolveBuiltinApiKey', () {
    test('用户保存的非空 Key 优先，且去掉首尾空白', () {
      expect(resolveBuiltinApiKey('  user-key  '), 'user-key');
    });

    test('用户 Key 为空或全是空白时回退构建期默认值', () {
      final String expected = builtinApiKey.trim();
      expect(resolveBuiltinApiKey(''), expected);
      expect(resolveBuiltinApiKey('   '), expected);
      expect(resolveBuiltinApiKey('\t\n'), expected);
    });

    test('回退值与构建期常量一致，不会凭空造出 Key', () {
      expect(resolveBuiltinApiKey(''), builtinApiKey.trim());
    });
  });

  group('builtinApiKeyAvailable', () {
    test('与构建期常量是否为空严格对应', () {
      expect(builtinApiKeyAvailable, builtinApiKey.trim().isNotEmpty);
    });

    test('可用时回退结果非空，不可用时回退结果为空', () {
      expect(resolveBuiltinApiKey('').isNotEmpty, builtinApiKeyAvailable);
    });
  });

  group('buildBuiltinAiConfig 默认合并', () {
    test('默认 resolveDefaultKey 为 true，会合并构建期默认值', () {
      final AiConfig config = buildBuiltinAiConfig(
        apiKey: '',
        modelName: 'gpt-x',
        apiType: AiApiType.openai,
      );
      expect(config.apiKey, builtinApiKey.trim());
      expect(config.apiKey.isNotEmpty, builtinApiKeyAvailable);
    });

    test('用户 Key 非空时覆盖构建期默认值', () {
      final AiConfig config = buildBuiltinAiConfig(
        apiKey: '  user-key  ',
        modelName: 'gpt-x',
        apiType: AiApiType.openai,
      );
      expect(config.apiKey, 'user-key');
    });

    test('固定字段始终取常量，不受入参影响', () {
      final AiConfig config = buildBuiltinAiConfig(
        apiKey: 'user-key',
        modelName: 'gpt-x',
        apiType: AiApiType.anthropic,
      );
      expect(config.id, builtinAiConfigId);
      expect(config.name, builtinAiConfigName);
      expect(config.apiUrl, builtinAiConfigBaseUrl);
      expect(config.maxToken, builtinAiConfigMaxToken);
      expect(config.temperature, builtinAiConfigTemperature);
      expect(config.modelName, 'gpt-x');
      expect(config.apiType, AiApiType.anthropic);
    });
  });

  group('buildBuiltinAiConfig 落盘路径', () {
    test('resolveDefaultKey 为 false 时绝不返回构建期默认 Key', () {
      final AiConfig config = buildBuiltinAiConfig(
        apiKey: '',
        modelName: 'gpt-x',
        apiType: AiApiType.openai,
        resolveDefaultKey: false,
      );
      expect(config.apiKey, isEmpty);
      // 即使构建期已注入默认值，落盘配置里也不能带上它，
      // 否则「打开编辑页直接点保存」就会把默认 Key 写进安全存储。
      // 未注入时默认值为空串，上面那条 isEmpty 已经覆盖，这里跳过。
      if (builtinApiKeyAvailable) {
        expect(config.apiKey, isNot(builtinApiKey.trim()));
      }
    });

    test('resolveDefaultKey 为 false 时原样保留用户输入（去掉首尾空白）', () {
      final AiConfig config = buildBuiltinAiConfig(
        apiKey: '  user-key  ',
        modelName: '',
        apiType: AiApiType.openai,
        resolveDefaultKey: false,
      );
      expect(config.apiKey, 'user-key');
    });

    test('空白输入落盘为空串，而不是默认 Key', () {
      final AiConfig config = buildBuiltinAiConfig(
        apiKey: '   ',
        modelName: '',
        apiType: AiApiType.openai,
        resolveDefaultKey: false,
      );
      expect(config.apiKey, isEmpty);
    });

    test('落盘配置回灌查询侧后仍能得到构建期默认值', () {
      final AiConfig stored = buildBuiltinAiConfig(
        apiKey: '',
        modelName: '',
        apiType: AiApiType.openai,
        resolveDefaultKey: false,
      );
      final AiConfig effective = buildBuiltinAiConfig(
        apiKey: stored.apiKey,
        modelName: stored.modelName,
        apiType: stored.apiType,
      );
      expect(effective.apiKey, builtinApiKey.trim());
    });
  });
}
