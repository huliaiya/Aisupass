// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'escalation_query_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// 提权链路只读数据源。

@ProviderFor(escalationQueryDatasource)
const escalationQueryDatasourceProvider = EscalationQueryDatasourceProvider._();

/// 提权链路只读数据源。

final class EscalationQueryDatasourceProvider
    extends
        $FunctionalProvider<
          EscalationQueryDatasource,
          EscalationQueryDatasource,
          EscalationQueryDatasource
        >
    with $Provider<EscalationQueryDatasource> {
  /// 提权链路只读数据源。
  const EscalationQueryDatasourceProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'escalationQueryDatasourceProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$escalationQueryDatasourceHash();

  @$internal
  @override
  $ProviderElement<EscalationQueryDatasource> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  EscalationQueryDatasource create(Ref ref) {
    return escalationQueryDatasource(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(EscalationQueryDatasource value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<EscalationQueryDatasource>(value),
    );
  }
}

String _$escalationQueryDatasourceHash() =>
    r'b8442bc2e62280938975aa5a935375f2c3e46f30';

/// 提权链路只读仓储。

@ProviderFor(escalationQueryRepository)
const escalationQueryRepositoryProvider = EscalationQueryRepositoryProvider._();

/// 提权链路只读仓储。

final class EscalationQueryRepositoryProvider
    extends
        $FunctionalProvider<
          EscalationQueryRepository,
          EscalationQueryRepository,
          EscalationQueryRepository
        >
    with $Provider<EscalationQueryRepository> {
  /// 提权链路只读仓储。
  const EscalationQueryRepositoryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'escalationQueryRepositoryProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$escalationQueryRepositoryHash();

  @$internal
  @override
  $ProviderElement<EscalationQueryRepository> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  EscalationQueryRepository create(Ref ref) {
    return escalationQueryRepository(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(EscalationQueryRepository value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<EscalationQueryRepository>(value),
    );
  }
}

String _$escalationQueryRepositoryHash() =>
    r'f39df6252fadb64e951d0101c048532165c80d20';

/// 全部载荷条目。

@ProviderFor(payloads)
const payloadsProvider = PayloadsProvider._();

/// 全部载荷条目。

final class PayloadsProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<Payload>>,
          List<Payload>,
          FutureOr<List<Payload>>
        >
    with $FutureModifier<List<Payload>>, $FutureProvider<List<Payload>> {
  /// 全部载荷条目。
  const PayloadsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'payloadsProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$payloadsHash();

  @$internal
  @override
  $FutureProviderElement<List<Payload>> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<List<Payload>> create(Ref ref) {
    return payloads(ref);
  }
}

String _$payloadsHash() => r'65474f533991bbb0e484ad042782b2667fbdffb1';

/// 设备上真实安装的 root 管理器。

@ProviderFor(installedRootManagers)
const installedRootManagersProvider = InstalledRootManagersProvider._();

/// 设备上真实安装的 root 管理器。

final class InstalledRootManagersProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<RootManager>>,
          List<RootManager>,
          FutureOr<List<RootManager>>
        >
    with
        $FutureModifier<List<RootManager>>,
        $FutureProvider<List<RootManager>> {
  /// 设备上真实安装的 root 管理器。
  const InstalledRootManagersProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'installedRootManagersProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$installedRootManagersHash();

  @$internal
  @override
  $FutureProviderElement<List<RootManager>> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<List<RootManager>> create(Ref ref) {
    return installedRootManagers(ref);
  }
}

String _$installedRootManagersHash() =>
    r'fbe6c2c299bb213aff9346795e1fd1f6c3d4fa81';

/// 当前设备身份。

@ProviderFor(currentDeviceIdentity)
const currentDeviceIdentityProvider = CurrentDeviceIdentityProvider._();

/// 当前设备身份。

final class CurrentDeviceIdentityProvider
    extends
        $FunctionalProvider<
          AsyncValue<DeviceIdentity>,
          DeviceIdentity,
          FutureOr<DeviceIdentity>
        >
    with $FutureModifier<DeviceIdentity>, $FutureProvider<DeviceIdentity> {
  /// 当前设备身份。
  const CurrentDeviceIdentityProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'currentDeviceIdentityProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$currentDeviceIdentityHash();

  @$internal
  @override
  $FutureProviderElement<DeviceIdentity> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<DeviceIdentity> create(Ref ref) {
    return currentDeviceIdentity(ref);
  }
}

String _$currentDeviceIdentityHash() =>
    r'466dcecb5e1b11e47df2c078781a127de9573c7b';

/// 用户上次选定的 root 管理器；设备上一个都没装时为 `null`。

@ProviderFor(selectedRootManager)
const selectedRootManagerProvider = SelectedRootManagerProvider._();

/// 用户上次选定的 root 管理器；设备上一个都没装时为 `null`。

final class SelectedRootManagerProvider
    extends
        $FunctionalProvider<
          AsyncValue<RootManager?>,
          RootManager?,
          FutureOr<RootManager?>
        >
    with $FutureModifier<RootManager?>, $FutureProvider<RootManager?> {
  /// 用户上次选定的 root 管理器；设备上一个都没装时为 `null`。
  const SelectedRootManagerProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'selectedRootManagerProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$selectedRootManagerHash();

  @$internal
  @override
  $FutureProviderElement<RootManager?> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<RootManager?> create(Ref ref) {
    return selectedRootManager(ref);
  }
}

String _$selectedRootManagerHash() =>
    r'5a06e5659196e105403ef2c76958b7494581a919';

/// 自动匹配当前设备的最佳载荷；没有候选时为 `null`。
///
/// 同一档内优先选在这台设备当前内核上复核到过 `uid=0` 的载荷。

@ProviderFor(resolvedPayload)
const resolvedPayloadProvider = ResolvedPayloadFamily._();

/// 自动匹配当前设备的最佳载荷；没有候选时为 `null`。
///
/// 同一档内优先选在这台设备当前内核上复核到过 `uid=0` 的载荷。

final class ResolvedPayloadProvider
    extends
        $FunctionalProvider<
          AsyncValue<PayloadMatch?>,
          PayloadMatch?,
          FutureOr<PayloadMatch?>
        >
    with $FutureModifier<PayloadMatch?>, $FutureProvider<PayloadMatch?> {
  /// 自动匹配当前设备的最佳载荷；没有候选时为 `null`。
  ///
  /// 同一档内优先选在这台设备当前内核上复核到过 `uid=0` 的载荷。
  const ResolvedPayloadProvider._({
    required ResolvedPayloadFamily super.from,
    required bool super.argument,
  }) : super(
         retry: null,
         name: r'resolvedPayloadProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$resolvedPayloadHash();

  @override
  String toString() {
    return r'resolvedPayloadProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $FutureProviderElement<PayloadMatch?> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<PayloadMatch?> create(Ref ref) {
    final argument = this.argument as bool;
    return resolvedPayload(ref, allowVendorFallback: argument);
  }

  @override
  bool operator ==(Object other) {
    return other is ResolvedPayloadProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$resolvedPayloadHash() => r'aa818153158032f953254695e72d1b413bed142a';

/// 自动匹配当前设备的最佳载荷；没有候选时为 `null`。
///
/// 同一档内优先选在这台设备当前内核上复核到过 `uid=0` 的载荷。

final class ResolvedPayloadFamily extends $Family
    with $FunctionalFamilyOverride<FutureOr<PayloadMatch?>, bool> {
  const ResolvedPayloadFamily._()
    : super(
        retry: null,
        name: r'resolvedPayloadProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// 自动匹配当前设备的最佳载荷；没有候选时为 `null`。
  ///
  /// 同一档内优先选在这台设备当前内核上复核到过 `uid=0` 的载荷。

  ResolvedPayloadProvider call({bool allowVendorFallback = false}) =>
      ResolvedPayloadProvider._(argument: allowVendorFallback, from: this);

  @override
  String toString() => r'resolvedPayloadProvider';
}

/// 本机当前内核与机型上复核到过 `uid=0` 的提权模式。
///
/// 选择面板靠它标记「已有成功记录」。只认同一内核、同一机型：换个内核或换台
/// 机型，之前的证据就不再能说明这条路现在跑得通。

@ProviderFor(provenModes)
const provenModesProvider = ProvenModesProvider._();

/// 本机当前内核与机型上复核到过 `uid=0` 的提权模式。
///
/// 选择面板靠它标记「已有成功记录」。只认同一内核、同一机型：换个内核或换台
/// 机型，之前的证据就不再能说明这条路现在跑得通。

final class ProvenModesProvider
    extends
        $FunctionalProvider<
          AsyncValue<Set<EscalationMode>>,
          Set<EscalationMode>,
          FutureOr<Set<EscalationMode>>
        >
    with
        $FutureModifier<Set<EscalationMode>>,
        $FutureProvider<Set<EscalationMode>> {
  /// 本机当前内核与机型上复核到过 `uid=0` 的提权模式。
  ///
  /// 选择面板靠它标记「已有成功记录」。只认同一内核、同一机型：换个内核或换台
  /// 机型，之前的证据就不再能说明这条路现在跑得通。
  const ProvenModesProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'provenModesProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$provenModesHash();

  @$internal
  @override
  $FutureProviderElement<Set<EscalationMode>> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<Set<EscalationMode>> create(Ref ref) {
    return provenModes(ref);
  }
}

String _$provenModesHash() => r'd6bb1ad8b7736fd5894f33e166b7cb596212ad9b';

/// GhostLock profile 编辑只读数据源。

@ProviderFor(ghostLockProfileEditQueryDatasource)
const ghostLockProfileEditQueryDatasourceProvider =
    GhostLockProfileEditQueryDatasourceProvider._();

/// GhostLock profile 编辑只读数据源。

final class GhostLockProfileEditQueryDatasourceProvider
    extends
        $FunctionalProvider<
          GhostLockProfileEditQueryDatasource,
          GhostLockProfileEditQueryDatasource,
          GhostLockProfileEditQueryDatasource
        >
    with $Provider<GhostLockProfileEditQueryDatasource> {
  /// GhostLock profile 编辑只读数据源。
  const GhostLockProfileEditQueryDatasourceProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'ghostLockProfileEditQueryDatasourceProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() =>
      _$ghostLockProfileEditQueryDatasourceHash();

  @$internal
  @override
  $ProviderElement<GhostLockProfileEditQueryDatasource> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  GhostLockProfileEditQueryDatasource create(Ref ref) {
    return ghostLockProfileEditQueryDatasource(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(GhostLockProfileEditQueryDatasource value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<GhostLockProfileEditQueryDatasource>(
        value,
      ),
    );
  }
}

String _$ghostLockProfileEditQueryDatasourceHash() =>
    r'3f0cb3f56041ca95c81af6c579610d7c556b3840';

/// GhostLock profile 编辑只读仓储。

@ProviderFor(ghostLockProfileEditQueryRepository)
const ghostLockProfileEditQueryRepositoryProvider =
    GhostLockProfileEditQueryRepositoryProvider._();

/// GhostLock profile 编辑只读仓储。

final class GhostLockProfileEditQueryRepositoryProvider
    extends
        $FunctionalProvider<
          GhostLockProfileEditQueryRepository,
          GhostLockProfileEditQueryRepository,
          GhostLockProfileEditQueryRepository
        >
    with $Provider<GhostLockProfileEditQueryRepository> {
  /// GhostLock profile 编辑只读仓储。
  const GhostLockProfileEditQueryRepositoryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'ghostLockProfileEditQueryRepositoryProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() =>
      _$ghostLockProfileEditQueryRepositoryHash();

  @$internal
  @override
  $ProviderElement<GhostLockProfileEditQueryRepository> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  GhostLockProfileEditQueryRepository create(Ref ref) {
    return ghostLockProfileEditQueryRepository(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(GhostLockProfileEditQueryRepository value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<GhostLockProfileEditQueryRepository>(
        value,
      ),
    );
  }
}

String _$ghostLockProfileEditQueryRepositoryHash() =>
    r'15b3336df452d80ba164327134f767feda09fc38';

/// 当前生效来源：内置层选中的 release 与「我的配置」文档名。
///
/// 切换后由写操作失效本 provider。

@ProviderFor(ghostLockActiveSource)
const ghostLockActiveSourceProvider = GhostLockActiveSourceProvider._();

/// 当前生效来源：内置层选中的 release 与「我的配置」文档名。
///
/// 切换后由写操作失效本 provider。

final class GhostLockActiveSourceProvider
    extends
        $FunctionalProvider<
          AsyncValue<GhostLockActiveSource>,
          GhostLockActiveSource,
          FutureOr<GhostLockActiveSource>
        >
    with
        $FutureModifier<GhostLockActiveSource>,
        $FutureProvider<GhostLockActiveSource> {
  /// 当前生效来源：内置层选中的 release 与「我的配置」文档名。
  ///
  /// 切换后由写操作失效本 provider。
  const GhostLockActiveSourceProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'ghostLockActiveSourceProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$ghostLockActiveSourceHash();

  @$internal
  @override
  $FutureProviderElement<GhostLockActiveSource> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<GhostLockActiveSource> create(Ref ref) {
    return ghostLockActiveSource(ref);
  }
}

String _$ghostLockActiveSourceHash() =>
    r'5c927dab34ee69803bfb8aa5cf344b10d8024f42';
