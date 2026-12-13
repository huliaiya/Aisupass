import 'package:Aisupass/common/widgets/app_glass.dart';
import 'package:Aisupass/core/extensions/context_extensions.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

/// 通用状态卡片：图标 + 标题 + 状态文案，右侧可选刷新按钮。
///
/// 激活态铺主题表面色（日间白、夜间深灰）并加主题色描边，
/// 未激活态退为淡中性底，一眼能分出状态。
class AppStatusCard extends HookWidget {
  const AppStatusCard({
    super.key,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.isActivated,
    this.isLoading = false,
    this.isRefreshing = false,
    this.onRefresh,
    this.footer,
  });

  final String title;

  /// 状态文案，如「已激活」「已激活（无线、有线）」。
  final String subtitle;

  final IconData icon;
  final bool isActivated;

  /// 检测中：图标与文案降级为中性，避免闪烁出错误状态。
  final bool isLoading;

  /// 刷新中：保留上一次的结果，只禁用刷新按钮。
  final bool isRefreshing;

  /// 重新检测该项状态；为 null 时不显示刷新按钮。
  final VoidCallback? onRefresh;

  /// 卡片底部的附加内容，与标题/状态同处一个卡片容器内。
  ///
  /// 用于「状态之外还带一个动作」的检测项（如 ADB 卡片的 shell 通道）。
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = context.colorScheme;
    final bool isDark = context.isDark;
    final bool highlight = isActivated && !isLoading;

    // 走 AppGlass 而不是自己铺 surface 色：不透明的白会把背景层整个挡掉，
    // 卡片看起来就是一张实心纸，与周围玻璃没有层次差别。
    return AppGlass(
      borderRadius: BorderRadius.circular(16.r),
      // 底色只用 surface：onSurface（浅色主题下是黑）压在暗色壁纸上会变成
      // 黑卡配黑字，和别处的白卡完全对不上。状态差异靠描边与文字色区分，
      // 不靠换底色，这样任何壁纸上所有卡片都一致。
      color: highlight
          ? null
          : colorScheme.surface.withValues(alpha: isDark ? 0.42 : 0.55),
      borderColor: highlight
          ? colorScheme.primary.withValues(alpha: isDark ? 0.42 : 0.28)
          : colorScheme.outline.withValues(alpha: isDark ? 0.24 : 0.12),
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: 76.h),
        child: Padding(
          padding: EdgeInsets.fromLTRB(14.w, 12.h, 6.w, 12.h),
          // 透明 Material 承载刷新按钮的水波纹，否则会被卡片底色盖住。
          child: Material(
            type: MaterialType.transparency,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Icon(
                      icon,
                      size: 26.sp,
                      color: highlight
                          ? colorScheme.primary
                          : colorScheme.onSurfaceVariant.withValues(
                              alpha: 0.62,
                            ),
                    ),
                    SizedBox(width: 12.w),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: <Widget>[
                          Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 15.sp,
                              fontWeight: FontWeight.w700,
                              height: 1.2,
                              color: colorScheme.onSurface.withValues(
                                alpha: 0.90,
                              ),
                            ),
                          ),
                          SizedBox(height: 3.h),
                          Text(
                            subtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12.sp,
                              fontWeight: FontWeight.w500,
                              height: 1.2,
                              color: highlight
                                  ? colorScheme.primary
                                  : colorScheme.onSurface.withValues(
                                      alpha: 0.56,
                                    ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (onRefresh != null) ...<Widget>[
                      SizedBox(width: 6.w),
                      _RefreshButton(
                        onPressed: isRefreshing ? null : onRefresh,
                        color: highlight
                            ? colorScheme.primary
                            : colorScheme.onSurfaceVariant.withValues(
                                alpha: 0.62,
                              ),
                        tooltip: context.l10n.refreshTooltip,
                      ),
                    ],
                  ],
                ),
                if (footer != null) ...<Widget>[
                  SizedBox(height: 10.h),
                  Padding(
                    // 右侧补回刷新按钮占掉的内边距，让底部内容与左侧图标对齐。
                    padding: EdgeInsets.only(right: 8.w),
                    child: footer!,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 卡片右下角的刷新按钮，检测中禁用并降低透明度。
class _RefreshButton extends HookWidget {
  const _RefreshButton({
    required this.onPressed,
    required this.color,
    required this.tooltip,
  });

  final VoidCallback? onPressed;
  final Color color;
  final String tooltip;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      onPressed: onPressed,
      tooltip: tooltip,
      icon: Icon(Icons.refresh_rounded, size: 18.sp),
      color: color,
      disabledColor: color.withValues(alpha: 0.32),
      padding: EdgeInsets.zero,
      visualDensity: VisualDensity.compact,
      constraints: BoxConstraints.tightFor(width: 32.w, height: 32.w),
    );
  }
}
