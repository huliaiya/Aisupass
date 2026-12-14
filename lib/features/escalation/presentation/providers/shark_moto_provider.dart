import 'package:Aisupass/features/escalation/data/datasources/shark_moto_action_datasource.dart';
import 'package:Aisupass/features/escalation/data/datasources/shark_moto_channel.dart';
import 'package:Aisupass/features/escalation/domain/enums/escalation_mode.dart';
import 'package:Aisupass/features/escalation/presentation/providers/escalation_record_provider.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'shark_moto_provider.g.dart';

@riverpod
SharkMotoChannel sharkMotoChannel(Ref ref) => const SharkMotoChannel();

@riverpod
SharkMotoActionDatasource sharkMotoActionDatasource(Ref ref) =>
    SharkMotoActionDatasource(channel: ref.watch(sharkMotoChannelProvider));

/// 当前内核的 Shark-Moto 支持状态。
@riverpod
Future<SharkMotoStatus> sharkMotoStatus(Ref ref) =>
    ref.watch(sharkMotoActionDatasourceProvider).status();

/// 跑一次 Shark-Moto 提权。
///
/// kernelRelease 由调用方给；执行通道与记账对象都在第一个 await 前取好，
/// 避免 payload 长跑期间 ref 被回收后闭包里再读会抛 disposed。
@riverpod
Future<SharkMotoOutcome> runSharkMoto(
  Ref ref, {
  required String managerPackage,
  required String ksudPath,
  required String kernelRelease,
  String profile = '',
}) async {
  final SharkMotoActionDatasource datasource = ref.watch(
    sharkMotoActionDatasourceProvider,
  );
  final EscalationRecordActions recordActions = ref.read(
    escalationRecordActionsProvider,
  );

  final SharkMotoOutcome outcome = await datasource.run(
    managerPackage: managerPackage,
    ksudPath: ksudPath,
    kernelRelease: kernelRelease,
  );

  // 记账：复核 uid=0 由 record() 里的 probeUid 完成，退出码只作触发条件。
  // verify 用 outcome.success，复核拿不到 uid=0 时记录会落到失败分支。
  await recordActions.recordForCurrentDevice(
    mode: EscalationMode.sharkMoto,
    profile: profile.isEmpty ? kernelRelease : profile,
    exitCode: outcome.exitCode,
    durationMs: 0,
    verify: outcome.success,
  );
  return outcome;
}
