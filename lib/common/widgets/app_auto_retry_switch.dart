import 'package:Aisupass/common/widgets/app_setting_icon.dart';
import 'package:Aisupass/core/extensions/context_extensions.dart';
import 'package:Aisupass/core/providers/auto_retry_provider.dart';
import 'package:Aisupass/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

/// 对话自动重试设置项。
///
/// 模型请求偶发超时、网关 5xx、SSE 半途断开时，自动补发一次，
/// 用户不用手动点「重新生成」。默认开启，可在这里关掉。
class AppAutoRetrySwitch extends HookConsumerWidget {
  const AppAutoRetrySwitch({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = context.l10n;
    final ColorScheme colors = context.colorScheme;
    final bool enabled = ref.watch(autoRetryProvider);

    /* 水波纹宿主放在分组卡片圆角裁剪之内，否则长按高亮溢出成方角。 */
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () =>
            ref.read(autoRetryProvider.notifier).setEnabled(!enabled),
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 14.h),
          child: Row(
            children: <Widget>[
              const AppSettingIcon(icon: Icons.refresh_rounded),
              SizedBox(width: 12.w),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      l10n.settingsAutoRetryTitle,
                      style: context.textTheme.titleSmall?.copyWith(
                        fontSize: 15.sp,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    SizedBox(height: 2.h),
                    Text(
                      l10n.settingsAutoRetryDesc,
                      style: TextStyle(
                        fontSize: 11.sp,
                        height: 1.3,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(width: 8.w),
              Switch(
                value: enabled,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                onChanged: (bool value) =>
                    ref.read(autoRetryProvider.notifier).setEnabled(value),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
