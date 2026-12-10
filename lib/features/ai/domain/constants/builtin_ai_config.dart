import 'package:Aisupass/features/ai/domain/enums/ai_api_type.dart';
import 'package:Aisupass/features/ai/domain/models/ai_config.dart';

/// 内置服务：huli 接口。
///
/// 内置配置不写入用户配置列表的存储，而是读取时由 `aiConfigProvider`
/// 拼在列表最前；写入时只落用户可改的字段，避免被当成普通配置整表覆盖。
const String builtinAiConfigId = 'builtin_huli';
const String builtinAiConfigName = 'huli 接口';
const String builtinAiConfigBaseUrl = 'https://aiapi.huliaiya.icu/v1';

/// 内置配置的默认最大输出 Token。
const int builtinAiConfigMaxToken = 4096;

/// 内置配置的默认采样温度。
const double builtinAiConfigTemperature = 1.0;

/// 构建期注入的默认 API Key。
///
/// 由 CI 以 `--dart-define=BUILTIN_API_KEY=...` 传入，源码与仓库里不出现明文。
/// 未注入时为空串，此时内置渠道仍需用户自己填 Key。
///
/// 注意：该值编译后会留在 APK 的常量池里，能被反编译提取。
/// 因此只用于「开箱即用」，服务端必须给它配额度上限与限流；
/// 用户在编辑页保存的非空 Key 优先级更高，会覆盖它。
const String builtinApiKey = String.fromEnvironment('BUILTIN_API_KEY');

/// 内置配置实际生效的 API Key。
///
/// 用户在编辑页保存过非空 Key 就用用户的，否则回退到构建期默认值。
/// 这是唯一的合并点：UI 与请求层拿到的都是合并后的结果。
String resolveBuiltinApiKey(String userApiKey) {
  final String user = userApiKey.trim();
  if (user.isNotEmpty) return user;
  return builtinApiKey.trim();
}

/// 内置渠道是否开箱可用（构建期已注入默认 Key）。
bool get builtinApiKeyAvailable => builtinApiKey.trim().isNotEmpty;

/// 组装内置配置。
///
/// 名称与地址由服务方决定；协议、模型、API Key 由用户在编辑页填写，
/// 各自单独持久化后在这里合并，不做硬编码。
///
/// [apiKey] 传用户保存的值；留空时由 [resolveBuiltinApiKey] 回退到构建期默认值。
///
/// [resolveDefaultKey] 为 `false` 时不合并构建期默认值，`apiKey` 原样返回。
/// 保存路径必须传 `false`：否则用户打开编辑页直接点保存，
/// 构建期默认 Key 就会被写进安全存储，丢掉「默认 Key 不落盘」的约束。
AiConfig buildBuiltinAiConfig({
  required AiApiType apiType,
  String apiKey = '',
  String modelName = '',
  bool resolveDefaultKey = true,
}) => AiConfig(
  id: builtinAiConfigId,
  name: builtinAiConfigName,
  apiUrl: builtinAiConfigBaseUrl,
  apiKey: resolveDefaultKey ? resolveBuiltinApiKey(apiKey) : apiKey.trim(),
  modelName: modelName,
  maxToken: builtinAiConfigMaxToken,
  temperature: builtinAiConfigTemperature,
  apiType: apiType,
);

bool isBuiltinAiConfigId(String id) => id == builtinAiConfigId;

bool isBuiltinAiConfig(AiConfig config) => isBuiltinAiConfigId(config.id);
