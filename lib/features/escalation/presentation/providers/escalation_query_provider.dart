import 'package:Aisupass/core/providers/asset_bundle_provider.dart';
import 'package:Aisupass/core/providers/device_identity_provider.dart';
import 'package:Aisupass/core/providers/escalation_native_provider.dart';
import 'package:Aisupass/core/providers/root_manager_provider.dart';
import 'package:Aisupass/core/storage/storage_providers.dart';
import 'package:Aisupass/features/escalation/data/datasources/escalation_query_datasource.dart';
import 'package:Aisupass/features/escalation/data/datasources/ghost_lock_profile_edit_query_datasource.dart';
import 'package:Aisupass/features/escalation/data/repositories/escalation_query_repository_impl.dart';
import 'package:Aisupass/features/escalation/data/repositories/ghost_lock_profile_edit_query_repository_impl.dart';
import 'package:Aisupass/features/escalation/domain/enums/escalation_mode.dart';
import 'package:Aisupass/features/escalation/domain/models/device_identity.dart';
import 'package:Aisupass/features/escalation/domain/models/escalation_record.dart';
import 'package:Aisupass/features/escalation/domain/models/ghost_lock_active_source.dart';
import 'package:Aisupass/features/escalation/domain/models/payload.dart';
import 'package:Aisupass/features/escalation/domain/models/payload_match.dart';
import 'package:Aisupass/features/escalation/domain/models/root_manager.dart';
import 'package:Aisupass/features/escalation/domain/repositories/escalation_query_repository.dart';
import 'package:Aisupass/features/escalation/domain/repositories/ghost_lock_profile_edit_query_repository.dart';
import 'package:Aisupass/features/escalation/presentation/providers/escalation_record_provider.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'escalation_query_provider.g.dart';

/// 提权链路只读数据源。
@riverpod
EscalationQueryDatasource escalationQueryDatasource(Ref ref) =>
    EscalationQueryDatasource(
      bundle: ref.watch(assetBundleProvider),
      native: ref.watch(deviceIdentityNativeProvider),
      managers: ref.watch(rootManagerNativeProvider),
      storage: ref.watch(preferencesStoreProvider),
    );

/// 提权链路只读仓储。
@riverpod
EscalationQueryRepository escalationQueryRepository(Ref ref) =>
    EscalationQueryRepositoryImpl(
      datasource: ref.watch(escalationQueryDatasourceProvider),
    );

/// 全部载荷条目。
@riverpod
Future<List<Payload>> payloads(Ref ref) =>
    ref.watch(escalationQueryRepositoryProvider).listPayloads();

/// 设备上真实安装的 root 管理器。
@riverpod
Future<List<RootManager>> installedRootManagers(Ref ref) =>
    ref.watch(escalationQueryRepositoryProvider).installedRootManagers();

/// 当前设备身份。
@riverpod
Future<DeviceIdentity> currentDeviceIdentity(Ref ref) =>
    ref.watch(escalationQueryRepositoryProvider).deviceIdentity();

/// 用户上次选定的 root 管理器；设备上一个都没装时为 `null`。
@riverpod
Future<RootManager?> selectedRootManager(Ref ref) =>
    ref.watch(escalationQueryRepositoryProvider).selectedRootManager();

/// 自动匹配当前设备的最佳载荷；没有候选时为 `null`。
///
/// 同一档内优先选在这台设备当前内核上复核到过 `uid=0` 的载荷。
@riverpod
Future<PayloadMatch?> resolvedPayload(
  Ref ref, {
  bool allowVendorFallback = false,
}) async {
  final EscalationQueryRepository repository = ref.watch(
    escalationQueryRepositoryProvider,
  );
  final Future<DeviceIdentity> deviceFuture = ref.watch(
    currentDeviceIdentityProvider.future,
  );
  final Future<List<EscalationRecord>> recordsFuture = ref.watch(
    escalationRecordsProvider.future,
  );
  final DeviceIdentity device = await deviceFuture;
  final List<EscalationRecord> records = await recordsFuture;
  final Set<String> proven = <String>{
    for (final EscalationRecord record in records)
      if (record.proven &&
          record.escalationMode == EscalationMode.stellar &&
          record.kernel == device.kernelRelease &&
          record.device == device.model)
        record.profile,
  };
  return repository.resolve(
    allowVendorFallback: allowVendorFallback,
    provenProfiles: proven,
  );
}

/// 本机当前内核与机型上复核到过 `uid=0` 的提权模式。
///
/// 选择面板靠它标记「已有成功记录」。只认同一内核、同一机型：换个内核或换台
/// 机型，之前的证据就不再能说明这条路现在跑得通。
@riverpod
Future<Set<EscalationMode>> provenModes(Ref ref) async {
  final Future<DeviceIdentity> deviceFuture = ref.watch(
    currentDeviceIdentityProvider.future,
  );
  final Future<List<EscalationRecord>> recordsFuture = ref.watch(
    escalationRecordsProvider.future,
  );
  final DeviceIdentity device = await deviceFuture;
  final List<EscalationRecord> records = await recordsFuture;
  return <EscalationMode>{
    for (final EscalationRecord record in records)
      if (record.proven &&
          record.kernel == device.kernelRelease &&
          record.device == device.model &&
          record.escalationMode != null)
        record.escalationMode!,
  };
}

/// GhostLock profile 编辑只读数据源。
@riverpod
GhostLockProfileEditQueryDatasource ghostLockProfileEditQueryDatasource(
  Ref ref,
) => GhostLockProfileEditQueryDatasource(
  native: ref.watch(ghostLockProfileEditNativeProvider),
);

/// GhostLock profile 编辑只读仓储。
@riverpod
GhostLockProfileEditQueryRepository ghostLockProfileEditQueryRepository(
  Ref ref,
) => GhostLockProfileEditQueryRepositoryImpl(
  datasource: ref.watch(ghostLockProfileEditQueryDatasourceProvider),
);

/// 当前生效来源：内置层选中的 release 与「我的配置」文档名。
///
/// 切换后由写操作失效本 provider。
@riverpod
Future<GhostLockActiveSource> ghostLockActiveSource(Ref ref) =>
    ref.watch(ghostLockProfileEditQueryRepositoryProvider).activeSource();
