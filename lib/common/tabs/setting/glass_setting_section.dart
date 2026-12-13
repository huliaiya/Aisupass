import 'dart:io';

import 'package:Aisupass/common/widgets/app_glass.dart';
import 'package:Aisupass/common/widgets/app_setting_icon.dart';
import 'package:Aisupass/common/widgets/toast.dart';
import 'package:Aisupass/core/extensions/context_extensions.dart';
import 'package:Aisupass/core/providers/glass_settings_provider.dart';
import 'package:Aisupass/l10n/app_localizations.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

/// 设置页「背景与玻璃」分组：自定义背景图 + 三档玻璃参数。
///
/// 三个滑块都直接写回 provider，不落地本地草稿：用户拖动时要能立刻看到页面
/// 背后的毛玻璃跟着变，攒一次再提交就没有预览了。
class GlassSettingSection extends HookConsumerWidget {
  const GlassSettingSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = context.l10n;
    final GlassSettings settings = ref.watch(glassSettingsProvider);
    final GlassSettingsNotifier notifier = ref.read(
      glassSettingsProvider.notifier,
    );

    Future<void> pickImage() async {
      // 取消选择、无相册权限都会从这里抛出；设置页不该因为一次选图报错。
      try {
        final FilePickerResult? result = await FilePicker.pickFiles(
          type: FileType.image,
        );
        final String? path = result?.files.single.path;
        if (path == null) return;
        await notifier.setBackgroundImage(File(path));
      } catch (_) {
        // 选图或写盘失败必须让用户看见，静默 catch 会表现成点了没反应。
        ToastMessage.error(l10n.glassBackgroundFailed);
      }
    }

    Future<void> openBackgroundSheet() async {
      final String? action = await _showBackgroundSheet(context, settings);
      if (action == null) return;
      if (action == 'pick') {
        await pickImage();
      } else {
        await notifier.clearBackgroundImage();
      }
    }

