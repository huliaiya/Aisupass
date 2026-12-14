import 'dart:io';

import 'package:file_picker/file_picker.dart';

import 'package:Aisupass/features/escalation/data/datasources/shark_moto_channel.dart';

/// boot.img 解析失败的原因。
class SharkMotoException implements Exception {
  const SharkMotoException(this.code, {this.detail = ''});

  final String code;
  final String detail;

  @override
  String toString() => detail.isEmpty ? code : '$code: $detail';
}

/// Shark-Moto 的设备侧编排：选 boot.img、推导 profile、跑加载。
class SharkMotoActionDatasource {
  const SharkMotoActionDatasource({required this.channel});

  final SharkMotoChannel channel;

  /// boot.img 允许的扩展名；Android 上 MIME 过滤会退化成任意文件，选中后按文件名再判一次。
  static const Set<String> bootExtensions = <String>{'img', 'bin'};

  /// 弹出系统文件选择器，返回用户选中的 boot.img；取消返回 null。
  Future<File?> pickBootImage() async {
    final FilePickerResult? picked = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: bootExtensions.toList(),
      withData: false,
    );
    final String? path = picked?.files.firstOrNull?.path;
    if (path == null) return null;
    final String lower = path.toLowerCase();
    final int dot = lower.lastIndexOf('.');
    if (dot < 0 || !bootExtensions.contains(lower.substring(dot + 1))) {
      throw const SharkMotoException('unsupportedBoot');
    }
    final File file = File(path);
    if (!file.existsSync() || file.lengthSync() == 0) {
      throw const SharkMotoException('emptyBoot');
    }
    return file;
  }

  /// 用选中的 boot.img 推导 13 字段 profile。
  Future<SharkMotoProfileResult> buildProfileFromBoot(File boot) async {
    if (!boot.existsSync() || boot.lengthSync() == 0) {
      throw const SharkMotoException('emptyBoot');
    }
    return channel.buildProfile(bootPath: boot.path);
  }

  /// 跑一次提权。
  Future<SharkMotoOutcome> run({
    required String managerPackage,
    required String ksudPath,
    required String kernelRelease,
  }) =>
      channel.run(
        managerPackage: managerPackage,
        ksudPath: ksudPath,
        kernelRelease: kernelRelease,
      );

  /// 查询支持状态。
  Future<SharkMotoStatus> status() => channel.status();
}
