import 'package:Aisupass/core/providers/asset_bundle_provider.dart';
import 'package:Aisupass/features/escalation/data/datasources/escalation_query_datasource.dart';
import 'package:Aisupass/features/escalation/data/datasources/vivo_wired_action_datasource.dart';
import 'package:Aisupass/features/escalation/data/datasources/vivo_wired_channel.dart';
import 'package:Aisupass/features/escalation/domain/enums/escalation_mode.dart';
import 'package:Aisupass/features/escalation/domain/models/device_identity.dart';
import 'package:Aisupass/features/escalation/presentation/providers/escalation_query_provider.dart';
import 'package:Aisupass/features/escalation/presentation/providers/escalation_record_provider.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'vivo_wired_provider.g.dart';

@riverpod
VivoWiredChannel vivoWiredChannel(Ref ref) => const VivoWiredChannel();

@riverpod
VivoWiredActionDatasource vivoWiredActionDatasource(Ref ref) =>
    VivoWiredActionDatasource(
      channel: ref.watch(vivoWiredChannelProvider),
      bundle: ref.watch(assetBundleProvider),
    );

/// 当前插着的可用 ADB 目标设备。
@riverpod
Future<List<WiredDeviceInfo>> vivoWiredDevices(Ref ref) =>
    ref.watch(vivoWiredActionDatasourceProvider).listDevices();

/// 跑一次 vivo / iQOO 有线提权。
///
/// [deviceId] 来自 [vivoWiredDevices]；不传时用第一台有权限的设备。
@riverpod
Future<VivoWiredOutcome> runVivoWired(
  Ref ref, {
  required String managerPackage,
  int? deviceId,
}) async {
  final VivoWiredActionDatasource datasource = ref.watch(
    vivoWiredActionDatasourceProvider,
  );
  final Future<DeviceIdentity> deviceFuture = ref.watch(
    currentDeviceIdentityProvider.future,
  );
  final EscalationQueryDatasource queryDatasource = ref.read(
    escalationQueryDatasourceProvider,
  );
  final EscalationRecordActions recordActions = ref.read(
    escalationRecordActionsProvider,
  );
  final DeviceIdentity device = await deviceFuture;

  // ksud 路径只从原生解析一个来源：管理器可能改了名，不能按包名猜。
  // 解析不到就传空串，让激活脚本走它自己的兜底扫寻。
  String ksudPath = '';
  try {
    ksudPath = await queryDatasource.resolveKsudPath(managerPackage);
  } catch (_) {
    // 管理器可能改了名或没有自带 ksud；空串让脚本走自己的兜底扫寻。
  }

  final int targetId;
  if (deviceId != null) {
    targetId = deviceId;
  } else {
    final List<WiredDeviceInfo> devices = await datasource.listDevices();
    final WiredDeviceInfo? first = devices
        .where((WiredDeviceInfo d) => d.hasPermission)
        .firstOrNull;
    if (first == null) throw const VivoWiredException('noDevice');
    targetId = first.deviceId;
  }

  final VivoWiredOutcome outcome = await datasource.run(
    deviceId: targetId,
    managerPackage: managerPackage,
    ksudPath: ksudPath,
  );

  // 记账：有线链路以激活脚本的退出码为准，没有单独复核 uid=0 的机会。
  await recordActions.record(
    kernel: device.kernelRelease,
    mode: EscalationMode.vivoWired,
    profile: '',
    device: device.model,
    exitCode: outcome.exitCode,
    durationMs: outcome.durationMs,
    verify: outcome.success,
  );
  return outcome;
}
