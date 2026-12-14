import 'package:flutter/services.dart';

/// Shark-Moto 提权的原生出口。
///
/// 走裸 `MethodChannel`，与 Kotlin 侧 `aisupass/shark_moto` 对齐；
/// 原生不经 Pigeon，两边靠这份文件里的字段名约定。
class SharkMotoChannel {
  const SharkMotoChannel({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel('aisupass/shark_moto');

  final MethodChannel _channel;

  /// 从 boot.img 推导 13 字段 profile。失败时返回带 `code` / `message` 的 map。
  ///
  /// 厂商、机型与 build 串由 Kotlin 侧自己读系统属性，Dart 只传 boot 路径。
  Future<SharkMotoProfileResult> buildProfile({required String bootPath}) async {
    // 原生解析偶尔会永久挂住（畸形 boot）；没有超时 Dart 这侧就永远停在 running。
    final Map<Object?, Object?>? raw = await _channel
        .invokeMethod<Map<Object?, Object?>>(
          'buildProfile',
          <String, Object?>{'bootPath': bootPath},
        )
        .timeout(const Duration(seconds: 60));
    return SharkMotoProfileResult.fromMap(
      raw ?? const <Object?, Object?>{},
    );
  }

  /// 加载模块并移交 root 给管理器。
  Future<SharkMotoOutcome> run({
    required String managerPackage,
    required String ksudPath,
    required String kernelRelease,
  }) async {
    final Map<Object?, Object?>? raw = await _channel
        .invokeMethod<Map<Object?, Object?>>('run', <String, Object?>{
          'managerPackage': managerPackage,
          'ksudPath': ksudPath,
          'kernelRelease': kernelRelease,
        });
    if (raw == null) {
      return const SharkMotoOutcome(
        success: false,
        exitCode: -1,
        output: '',
        error: 'native returned null',
      );
    }
    return SharkMotoOutcome(
      success: (raw['success'] as bool?) ?? false,
      exitCode: (raw['exitCode'] as int?) ?? -1,
      output: (raw['output'] as String?) ?? '',
      error: (raw['error'] as String?) ?? '',
    );
  }

  /// 当前内核支持情况、可用 runner 与 profile 缓存状态。
  Future<SharkMotoStatus> status() async {
    final Map<Object?, Object?>? raw = await _channel
        .invokeMethod<Map<Object?, Object?>>('status');
    return SharkMotoStatus.fromMap(raw ?? const <Object?, Object?>{});
  }
}

/// 从 boot.img 推导出的 profile，13 个字段。
///
/// 字段顺序与 Kotlin 侧一致；数值字段原生可能给的是 `int`，这里统一收成 `String`
/// 便于直接展示与比对，空串表示原生没给。
class SharkMotoProfile {
  const SharkMotoProfile({
    required this.kernelRelease,
    required this.osVersion,
    required this.manufacturer,
    required this.model,
    required this.buildString,
    required this.bootHash,
    required this.ramdiskOffset,
    required this.ramdiskSize,
    required this.kernelOffset,
    required this.kernelSize,
    required this.dtbOffset,
    required this.dtbSize,
    required this.pageSize,
  });

  final String kernelRelease;
  final String osVersion;
  final String manufacturer;
  final String model;
  final String buildString;
  final String bootHash;
  final String ramdiskOffset;
  final String ramdiskSize;
  final String kernelOffset;
  final String kernelSize;
  final String dtbOffset;
  final String dtbSize;
  final String pageSize;

  Map<String, Object?> toJson() => <String, Object?>{
    'kernelRelease': kernelRelease,
    'osVersion': osVersion,
    'manufacturer': manufacturer,
    'model': model,
    'buildString': buildString,
    'bootHash': bootHash,
    'ramdiskOffset': ramdiskOffset,
    'ramdiskSize': ramdiskSize,
    'kernelOffset': kernelOffset,
    'kernelSize': kernelSize,
    'dtbOffset': dtbOffset,
    'dtbSize': dtbSize,
    'pageSize': pageSize,
  };

  static SharkMotoProfile fromMap(Map<Object?, Object?> map) =>
      SharkMotoProfile(
        kernelRelease: _str(map['kernelRelease']),
        osVersion: _str(map['osVersion']),
        manufacturer: _str(map['manufacturer']),
        model: _str(map['model']),
        buildString: _str(map['buildString']),
        bootHash: _str(map['bootHash']),
        ramdiskOffset: _str(map['ramdiskOffset']),
        ramdiskSize: _str(map['ramdiskSize']),
        kernelOffset: _str(map['kernelOffset']),
        kernelSize: _str(map['kernelSize']),
        dtbOffset: _str(map['dtbOffset']),
        dtbSize: _str(map['dtbSize']),
        pageSize: _str(map['pageSize']),
      );

  static String _str(Object? value) => value == null ? '' : '$value';
}

/// `buildProfile` 的返回体：要么拿到 profile，要么拿到错误码与原因。
class SharkMotoProfileResult {
  const SharkMotoProfileResult({this.profile, this.code, this.message});

  final SharkMotoProfile? profile;
  final String? code;
  final String? message;

  bool get success => profile != null;

  static SharkMotoProfileResult fromMap(Map<Object?, Object?> map) {
    final Object? rawProfile = map['profile'];
    if (rawProfile is Map) {
      return SharkMotoProfileResult(
        profile: SharkMotoProfile.fromMap(
          rawProfile.map(
            (Object? key, Object? value) =>
                MapEntry<Object?, Object?>(key, value),
          ),
        ),
      );
    }
    final SharkMotoProfile profile = SharkMotoProfile.fromMap(map);
    if (profile.kernelRelease.isNotEmpty || profile.bootHash.isNotEmpty) {
      return SharkMotoProfileResult(profile: profile);
    }
    return SharkMotoProfileResult(
      code: map['code'] == null ? null : '${map['code']}',
      message: map['message']?.toString(),
    );
  }
}

/// 一次 Shark-Moto 运行的结果。
class SharkMotoOutcome {
  const SharkMotoOutcome({
    required this.success,
    required this.exitCode,
    required this.output,
    required this.error,
  });

  final bool success;
  final int exitCode;
  final String output;
  final String error;
}

/// 原生给出的支持状态。
class SharkMotoStatus {
  const SharkMotoStatus({
    required this.supportedSeries,
    required this.runners,
    required this.cachedProfileRelease,
    required this.currentRelease,
    required this.supported,
  });

  final List<String> supportedSeries;
  final List<String> runners;
  final String cachedProfileRelease;
  final String currentRelease;
  final bool supported;

  static SharkMotoStatus fromMap(Map<Object?, Object?> map) {
    final List<String> series = _stringList(map['supportedSeries']);
    final String release = _str(map['currentRelease']);
    return SharkMotoStatus(
      supportedSeries: series,
      runners: _stringList(map['runners']),
      cachedProfileRelease: _str(map['cachedProfileRelease']),
      currentRelease: release,
      supported: (map['supported'] as bool?) ??
          (release.isNotEmpty &&
              series.any((String value) => release.startsWith(value))),
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'supportedSeries': supportedSeries,
    'runners': runners,
    'cachedProfileRelease': cachedProfileRelease,
    'currentRelease': currentRelease,
    'supported': supported,
  };

  static List<String> _stringList(Object? value) => value is List
      ? value.whereType<String>().toList()
      : <String>[];

  static String _str(Object? value) => value == null ? '' : '$value';
}
