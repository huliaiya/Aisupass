import 'package:Aisupass/features/escalation/domain/enums/dirty_frag_kind.dart';
import 'package:Aisupass/features/escalation/domain/enums/escalation_mode.dart';
import 'package:Aisupass/features/escalation/domain/models/device_identity.dart';
import 'package:Aisupass/features/escalation/domain/models/mode_recommendation.dart';

/// 算分时某条路线的实时信号；字段缺失即视为「该前置条件不满足」。
class ModeSignals {
  const ModeSignals({
    required this.device,
    required this.proven,
    required this.payloadMatch,
    required this.uhidProfileMatch,
    required this.sharkSupportedSeries,
    required this.sharkRunners,
    required this.sharkCurrentRelease,
    required this.wiredDeviceCount,
    required this.managerInstalled,
    required this.kernelProfileAvailable,
    required this.sdkInt,
  });

  final DeviceIdentity device;
  final Set<EscalationMode> proven;

  /// Stellar：自动匹配到当前机型的载荷。
  final bool payloadMatch;

  /// UHIDRoot：有与当前内核 release 精确对应的 profile。
  final bool uhidProfileMatch;

  /// Shark-Moto：原生报告的支持系列 / 已就绪 runner / 当前 release。
  final List<String> sharkSupportedSeries;
  final List<String> sharkRunners;
  final String sharkCurrentRelease;

  /// vivo 有线：已连接且有权限的 USB 设备数。
  final int wiredDeviceCount;

  /// 已安装 root 管理器（交接-phase 的前置）。
  final bool managerInstalled;

  /// GhostKey / GhostLock：内核 profile 表可用。
  final bool kernelProfileAvailable;

  /// 系统 API 等级；读不到时用 0，让带 minSdk 的模式按「不够」处理。
  final int sdkInt;
}

const int _provenBonus = 1000;
const int _scoreStellar = 100;
const int _scoreDirtyFrag = 90;
const int _scoreUhidRoot = 85;
const int _scoreVivoWired = 80;
const int _scoreSharkMoto = 70;
const int _scoreGhost = 60;

/// 综合所有信号给七个模式算分、排序、定名次。
///
/// 纯函数：所有 IO 都在 [ModeSignals] 里，便于单测把任意设备/信号组合喂进来。
List<ModeRecommendation> rankModes(ModeSignals signals) {
  final List<ModeRecommendation> ranked = <ModeRecommendation>[
    for (final EscalationMode mode in EscalationMode.values)
      _scoreMode(mode, signals),
  ];

  // 可用优先、分数降序；同名次的稳定顺序靠枚举原序兜底。
  ranked.sort((ModeRecommendation a, ModeRecommendation b) {
    if (a.usable != b.usable) return a.usable ? -1 : 1;
    final int byScore = b.score.compareTo(a.score);
    if (byScore != 0) return byScore;
    return a.mode.index.compareTo(b.mode.index);
  });

  return <ModeRecommendation>[
    for (int i = 0; i < ranked.length; i++)
      ModeRecommendation(
        mode: ranked[i].mode,
        score: ranked[i].score,
        rank: i + 1,
        usable: ranked[i].usable,
        reason: ranked[i].reason,
      ),
  ];
}

ModeRecommendation _scoreMode(EscalationMode mode, ModeSignals signals) {
  final bool proven = signals.proven.contains(mode);
  final String provenReason = proven ? '本机已验证成功；' : '';
  final String? unusable = _unusableReason(mode, signals);
  if (unusable != null) {
    return ModeRecommendation(
      mode: mode,
      score: -1,
      rank: 0,
      usable: false,
      reason: provenReason + unusable,
    );
  }

  final int base;
  final String baseReason;
  switch (mode) {
    case EscalationMode.stellar:
      base = _scoreStellar;
      baseReason = '有匹配本机的载荷，通用方案';
    case EscalationMode.dirtyFragVr:
      base = _scoreDirtyFrag;
      baseReason = '内核 ${signals.device.kernelSeries} 在 DirtyFrag 支持列表';
    case EscalationMode.uhidRoot:
      base = _scoreUhidRoot;
      baseReason = '有匹配当前内核 ${signals.device.kernelRelease} 的 profile';
    case EscalationMode.vivoWired:
      base = _scoreVivoWired;
      baseReason = '已连接 ${signals.wiredDeviceCount} 台可用 USB 设备';
    case EscalationMode.sharkMoto:
      base = _scoreSharkMoto;
      baseReason = _sharkReadyReason(signals);
    case EscalationMode.ghostKey:
      base = _scoreGhost;
      baseReason = '通用方案，内核 profile 已就绪';
    case EscalationMode.ghostLock:
      base = _scoreGhost;
      baseReason = '通用方案，内核 profile 已就绪';
  }

  return ModeRecommendation(
    mode: mode,
    score: base + (proven ? _provenBonus : 0),
    rank: 0,
    usable: true,
    reason: provenReason + baseReason,
  );
}

/// 返回不可用的原因；可用时返回 null。
String? _unusableReason(EscalationMode mode, ModeSignals signals) {
  if (!mode.available) return '本版本尚未接入';
  if (signals.sdkInt < mode.minSdk) {
    return '需要 Android API ${mode.minSdk} 及以上，当前 ${signals.sdkInt}';
  }

  switch (mode) {
    case EscalationMode.stellar:
      if (!signals.payloadMatch) return '没有匹配当前机型的载荷';
    case EscalationMode.dirtyFragVr:
      if (!isDirtyFragKernelSupported(signals.device.kernelSeries)) {
        final String series = signals.device.kernelSeries;
        return series.isEmpty
            ? '内核版本读不到，无法确认 DirtyFrag 支持'
            : '当前内核 $series 不在 DirtyFrag 支持列表';
      }
    case EscalationMode.uhidRoot:
      if (!signals.uhidProfileMatch) {
        return '没有匹配当前内核 ${signals.device.kernelRelease} 的 profile';
      }
    case EscalationMode.vivoWired:
      if (signals.wiredDeviceCount == 0) return '没有连接可用的 USB 设备';
    case EscalationMode.sharkMoto:
      if (signals.sharkRunners.isEmpty) return 'Shark-Moto runner 尚未就绪';
      if (signals.sharkSupportedSeries.isNotEmpty &&
          !signals.sharkSupportedSeries.any(
            (String series) =>
                signals.sharkCurrentRelease.startsWith(series),
          )) {
        return '当前内核 ${_sharkDisplayRelease(signals)} 不在 Shark-Moto 支持系列';
      }
    case EscalationMode.ghostKey:
    case EscalationMode.ghostLock:
      if (!signals.kernelProfileAvailable) return '没有可用的内核 profile';
  }
  return null;
}

String _sharkReadyReason(ModeSignals signals) =>
    'Shark-Moto runner 已就绪，内核 ${_sharkDisplayRelease(signals)} 受支持';

String _sharkDisplayRelease(ModeSignals signals) {
  final String release = signals.sharkCurrentRelease.isNotEmpty
      ? signals.sharkCurrentRelease
      : signals.device.kernelRelease;
  return release.isEmpty ? signals.device.kernelSeries : release;
}
