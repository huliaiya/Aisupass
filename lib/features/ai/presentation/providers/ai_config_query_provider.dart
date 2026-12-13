import 'package:Aisupass/core/storage/storage_providers.dart';
import 'package:Aisupass/features/ai/data/datasources/ai_config_query_datasource.dart';
import 'package:Aisupass/features/ai/data/datasources/ai_model_query_datasource.dart';
import 'package:Aisupass/features/ai/data/repositories/ai_config_query_repository_impl.dart';
import 'package:Aisupass/features/ai/domain/constants/builtin_ai_config.dart';
import 'package:Aisupass/features/ai/domain/enums/ai_api_type.dart';
import 'package:Aisupass/features/ai/domain/models/ai_activation_state.dart';
import 'package:Aisupass/features/ai/domain/models/ai_config.dart';
import 'package:Aisupass/features/ai/domain/repositories/ai_config_query_repository.dart';
import 'package:Aisupass/features/ai/domain/repositories/ai_model_query_repository.dart';
import 'package:Aisupass/features/ai/presentation/providers/ai_model_query_provider.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'ai_config_query_provider.g.dart';

/// AI 配置列表与当前启用项。
@immutable
class AiConfigState {
  const AiConfigState({
    required this.configs,
    required this.currentId,
    this.builtinUserApiKey = '',
  });

  /// 全部配置，按存储顺序排列。
  final List<AiConfig> configs;

  /// 当前启用的配置 id，未设置时为空串。
  final String currentId;

  /// 用户在内置配置里保存的 API Key 原始值（未回退构建期默认值）。
  ///
  /// [configs] 里内置配置的 `apiKey` 是合并后的有效值，构建期默认值也在里面；
  /// 编辑页要拿这个原始值，否则会把默认 Key 当成用户输入回写进安全存储。
  final String builtinUserApiKey;

  /// 当前启用的配置，未匹配到时回退到首项。
  AiConfig? get current {
    for (final AiConfig config in configs) {
      if (config.id == currentId) return config;
    }
    return configs.isEmpty ? null : configs.first;
  }

  /// 按 id 取配置，找不到返回 `null`。
  AiConfig? byId(String? id) {
    if (id == null || id.isEmpty) return null;
    for (final AiConfig config in configs) {
      if (config.id == id) return config;
    }
    return null;
  }
}

/// AI 配置的只读数据源。
@riverpod
AiConfigQueryDatasource aiConfigQueryDatasource(Ref ref) {
  return AiConfigQueryDatasource(
    preferences: ref.watch(preferencesStoreProvider),
    secure: ref.watch(secureStoreProvider),
  );
}

/// AI 配置的查询仓储。
@riverpod
AiConfigQueryRepository aiConfigQueryRepository(Ref ref) {
  return AiConfigQueryRepositoryImpl(
    datasource: ref.watch(aiConfigQueryDatasourceProvider),
  );
}

/// 读取全部 AI 配置及当前启用项。
///
/// 只读，写操作统一走 `aiConfigActionsProvider`，写完后由写侧失效本 Provider。
@riverpod
Future<AiConfigState> aiConfig(Ref ref) async {
  final AiConfigQueryRepository repository = ref.watch(
    aiConfigQueryRepositoryProvider,
  );
  final List<AiConfig> stored = await repository.loadAll();
  final String storedId = await repository.readCurrentId();

  // 内置配置不落用户列表，读取时拼在最前，保证列表永远至少有一项。
  // 用户保存的 Key 为空时，buildBuiltinAiConfig 会回退到构建期默认值。
  final String builtinUserApiKey = await repository.readApiKey(
    builtinAiConfigId,
  );
  final AiConfig builtin = buildBuiltinAiConfig(
    apiKey: builtinUserApiKey,
    modelName: await repository.readBuiltinModel(),
    apiType: AiApiType.fromName(await repository.readBuiltinApiTypeName()),
  );
  final List<AiConfig> configs = <AiConfig>[
    builtin,
    ...stored.where((AiConfig config) => !isBuiltinAiConfig(config)),
  ];

  final String currentId =
      configs.any((AiConfig config) => config.id == storedId)
      ? storedId
      : configs.first.id;
  return AiConfigState(
    configs: configs,
    currentId: currentId,
    builtinUserApiKey: builtinUserApiKey,
  );
}

/// AI 激活的三态判定（未配置 / 连不上 / 已激活）。
///
/// 判定与配置编辑页的连通性检测同源：fetchModels 成功即激活；
/// 失败时把 `AiRequestException` 的可读文案带给界面，用户能直接看到
/// 是 Key 无效、服务端故障还是断网，而不是全都误读成「配置丢了」。
///
/// 用非 autoDispose 缓存结果，避免每次进入首页都请求一次；
/// 配置保存、切换、删除都会失效 [aiConfigProvider]，本 Provider 随之重算。
final FutureProvider<AiActivationStatus> aiActivationProvider =
    FutureProvider<AiActivationStatus>((Ref ref) async {
      // 仓储必须在第一个 await 之前取出：await 之后再用 ref 会命中已销毁的 Ref。
      final AiModelQueryRepository repository = ref.read(
        aiModelQueryRepositoryProvider,
      );
      final AiConfigState state = await ref.watch(aiConfigProvider.future);
      final AiConfig? config = state.current;

      // config.apiKey 是合并后的有效 Key（用户 Key 或内置构建期默认 Key），
      // 为空即两者皆空，再发请求也必然失败。
      if (config == null ||
          config.apiUrl.trim().isEmpty ||
          config.apiKey.trim().isEmpty) {
        return AiActivationStatus(
          state: AiActivationState.notConfigured,
          builtinKeyMissing:
              config != null &&
              isBuiltinAiConfig(config) &&
              config.apiKey.trim().isEmpty,
        );
      }

      try {
        await repository.fetchModels(config);
        return const AiActivationStatus(state: AiActivationState.active);
      } on AiRequestException catch (error) {
        return AiActivationStatus(
          state: AiActivationState.unreachable,
          message: error.message,
        );
      }
    });

/// AI 是否可用（bool 兼容层）。
///
/// 仅供只关心「能不能用」的消费点使用；
/// 需要区分「未配置」与「连不上」时直接读 [aiActivationProvider]。
final FutureProvider<bool> aiStatusProvider = FutureProvider<bool>((
  Ref ref,
) async {
  final AiActivationStatus status = await ref.watch(
    aiActivationProvider.future,
  );
  return status.state == AiActivationState.active;
});
