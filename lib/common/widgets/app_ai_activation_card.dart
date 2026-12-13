import 'package:Aisupass/common/widgets/app_glass.dart';
import 'package:Aisupass/core/extensions/context_extensions.dart';
import 'package:Aisupass/core/themes/ai_activation_theme.dart';
import 'package:Aisupass/features/ai/domain/models/ai_activation_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

/// AI 激活状态卡片。
///
/// 已激活时用渐变描边包一层外发光，图标与标题同步走渐变；
/// 未配置时降级为中性底色，提示先去配置大模型；
/// 连不上时保持卡片可读但换警示色，把失败原因给出来，避免被误读成「配置丢了」。
class AppAiActivationCard extends HookWidget {
  const AppAiActivationCard({
    super.key,
    required this.status,
    this.isLoading = false,
  });

  final AiActivationStatus status;

  /// 检测中：先按中性态展示，避免把「还在检测」误读成「未激活」。
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = context.colorScheme;
    final bool isDark = context.isDark;
    final bool highlight = status.isActive && !isLoading;
    // 连不上的警示色比 error 柔一档：整卡着色太刺眼，只做底色与描边的暗示。
    final Color warnColor = colorScheme.error.withValues(
      alpha: isDark ? 0.16 : 0.10,
    );
    final Color warnBorder = colorScheme.error.withValues(
      alpha: isDark ? 0.45 : 0.35,
    );
    final bool unreachable =
        !isLoading && status.state == AiActivationState.unreachable;

    return Container(
      constraints: BoxConstraints(minHeight: 96.h),
      // 激活态靠 2 的 padding 露出外层渐变，形成描边。
      padding: highlight ? EdgeInsets.all(2.w) : EdgeInsets.zero,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16.r),
        gradient: highlight ? aiActivationGradient : null,
        color: highlight
            ? null
            : unreachable
            ? warnColor
            : colorScheme.onSurface.withValues(alpha: isDark ? 0.08 : 0.05),
        border: unreachable ? Border.all(color: warnBorder, width: 1.w) : null,
        boxShadow: highlight
            ? buildAiActivationGlowShadows(isDark: isDark)
            : null,
      ),
      // 内层走 AppGlass：铺不透明的 surface 色会把背景层完全挡住，
      // 这张卡就成了实心纸，与右侧状态卡的玻璃质感对不上。
      child: AppGlass(
        borderRadius: BorderRadius.circular(highlight ? 14.r : 16.r),
        borderWidth: 0,
        padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 12.h),
        child: Row(
          children: <Widget>[
            _buildIcon(context, highlight),
            SizedBox(width: 14.w),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  _buildText(
                    context,
                    context.l10n.aiTitle,
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    highlighted: highlight,
                    error: unreachable,
                  ),
                  SizedBox(height: 4.h),
                  _buildText(
                    context,
                    _statusLabel(context),
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    highlighted: highlight,
                    error: unreachable,
                  ),
                  if (unreachable && status.message.isNotEmpty) ...<Widget>[
                    SizedBox(height: 2.h),
                    Text(
                      status.message,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.sp,
                        height: 1.3,
                        color: colorScheme.error,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _statusLabel(BuildContext context) {
    if (isLoading) return context.l10n.statusDetecting;
    return switch (status.state) {
      AiActivationState.active => context.l10n.activated,
      AiActivationState.unreachable => context.l10n.aiStatusUnreachable,
      AiActivationState.notConfigured =>
        status.builtinKeyMissing
            ? context.l10n.aiStatusBuiltinKeyMissing
            : context.l10n.notActivated,
    };
  }

  Widget _buildIcon(
    BuildContext context,
    bool highlighted, {
    bool error = false,
  }) {
    final IconData icon = isLoading
        ? Icons.sync_rounded
        : status.isActive
        ? Icons.check_rounded
        : Icons.error_outline_rounded;

    if (!highlighted) {
      return Icon(
        icon,
        size: 40.sp,
        color: error
            ? context.colorScheme.error
            : context.colorScheme.onSurface.withValues(alpha: 0.42),
      );
    }

    return ShaderMask(
      blendMode: BlendMode.srcIn,
      shaderCallback: (Rect bounds) =>
          aiActivationGradient.createShader(bounds),
      child: Icon(icon, size: 40.sp, color: Colors.white),
    );
  }

  /// 激活态用渐变填充文字，未激活态退回中性色，连不上时标题与状态都染警示色。
  Widget _buildText(
    BuildContext context,
    String text, {
    required double fontSize,
    required FontWeight fontWeight,
    required bool highlighted,
    bool error = false,
  }) {
    final TextStyle style = TextStyle(
      fontSize: fontSize.sp,
      fontWeight: fontWeight,
      height: 1.2,
    );

    if (!highlighted) {
      return Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: style.copyWith(
          color: error
              ? context.colorScheme.error
              : context.colorScheme.onSurface.withValues(
                  alpha: fontWeight == FontWeight.w800 ? 0.86 : 0.58,
                ),
        ),
      );
    }

    return ShaderMask(
      blendMode: BlendMode.srcIn,
      shaderCallback: (Rect bounds) =>
          aiActivationGradient.createShader(bounds),
      child: Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: style.copyWith(color: Colors.white),
      ),
    );
  }
}
