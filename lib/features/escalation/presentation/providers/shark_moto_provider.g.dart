// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'shark_moto_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(sharkMotoChannel)
const sharkMotoChannelProvider = SharkMotoChannelProvider._();

final class SharkMotoChannelProvider
    extends
        $FunctionalProvider<
          SharkMotoChannel,
          SharkMotoChannel,
          SharkMotoChannel
        >
    with $Provider<SharkMotoChannel> {
  const SharkMotoChannelProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'sharkMotoChannelProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$sharkMotoChannelHash();

  @$internal
  @override
  $ProviderElement<SharkMotoChannel> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  SharkMotoChannel create(Ref ref) {
    return sharkMotoChannel(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(SharkMotoChannel value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<SharkMotoChannel>(value),
    );
  }
}

String _$sharkMotoChannelHash() => r'95e62bde2b9072fe258ddda5627c67e6f963105d';

@ProviderFor(sharkMotoActionDatasource)
const sharkMotoActionDatasourceProvider = SharkMotoActionDatasourceProvider._();

final class SharkMotoActionDatasourceProvider
    extends
        $FunctionalProvider<
          SharkMotoActionDatasource,
          SharkMotoActionDatasource,
          SharkMotoActionDatasource
        >
    with $Provider<SharkMotoActionDatasource> {
  const SharkMotoActionDatasourceProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'sharkMotoActionDatasourceProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$sharkMotoActionDatasourceHash();

  @$internal
  @override
  $ProviderElement<SharkMotoActionDatasource> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  SharkMotoActionDatasource create(Ref ref) {
    return sharkMotoActionDatasource(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(SharkMotoActionDatasource value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<SharkMotoActionDatasource>(value),
    );
  }
}

String _$sharkMotoActionDatasourceHash() =>
    r'6c1cca32aa4c9a16a881a7da95e0633a04fdea0e';

/// 当前内核的 Shark-Moto 支持状态。

@ProviderFor(sharkMotoStatus)
const sharkMotoStatusProvider = SharkMotoStatusProvider._();

/// 当前内核的 Shark-Moto 支持状态。

final class SharkMotoStatusProvider
    extends
        $FunctionalProvider<
          AsyncValue<SharkMotoStatus>,
          SharkMotoStatus,
          FutureOr<SharkMotoStatus>
        >
    with $FutureModifier<SharkMotoStatus>, $FutureProvider<SharkMotoStatus> {
  /// 当前内核的 Shark-Moto 支持状态。
  const SharkMotoStatusProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'sharkMotoStatusProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$sharkMotoStatusHash();

  @$internal
  @override
  $FutureProviderElement<SharkMotoStatus> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<SharkMotoStatus> create(Ref ref) {
    return sharkMotoStatus(ref);
  }
}

String _$sharkMotoStatusHash() => r'd8a3551b204ad2b9c20a6fb9589a5cc549cd4010';

/// 跑一次 Shark-Moto 提权。
///
/// kernelRelease 由调用方给；执行通道与记账对象都在第一个 await 前取好，
/// 避免 payload 长跑期间 ref 被回收后闭包里再读会抛 disposed。

@ProviderFor(runSharkMoto)
const runSharkMotoProvider = RunSharkMotoFamily._();

/// 跑一次 Shark-Moto 提权。
///
/// kernelRelease 由调用方给；执行通道与记账对象都在第一个 await 前取好，
/// 避免 payload 长跑期间 ref 被回收后闭包里再读会抛 disposed。

final class RunSharkMotoProvider
    extends
        $FunctionalProvider<
          AsyncValue<SharkMotoOutcome>,
          SharkMotoOutcome,
          FutureOr<SharkMotoOutcome>
        >
    with $FutureModifier<SharkMotoOutcome>, $FutureProvider<SharkMotoOutcome> {
  /// 跑一次 Shark-Moto 提权。
  ///
  /// kernelRelease 由调用方给；执行通道与记账对象都在第一个 await 前取好，
  /// 避免 payload 长跑期间 ref 被回收后闭包里再读会抛 disposed。
  const RunSharkMotoProvider._({
    required RunSharkMotoFamily super.from,
    required ({
      String managerPackage,
      String ksudPath,
      String kernelRelease,
      String profile,
    })
    super.argument,
  }) : super(
         retry: null,
         name: r'runSharkMotoProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$runSharkMotoHash();

  @override
  String toString() {
    return r'runSharkMotoProvider'
        ''
        '$argument';
  }

  @$internal
  @override
  $FutureProviderElement<SharkMotoOutcome> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<SharkMotoOutcome> create(Ref ref) {
    final argument =
        this.argument
            as ({
              String managerPackage,
              String ksudPath,
              String kernelRelease,
              String profile,
            });
    return runSharkMoto(
      ref,
      managerPackage: argument.managerPackage,
      ksudPath: argument.ksudPath,
      kernelRelease: argument.kernelRelease,
      profile: argument.profile,
    );
  }

  @override
  bool operator ==(Object other) {
    return other is RunSharkMotoProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$runSharkMotoHash() => r'c963907a977a1477f5b722791a88a6a273f45916';

/// 跑一次 Shark-Moto 提权。
///
/// kernelRelease 由调用方给；执行通道与记账对象都在第一个 await 前取好，
/// 避免 payload 长跑期间 ref 被回收后闭包里再读会抛 disposed。

final class RunSharkMotoFamily extends $Family
    with
        $FunctionalFamilyOverride<
          FutureOr<SharkMotoOutcome>,
          ({
            String managerPackage,
            String ksudPath,
            String kernelRelease,
            String profile,
          })
        > {
  const RunSharkMotoFamily._()
    : super(
        retry: null,
        name: r'runSharkMotoProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// 跑一次 Shark-Moto 提权。
  ///
  /// kernelRelease 由调用方给；执行通道与记账对象都在第一个 await 前取好，
  /// 避免 payload 长跑期间 ref 被回收后闭包里再读会抛 disposed。

  RunSharkMotoProvider call({
    required String managerPackage,
    required String ksudPath,
    required String kernelRelease,
    String profile = '',
  }) => RunSharkMotoProvider._(
    argument: (
      managerPackage: managerPackage,
      ksudPath: ksudPath,
      kernelRelease: kernelRelease,
      profile: profile,
    ),
    from: this,
  );

  @override
  String toString() => r'runSharkMotoProvider';
}