    final String backgroundValue = settings.hasCustomBackground
        ? settings.backgroundPath!
        : l10n.settingsGlassBackgroundNone;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: openBackgroundSheet,
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 14.h),
              child: Row(
                children: <Widget>[
                  const AppSettingIcon(icon: Icons.image_outlined),
                  SizedBox(width: 12.w),
                  Expanded(
                    child: Text(
                      l10n.settingsGlassBackgroundImage,
                      style: TextStyle(
                        fontSize: 15.sp,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  SizedBox(width: 8.w),
                  ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: 160.w),
                    child: Text(
                      backgroundValue,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.end,
                      style: TextStyle(
                        fontSize: 12.5.sp,
                        color: context.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  SizedBox(width: 4.w),
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 20.sp,
                    color: context.colorScheme.onSurface.withValues(alpha: 0.72),
                  ),
                ],
              ),
            ),
          ),
        ),
        const _SectionDivider(),
        _GlassSlider(
          icon: Icons.blur_on_rounded,
          title: l10n.settingsGlassBlur,
          value: settings.blurSigma,
          min: 0,
          max: 40,
          divisions: 40,
          valueLabel:
              '${settings.blurSigma.round()} · ${_blurStrengthLabel(settings.blurSigma, l10n)}',
          onChanged: notifier.setBlurSigma,
        ),
        const _SectionDivider(),
        _GlassSlider(
          icon: Icons.opacity_rounded,
          title: l10n.settingsGlassSurfaceAlpha,
          value: settings.surfaceAlpha,
          min: 0.5,
          max: 0.95,
          divisions: 45,
          valueLabel: '${(settings.surfaceAlpha * 100).round()}%',
          onChanged: notifier.setSurfaceAlpha,
        ),
        const _SectionDivider(),
        // 背景图透明度对纯色背景没有意义，没有自定义图时整行置灰。
        _GlassSlider(
          icon: Icons.wallpaper_rounded,
          title: l10n.settingsGlassBgOpacity,
          value: settings.backgroundOpacity,
          min: 0,
          max: 1,
          divisions: 100,
          valueLabel: '${(settings.backgroundOpacity * 100).round()}%',
          enabled: settings.hasCustomBackground,
          onChanged: notifier.setBackgroundOpacity,
        ),
        const _SectionDivider(),
        _GlassSlider(
          icon: Icons.contrast_rounded,
          title: l10n.settingsGlassChatScrim,
          value: settings.chatScrimAlpha,
          min: 0,
          max: 1,
          divisions: 100,
          valueLabel: '${(settings.chatScrimAlpha * 100).round()}%',
          onChanged: notifier.setChatScrimAlpha,
        ),
      ],
    );
  }

  /// 模糊档位只做粗读：具体数值留在左侧，这里给一个「看起来有多糊」的判断。
  String _blurStrengthLabel(double sigma, AppLocalizations l10n) {
    if (sigma <= 0) return l10n.glassBlurOff;
    if (sigma <= 12) return l10n.glassBlurWeak;
    if (sigma <= 26) return l10n.glassBlurMedium;
    return l10n.glassBlurStrong;
  }

  Future<String?> _showBackgroundSheet(
    BuildContext context,
    GlassSettings settings,
  ) {
    return showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (BuildContext sheetContext) {
        final AppLocalizations l10n = sheetContext.l10n;
        return AppGlass(
          borderRadius: BorderRadius.vertical(top: Radius.circular(22.r)),
          child: Material(
            color: Colors.transparent,
            child: SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  SizedBox(height: 16.h),
                  _SheetAction(
                    icon: Icons.photo_library_outlined,
                    title: l10n.settingsGlassBackgroundPick,
                    onTap: () => Navigator.of(sheetContext).pop('pick'),
                  ),
                  if (settings.hasCustomBackground)
                    _SheetAction(
                      icon: Icons.delete_outline_rounded,
                      title: l10n.settingsGlassBackgroundClear,
                      color: sheetContext.colorScheme.error,
                      onTap: () => Navigator.of(sheetContext).pop('clear'),
                    ),
                  SizedBox(height: 12.h),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// 单个参数滑块：标题行 + 滑轨。数值与标题同一行，拖动时不会跳行。
class _GlassSlider extends StatelessWidget {
  const _GlassSlider({
    required this.icon,
    required this.title,
    required this.value,
    required this.min,
    required this.max,
    required this.divisions,
    required this.valueLabel,
    required this.onChanged,
    this.enabled = true,
  });

  final IconData icon;
  final String title;
  final double value;
  final double min;
  final double max;
  final int divisions;
  final String valueLabel;
  final ValueChanged<double> onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = context.colorScheme;
    final double opacity = enabled ? 1 : 0.4;

    return Opacity(
      opacity: opacity,
      child: Padding(
        padding: EdgeInsets.fromLTRB(16.w, 14.h, 16.w, 4.h),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                AppSettingIcon(icon: icon),
                SizedBox(width: 12.w),
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15.sp,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                SizedBox(width: 8.w),
                Text(
                  valueLabel,
                  style: TextStyle(
                    fontSize: 12.5.sp,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: 3,
                overlayShape: SliderComponentShape.noOverlay,
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 8),
              ),
              child: Slider(
                value: value.clamp(min, max),
                min: min,
                max: max,
                divisions: divisions,
                onChanged: enabled ? onChanged : null,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 弹层里的单条动作。
class _SheetAction extends StatelessWidget {
  const _SheetAction({
    required this.icon,
    required this.title,
    required this.onTap,
    this.color,
  });

  final IconData icon;
  final String title;
  final VoidCallback onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final Color tint = color ?? context.colorScheme.onSurface;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: 20.w, vertical: 14.h),
          child: Row(
            children: <Widget>[
              Icon(icon, size: 20.sp, color: tint),
              SizedBox(width: 12.w),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: 15.sp,
                    fontWeight: FontWeight.w600,
                    color: tint,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionDivider extends StatelessWidget {
  const _SectionDivider();

  @override
  Widget build(BuildContext context) => Divider(
    height: 1,
    indent: 62.w,
    endIndent: 16.w,
    color: context.colorScheme.outlineVariant.withValues(alpha: 0.5),
  );
}
