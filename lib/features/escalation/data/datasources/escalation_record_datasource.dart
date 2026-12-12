import 'package:Aisupass/core/constants/storage_keys.dart';
import 'package:Aisupass/core/storage/key_value_store.dart';

/// 成功表的落盘层：只做整份 JSON 串的读出与写回，不解析语义。
class EscalationRecordDatasource {
  const EscalationRecordDatasource({required this._storage});

  final KeyValueStore _storage;

  /// 读出原始串；没写过或读失败时为空串。
  Future<String> readRaw() async {
    try {
      return await _storage.read<String>(
        StorageKeys.escalationRunRecords,
        defaultValue: '',
      );
    } catch (_) {
      return '';
    }
  }

  Future<void> writeRaw(String raw) =>
      _storage.write<String>(StorageKeys.escalationRunRecords, raw);
}
