import 'dart:io';

import 'package:Aisupass/core/storage/preferences_store.dart';
import 'package:Aisupass/core/storage/storage_providers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

/// 毛玻璃与背景的外观设置。
///
/// 模糊在纯色背景上是看不见的——模糊一块纯色得到的还是同一块纯色。所以这里
/// 不只是「玻璃参数」，还包含背景本身：没有内容的背景，再强的模糊也没有效果。
@immutable
class GlassSettings {
  const GlassSettings({
    this.blurSigma = 24,
    this.surfaceAlpha = 0.72,
    this.backgroundOpacity = 1,
    this.chatScrimAlpha = 0.55,
    this.backgroundPath,
  });

  /// 背景模糊半径；0 表示不模糊，直接透出背景。
  final double blurSigma;

  /// 玻璃表面的不透明度：越低越透，但文字对比度也越低。
  final double surfaceAlpha;

  /// 背景图自身的不透明度，用来把壁纸压淡以免盖过前景文字。
  final double backgroundOpacity;

  /// 对话页压在壁纸上、文字之下的遮罩不透明度。
  final double chatScrimAlpha;

  /// 自定义背景图的文件名（存在应用文档目录的 `glass/` 下）。
  /// 只存文件名不存绝对路径：iOS 的应用沙箱路径每次安装都会变。
  final String? backgroundPath;

  bool get hasCustomBackground =>
      backgroundPath != null && backgroundPath!.isNotEmpty;

  GlassSettings copyWith({
    double? blurSigma,
    double? surfaceAlpha,
    double? backgroundOpacity,
    double? chatScrimAlpha,
    String? backgroundPath,
    bool clearBackground = false,
  }) => GlassSettings(
    blurSigma: blurSigma ?? this.blurSigma,
    surfaceAlpha: surfaceAlpha ?? this.surfaceAlpha,
    backgroundOpacity: backgroundOpacity ?? this.backgroundOpacity,
    chatScrimAlpha: chatScrimAlpha ?? this.chatScrimAlpha,
    backgroundPath: clearBackground ? null : (backgroundPath ?? this.backgroundPath),
  );

  Map<String, Object?> toJson() => <String, Object?>{
    'blurSigma': blurSigma,
    'surfaceAlpha': surfaceAlpha,
    'backgroundOpacity': backgroundOpacity,
    'chatScrimAlpha': chatScrimAlpha,
    'backgroundPath': backgroundPath,
  };

  static GlassSettings fromJson(Map<String, dynamic> json) => GlassSettings(
    blurSigma: (json['blurSigma'] as num?)?.toDouble() ?? 24,
    // 老版本存过 0.45 这类过透的值，在复杂壁纸上文字完全读不清。
    // 读取时钳到下限，用户可以在设置里再往上调，但不会被旧值卡在不可读状态。
    surfaceAlpha: ((json['surfaceAlpha'] as num?)?.toDouble() ?? 0.72).clamp(0.5, 1),
    backgroundOpacity: (json['backgroundOpacity'] as num?)?.toDouble() ?? 1,
    // 旧配置没有这个键，给出可读的默认值；坏数据也不能把遮罩拉到全透明或全黑。
    chatScrimAlpha: ((json['chatScrimAlpha'] as num?)?.toDouble() ?? 0.55).clamp(0, 1),
    backgroundPath: json['backgroundPath'] as String?,
  );
}

/// 背景图的落盘位置。
///
/// 用户选中的图先复制进来再保存文件名：原图可能来自相册临时缓存，
/// 系统回收后路径就失效了。
Future<Directory> glassBackgroundDir() async {
  final Directory docs = await getApplicationDocumentsDirectory();
  final Directory dir = Directory('${docs.path}/glass');
  if (!await dir.exists()) await dir.create(recursive: true);
  return dir;
}

