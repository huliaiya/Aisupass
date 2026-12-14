import 'dart:convert';

import 'package:Aisupass/core/providers/asset_bundle_provider.dart';
import 'package:Aisupass/core/providers/device_info_provider.dart';
import 'package:Aisupass/features/escalation/data/datasources/shark_moto_channel.dart';
import 'package:Aisupass/features/escalation/data/datasources/vivo_wired_channel.dart';
import 'package:Aisupass/features/escalation/domain/enums/escalation_mode.dart';
import 'package:Aisupass/features/escalation/domain/models/device_identity.dart';
import 'package:Aisupass/features/escalation/domain/models/kernel_profile.dart';
import 'package:Aisupass/features/escalation/domain/models/mode_recommendation.dart';
import 'package:Aisupass/features/escalation/domain/models/mode_recommendation_scorer.dart';
import 'package:Aisupass/features/escalation/domain/models/payload_match.dart';
import 'package:Aisupass/features/escalation/domain/models/root_manager.dart';
import 'package:Aisupass/features/escalation/presentation/providers/escalation_query_provider.dart';
import 'package:Aisupass/features/escalation/presentation/providers/kernel_profile_query_provider.dart';
import 'package:Aisupass/features/escalation/presentation/providers/shark_moto_provider.dart';
import 'package:Aisupass/features/escalation/presentation/providers/vivo_wired_provider.dart';
import 'package:flutter/services.dart' show AssetBundle;
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'mode_recommendation_provider.g.dart';

/// UHIDRoot 内置 profile 索引，按完整 `uname -r` 匹配。
const String _uhidProfileIndex =
    'assets/escalation/uhidroot/profiles/aapplle/index.json';

/// 对本机七个提权模式算出成功率排序。
///
/// 所有 ref 在第一个 await 之前取完：信号 provider 里含原生通道与长跑异步，
/// ref 被回收后再读会抛 disposed。每个信号单独容错，坏一路只让对应模式
/// 不可用，不拖垮整张表。
@riverpod
Future<List<ModeRecommendation>> modeRecommendations(Ref ref) async {
  final Future<DeviceIdentity> deviceFuture = ref.watch(
    currentDeviceIdentityProvider.future,
  );
  final Future<Set<EscalationMode>> provenFuture = ref.watch(
    provenModesProvider.future,
  );
  final Future<PayloadMatch?> payloadFuture = ref.watch(
    resolvedPayloadProvider().future,
  );
  final Future<RootManager?> managerFuture = ref.watch(
    selectedRootManagerProvider.future,
  );
  final Future<List<WiredDeviceInfo>> wiredFuture = ref.watch(
    vivoWiredDevicesProvider.future,
  );
  final Future<SharkMotoStatus> sharkFuture = ref.watch(
    sharkMotoStatusProvider.future,
  );
  final Future<List<KernelProfile>> kernelProfilesFuture = ref.watch(
    kernelProfileListProvider.future,
  );
  final Future<List<KernelProfile>> builtinProfilesFuture = ref.watch(
    kernelProfileBuiltinListProvider.future,
  );
  final Future<DeviceSnapshot> snapshotFuture = ref.watch(
    deviceSnapshotProvider.future,
  );
  final AssetBundle bundle = ref.watch(assetBundleProvider);

  final DeviceIdentity device =
      (await _guard<DeviceIdentity>(deviceFuture, fallback: _emptyDevice))
          .value;
  final Set<EscalationMode> proven =
      (await _guard<Set<EscalationMode>>(
              provenFuture,
              fallback: const <EscalationMode>{},
            ))
          .value;
  final PayloadMatch? payload =
      (await _guard<PayloadMatch?>(payloadFuture, fallback: null)).value;
  final RootManager? manager =
      (await _guard<RootManager?>(managerFuture, fallback: null)).value;
  final List<WiredDeviceInfo> wired =
      (await _guard<List<WiredDeviceInfo>>(
              wiredFuture,
              fallback: const <WiredDeviceInfo>[],
            ))
          .value;
  final SharkMotoStatus? shark =
      (await _guard<SharkMotoStatus?>(sharkFuture, fallback: null)).value;
  final List<KernelProfile> userProfiles =
      (await _guard<List<KernelProfile>>(
              kernelProfilesFuture,
              fallback: const <KernelProfile>[],
            ))
          .value;
  final List<KernelProfile> builtinProfiles =
      (await _guard<List<KernelProfile>>(
              builtinProfilesFuture,
              fallback: const <KernelProfile>[],
            ))
          .value;
  final DeviceSnapshot snapshot =
      (await _guard<DeviceSnapshot>(
              snapshotFuture,
              fallback: const DeviceSnapshot(<DeviceInfoItem>[]),
            ))
          .value;

  final bool uhidProfileMatch = await _uhidProfileMatch(
    bundle,
    device.kernelRelease,
  );
  final bool kernelProfileAvailable =
      userProfiles.isNotEmpty || builtinProfiles.isNotEmpty;
  final int sdkInt = _sdkIntOf(snapshot);

  final ModeSignals signals = ModeSignals(
    device: device,
    proven: proven,
    payloadMatch: payload != null,
    uhidProfileMatch: uhidProfileMatch,
    sharkSupportedSeries: shark?.supportedSeries ?? const <String>[],
    sharkRunners: shark?.runners ?? const <String>[],
    sharkCurrentRelease: shark?.currentRelease ?? device.kernelRelease,
    wiredDeviceCount:
        wired.where((WiredDeviceInfo d) => d.hasPermission).length,
    managerInstalled: manager != null,
    kernelProfileAvailable: kernelProfileAvailable,
    sdkInt: sdkInt,
  );
  return rankModes(signals);
}

const DeviceIdentity _emptyDevice = DeviceIdentity(
  identityText: '',
  kernelRelease: '',
  kernelVersion: '',
  kernelCommit: '',
  manufacturer: '',
  model: '',
  pageSize: 0,
);

/// 信号读取失败时保留模式表：坏一路只让对应模式落不可用。
class _Guarded<T> {
  const _Guarded(this.value);

  final T value;
}

Future<_Guarded<T>> _guard<T>(Future<T> future, {required T fallback}) async {
  try {
    return _Guarded<T>(await future);
  } catch (_) {
    return _Guarded<T>(fallback);
  }
}

/// 从设备快照取 API 等级；桌面端没有该字段时按 0 处理。
int _sdkIntOf(DeviceSnapshot snapshot) {
  for (final DeviceInfoItem item in snapshot.items) {
    if (item.field == DeviceInfoField.apiLevel) {
      return int.tryParse(item.value) ?? 0;
    }
  }
  return 0;
}

Future<bool> _uhidProfileMatch(AssetBundle bundle, String kernelRelease) async {
  if (kernelRelease.isEmpty) return false;
  try {
    final String raw = await bundle.loadString(_uhidProfileIndex);
    final Map<String, dynamic> root = jsonDecode(raw) as Map<String, dynamic>;
    final List<dynamic> profiles =
        root['profiles'] as List<dynamic>? ?? const <dynamic>[];
    for (final dynamic entry in profiles) {
      final Map<String, dynamic> map = entry as Map<String, dynamic>;
      if (map['release'] == kernelRelease) return true;
    }
  } catch (_) {
    // 索引读不到不代表没有 profile：继续查 wacom 档。
  }
  try {
    await bundle.loadString(
      'assets/escalation/uhidroot/profiles/wacom/$kernelRelease.json',
    );
    return true;
  } catch (_) {
    return false;
  }
}
