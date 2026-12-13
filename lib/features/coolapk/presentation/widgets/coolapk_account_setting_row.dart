import 'package:Aisupass/common/widgets/app_glass_dialog.dart';
import 'package:Aisupass/common/widgets/app_setting_icon.dart';
import 'package:Aisupass/common/widgets/toast.dart';
import 'package:Aisupass/core/extensions/context_extensions.dart';
import 'package:Aisupass/core/routes/app_route.dart';
import 'package:Aisupass/core/themes/app_colors.dart';
import 'package:Aisupass/core/utils/platform.dart';
import 'package:Aisupass/features/coolapk/domain/models/coolapk_auth_state.dart';
import 'package:Aisupass/features/coolapk/presentation/providers/coolapk_auth_action_provider.dart';
import 'package:Aisupass/features/coolapk/presentation/providers/coolapk_auth_query_provider.dart';
import 'package:Aisupass/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

/// 设置页的酷安账号入口。
///
/// 登录本身还是那个 WebView 页面（[AppRoute.coolapkLogin]），这里只负责
/// 把它从「工具失败后才出现的卡片」搬到设置里，让用户想登录时随时能进。
/// 对话内的登录卡片仍然保留：两条入口指向同一个页面、同一份登录态。
///
/// 右侧按钮随状态切换：未登录是「登录」，已登录是「退出」，不必再进页面
/// 找那个 Cookie 按钮。
class CoolapkAccountSettingRow extends HookConsumerWidget {
  const CoolapkAccountSettingRow({super.key});

  /// 行内可用宽度低于该值时把按钮换到说明下方。
  static const double _stackedBreakpoint = 400;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = context.l10n;
    final ColorScheme colors = context.colorScheme;
    final bool android = isAndroidPlatform;

    final AsyncValue<CoolapkAuthState> auth = ref.watch(coolapkAuthProvider);
    final CoolapkAuthState? state = auth.value;
    final bool loggedIn = state?.isLoggedIn ?? false;
    // 首次进设置页时还没读到本地会话，给一句「读取中」而不是直接说未登录。
    final bool reading = state == null && auth.isLoading;

    final String subtitle;
    if (reading) {
      subtitle = l10n.settingsCoolapkAccountDescLoading;
    } else if (!loggedIn) {
      subtitle = l10n.settingsCoolapkAccountDescGuest;
    } else {
      final String name = (state?.username ?? '').trim();
      subtitle = name.isEmpty
          ? l10n.settingsCoolapkAccountSignedIn
          : l10n.settingsCoolapkAccountSignedInAs(name);
    }

    /// 桌面端没有 WebView，抓不到登录会话，只能去 Android 上登录。
    void openLogin() {
      if (!android) {
        ToastMessage.show(l10n.settingsCoolapkDesktopUnsupported);
        return;
      }
      context.push(AppRoute.coolapkLogin);
    }

    Future<void> logout() async {
      final bool? confirmed = await showDialog<bool>(
        context: context,
        builder: (BuildContext dialogContext) => AppGlassDialog(
          title: Text(l10n.settingsCoolapkAccountLogout),
          content: Text(l10n.settingsCoolapkAccountLogoutConfirm),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(l10n.aiCancel),
            ),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(l10n.aiDelete),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
      await ref.read(coolapkAuthActionsProvider).logout();
      ToastMessage.success(l10n.settingsCoolapkAccountLoggedOut);
    }

    final Widget info = Row(
      children: <Widget>[
        AppSettingIcon(icon: Icons.forum_rounded, color: AppColors.coolapk),
        SizedBox(width: 12.w),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Text(
                    l10n.settingsCoolapkAccountTitle,
                    style: context.textTheme.titleSmall?.copyWith(
                      fontSize: 15.sp,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (loggedIn) ...<Widget>[
                    SizedBox(width: 6.w),
                    Container(
                      padding: EdgeInsets.symmetric(
                        horizontal: 6.w,
                        vertical: 1.5.h,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.coolapk.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(6.r),
                      ),
                      child: Text(
                        l10n.settingsCoolapkAccountSignedIn,
                        style: TextStyle(
                          fontSize: 9.5.sp,
                          height: 1.2,
                          fontWeight: FontWeight.w600,
                          color: AppColors.coolapk,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              SizedBox(height: 2.h),
              Text(
                subtitle,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11.sp,
                  height: 1.3,
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ],
    );

    final Widget control = loggedIn
        ? OutlinedButton(
            onPressed: logout,
            style: OutlinedButton.styleFrom(
              visualDensity: VisualDensity.compact,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 6.h),
              textStyle: TextStyle(
                fontSize: 12.sp,
                fontWeight: FontWeight.w600,
              ),
            ),
            child: Text(l10n.settingsCoolapkAccountLogout),
          )
        : FilledButton(
            onPressed: reading ? null : openLogin,
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.coolapk,
              foregroundColor: AppColors.onCoolapk,
              visualDensity: VisualDensity.compact,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 6.h),
              textStyle: TextStyle(
                fontSize: 12.sp,
                fontWeight: FontWeight.w600,
              ),
            ),
            child: Text(l10n.settingsCoolapkAccountLogin),
          );

    /* 水波纹宿主放在分组卡片圆角裁剪之内，否则长按高亮溢出成方角。 */
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: openLogin,
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 14.h),
          child: LayoutBuilder(
            builder: (BuildContext context, BoxConstraints constraints) {
              if (constraints.maxWidth < _stackedBreakpoint) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    info,
                    SizedBox(height: 10.h),
                    Align(alignment: Alignment.centerRight, child: control),
                  ],
                );
              }
              return Row(
                children: <Widget>[
                  Expanded(child: info),
                  SizedBox(width: 8.w),
                  control,
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
