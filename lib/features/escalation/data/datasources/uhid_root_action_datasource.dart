import 'dart:io';
import 'dart:typed_data';

import 'package:Aisupass/core/utils/payload_shell.dart';
import 'package:Aisupass/core/utils/su_shell.dart';
import 'package:Aisupass/generated/adb_shell.g.dart' as pigeon;
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

/// UHIDRoot 运行失败的原因码。
class UhidRootException implements Exception {
  const UhidRootException(this.code, {this.detail = ''});

  /// `assetMissing` / `noProfile` / `pushFailed` / `runFailed`。
  final String code;

  /// 设备侧原文，用于写屏。
  final String detail;

  @override
  String toString() => detail.isEmpty ? code : '$code: $detail';
}

/// UHIDRoot 一次运行的结果。
typedef UhidRootOutcome = ({
  int exitCode,
  String output,
  int durationMs,
  bool timedOut,
});

/// UHIDRoot 运行数据源。
///
/// 上游 `aapplle/uhidroot`（GPL-2.0）把攻击做成了一个 PIE 可执行文件，交接做成
/// 一个 shell 脚本，机型偏移放在 profile JSON 里。本类只负责把这三样推到设备
/// 并执行，不重写它的逻辑。
class UhidRootActionDatasource {
  const UhidRootActionDatasource({required this._exec});

  /// 带标准输入的一次性命令出口：`tool` 是 528KB 的二进制，只能走 `cat >`。
  final ShellExecWithStdin _exec;

  /// 设备侧工作目录，与 `late-load.sh` 里写死的路径一致。
  static const String deviceDir = '/data/local/tmp/uhidroot';

  /// 推送超时：`tool` 有 528KB，比普通命令放得宽。
  static const int pushTimeoutMs = 120000;

  /// 一次性短命令超时（mkdir / chmod / 校验）。
  static const int shortTimeoutMs = 15000;

  /// 运行超时：攻击与模块加载加起来，上游实测在两分钟内。
  static const int runTimeoutMs = 300000;

  /// 资产根目录。
  static const String assetRoot = 'escalation/uhidroot';

  /// 把 `tool` 与交接脚本解包到本机临时目录，返回两份本地路径。
  ///
  /// 每次运行都重解：上游可能随版本更新，留旧文件会让行为与资产不一致。
  /// 找不到资产抛 [UhidRootException]，不要在缺文件的情况下继续推。
  Future<({String toolPath, String stageScriptPath})> extract() async {
    final Directory dir = Directory(
      '${(await getTemporaryDirectory()).path}/uhidroot',
    );
    await dir.create(recursive: true);
    try {
      final ByteData tool = await rootBundle.load('assets/$assetRoot/tool');
      final ByteData stage = await rootBundle.load(
        'assets/$assetRoot/late-load.sh',
      );
      final File toolFile = File('${dir.path}/tool');
      final File stageFile = File('${dir.path}/late-load.sh');
      await toolFile.writeAsBytes(tool.buffer.asUint8List(), flush: true);
      await stageFile.writeAsBytes(stage.buffer.asUint8List(), flush: true);
      return (toolPath: toolFile.path, stageScriptPath: stageFile.path);
    } catch (_) {
      throw const UhidRootException('assetMissing');
    }
  }

  /// 按内核版本挑一份 ko 符号表并写到临时目录，返回本地路径。
  ///
  /// 只接受与本机内核完全同名的那份：符号地址跟内核构建绑定，拿别家的表去
  /// 重定位会写错内核内存。没有精确匹配时返回 `null`。
  Future<String?> writeSyms(String kernelRelease) async {
    if (kernelRelease.isEmpty) return null;
    final String? content = await _readAsset('kosyms/ko-syms-$kernelRelease.txt');
    if (content == null) return null;
    final Directory dir = Directory(
      '${(await getTemporaryDirectory()).path}/uhidroot',
    );
    await dir.create(recursive: true);
    final File file = File('${dir.path}/ko-syms.txt');
    await file.writeAsString(content, flush: true);
    return file.path;
  }

  /// 按内核版本挑一份 profile 并写到临时目录，返回本地路径。
  ///
  /// 两级：先查 `aapplle/` 内置标定档（键是完整 `uname -r`），没有再退到
  /// `wacom/` 的按大版本档案。两级都不命中返回 `null`——没有 profile 就跑不了。
  Future<String?> writeProfile(String kernelRelease) async {
    if (kernelRelease.isEmpty) return null;
    final String? content =
        await _builtinProfile(kernelRelease) ??
        await _readAsset('profiles/wacom/$kernelRelease.json');
    if (content == null) return null;
    final Directory dir = Directory(
      '${(await getTemporaryDirectory()).path}/uhidroot',
    );
    await dir.create(recursive: true);
    final File file = File('${dir.path}/profile.json');
    await file.writeAsString(content, flush: true);
    return file.path;
  }

  /// 内置标定档：`profiles/aapplle/index.json` 里的 `release` 精确匹配。
  Future<String?> _builtinProfile(String kernelRelease) async {
    final String? index = await _readAsset('profiles/aapplle/index.json');
    if (index == null) return null;
    final RegExp pattern = RegExp(
      r'"release"\s*:\s*"([^"]+)"[^}]*?"file"\s*:\s*"([^"]+)"',
    );
    for (final RegExpMatch match in pattern.allMatches(index)) {
      if (match.group(1) != kernelRelease) continue;
      final String name = match.group(2)!.split('/').last;
      return _readAsset('profiles/aapplle/$name');
    }
    return null;
  }

