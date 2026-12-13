// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'uhid_root_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(uhidRootActionDatasource)
const uhidRootActionDatasourceProvider = UhidRootActionDatasourceProvider._();

final class UhidRootActionDatasourceProvider
    extends
        $FunctionalProvider<
          UhidRootActionDatasource,
          UhidRootActionDatasource,
          UhidRootActionDatasource
        >
    with $Provider<UhidRootActionDatasource> {
  const UhidRootActionDatasourceProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'uhidRootActionDatasourceProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$uhidRootActionDatasourceHash();

  @$internal
  @override
  $ProviderElement<UhidRootActionDatasource> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  UhidRootActionDatasource create(Ref ref) {
    return uhidRootActionDatasource(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(UhidRootActionDatasource value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<UhidRootActionDatasource>(value),
    );
  }
}

String _$uhidRootActionDatasourceHash() =>
    r'5999107a9880e086470142e2aeebe8482fe136ea';

/// UHIDRoot 的运行编排。
///
/// 顺序固定为「解包 → 选 profile 与符号表 → 推送 → 校验 → 执行」。任何一步
/// 缺资产都直接报错：拿不完整的载荷去打内核比不跑更危险。

@ProviderFor(runUhidRoot)
const runUhidRootProvider = RunUhidRootFamily._();

/// UHIDRoot 的运行编排。
///
/// 顺序固定为「解包 → 选 profile 与符号表 → 推送 → 校验 → 执行」。任何一步
/// 缺资产都直接报错：拿不完整的载荷去打内核比不跑更危险。

final class RunUhidRootProvider
    extends
        $FunctionalProvider<
          AsyncValue<UhidRootOutcome>,
          UhidRootOutcome,
          FutureOr<UhidRootOutcome>
        >
    with $FutureModifier<UhidRootOutcome>, $FutureProvider<UhidRootOutcome> {
  /// UHIDRoot 的运行编排。
  ///
  /// 顺序固定为「解包 → 选 profile 与符号表 → 推送 → 校验 → 执行」。任何一步
  /// 缺资产都直接报错：拿不完整的载荷去打内核比不跑更危险。
  const RunUhidRootProvider._({
    required RunUhidRootFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'runUhidRootProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$runUhidRootHash();

  @override
  String toString() {
    return r'runUhidRootProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $FutureProviderElement<UhidRootOutcome> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<UhidRootOutcome> create(Ref ref) {
    final argument = this.argument as String;
    return runUhidRoot(ref, managerPackage: argument);
  }

  @override
  bool operator ==(Object other) {
    return other is RunUhidRootProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$runUhidRootHash() => r'04a7d20578042c86e6068fec5b80121060b9fd59';

/// UHIDRoot 的运行编排。
///
/// 顺序固定为「解包 → 选 profile 与符号表 → 推送 → 校验 → 执行」。任何一步
/// 缺资产都直接报错：拿不完整的载荷去打内核比不跑更危险。

final class RunUhidRootFamily extends $Family
    with $FunctionalFamilyOverride<FutureOr<UhidRootOutcome>, String> {
  const RunUhidRootFamily._()
    : super(
        retry: null,
        name: r'runUhidRootProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// UHIDRoot 的运行编排。
  ///
  /// 顺序固定为「解包 → 选 profile 与符号表 → 推送 → 校验 → 执行」。任何一步
  /// 缺资产都直接报错：拿不完整的载荷去打内核比不跑更危险。

  RunUhidRootProvider call({required String managerPackage}) =>
      RunUhidRootProvider._(argument: managerPackage, from: this);

  @override
  String toString() => r'runUhidRootProvider';
}
