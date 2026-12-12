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
  group('模式表契约', () {
    test('七个 id 与声明顺序一致', () {
      expect(
        EscalationMode.values.map((EscalationMode mode) => mode.id).toList(),
        <String>[
          'stellar',
          'dirtyfrag_vr',
          'ghostlock',
          'ghostkey',
          'vivo_iqoo_wired',
          'uhidroot',
          'shark_moto',
        ],
      );
    });

    test('每个 id 都能回解成同一个枚举值', () {
      for (final EscalationMode mode in EscalationMode.values) {
        expect(EscalationMode.fromId(mode.id), same(mode));
      }
    });
  });

  group('fromId', () {
    test('已知 id 能解析', () {
      expect(EscalationMode.fromId('stellar'), EscalationMode.stellar);
      expect(EscalationMode.fromId('dirtyfrag_vr'), EscalationMode.dirtyFragVr);
      expect(EscalationMode.fromId('ghostlock'), EscalationMode.ghostLock);
      expect(EscalationMode.fromId('ghostkey'), EscalationMode.ghostKey);
      expect(
        EscalationMode.fromId('vivo_iqoo_wired'),
        EscalationMode.vivoWired,
      );
      expect(EscalationMode.fromId('uhidroot'), EscalationMode.uhidRoot);
      expect(EscalationMode.fromId('shark_moto'), EscalationMode.sharkMoto);
    });

    test('null、空串、未知串都返回 null', () {
      expect(EscalationMode.fromId(null), isNull);
      expect(EscalationMode.fromId(''), isNull);
      expect(EscalationMode.fromId('ghost'), isNull);
      expect(EscalationMode.fromId('GHOSTKEY'), isNull);
      expect(EscalationMode.fromId(' stellar'), isNull);
    });
  });

  group('去重键', () {
    String key({
      String k = '6.6.57-android15',
      String m = 'ghostkey',
      String p = 'vivo_iqoo13_6657_a',
      String d = 'iqoo13',
    }) => EscalationRecord.keyOf(kernel: k, mode: m, profile: p, device: d);

    test('同四元组键相同', () {
      const EscalationRecord record = EscalationRecord(
        kernel: '6.6.57-android15',
        mode: 'ghostkey',
        profile: 'vivo_iqoo13_6657_a',
        device: 'iqoo13',
        successCount: 0,
        failureCount: 0,
        lastAt: 0,
        lastExitCode: -1,
        lastDurationMs: 0,
        lastUid: -1,
      );

      expect(record.key, key());
    });

    test('任一维度不同就是不同键', () {
      final String base = key();
      expect(key(k: '6.1.75-android14'), isNot(base));
      expect(key(m: 'stellar'), isNot(base));
      expect(key(p: 'other_payload'), isNot(base));
      expect(key(d: 'pjz110'), isNot(base));
    });

    test('键串按 kernel|mode|profile|device 拼接', () {
      expect(key(), '6.6.57-android15|ghostkey|vivo_iqoo13_6657_a|iqoo13');
    });
  });

  group('成功表按模式隔离', () {
    late EscalationRecordRepositoryImpl repository;

    setUp(() {
      repository = EscalationRecordRepositoryImpl(
        datasource: EscalationRecordDatasource(storage: _FakeStore()),
      );
    });

    test('模式不同时同内核同路径同机型是两条记录', () async {
      final EscalationRecord ghostKeyRecord = await repository.recordRun(
        kernel: '6.6.57-android15',
        mode: EscalationMode.ghostKey,
        profile: 'vivo_iqoo13_6657_a',
        device: 'iqoo13',
        exitCode: 0,
        durationMs: 1,
        uid: 0,
      );
      final EscalationRecord stellarRecord = await repository.recordRun(
        kernel: '6.6.57-android15',
        mode: EscalationMode.stellar,
        profile: 'vivo_iqoo13_6657_a',
        device: 'iqoo13',
        exitCode: 0,
        durationMs: 1,
        uid: 0,
      );

      final List<EscalationRecord> all = await repository.records();
      expect(all, hasLength(2));
      expect(ghostKeyRecord.mode, 'ghostkey');
      expect(stellarRecord.mode, 'stellar');
      expect(ghostKeyRecord.successCount, 1);
      expect(stellarRecord.successCount, 1);
    });

    test('各模式的 successCount 独立累加', () async {
      Future<EscalationRecord> run(EscalationMode mode, int uid) =>
          repository.recordRun(
            kernel: '6.6.57-android15',
            mode: mode,
            profile: 'vivo_iqoo13_6657_a',
            device: 'iqoo13',
            exitCode: 0,
            durationMs: 1,
            uid: uid,
          );

      await run(EscalationMode.ghostKey, 0);
      await run(EscalationMode.ghostKey, 0);
      final EscalationRecord ghostKeyRecord = await run(
        EscalationMode.ghostKey,
        -1,
      );
      final EscalationRecord stellarRecord = await run(
        EscalationMode.stellar,
        0,
      );

      expect(ghostKeyRecord.successCount, 2);
      expect(ghostKeyRecord.failureCount, 1);
      expect(stellarRecord.successCount, 1);
      expect(stellarRecord.failureCount, 0);

      final List<EscalationRecord> all = await repository.records();
      expect(all, hasLength(2));
      expect(
        all
            .firstWhere((EscalationRecord r) => r.mode == 'ghostkey')
            .successCount,
        2,
      );
      expect(
        all
            .firstWhere((EscalationRecord r) => r.mode == 'stellar')
            .successCount,
        1,
      );
    });

    test('同模式连续两次运行仍累加到同一行', () async {
      await repository.recordRun(
        kernel: '6.6.57-android15',
        mode: EscalationMode.ghostKey,
        profile: 'vivo_iqoo13_6657_a',
        device: 'iqoo13',
        exitCode: 0,
        durationMs: 1,
        uid: 0,
      );
      final EscalationRecord second = await repository.recordRun(
        kernel: '6.6.57-android15',
        mode: EscalationMode.ghostKey,
        profile: 'vivo_iqoo13_6657_a',
        device: 'iqoo13',
        exitCode: 0,
        durationMs: 1,
        uid: 0,
      );

      expect(second.successCount, 2);
      expect(await repository.records(), hasLength(1));
    });
  });

  group('旧数据兼容', () {
    test('缺少 mode 字段的旧记录能解析，mode 为空串', () {
      final EscalationRecord? parsed = EscalationRecord.fromJson(
        <String, Object?>{
          'kernel': '6.6.57-android15',
          'profile': 'vivo_iqoo13_6657_a',
          'device': 'iqoo13',
          'successCount': 3,
          'failureCount': 1,
          'lastAt': 1700000000000,
          'lastExitCode': 0,
          'lastDurationMs': 1200,
          'lastUid': 0,
        },
      );

      expect(parsed, isNotNull);
      final EscalationRecord record = parsed!;
      expect(record.mode, '');
      expect(record.escalationMode, isNull);
      expect(record.successCount, 3);
      expect(record.failureCount, 1);
      expect(record.proven, isTrue);
    });

    test('mode 不是字符串时回落空串', () {
      final EscalationRecord? parsed = EscalationRecord.fromJson(
        <String, Object?>{
          'kernel': 'k',
          'mode': 42,
          'profile': 'p',
          'device': 'd',
        },
      );

      expect(parsed, isNotNull);
      final EscalationRecord record = parsed!;
      expect(record.mode, '');
      expect(record.escalationMode, isNull);
    });

    test('未知 mode 串保留原样，escalationMode 为 null', () {
      final EscalationRecord? parsed = EscalationRecord.fromJson(
        <String, Object?>{
          'kernel': 'k',
          'mode': 'ghostlock_v2',
          'profile': 'p',
          'device': 'd',
        },
      );

      expect(parsed, isNotNull);
      final EscalationRecord record = parsed!;
      expect(record.mode, 'ghostlock_v2');
      expect(record.escalationMode, isNull);
      expect(record.key, 'k|ghostlock_v2|p|d');
    });

    test('旧数据与新数据能共存于同一张表', () async {
      final _FakeStore store = _FakeStore();
      final EscalationRecordRepositoryImpl repository =
          EscalationRecordRepositoryImpl(
            datasource: EscalationRecordDatasource(storage: store),
          );
      store.values[StorageKeys.escalationRunRecords] = jsonEncode(<Object?>[
        <String, Object?>{
          'kernel': '6.6.57-android15',
          'profile': 'vivo_iqoo13_6657_a',
          'device': 'iqoo13',
          'successCount': 2,
          'failureCount': 0,
          'lastAt': 1700000000000,
          'lastExitCode': 0,
          'lastDurationMs': 1200,
          'lastUid': 0,
        },
      ]);

      await repository.recordRun(
        kernel: '6.6.57-android15',
        mode: EscalationMode.ghostKey,
        profile: 'vivo_iqoo13_6657_a',
        device: 'iqoo13',
        exitCode: 0,
        durationMs: 1,
        uid: 0,
      );

      final List<EscalationRecord> all = await repository.records();
      expect(all, hasLength(2));
      expect(
        all.firstWhere((EscalationRecord r) => r.mode == '').successCount,
        2,
      );
      expect(
        all
            .firstWhere((EscalationRecord r) => r.mode == 'ghostkey')
            .successCount,
        1,
      );
    });
  });

  group('JSON 往返', () {
    test('toJson 带出 mode 字段', () {
      const EscalationRecord record = EscalationRecord(
        kernel: '6.6.57-android15',
        mode: 'ghostkey',
        profile: 'vivo_iqoo13_6657_a',
        device: 'iqoo13',
        successCount: 2,
        failureCount: 1,
        lastAt: 1700000000000,
        lastExitCode: 0,
        lastDurationMs: 1200,
        lastUid: 0,
      );

      expect(record.toJson()['mode'], 'ghostkey');
    });

    test('toJson 再 fromJson 后各字段一致', () {
      const EscalationRecord record = EscalationRecord(
        kernel: '6.6.57-android15',
        mode: 'dirtyfrag_vr',
        profile: 'payload_a',
        device: 'iqoo13',
        successCount: 4,
        failureCount: 2,
        lastAt: 1700000000123,
        lastExitCode: 0,
        lastDurationMs: 900,
        lastUid: 0,
      );

      final EscalationRecord? parsed = EscalationRecord.fromJson(
        record.toJson(),
      );

      expect(parsed, isNotNull);
      final EscalationRecord restored = parsed!;
      expect(restored.kernel, record.kernel);
      expect(restored.mode, record.mode);
      expect(restored.profile, record.profile);
      expect(restored.device, record.device);
      expect(restored.successCount, record.successCount);
      expect(restored.failureCount, record.failureCount);
      expect(restored.lastAt, record.lastAt);
      expect(restored.lastExitCode, record.lastExitCode);
      expect(restored.lastDurationMs, record.lastDurationMs);
      expect(restored.lastUid, record.lastUid);
      expect(restored.key, record.key);
      expect(restored.escalationMode, EscalationMode.dirtyFragVr);
    });

    test('mode 为空串的往返保持空串', () {
      const EscalationRecord record = EscalationRecord(
        kernel: 'k',
        mode: '',
        profile: 'p',
        device: 'd',
        successCount: 0,
        failureCount: 1,
        lastAt: 1,
        lastExitCode: 1,
        lastDurationMs: 1,
        lastUid: -1,
      );

      final EscalationRecord? parsed = EscalationRecord.fromJson(
        record.toJson(),
      );

      expect(parsed, isNotNull);
      final EscalationRecord restored = parsed!;
      expect(restored.mode, '');
      expect(restored.escalationMode, isNull);
    });
  });
}
