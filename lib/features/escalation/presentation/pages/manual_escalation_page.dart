import 'dart:async';

import 'package:Aisupass/common/widgets/app_background.dart';
import 'package:Aisupass/common/widgets/app_setting_icon.dart';
import 'package:Aisupass/common/widgets/app_settings_section.dart';
import 'package:Aisupass/core/extensions/context_extensions.dart';
import 'package:Aisupass/core/routes/app_route.dart';
import 'package:Aisupass/features/escalation/domain/enums/escalation_mode.dart';
import 'package:Aisupass/features/escalation/presentation/widgets/escalation_mode_dialog.dart';
import 'package:Aisupass/features/escalation/presentation/widgets/kernel_profile_setting_row.dart';
import 'package:Aisupass/features/escalation/presentation/widgets/terminal_link_notice.dart';
import 'package:Aisupass/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:go_router/go_router.dart';

/// 手动提权页：一屏提权操作入口。
///
/// 终端与提权流程都在 `TerminalPage` 里执行，这一页只负责挑动作：点哪一项就把
/// 动作名带进终端页，由终端页发起并写屏，输出与结果都在那一屏上。
class ManualEscalationPage extends HookWidget {
  const ManualEscalationPage({super.key});

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = context.l10n;

    /// 带着动作跳终端页，动作在终端页首帧之后执行。
    void openTerminal(String action) {
      context.push(AppRoute.manualEscalationTerminalPath(action: action));
    }

    /// 选模式再进终端：终端页只认固定几个动作名，这里把模式 id 映射过去。
    Future<void> pickMode() async {
      final EscalationMode? mode = await showEscalationModeDialog(
        context,
        current: null,
      );
      if (mode == null || !context.mounted) return;
      final String? action = _terminalActionOf(mode);
      if (action == null) return;
      openTerminal(action);
    }

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: Text(l10n.escalationTitle),
        actions: <Widget>[
          // 不带动作用途：只是进终端看看、敲点命令。
          IconButton(
            tooltip: l10n.escalationTerminalEntry,
            onPressed: () => context.push(AppRoute.manualEscalationTerminal),
            icon: Icon(Icons.terminal_rounded, size: 20.r),
          ),
        ],
      ),
      body: Stack(
        children: <Widget>[
          const Positioned.fill(child: AppBackground()),
          Column(
            children: <Widget>[
              // 终端只跑在无线 ADB 上；没连上时在这里说明，并提供连接入口。
              const TerminalLinkNotice(),
              Expanded(
                child: ListView(
                  padding: EdgeInsets.fromLTRB(16.w, 12.h, 16.w, 24.h),
                  children: <Widget>[
                    AppSettingsSection(
                      title: l10n.escalationToolSection,
                      children: <Widget>[
                        _ActionRow(
                          icon: Icons.tune_rounded,
                          title: l10n.escalationModeEntry,
                          onTap: () => unawaited(pickMode()),
                        ),
                      ],
                    ),
                    SizedBox(height: 20.h),
                    AppSettingsSection(
                      title: l10n.escalationKernelSection,
                      children: const <Widget>[
                        // 内核表入口：为 GhostKey / GhostLock 生成内核参数，二级页面。
                        KernelProfileSettingRow(),
                      ],
                    ),
                    SizedBox(height: 20.h),
                    AppSettingsSection(
                      title: l10n.escalationHandoffSection,
                      children: <Widget>[
                        _ActionRow(
                          icon: Icons.verified_user_rounded,
                          title: l10n.escalationHandoffCurrent,
                          onTap: () => openTerminal('handoff'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// 模式 id 到终端页动作名的映射。
///
/// 终端页目前只认这五个动作；后三条路线还没接进来，弹窗里也不可选，
/// 映射不到就返回 `null`，不把未实现的动作带进终端。
String? _terminalActionOf(EscalationMode mode) => switch (mode) {
  EscalationMode.stellar => 'payload',
  EscalationMode.dirtyFragVr => 'dirtyFrag',
  EscalationMode.ghostKey => 'ghostKey',
  EscalationMode.ghostLock => 'ghostLock',
  EscalationMode.vivoWired ||
  EscalationMode.uhidRoot ||
  EscalationMode.sharkMoto => null,
};

/// 提权操作的一行：图标 + 标题 + 箭头，版式与设置页的入口行一致。
class _ActionRow extends StatelessWidget {
  const _ActionRow({
    required this.icon,
    required this.title,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    /* 水波纹画在最近的 Material 上；这层 Material 必须落在分组卡片的圆角裁剪
       之内，否则长按高亮会越过圆角、露出卡片外的方角。 */
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 14.h),
          child: Row(
            children: <Widget>[
              AppSettingIcon(icon: icon),
              SizedBox(width: 12.w),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: 15.sp,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              SizedBox(width: 8.w),
              Icon(
                Icons.chevron_right_rounded,
                size: 20.sp,
                color: context.colorScheme.onSurface.withValues(alpha: 0.72),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
