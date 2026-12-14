import 'dart:async';

import 'package:Aisupass/common/widgets/app_setting_icon.dart';
import 'package:Aisupass/common/widgets/app_settings_section.dart';
import 'package:Aisupass/core/extensions/context_extensions.dart';
import 'package:Aisupass/core/routes/app_route.dart';
import 'package:Aisupass/features/escalation/domain/enums/escalation_mode.dart';
import 'package:Aisupass/features/escalation/domain/models/mode_recommendation.dart';
import 'package:Aisupass/features/escalation/presentation/providers/mode_recommendation_provider.dart';
import 'package:Aisupass/features/escalation/presentation/widgets/escalation_log_panel.dart';
import 'package:Aisupass/features/escalation/presentation/widgets/escalation_mode_dialog.dart';
import 'package:Aisupass/features/escalation/presentation/widgets/escalation_run_dialog.dart';
import 'package:Aisupass/features/escalation/presentation/widgets/kernel_profile_setting_row.dart';
import 'package:Aisupass/features/escalation/presentation/widgets/terminal_link_notice.dart';
import 'package:Aisupass/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:go_router/go_router.dart';

/// 手动提权页：一屏提权操作入口。
///
/// 终端与提权流程都在 `TerminalPage` 里执行，这一页只负责挑动作：点哪一项就把
/// 动作名带进终端页，由终端页发起并写屏，输出与结果都在那一屏上。
class ManualEscalationPage extends HookConsumerWidget {
  const ManualEscalationPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = context.l10n;
    final AsyncValue<List<ModeRecommendation>> recommendations = ref.watch(
      modeRecommendationsProvider,
    );
    final String? recommendedName = recommendations.whenOrNull(
      data: (List<ModeRecommendation> list) => list
          .where((ModeRecommendation r) => r.usable)
          .firstOrNull
          ?.mode.displayName,
    );
    final String recommendSubtitle = recommendations.when(
      data: (_) => recommendedName == null
          ? l10n.escalationRecommendNone
          : l10n.escalationRecommended(recommendedName),
      loading: () => l10n.escalationRecommendDetecting,
      error: (_, __) => l10n.escalationRecommendDetecting,
    );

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
      // vivo 有线 / UHIDRoot / Shark-Moto 已在手动页就地接好 provider，
      // 走统一的执行对话框；其余模式仍带动作名跳终端页。
      if (_runsInPlace(mode)) {
        await showEscalationRunDialog(context, mode);
        return;
      }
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
      body: Column(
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
                      subtitle: recommendSubtitle,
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
          const EscalationLogPanel(),
        ],
      ),
    );
  }
}

/// 这三条路线在手动页就地跑，不走终端页。
bool _runsInPlace(EscalationMode mode) => switch (mode) {
  EscalationMode.vivoWired ||
  EscalationMode.uhidRoot ||
  EscalationMode.sharkMoto => true,
  _ => false,
};

/// 模式 id 到终端页动作名的映射。
///
/// 终端页只认这五个动作；其余模式要么就地执行（[_runsInPlace]），
/// 要么映射不到就不把动作带进终端。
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
    this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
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
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 15.sp,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (subtitle != null && subtitle!.isNotEmpty)
                      Padding(
                        padding: EdgeInsets.only(top: 3.h),
                        child: Text(
                          subtitle!,
                          style: TextStyle(
                            fontSize: 12.sp,
                            color: context.colorScheme.primary,
                          ),
                        ),
                      ),
                  ],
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
