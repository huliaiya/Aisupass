// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'vivo_wired_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(vivoWiredChannel)
const vivoWiredChannelProvider = VivoWiredChannelProvider._();

final class VivoWiredChannelProvider
    extends
        $FunctionalProvider<
          VivoWiredChannel,
          VivoWiredChannel,
          VivoWiredChannel
        >
    with $Provider<VivoWiredChannel> {
  const VivoWiredChannelProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'vivoWiredChannelProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$vivoWiredChannelHash();

  @$internal
  @override
  $ProviderElement<VivoWiredChannel> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  VivoWiredChannel create(Ref ref) {
    return vivoWiredChannel(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(VivoWiredChannel value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<VivoWiredChannel>(value),
    );
  }
}

String _$vivoWiredChannelHash() => r'd208ba078a80b469674eed442ab4782e5d8c2bd3';

@ProviderFor(vivoWiredActionDatasource)
const vivoWiredActionDatasourceProvider = VivoWiredActionDatasourceProvider._();

final class VivoWiredActionDatasourceProvider
    extends
        $FunctionalProvider<
          VivoWiredActionDatasource,
          VivoWiredActionDatasource,
          VivoWiredActionDatasource
        >
    with $Provider<VivoWiredActionDatasource> {
  const VivoWiredActionDatasourceProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'vivoWiredActionDatasourceProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$vivoWiredActionDatasourceHash();

  @$internal
  @override
  $ProviderElement<VivoWiredActionDatasource> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  VivoWiredActionDatasource create(Ref ref) {
    return vivoWiredActionDatasource(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(VivoWiredActionDatasource value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<VivoWiredActionDatasource>(value),
    );
  }
}

String _$vivoWiredActionDatasourceHash() =>
    r'89ef54698de0e4728ba3fdd86d6804d8d25bceea';

/// 当前插着的可用 ADB 目标设备。

@ProviderFor(vivoWiredDevices)
const vivoWiredDevicesProvider = VivoWiredDevicesProvider._();

/// 当前插着的可用 ADB 目标设备。

final class VivoWiredDevicesProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<WiredDeviceInfo>>,
          List<WiredDeviceInfo>,
          FutureOr<List<WiredDeviceInfo>>
        >
    with
        $FutureModifier<List<WiredDeviceInfo>>,
        $FutureProvider<List<WiredDeviceInfo>> {
  /// 当前插着的可用 ADB 目标设备。
  const VivoWiredDevicesProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'vivoWiredDevicesProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$vivoWiredDevicesHash();

  @$internal
  @override
  $FutureProviderElement<List<WiredDeviceInfo>> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<List<WiredDeviceInfo>> create(Ref ref) {
    return vivoWiredDevices(ref);
  }
}

String _$vivoWiredDevicesHash() => r'd7fb67ea1e14a37ccd85e65a4a17c0d8e5350f0c';

/// 跑一次 vivo / iQOO 有线提权。
///
/// [deviceId] 来自 [vivoWiredDevices]；不传时用第一台有权限的设备。

@ProviderFor(runVivoWired)
const runVivoWiredProvider = RunVivoWiredFamily._();

/// 跑一次 vivo / iQOO 有线提权。
///
/// [deviceId] 来自 [vivoWiredDevices]；不传时用第一台有权限的设备。

final class RunVivoWiredProvider
    extends
        $FunctionalProvider<
          AsyncValue<VivoWiredOutcome>,
          VivoWiredOutcome,
          FutureOr<VivoWiredOutcome>
        >
    with $FutureModifier<VivoWiredOutcome>, $FutureProvider<VivoWiredOutcome> {
  /// 跑一次 vivo / iQOO 有线提权。
  ///
  /// [deviceId] 来自 [vivoWiredDevices]；不传时用第一台有权限的设备。
  const RunVivoWiredProvider._({
    required RunVivoWiredFamily super.from,
    required ({String managerPackage, String ksudPath, int? deviceId})
    super.argument,
  }) : super(
         retry: null,
         name: r'runVivoWiredProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$runVivoWiredHash();

  @override
  String toString() {
    return r'runVivoWiredProvider'
        ''
        '$argument';
  }

  @$internal
  @override
  $FutureProviderElement<VivoWiredOutcome> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<VivoWiredOutcome> create(Ref ref) {
    final argument =
        this.argument
            as ({String managerPackage, String ksudPath, int? deviceId});
    return runVivoWired(
      ref,
      managerPackage: argument.managerPackage,
      ksudPath: argument.ksudPath,
      deviceId: argument.deviceId,
    );
  }

  @override
  bool operator ==(Object other) {
    return other is RunVivoWiredProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$runVivoWiredHash() => r'f3be1d6a6e5edc00893700be2b7ce0fff2b1f155';

/// 跑一次 vivo / iQOO 有线提权。
///
/// [deviceId] 来自 [vivoWiredDevices]；不传时用第一台有权限的设备。

final class RunVivoWiredFamily extends $Family
    with
        $FunctionalFamilyOverride<
          FutureOr<VivoWiredOutcome>,
          ({String managerPackage, String ksudPath, int? deviceId})
        > {
  const RunVivoWiredFamily._()
    : super(
        retry: null,
        name: r'runVivoWiredProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// 跑一次 vivo / iQOO 有线提权。
  ///
  /// [deviceId] 来自 [vivoWiredDevices]；不传时用第一台有权限的设备。

  RunVivoWiredProvider call({
    required String managerPackage,
    required String ksudPath,
    int? deviceId,
  }) => RunVivoWiredProvider._(
    argument: (
      managerPackage: managerPackage,
      ksudPath: ksudPath,
      deviceId: deviceId,
    ),
    from: this,
  );

  @override
  String toString() => r'runVivoWiredProvider';
}