/// 解析出自定义背景图的绝对路径；文件不存在时返回 null。
///
/// 文件可能被用户在系统文件管理器里删掉，这时要退回默认背景而不是留一块空白。
Future<File?> resolveGlassBackground(String? name) async {
  if (name == null || name.isEmpty) return null;
  try {
    final Directory dir = await glassBackgroundDir();
    final File file = File('${dir.path}/$name');
    return await file.exists() ? file : null;
  } catch (_) {
    return null;
  }
}

class GlassSettingsNotifier extends Notifier<GlassSettings> {
  static const _key = 'glass_settings';

  @override
  GlassSettings build() {
    Future.microtask(_load);
    return const GlassSettings();
  }

  PreferencesStore get _store => ref.read(preferencesStoreProvider);

  Future<void> _load() async {
    try {
      final GlassSettings stored = await _store.read<GlassSettings>(
        _key,
        defaultValue: const GlassSettings(),
        fromJson: (json) => GlassSettings.fromJson(json as Map<String, dynamic>),
      );
      state = stored;
    } catch (_) {
      // 存储不可用时用默认值，不阻塞界面。
    }
  }

  Future<void> _persist() => _store.write<GlassSettings>(_key, state);

  Future<void> setBlurSigma(double value) async {
    state = state.copyWith(blurSigma: value);
    await _persist();
  }

  Future<void> setSurfaceAlpha(double value) async {
    state = state.copyWith(surfaceAlpha: value);
    await _persist();
  }

  Future<void> setBackgroundOpacity(double value) async {
    state = state.copyWith(backgroundOpacity: value);
    await _persist();
  }

  Future<void> setChatScrimAlpha(double value) async {
    state = state.copyWith(chatScrimAlpha: value);
    await _persist();
  }

  /// 保存一张新背景图；[source] 是用户选中的原文件。
  ///
  /// 复制而不是引用原路径：相册缓存与外部存储的临时授权都会失效。
  Future<void> setBackgroundImage(File source) async {
    final GlassSettings previous = state;
    final String? oldName = previous.hasCustomBackground
        ? previous.backgroundPath
        : null;
    final String extension = source.path.contains('.')
        ? source.path.substring(source.path.lastIndexOf('.'))
        : '.jpg';
    final String name = 'background$extension';
    Directory? dir;
    File? staged;
    File? backup;
    String? backupPath;
    bool committed = false;

    try {
      dir = await glassBackgroundDir();
      final File target = File('${dir.path}/$name');

      // copy 会先删同名目标；先落到临时名，失败时才能把旧图放回去。
      staged = File('${dir.path}/.background_staged$extension');
      await source.copy(staged.path);

      if (oldName != null) {
        final File old = File('${dir.path}/$oldName');
        if (await old.exists()) {
          backupPath = old.path;
          backup = File('${dir.path}/.background_backup$extension');
          await old.copy(backup.path);
        }
      }

      state = previous.copyWith(backgroundPath: name);
      await _persist();

      // rename 在同一目录内原子替换，正式名不会暴露写了一半的文件。
      await staged.rename(target.path);
      staged = null;

      if (backup != null) {
        await backup.delete();
        backup = null;
      }
      committed = true;
    } catch (_) {
      if (!committed) {
        state = previous;
        try {
          await _persist();
        } catch (_) {}
      }
      if (staged != null) {
        try {
          if (await staged.exists()) await staged.delete();
        } catch (_) {}
      }
      if (!committed && backup != null && backupPath != null) {
        try {
          if (await backup.exists()) await backup.rename(backupPath);
        } catch (_) {}
      }
      rethrow;
    }
  }

  Future<void> clearBackgroundImage() async {
    final GlassSettings previous = state;
    state = previous.copyWith(clearBackground: true);
    await _persist();

    if (previous.hasCustomBackground) {
      try {
        final Directory dir = await glassBackgroundDir();
        final File old = File('${dir.path}/${previous.backgroundPath}');
        if (await old.exists()) await old.delete();
      } catch (_) {
        // 删不掉也只是占一点空间，state 已经切回默认背景。
      }
    }
  }
}

final glassSettingsProvider =
    NotifierProvider<GlassSettingsNotifier, GlassSettings>(
      GlassSettingsNotifier.new,
    );
