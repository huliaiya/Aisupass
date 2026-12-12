import 'dart:convert';

import 'package:Aisupass/features/escalation/data/datasources/escalation_record_datasource.dart';
import 'package:Aisupass/features/escalation/domain/enums/escalation_mode.dart';
import 'package:Aisupass/features/escalation/domain/models/escalation_record.dart';
import 'package:Aisupass/features/escalation/domain/repositories/escalation_record_repository.dart';

class EscalationRecordRepositoryImpl implements EscalationRecordRepository {
  const EscalationRecordRepositoryImpl({required this._datasource});

  final EscalationRecordDatasource _datasource;

  /// 表的上限。换内核、换机型都会开新行，留着老行只会把表撑长；
  /// 排序与候选都用不到那么旧的证据。
  static const int maxEntries = 200;

  @override
  Future<List<EscalationRecord>> records() async {
    final String raw = await _datasource.readRaw();
    if (raw.isEmpty) return const <EscalationRecord>[];
    final Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } catch (_) {
      return const <EscalationRecord>[];
    }
    if (decoded is! List) return const <EscalationRecord>[];
    final List<EscalationRecord> out = <EscalationRecord>[];
    for (final Object? item in decoded) {
      final EscalationRecord? record = EscalationRecord.fromJson(item);
      if (record != null) out.add(record);
    }
    return out;
  }

  @override
  Future<EscalationRecord> recordRun({
    required String kernel,
    required EscalationMode mode,
    required String profile,
    required String device,
    required int exitCode,
    required int durationMs,
    required int uid,
  }) async {
    final List<EscalationRecord> all = (await records()).toList();
    final String key = EscalationRecord.keyOf(
      kernel: kernel,
      mode: mode.id,
      profile: profile,
      device: device,
    );
    final int index = all.indexWhere((EscalationRecord record) => record.key == key);
    final EscalationRecord? previous = index >= 0 ? all[index] : null;
    final bool verified = uid == 0;
    final EscalationRecord next = EscalationRecord(
      kernel: kernel,
      mode: mode.id,
      profile: profile,
      device: device,
      successCount: (previous?.successCount ?? 0) + (verified ? 1 : 0),
      failureCount: (previous?.failureCount ?? 0) + (verified ? 0 : 1),
      lastAt: DateTime.now().millisecondsSinceEpoch,
      lastExitCode: exitCode,
      lastDurationMs: durationMs,
      lastUid: uid,
    );
    if (index >= 0) {
      all[index] = next;
    } else {
      all.add(next);
    }
    await _datasource.writeRaw(
      jsonEncode(<Object?>[for (final EscalationRecord r in _capped(all)) r.toJson()]),
    );
    return next;
  }

  List<EscalationRecord> _capped(List<EscalationRecord> all) {
    if (all.length <= maxEntries) return all;
    final List<EscalationRecord> sorted = all.toList()
      ..sort((EscalationRecord a, EscalationRecord b) => a.lastAt.compareTo(b.lastAt));
    return sorted.sublist(sorted.length - maxEntries);
  }
}
