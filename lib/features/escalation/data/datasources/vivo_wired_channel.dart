import 'package:flutter/services.dart';

/// 一台通过 USB 连上的 ADB 目标设备。
typedef WiredDeviceInfo = ({
  int deviceId,
  String label,
  int vendorId,
  int productId,
  bool hasPermission,
});

/// vivo / iQOO 有线模式的原生出口。
///
/// 走裸 `MethodChannel`：这条链路的接口只有三个动作，为它引入一套 Pigeon 生成
/// 代码不划算。原生侧同样不经 Pigeon，两边靠这份文件对齐。
class VivoWiredChannel {
  const VivoWiredChannel({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel('aisupass/vivo_wired');

  final MethodChannel _channel;

  /// 列出可用的 ADB USB 设备。
  Future<List<WiredDeviceInfo>> listDevices() async {
    final List<Object?>? raw = await _channel.invokeMethod<List<Object?>>(
      'listDevices',
    );
    if (raw == null) return const <WiredDeviceInfo>[];
    return raw.whereType<Map<Object?, Object?>>().map(_toInfo).toList();
  }

  /// 申请 USB 权限；返回是否拿到。
  Future<bool> requestPermission(int deviceId) async =>
      await _channel.invokeMethod<bool>('requestPermission', <String, Object?>{
        'deviceId': deviceId,
      }) ??
      false;

  /// 在目标设备上跑一条 shell，返回退出码与两路输出。
  Future<WiredShellResult> runShell({
    required int deviceId,
    required String command,
    int timeoutMs = 120000,
  }) async {
    final Map<Object?, Object?>? raw = await _channel
        .invokeMethod<Map<Object?, Object?>>('runShell', <String, Object?>{
          'deviceId': deviceId,
          'command': command,
          'timeoutMs': timeoutMs,
        });
    if (raw == null) {
      return (exitCode: -1, output: '', timedOut: false);
    }
    return (
      exitCode: (raw['exitCode'] as int?) ?? -1,
      output: (raw['output'] as String?) ?? '',
      timedOut: (raw['timedOut'] as bool?) ?? false,
    );
  }

  static WiredDeviceInfo _toInfo(Map<Object?, Object?> map) => (
    deviceId: (map['deviceId'] as int?) ?? -1,
    label: (map['label'] as String?) ?? '',
    vendorId: (map['vendorId'] as int?) ?? 0,
    productId: (map['productId'] as int?) ?? 0,
    hasPermission: (map['hasPermission'] as bool?) ?? false,
  );
}

/// 一次远端 shell 的结果。
typedef WiredShellResult = ({int exitCode, String output, bool timedOut});
