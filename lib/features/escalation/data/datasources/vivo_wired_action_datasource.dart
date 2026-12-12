import 'dart:convert';
import 'dart:io';

import 'package:Aisupass/features/escalation/data/datasources/vivo_wired_channel.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

/// vivo / iQOO 有线提权的失败原因。
class VivoWiredException implements Exception {
  const VivoWiredException(this.code, {this.detail = ''});

  /// `noDevice` / `noPermission` / `assetMissing` / `pushFailed` / `runFailed`。
  final String code;
  final String detail;

  @override
  String toString() => detail.isEmpty ? code : '$code: $detail';
}

/// 一次有线提权的阶段。
///
/// 与上游的 13 阶段对应，但只保留用户看得懂、也影响判定的那几个：连接、推送、
/// 执行、激活。中间的下载/重连/等开机在上游是为 OTA 场景准备的，这里不需要。
enum VivoWiredStage {
  connecting('连接目标设备'),
  pushing('推送载荷'),
  executing('执行载荷'),
  activating('激活 KernelSU'),
  done('完成'),
  failed('失败');

  const VivoWiredStage(this.label);

  final String label;
}

/// 一次运行的进度快照。
typedef VivoWiredProgress = ({VivoWiredStage stage, String log});

/// 一次运行的结果。
typedef VivoWiredOutcome = ({
  bool success,
  int exitCode,
  String output,
  int durationMs,
});

/// vivo / iQOO 有线提权编排。
///
/// 上游这条路线不依赖 ADB server：应用直接通过 USB 端点说 ADB 协议，在目标机
/// 上跑 shell。载荷是 `libbs.so`（`role=payload-vivo`），以 `LD_PRELOAD` 方式
/// 注入 `id`；拿到临时 root 后用 `yhroot_ksu_activate.sh` 把 KernelSU 装上去。
class VivoWiredActionDatasource {
  const VivoWiredActionDatasource({
    required this._channel,
    required this._bundle,
  });

  final VivoWiredChannel _channel;
  final AssetBundle _bundle;

  /// 设备侧工作目录。与激活脚本里的默认 `YHROOT_TMP_ROOT` 一致。
  static const String deviceDir = '/data/local/tmp';

  /// 载荷落点。
  static const String preloadPath = '$deviceDir/preload.so';

  /// 激活脚本落点。
  static const String activatePath = '$deviceDir/yhroot_ksu_activate.sh';

  /// 安全设置脚本落点。
  static const String safetyPath = '$deviceDir/yh_safety.sh';

  static const String assetRoot = 'escalation/vivo_wired';

  /// 列出可用的目标设备。
  Future<List<WiredDeviceInfo>> listDevices() => _channel.listDevices();

  /// 申请 USB 权限。
  Future<bool> requestPermission(int deviceId) =>
      _channel.requestPermission(deviceId);

  /// 跑一次有线提权。
  ///
  /// [onProgress] 每推进一步回调一次，用于写屏。[ksudPath] 是选中管理器的
  /// ksud；为空时激活脚本会自己按包名扫。
  Future<VivoWiredOutcome> run({
    required int deviceId,
    required String managerPackage,
    required String ksudPath,
    void Function(VivoWiredProgress)? onProgress,
  }) async {
    final Stopwatch watch = Stopwatch()..start();
    void report(VivoWiredStage stage, String log) =>
        onProgress?.call((stage: stage, log: log));

    try {
      report(VivoWiredStage.connecting, '检查目标设备…');
      final List<WiredDeviceInfo> devices = await _channel.listDevices();
      final WiredDeviceInfo? target = devices
          .where((WiredDeviceInfo d) => d.deviceId == deviceId)
          .firstOrNull;
      if (target == null) {
        throw const VivoWiredException('noDevice');
      }
      if (!target.hasPermission) {
        report(VivoWiredStage.connecting, '申请 USB 权限…');
        final bool granted = await _channel.requestPermission(deviceId);
        if (!granted) throw const VivoWiredException('noPermission');
      }
      report(VivoWiredStage.connecting, '已连上 ${target.label}');

      report(VivoWiredStage.pushing, '推送载荷…');
      final String preloadLocal = await _extract('libbs.so', 'libbs.so');
      final String activateLocal = await _extract(
        'yhroot_ksu_activate.sh',
        'yhroot_ksu_activate.sh',
      );
      final String safetyLocal = await _extract(
        'yh_safety.sh',
        'yh_safety.sh',
      );

      // 载荷与脚本都走 base64：USB 链路的 shell 读 stdin 不稳，纯文本最可靠。
      await _push(deviceId, preloadLocal, preloadPath);
      await _push(deviceId, activateLocal, activatePath);
      await _push(deviceId, safetyLocal, safetyPath);

      report(VivoWiredStage.executing, '执行载荷…');
      final WiredShellResult executed = await _channel.runShell(
        deviceId: deviceId,
        command: _preloadCommand(),
      );
      if (executed.exitCode != 0) {
        watch.stop();
        return (
          success: false,
          exitCode: executed.exitCode,
          output: executed.output,
          durationMs: watch.elapsedMilliseconds,
        );
      }

      report(VivoWiredStage.activating, '激活 KernelSU…');
      final WiredShellResult activated = await _channel.runShell(
        deviceId: deviceId,
        command: _activateCommand(
          managerPackage: managerPackage,
          ksudPath: ksudPath,
        ),
        timeoutMs: 180000,
      );
      watch.stop();
      report(
        activated.exitCode == 0 ? VivoWiredStage.done : VivoWiredStage.failed,
        activated.exitCode == 0 ? '完成' : '激活失败',
      );
      return (
        success: activated.exitCode == 0,
        exitCode: activated.exitCode,
        output: '${executed.output}\n${activated.output}',
        durationMs: watch.elapsedMilliseconds,
      );
    } on VivoWiredException {
      watch.stop();
      rethrow;
    } catch (error) {
      watch.stop();
      throw VivoWiredException('runFailed', detail: '$error');
    }
  }

