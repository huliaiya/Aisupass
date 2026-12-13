import 'package:flutter/foundation.dart';

import 'package:Aisupass/core/providers/channel_exec_provider.dart';
import 'package:Aisupass/core/storage/storage_providers.dart';
import 'package:Aisupass/core/utils/su_shell.dart';
import 'package:Aisupass/features/escalation/data/datasources/escalation_record_datasource.dart';
import 'package:Aisupass/features/escalation/data/repositories/escalation_record_repository_impl.dart';
import 'package:Aisupass/features/escalation/domain/enums/escalation_mode.dart';
import 'package:Aisupass/features/escalation/domain/models/device_identity.dart';
import 'package:Aisupass/features/escalation/domain/models/escalation_record.dart';
import 'package:Aisupass/features/escalation/domain/repositories/escalation_record_repository.dart';
import 'package:Aisupass/features/escalation/presentation/providers/escalation_query_provider.dart';
import 'package:Aisupass/generated/adb_shell.g.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'escalation_record_provider.g.dart';

@riverpod
EscalationRecordDatasource escalationRecordDatasource(Ref ref) =>
    EscalationRecordDatasource(storage: ref.watch(preferencesStoreProvider));

@riverpod
EscalationRecordRepository escalationRecordRepository(Ref ref) =>
    EscalationRecordRepositoryImpl(
      datasource: ref.watch(escalationRecordDatasourceProvider),
    );

/// 成功表全表。
@riverpod
Future<List<EscalationRecord>> escalationRecords(Ref ref) =>
    ref.watch(escalationRecordRepositoryProvider).records();

/// 成功表的写入口，含跑完之后的 uid=0 复核。
///
/// 执行通道在 build 阶段就取好：这里返回的对象会被提权链路长期持有，
/// 那时 [channelShellExecProvider] 可能已被回收，闭包里再碰 `ref` 会抛
/// 「Cannot use the Ref ... after it has been disposed」。
@Riverpod(keepAlive: true)
EscalationRecordActions escalationRecordActions(Ref ref) => EscalationRecordActions(
  ref: ref,
  exec: ref.watch(channelShellExecProvider),
);

class EscalationRecordActions {
  EscalationRecordActions({required this._ref, required ShellExec exec})
    : _shell = SuShell(exec: exec);

  final Ref _ref;
  final SuShell _shell;

  /// 复核次数与间隔：载荷刚退出时 `su` 可能还没就绪，一次读不到就判失败
  /// 会把成功的运行记成失败。
  static const int probeAttempts = 3;
  static const Duration probeInterval = Duration(milliseconds: 350);

  /// 单次复核的上限。这里只读一个 uid，不该等管理器弹框那么久。
  static const int probeTimeoutMs = 1500;

  /// 记一次运行。[verify] 为真时先复核 uid=0，复核结果决定这次算成功还是失败。
  ///
  /// 写盘失败不抛：运行日志与提权结果都不该被一张统计表拖住。
  Future<EscalationRecord?> record({
    required String kernel,
    required EscalationMode mode,
    required String profile,
    required String device,
    required int exitCode,
    required int durationMs,
    required bool verify,
  }) async {
    final int uid = verify ? await probeUid() : -1;
    try {
      final EscalationRecord record = await _ref
          .read(escalationRecordRepositoryProvider)
          .recordRun(
            kernel: kernel,
            mode: mode,
            profile: profile,
            device: device,
            exitCode: exitCode,
            durationMs: durationMs,
            uid: uid,
          );
      _ref.invalidate(escalationRecordsProvider);
      return record;
    } catch (error, stack) {
      // 记账失败静默不抛，只在 debug 留痕供排查。
      debugPrint('recordRun failed: $error\n$stack');
      return null;
    }
  }

  /// 按当前设备身份记一次运行。
  ///
  /// 不经过运行日志、自己直接收尾的链路（例如 DirtyFrag）用这个：它们没有
  /// `RunLogSession` 里那份身份四元组，只能现读。读不到身份就放弃记账。
  Future<EscalationRecord?> recordForCurrentDevice({
    required EscalationMode mode,
    required String profile,
    required int exitCode,
    required int durationMs,
    required bool verify,
  }) async {
    final DeviceIdentity device;
    try {
      device = await _ref.read(currentDeviceIdentityProvider.future);
    } catch (_) {
      return null;
    }
    return record(
      kernel: device.kernelRelease,
      mode: mode,
      profile: profile,
      device: device.model,
      exitCode: exitCode,
      durationMs: durationMs,
      verify: verify,
    );
  }

  /// 复核 uid=0；拿到返回 `0`，否则返回 `-1`。
  Future<int> probeUid() async {
    for (int attempt = 0; attempt < probeAttempts; attempt++) {
      try {
        final ShellExecResult result = await _shell.run(
          'id -u',
          timeoutMs: probeTimeoutMs,
        );
        if (result.exitCode == 0 && result.stdout.trim() == '0') return 0;
      } catch (_) {
        // 通道没连上或原生未注册：当作这一轮没复核到。
      }
      if (attempt < probeAttempts - 1) {
        await Future<void>.delayed(probeInterval);
      }
    }
    return -1;
  }
}
