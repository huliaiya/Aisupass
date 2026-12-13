import 'package:Aisupass/features/ai/data/datasources/ai_model_query_datasource.dart';
import 'package:Aisupass/features/ai/domain/constants/builtin_ai_config.dart';
import 'package:Aisupass/features/ai/domain/enums/ai_api_type.dart';
import 'package:Aisupass/features/ai/domain/models/ai_activation_state.dart';
import 'package:Aisupass/features/ai/domain/models/ai_chat_probe_event.dart';
import 'package:Aisupass/features/ai/domain/models/ai_config.dart';
import 'package:Aisupass/features/ai/domain/repositories/ai_model_query_repository.dart';
import 'package:Aisupass/features/ai/presentation/providers/ai_config_query_provider.dart';
import 'package:Aisupass/features/ai/presentation/providers/ai_model_query_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

/// 覆盖 AI 激活的三态判定：不能把「未配置」和「连不上」压成一个 bool，
/// 用户反馈的「我明明配好了却显示未激活」就是后一种被误读成前一种。
void main() {
  setUp(() {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
  });

  test('无配置（当前无任何配置项）→ notConfigured', () async {
    final _FakeModelRepository repository = _FakeModelRepository(
      _FakeModelRepositoryBehavior.success,
    );
    final ProviderContainer container = _container(
      repository,
      configState: const AiConfigState(configs: <AiConfig>[], currentId: ''),
    );
    addTearDown(container.dispose);

    final AiActivationStatus status = await container.read(
      aiActivationProvider.future,
    );

    expect(status.state, AiActivationState.notConfigured);
    expect(status.message, isEmpty);
  });

  test('内置渠道有 apiUrl 但无 Key（未注入默认 Key）→ notConfigured 且标记缺 Key', () async {
    final _FakeModelRepository repository = _FakeModelRepository(
      _FakeModelRepositoryBehavior.success,
    );
    final ProviderContainer container = _container(
      repository,
      apiKey: '',
      builtin: true,
    );
    addTearDown(container.dispose);

    final AiActivationStatus status = await container.read(
      aiActivationProvider.future,
    );

    expect(status.state, AiActivationState.notConfigured);
    expect(status.builtinKeyMissing, isTrue);
    expect(repository.calls, 0, reason: '无 Key 时不应发请求');
  });

  test('有配置但 fetchModels 抛异常 → unreachable，message 非空', () async {
    final _FakeModelRepository repository = _FakeModelRepository(
      _FakeModelRepositoryBehavior.unauthorized,
    );
    final ProviderContainer container = _container(repository);
    addTearDown(container.dispose);

    final AiActivationStatus status = await container.read(
      aiActivationProvider.future,
    );

    expect(status.state, AiActivationState.unreachable);
    expect(status.message, isNotEmpty);
    expect(status.message, contains('401'));
    expect(repository.calls, 1);
  });

  test('有配置且 fetchModels 成功 → active；兼容层 aiStatusProvider 同步为 true', () async {
    final _FakeModelRepository repository = _FakeModelRepository(
      _FakeModelRepositoryBehavior.success,
    );
    final ProviderContainer container = _container(repository);
    addTearDown(container.dispose);

    final AiActivationStatus status = await container.read(
      aiActivationProvider.future,
    );

    expect(status.state, AiActivationState.active);
    expect(status.isActive, isTrue);
    expect(await container.read(aiStatusProvider.future), isTrue);
    expect(repository.calls, 1);
  });
}

ProviderContainer _container(
  _FakeModelRepository repository, {
  AiConfigState? configState,
  String apiKey = 'test-key',
  bool builtin = false,
}) => ProviderContainer(
  overrides: [
    aiModelQueryRepositoryProvider.overrideWith((ref) => repository),
    aiConfigProvider.overrideWith((ref) async {
      return configState ?? _defaultConfigState(apiKey, builtin);
    }),
  ],
);

AiConfigState _defaultConfigState(String apiKey, bool builtin) => AiConfigState(
  configs: <AiConfig>[
    _config(id: builtin ? builtinAiConfigId : 'cfg-1', apiKey: apiKey),
  ],
  currentId: builtin ? builtinAiConfigId : 'cfg-1',
);

AiConfig _config({required String id, required String apiKey}) => AiConfig(
  id: id,
  name: 'test',
  apiUrl: 'https://example.com/v1',
  apiKey: apiKey,
  modelName: 'test-model',
  maxToken: 0,
  temperature: -1,
  // apiType 用非内置枚举值即可，判定逻辑不读协议类型。
  apiType: AiApiType.values.first,
);

/// fetchModels 行为可编排的假仓储。
enum _FakeModelRepositoryBehavior {
  success,
  unauthorized,
}

class _FakeModelRepository implements AiModelQueryRepository {
  _FakeModelRepository(this._behavior);

  final _FakeModelRepositoryBehavior _behavior;

  int calls = 0;

  @override
  Future<List<String>> fetchModels(AiConfig config) async {
    calls += 1;
    return switch (_behavior) {
      _FakeModelRepositoryBehavior.success => const <String>['model-a'],
      // 数据源对 401/403 会把状态码拼进 message，这里复刻同一形态。
      _FakeModelRepositoryBehavior.unauthorized => throw const AiRequestException(
        'Invalid API key (HTTP 401)',
        statusCode: 401,
      ),
    };
  }

  @override
  Stream<AiChatProbeEvent> streamTestMessage(AiConfig config, String message) {
    throw UnimplementedError('激活判定不经过对话链路');
  }
}
