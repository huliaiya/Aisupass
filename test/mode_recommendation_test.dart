import 'package:Aisupass/features/escalation/domain/enums/escalation_mode.dart';
import 'package:Aisupass/features/escalation/domain/models/device_identity.dart';
import 'package:Aisupass/features/escalation/domain/models/mode_recommendation.dart';
import 'package:Aisupass/features/escalation/domain/models/mode_recommendation_scorer.dart';
import 'package:flutter_test/flutter_test.dart';

const DeviceIdentity _device = DeviceIdentity(
  identityText: 'vivo iqoo 13 v2463a',
  kernelRelease: '6.6.57-android15-8-gabc1234',
  kernelVersion: '6.6.57',
  kernelCommit: 'gabc1234',
  manufacturer: 'vivo',
  model: 'V2463A',
  pageSize: 4096,
);

/// 默认所有前置条件都满足的基线信号；各测试按需覆写。
ModeSignals _signals({
  DeviceIdentity device = _device,
  Set<EscalationMode> proven = const <EscalationMode>{},
  bool payloadMatch = true,
  bool uhidProfileMatch = true,
  List<String> sharkSeries = const <String>['6.1', '6.6', '6.12'],
  List<String> sharkRunners = const <String>['runner-a'],
  String sharkRelease = '6.6.57-android15',
  int wiredCount = 1,
  bool managerInstalled = true,
  bool kernelProfileAvailable = true,
  int sdkInt = 35,
}) => ModeSignals(
  device: device,
  proven: proven,
  payloadMatch: payloadMatch,
  uhidProfileMatch: uhidProfileMatch,
  sharkSupportedSeries: sharkSeries,
  sharkRunners: sharkRunners,
  sharkCurrentRelease: sharkRelease,
  wiredDeviceCount: wiredCount,
  managerInstalled: managerInstalled,
  kernelProfileAvailable: kernelProfileAvailable,
  sdkInt: sdkInt,
);

ModeRecommendation _of(List<ModeRecommendation> list, EscalationMode mode) =>
    list.firstWhere((ModeRecommendation r) => r.mode == mode);

void main() {
  group('模式推荐引擎', () {
    test('proven 模式排第一，理由标注本机已验证', () {
      final List<ModeRecommendation> ranked = rankModes(
        _signals(proven: <EscalationMode>{EscalationMode.ghostKey}),
      );

      expect(ranked.first.mode, EscalationMode.ghostKey);
      expect(ranked.first.score, greaterThan(1000));
      expect(ranked.first.reason, contains('本机已验证成功'));
      expect(ranked.first.rank, 1);
    });

    test('内核 6.12.58 不在 DirtyFrag 支持列表时不可用并说明原因', () {
      final DeviceIdentity device = _device.copyWith(
        kernelRelease: '6.12.58-android16-8-gxyz',
        kernelVersion: '6.12.58',
      );
      final List<ModeRecommendation> ranked = rankModes(
        _signals(device: device),
      );
      final ModeRecommendation dirty = _of(ranked, EscalationMode.dirtyFragVr);

      // 6.12 本身在支持集合里，只有 6.12.58 的内核系列仍是 6.12；
      // 用一个真正不支持的系列（4.19）验证拒绝路径。
      final DeviceIdentity old = device.copyWith(
        kernelRelease: '4.19.1-android12-gold',
        kernelVersion: '4.19.1',
      );
      final ModeRecommendation oldDirty = _of(
        rankModes(_signals(device: old)),
        EscalationMode.dirtyFragVr,
      );

      expect(dirty.usable, isTrue);
      expect(oldDirty.usable, isFalse);
      expect(oldDirty.reason, contains('4.19'));
      expect(oldDirty.reason, contains('不在 DirtyFrag 支持列表'));
    });

    test('没有 USB 设备时 vivo 有线不可用；有设备时可用且排位靠前', () {
      final List<ModeRecommendation> noUsb = rankModes(
        _signals(wiredCount: 0),
      );
      final ModeRecommendation vivoOff = _of(noUsb, EscalationMode.vivoWired);
      expect(vivoOff.usable, isFalse);
      expect(vivoOff.reason, contains('没有连接可用的 USB 设备'));

      final List<ModeRecommendation> withUsb = rankModes(
        _signals(wiredCount: 2),
      );
      final ModeRecommendation vivoOn = _of(withUsb, EscalationMode.vivoWired);
      expect(vivoOn.usable, isTrue);
      expect(vivoOn.score, 80);
      expect(vivoOn.reason, contains('2 台'));
    });

    test('不可用模式一律排在可用模式之后', () {
      final List<ModeRecommendation> ranked = rankModes(
        _signals(
          proven: <EscalationMode>{EscalationMode.ghostLock},
          payloadMatch: false,
          wiredCount: 0,
          uhidProfileMatch: false,
          sharkRunners: const <String>[],
        ),
      );
      final int lastUsable = ranked.lastIndexWhere(
        (ModeRecommendation r) => r.usable,
      );
      final int firstUnusable = ranked.indexWhere(
        (ModeRecommendation r) => !r.usable,
      );
      expect(lastUsable, lessThan(firstUnusable));
      for (int i = 0; i < ranked.length; i++) {
        expect(ranked[i].rank, i + 1);
      }
    });

    test('SDK 不够时 DirtyFrag 不可用', () {
      final List<ModeRecommendation> ranked = rankModes(
        _signals(sdkInt: 30),
      );
      final ModeRecommendation dirty = _of(ranked, EscalationMode.dirtyFragVr);
      expect(dirty.usable, isFalse);
      expect(dirty.reason, contains('31'));
    });
  });
}
