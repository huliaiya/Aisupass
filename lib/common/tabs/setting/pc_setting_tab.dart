import 'package:Aisupass/common/tabs/setting/about_setting_section.dart';
import 'package:Aisupass/common/tabs/setting/feature_wish_setting_row.dart';
import 'package:Aisupass/common/tabs/setting/glass_setting_section.dart';
import 'package:Aisupass/common/widgets/app_auto_retry_switch.dart';
import 'package:Aisupass/common/widgets/app_command_channel_switch.dart';
import 'package:Aisupass/common/widgets/app_language_switch.dart';
import 'package:Aisupass/common/widgets/app_settings_section.dart';
import 'package:Aisupass/common/widgets/app_theme_color_picker.dart';
import 'package:Aisupass/common/widgets/app_theme_mode_switch.dart';
import 'package:Aisupass/core/extensions/context_extensions.dart';
import 'package:Aisupass/features/ai/presentation/widgets/ai_config_entry.dart';
import 'package:Aisupass/features/coolapk/presentation/widgets/coolapk_account_setting_row.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

/// 桌面端设置内容。当前只有通用与外观两组，其余设置项等待业务接入。
///
/// 内容区限宽并居中，避免宽屏下设置行被拉成整屏宽；
/// 标题栏与左侧导航由 `DesktopPage` 提供，这里不要自带 Scaffold。
class PcSettingTab extends HookWidget {
  const PcSettingTab({super.key});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(28, 6, 28, 28),
          children: <Widget>[
            AppSettingsSection(
              title: context.l10n.settingsAiSection,

              children: const <Widget>[AiConfigEntry()],
            ),
            SizedBox(height: 20.h),
            AppSettingsSection(
              title: context.l10n.settingsCoolapkSection,
              children: const <Widget>[CoolapkAccountSettingRow()],
            ),
            SizedBox(height: 20.h),
            AppSettingsSection(
              title: context.l10n.settingsGeneralSection,
              children: <Widget>[
                const AppLanguageSwitch(),
                Divider(height: 1, indent: 62.w, endIndent: 16.w),
                const AppCommandChannelSwitch(),
                Divider(height: 1, indent: 62.w, endIndent: 16.w),
                const AppAutoRetrySwitch(),
                Divider(height: 1, indent: 62.w, endIndent: 16.w),
                const FeatureWishSettingRow(),
              ],
            ),
            SizedBox(height: 20.h),
            AppSettingsSection(
              title: context.l10n.settingsAppearanceSection,
              children: <Widget>[
                const AppThemeModeSwitch(),
                Divider(height: 1, indent: 62.w, endIndent: 16.w),
                const AppThemeColorPicker(),
              ],
            ),
            SizedBox(height: 20.h),
            AppSettingsSection(
              title: context.l10n.settingsGlassTitle,
              children: const <Widget>[GlassSettingSection()],
            ),
            SizedBox(height: 20.h),
            AppSettingsSection(
              title: context.l10n.settingsAboutSection,
              children: const <Widget>[AboutSettingSection()],
            ),
          ],
        ),
      ),
    );
  }
}
