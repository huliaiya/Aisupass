import 'dart:convert';

import 'package:Aisupass/core/constants/storage_keys.dart';
import 'package:Aisupass/core/storage/json_codec.dart';
import 'package:Aisupass/core/storage/key_value_store.dart';
import 'package:Aisupass/features/escalation/data/datasources/escalation_record_datasource.dart';
import 'package:Aisupass/features/escalation/data/repositories/escalation_record_repository_impl.dart';
import 'package:Aisupass/features/escalation/domain/enums/escalation_mode.dart';
import 'package:Aisupass/features/escalation/domain/models/escalation_record.dart';
import 'package:flutter_test/flutter_test.dart';

/// 内存版键值存储。
class _FakeStore implements KeyValueStore {
  final Map<String, Object?> values = <String, Object?>{};

  @override
  Future<T> read<T>(
    String key, {
    T? defaultValue,
    JsonDecoder<T>? fromJson,
  }) async {
    final Object? raw = values[key];
    if (raw is T) return raw;
    if (defaultValue != null) return defaultValue;
    if (T == String) return '' as T;
    throw StateError('缺少 defaultValue：$key');
  }

  @override
  Future<void> write<T>(String key, T value) async {
    values[key] = value;
  }

  @override
  Future<bool> containsKey(String key) async => values.containsKey(key);

  @override
  Future<Set<String>> keys() async => values.keys.toSet();

  @override
  Future<void> remove(String key) async {
    values.remove(key);
  }

  @override
  Future<void> clear() async {
    values.clear();
  }
}

void main() {
  late _FakeStore store;
  late EscalationRecordRepositoryImpl repository;

  setUp(() {
    store = _FakeStore();
    repository = EscalationRecordRepositoryImpl(
      datasource: EscalationRecordDatasource(storage: store),
    );
  });

  test('没写过时返回空表', () async {
    expect(await repository.records(), isEmpty);
  });

  test('原始串坏掉时按空表处理，不抛', () async {
    store.values[StorageKeys.escalationRunRecords] = '{not json';
    expect(await repository.records(), isEmpty);
  });

  test('复核到 uid=0 才算成功', () async {
    final EscalationRecord record = await repository.recordRun(
      kernel: '6.6.57-android15',
      mode: EscalationMode.ghostKey,
      profile: 'vivo_iqoo13_6657_a',
      device: 'iqoo13',
      exitCode: 0,
      durationMs: 1200,
      uid: 0,
    );

    expect(record.successCount, 1);
    expect(record.failureCount, 0);
    expect(record.proven, isTrue);
    expect(record.uid0Verified, isTrue);
    expect(record.lastUid, 0);
  });

  test('退出码 0 但没复核到 root 记失败', () async {
    final EscalationRecord record = await repository.recordRun(
      kernel: '6.6.57-android15',
      mode: EscalationMode.stellar,
      profile: 'vivo_iqoo13_6657_a',
      device: 'iqoo13',
      exitCode: 0,
      durationMs: 1200,
      uid: -1,
    );

    expect(record.successCount, 0);
    expect(record.failureCount, 1);
    expect(record.proven, isFalse);
    expect(record.uid0Verified, isFalse);
  });

  test('同内核同路径同机型累加到同一行', () async {
    Future<EscalationRecord> run(int uid) => repository.recordRun(
      kernel: '6.6.57-android15',
      mode: EscalationMode.ghostKey,
      profile: 'vivo_iqoo13_6657_a',
      device: 'iqoo13',
      exitCode: 0,
      durationMs: 1200,
      uid: uid,
    );

    await run(0);
    await run(-1);
    final EscalationRecord record = await run(0);

    final List<EscalationRecord> all = await repository.records();
    expect(all, hasLength(1));
    expect(record.successCount, 2);
    expect(record.failureCount, 1);
  });

  test('换内核开新行', () async {
    await repository.recordRun(
      kernel: '6.6.57-android15',
      mode: EscalationMode.ghostKey,
      profile: 'vivo_iqoo13_6657_a',
      device: 'iqoo13',
      exitCode: 0,
      durationMs: 1,
      uid: 0,
    );
    await repository.recordRun(
      kernel: '6.1.75-android14',
      mode: EscalationMode.ghostKey,
      profile: 'vivo_iqoo13_6657_a',
      device: 'iqoo13',
      exitCode: 0,
      durationMs: 1,
      uid: 0,
    );

    expect(await repository.records(), hasLength(2));
  });

  test('超过上限时丢最旧的行', () async {
    final List<Map<String, Object?>> seeded = <Map<String, Object?>>[
      for (int i = 0; i < 205; i++)
        EscalationRecord(
          kernel: 'kernel-$i',
          mode: EscalationMode.ghostKey.id,
          profile: 'payload',
          device: 'device',
          successCount: 1,
          failureCount: 0,
          lastAt: i,
          lastExitCode: 0,
          lastDurationMs: 1,
          lastUid: 0,
        ).toJson(),
    ];
    store.values[StorageKeys.escalationRunRecords] = jsonEncode(seeded);

    await repository.recordRun(
      kernel: 'fresh-kernel',
      mode: EscalationMode.ghostKey,
      profile: 'payload',
      device: 'device',
      exitCode: 0,
      durationMs: 1,
      uid: 0,
    );

    final List<EscalationRecord> all = await repository.records();
    expect(all, hasLength(EscalationRecordRepositoryImpl.maxEntries));
    expect(all.any((EscalationRecord r) => r.kernel == 'fresh-kernel'), isTrue);
    expect(all.any((EscalationRecord r) => r.kernel == 'kernel-0'), isFalse);
  });
}