  Future<String?> _readAsset(String relative) async {
    try {
      return await rootBundle.loadString('assets/$assetRoot/$relative');
    } catch (_) {
      return null;
    }
  }

  /// 推四份文件到设备。
  ///
  /// 每次运行都覆盖：上游可能随版本更新，留旧文件会让行为与资产不一致。
  Future<void> push({
    required String toolPath,
    required String stageScriptPath,
    required String profilePath,
    required String symsPath,
  }) async {
    await _runChecked('mkdir -p ${PayloadShell.quote(deviceDir)}');
    await _pushFile(toolPath, 'tool');
    await _pushFile(stageScriptPath, 'late-load.sh');
    await _pushFile(profilePath, 'profile.json');
    await _pushFile(symsPath, 'ko-syms.txt');
  }

  /// 推一份本地文件到设备工作目录。
  Future<void> _pushFile(String localPath, String deviceName) async {
    final File file = File(localPath);
    if (!file.existsSync()) {
      throw const UhidRootException('assetMissing');
    }
    final List<int> bytes = await file.readAsBytes();
    if (bytes.isEmpty) throw const UhidRootException('assetMissing');
    final String devicePath = '$deviceDir/$deviceName';
    final pigeon.ShellExecResult written = await _exec(
      'cat > ${PayloadShell.quote(devicePath)}',
      pushTimeoutMs,
      Uint8List.fromList(bytes),
    );
    if (written.exitCode != 0) {
      throw UhidRootException('pushFailed', detail: _detailOf(written));
    }
    await _runChecked('chmod 755 ${PayloadShell.quote(devicePath)}');
  }

  /// 校验四份文件都在且非空；缺一个就不往下走。
  Future<void> verifyPushed() =>
      _runChecked('cd ${PayloadShell.quote(deviceDir)} && '
          'test -s tool && test -s late-load.sh && '
          'test -s profile.json && test -s ko-syms.txt');

  /// 执行一次 UHIDRoot。
  ///
  /// [ksudPath] 是用户选中管理器的 ksud 路径；为空时脚本自己按包名扫。
  Future<UhidRootOutcome> run({
    required String managerPackage,
    required String ksudPath,
  }) async {
    final Stopwatch watch = Stopwatch()..start();
    final pigeon.ShellExecResult result = await _exec(
      _runCommand(managerPackage: managerPackage, ksudPath: ksudPath),
      runTimeoutMs,
      null,
    );
    watch.stop();
    return (
      exitCode: result.exitCode,
      output: _mergeOutput(result),
      durationMs: watch.elapsedMilliseconds,
      timedOut: result.timedOut,
    );
  }

  /// 拼出「落盘校验 + 攻击 + 交接」的整条命令。
  ///
  /// 参数顺序照上游验证过的写法：显式传 `--kmi` 会让管理器卡在启动页，所以
  /// 只传 `--allow-shell` 由脚本自己决定。
  String _runCommand({required String managerPackage, required String ksudPath}) {
    final String dir = PayloadShell.quote(deviceDir);
    final StringBuffer buffer = StringBuffer()
      ..write('cd $dir')
      ..write(' && chmod 755 tool late-load.sh')
      ..write(' && export MGR_PKG=${PayloadShell.quote(managerPackage)}')
      ..write(' && export OUT=$dir/late-load.txt');
    if (ksudPath.isNotEmpty) {
      buffer.write(' && export YH_KSUD_PATH=${PayloadShell.quote(ksudPath)}');
    }
    buffer
      ..write(' && ./tool --mode=real_cred --profile $dir/profile.json')
      ..write(' --syms $dir/ko-syms.txt')
      ..write(' --ksu --ksu-manager ${PayloadShell.quote(managerPackage)}')
      ..write(' && sh $dir/late-load.sh');
    return buffer.toString();
  }

  /// 一次性短命令；失败即抛，不在半成品状态上继续。
  Future<void> _runChecked(String command) async {
    final pigeon.ShellExecResult result = await _exec(
      command,
      shortTimeoutMs,
      null,
    );
    if (result.exitCode != 0) {
      throw UhidRootException('pushFailed', detail: _detailOf(result));
    }
  }

  /// 两路输出合并：上游脚本把日志同时写 stdout 与 late-load.txt，两路都要。
  static String _mergeOutput(pigeon.ShellExecResult result) {
    final String out = result.stdout;
    final String err = result.stderr;
    if (err.trim().isEmpty) return out;
    if (out.isEmpty) return err;
    return '$out\n$err';
  }

  /// 设备侧报错原文：stderr 优先，其次 stdout，都空时给退出码。
  static String _detailOf(pigeon.ShellExecResult result) {
    final String stderr = result.stderr.trim();
    if (stderr.isNotEmpty) return stderr;
    final String stdout = result.stdout.trim();
    if (stdout.isNotEmpty) return stdout;
    return 'exit ${result.exitCode}';
  }
}