  /// 用 `LD_PRELOAD` 把载荷挂到 `id` 上；输出里出现 `uid=0` 才算拿到临时 root。
  ///
  /// 这段与上游 `oe3.s()` 的兜底写法一致：载荷路径固定，命令里不留占位符。
  String _preloadCommand() =>
      'chmod 755 $preloadPath && '
      'LD_PRELOAD=$preloadPath /system/bin/id';

  /// 跑激活脚本。
  ///
  /// 必须把 ksud 与包名显式传进去：脚本自己不猜管理器，拿不到就直接退 1。
  String _activateCommand({
    required String managerPackage,
    required String ksudPath,
  }) {
    final StringBuffer buffer = StringBuffer()
      ..write('chmod 755 $activatePath $safetyPath')
      ..write(' && export YHROOT_KSU_PACKAGE=')
      ..write(_quote(managerPackage))
      ..write(' && export YHROOT_KSUD=')
      ..write(_quote(ksudPath))
      ..write(' && export YHROOT_SAFETY_SCRIPT=$safetyPath')
      ..write(' && sh $activatePath');
    return buffer.toString();
  }

  /// 把本地文件按 base64 推到设备。
  ///
  /// 载荷 176KB，直接 `cat >` 在这条链路上会截断，base64 走纯文本没有这个风险。
  Future<void> _push(int deviceId, String localPath, String remotePath) async {
    final File file = File(localPath);
    if (!file.existsSync()) throw const VivoWiredException('assetMissing');
    final List<int> bytes = await file.readAsBytes();
    if (bytes.isEmpty) throw const VivoWiredException('assetMissing');
    final String encoded = base64Encode(bytes);
    // 分块追加：单条命令塞 240KB base64 会撞上 shell 的参数长度上限。
    const int chunkSize = 60000;
    final List<String> chunks = <String>[];
    for (int offset = 0; offset < encoded.length; offset += chunkSize) {
      chunks.add(
        encoded.substring(
          offset,
          (offset + chunkSize).clamp(0, encoded.length),
        ),
      );
    }
    await _channel.runShell(deviceId: deviceId, command: ': > $remotePath');
    for (final String chunk in chunks) {
      final WiredShellResult result = await _channel.runShell(
        deviceId: deviceId,
        command: "printf '%s' '$chunk' | base64 -d >> $remotePath",
      );
      if (result.exitCode != 0) {
        throw VivoWiredException('pushFailed', detail: result.output);
      }
    }
  }

  /// 把资产解包到本机临时目录，返回路径。
  Future<String> _extract(String assetName, String fileName) async {
    final Directory dir = Directory(
      '${(await getTemporaryDirectory()).path}/vivo_wired',
    );
    await dir.create(recursive: true);
    final File target = File('${dir.path}/$fileName');
    try {
      final ByteData data = await _bundle.load('assets/$assetRoot/$assetName');
      await target.writeAsBytes(data.buffer.asUint8List(), flush: true);
      return target.path;
    } catch (_) {
      throw const VivoWiredException('assetMissing');
    }
  }

  static String _quote(String value) => "'${value.replaceAll("'", "'\\''")}'";
}
