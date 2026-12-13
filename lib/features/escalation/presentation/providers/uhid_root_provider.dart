import 'package:Aisupass/core/providers/channel_exec_provider.dart';
import 'package:Aisupass/features/escalation/data/datasources/escalation_query_datasource.dart';
import 'package:Aisupass/features/escalation/data/datasources/uhid_root_action_datasource.dart';
import 'package:Aisupass/features/escalation/domain/enums/escalation_mode.dart';
import 'package:Aisupass/features/escalation/domain/models/device_identity.dart';
import 'package:Aisupass/features/escalation/presentation/providers/escalation_query_provider.dart';
import 'package:Aisupass/features/escalation/presentation/providers/escalation_record_provider.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'uhid_root_provider.g.dart';

@riverpod
UhidRootActionDatasource uhidRootActionDatasource(Ref ref) =>
    UhidRootActionDatasource(exec: ref.watch(channelShellExecWithStdinProvider));

/// UHIDRoot 的运行编排。
///
/// 顺序固定为「解包 → 选 profile 与符号表 → 推送 → 校验 → 执行」。任何一步
/// 缺资产都直接报错：拿不完整的载荷去打内核比不跑更危险。
@riverpod
Future<UhidRootOutcome> runUhidRoot(
  Ref ref, {
  required String managerPackage,
}) async {
  final UhidRootActionDatasource datasource = ref.watch(
    uhidRootActionDatasourceProvider,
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
  // 解析不到就传空串，让 `late-load.sh` 走它自己的兜底扫寻。
  String ksudPath = '';
  try {
    ksudPath = await queryDatasource.resolveKsudPath(managerPackage);
  } catch (_) {
    // 管理器可能改了名或没有自带 ksud；空串让脚本走自己的兜底扫寻。
  }

  final ({String toolPath, String stageScriptPath}) local = await datasource
      .extract();
  final String? profilePath = await datasource.writeProfile(
    device.kernelRelease,
  );
  final String? symsPath = await datasource.writeSyms(device.kernelRelease);
  if (profilePath == null || symsPath == null) {
    throw const UhidRootException('noProfile');
  }

  await datasource.push(
    toolPath: local.toolPath,
    stageScriptPath: local.stageScriptPath,
    profilePath: profilePath,
    symsPath: symsPath,
  );
  await datasource.verifyPushed();

  final UhidRootOutcome outcome = await datasource.run(
    managerPackage: managerPackage,
    ksudPath: ksudPath,
  );

  // 记账：只有成功与失败进表，超时既不能证明能拿到 root，也不能证明不能。
  if (!outcome.timedOut) {
    await recordActions.record(
      kernel: device.kernelRelease,
      mode: EscalationMode.uhidRoot,
      profile: '',
      device: device.model,
      exitCode: outcome.exitCode,
      durationMs: outcome.durationMs,
      verify: outcome.exitCode == 0,
    );
  }
  return outcome;
}
