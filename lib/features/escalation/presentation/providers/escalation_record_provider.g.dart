// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'escalation_record_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(escalationRecordDatasource)
const escalationRecordDatasourceProvider =
    EscalationRecordDatasourceProvider._();

final class EscalationRecordDatasourceProvider
    extends
        $FunctionalProvider<
          EscalationRecordDatasource,
          EscalationRecordDatasource,
          EscalationRecordDatasource
        >
    with $Provider<EscalationRecordDatasource> {
  const EscalationRecordDatasourceProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'escalationRecordDatasourceProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$escalationRecordDatasourceHash();

  @$internal
  @override
  $ProviderElement<EscalationRecordDatasource> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  EscalationRecordDatasource create(Ref ref) {
    return escalationRecordDatasource(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(EscalationRecordDatasource value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<EscalationRecordDatasource>(value),
    );
  }
}

String _$escalationRecordDatasourceHash() =>
    r'b40e9f59a2c730254bea023c5e107c7bfb4f0bc3';

@ProviderFor(escalationRecordRepository)
const escalationRecordRepositoryProvider =
    EscalationRecordRepositoryProvider._();

final class EscalationRecordRepositoryProvider
    extends
        $FunctionalProvider<
          EscalationRecordRepository,
          EscalationRecordRepository,
          EscalationRecordRepository
        >
    with $Provider<EscalationRecordRepository> {
  const EscalationRecordRepositoryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'escalationRecordRepositoryProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$escalationRecordRepositoryHash();

  @$internal
  @override
  $ProviderElement<EscalationRecordRepository> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  EscalationRecordRepository create(Ref ref) {
    return escalationRecordRepository(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(EscalationRecordRepository value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<EscalationRecordRepository>(value),
    );
  }
}

String _$escalationRecordRepositoryHash() =>
    r'c5eecc9c7e55c39e43b1a78d19d5e998e536df26';

/// 成功表全表。

@ProviderFor(escalationRecords)
const escalationRecordsProvider = EscalationRecordsProvider._();

/// 成功表全表。

final class EscalationRecordsProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<EscalationRecord>>,
          List<EscalationRecord>,
          FutureOr<List<EscalationRecord>>
        >
    with
        $FutureModifier<List<EscalationRecord>>,
        $FutureProvider<List<EscalationRecord>> {
  /// 成功表全表。
  const EscalationRecordsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'escalationRecordsProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$escalationRecordsHash();

  @$internal
  @override
  $FutureProviderElement<List<EscalationRecord>> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<List<EscalationRecord>> create(Ref ref) {
    return escalationRecords(ref);
  }
}

String _$escalationRecordsHash() => r'9b8baa9542ea4d114c93001730db0a16b183b580';

/// 成功表的写入口，含跑完之后的 uid=0 复核。
///
/// 执行通道在 build 阶段就取好：这里返回的对象会被提权链路长期持有，
/// 那时 [channelShellExecProvider] 可能已被回收，闭包里再碰 `ref` 会抛
/// 「Cannot use the Ref ... after it has been disposed」。

@ProviderFor(escalationRecordActions)
const escalationRecordActionsProvider = EscalationRecordActionsProvider._();

/// 成功表的写入口，含跑完之后的 uid=0 复核。
///
/// 执行通道在 build 阶段就取好：这里返回的对象会被提权链路长期持有，
/// 那时 [channelShellExecProvider] 可能已被回收，闭包里再碰 `ref` 会抛
/// 「Cannot use the Ref ... after it has been disposed」。

final class EscalationRecordActionsProvider
    extends
        $FunctionalProvider<
          EscalationRecordActions,
          EscalationRecordActions,
          EscalationRecordActions
        >
    with $Provider<EscalationRecordActions> {
  /// 成功表的写入口，含跑完之后的 uid=0 复核。
  ///
  /// 执行通道在 build 阶段就取好：这里返回的对象会被提权链路长期持有，
  /// 那时 [channelShellExecProvider] 可能已被回收，闭包里再碰 `ref` 会抛
  /// 「Cannot use the Ref ... after it has been disposed」。
  const EscalationRecordActionsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'escalationRecordActionsProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$escalationRecordActionsHash();

  @$internal
  @override
  $ProviderElement<EscalationRecordActions> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  EscalationRecordActions create(Ref ref) {
    return escalationRecordActions(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(EscalationRecordActions value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<EscalationRecordActions>(value),
    );
  }
}

String _$escalationRecordActionsHash() =>
    r'a1811bb80b3a689a95d49629118236095e6cafad';
