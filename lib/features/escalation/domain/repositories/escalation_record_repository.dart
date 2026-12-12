import 'package:Aisupass/features/escalation/domain/enums/escalation_mode.dart';
import 'package:Aisupass/features/escalation/domain/models/escalation_record.dart';

/// 「内核 × 模式 × 路径」成功表的读写。
abstract interface class EscalationRecordRepository {
  /// 全部记录，按落盘顺序。
  Future<List<EscalationRecord>> records();

  /// 记一次运行；同键累加计数并刷新最近一次的快照。
  ///
  /// [uid] 为复核观测到的 uid，`-1` 表示这次没复核到（含没复核的情况）；
  /// 只有 `uid == 0` 才算成功。
  Future<EscalationRecord> recordRun({
    required String kernel,
    required EscalationMode mode,
    required String profile,
    required String device,
    required int exitCode,
    required int durationMs,
    required int uid,
  });
}
