import 'package:flutter/foundation.dart';

import 'package:Aisupass/features/escalation/domain/enums/escalation_mode.dart';

/// 一条「内核 × 模式 × 路径」的运行记录。
///
/// 成功与否不看载荷退出码，只看跑完之后能不能复核到 uid=0：退出码 0 但没拿到
/// root 的载荷很常见，那种运行算失败。
@immutable
class EscalationRecord {
  const EscalationRecord({
    required this.kernel,
    required this.mode,
    required this.profile,
    required this.device,
    required this.successCount,
    required this.failureCount,
    required this.lastAt,
    required this.lastExitCode,
    required this.lastDurationMs,
    required this.lastUid,
  });

  /// 内核完整串（`uname -r`）。
  final String kernel;

  /// 提权模式的稳定标识；解析不出具体模式时为空串。
  final String mode;

  /// 路径标识：载荷 id / GhostLock 的 release / GhostKey 为空串。
  final String profile;

  /// 机型代码。
  final String device;

  /// 复核到 uid=0 的次数。
  final int successCount;

  /// 未复核到 uid=0 的次数。
  final int failureCount;

  /// 最近一次运行的完成时刻（毫秒时间戳）。
  final int lastAt;

  final int lastExitCode;
  final int lastDurationMs;

  /// 最近一次复核观测到的 uid；`-1` 表示这次运行没有复核（或复核没成功）。
  final int lastUid;

  /// 去重键：同一内核 + 同一模式 + 同一路径 + 同一机型算一条。
  static String keyOf({
    required String kernel,
    required String mode,
    required String profile,
    required String device,
  }) => '$kernel|$mode|$profile|$device';

  String get key => keyOf(
    kernel: kernel,
    mode: mode,
    profile: profile,
    device: device,
  );

  /// 这条记录属于哪个模式；表里留着已下线模式的记录时返回 `null`。
  EscalationMode? get escalationMode => EscalationMode.fromId(mode);

  /// 是否在这条路径上真的拿到过 root。
  bool get proven => successCount > 0;

  /// 最近一次运行是否复核到 uid=0。
  bool get uid0Verified => lastUid == 0;

  Map<String, Object?> toJson() => <String, Object?>{
    'kernel': kernel,
    'mode': mode,
    'profile': profile,
    'device': device,
    'successCount': successCount,
    'failureCount': failureCount,
    'lastAt': lastAt,
    'lastExitCode': lastExitCode,
    'lastDurationMs': lastDurationMs,
    'lastUid': lastUid,
  };

  /// 解析一条记录；结构不对返回 `null`，由调用方丢弃。
  ///
  /// `mode` 缺失时按空串读：模式维度是后加的，早先写下的记录没有这个字段，
  /// 直接丢弃会把已经攒下来的成功证据一起抹掉。
  static EscalationRecord? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final Object? kernel = raw['kernel'];
    final Object? profile = raw['profile'];
    final Object? device = raw['device'];
    if (kernel is! String || profile is! String || device is! String) {
      return null;
    }
    final Object? mode = raw['mode'];
    int asInt(Object? value, int fallback) => value is num
        ? value.toInt()
        : fallback;
    return EscalationRecord(
      kernel: kernel,
      mode: mode is String ? mode : '',
      profile: profile,
      device: device,
      successCount: asInt(raw['successCount'], 0),
      failureCount: asInt(raw['failureCount'], 0),
      lastAt: asInt(raw['lastAt'], 0),
      lastExitCode: asInt(raw['lastExitCode'], -1),
      lastDurationMs: asInt(raw['lastDurationMs'], 0),
      lastUid: asInt(raw['lastUid'], -1),
    );
  }
}
