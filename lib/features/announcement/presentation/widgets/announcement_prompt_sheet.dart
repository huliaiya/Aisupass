import 'package:Aisupass/common/widgets/app_glass.dart';
import 'package:Aisupass/core/extensions/context_extensions.dart';
import 'package:Aisupass/core/utils/platform.dart';
import 'package:Aisupass/features/announcement/domain/models/announcement.dart';
import 'package:Aisupass/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

/// 展示公告底部弹层，等用户关闭后返回。
Future<void> showAnnouncementPrompt(
  BuildContext context, {
  required Announcement announcement,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  // 自带的拖拽把手画在 sheet 的 Material 之上，底透明后它会悬在模糊层外面，
  // 所以关掉，改成和其他弹层一样在玻璃内部画一条。
  showDragHandle: false,
  backgroundColor: Colors.transparent,
  builder: (BuildContext sheetContext) =>
      _AnnouncementSheet(announcement: announcement),
);

class _AnnouncementSheet extends HookWidget {
  const _AnnouncementSheet({required this.announcement});

  final Announcement announcement;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = context.l10n;
    final ColorScheme scheme = context.colorScheme;
    final bool isDesktop = isDesktopPlatform;
    final double radius = isDesktop ? 16 : 22.r;

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.6,
      ),
      // SafeArea 放在玻璃里面：路由背景已经透明，SafeArea 若在外面，
      // 底部安全区会留一条没有玻璃的空白，透出下层页面。
      child: AppGlass(
        borderRadius: BorderRadius.vertical(top: Radius.circular(radius)),
        // 公告内容较长，跟随全局表面不透明度以保持所有玻璃卡一致。
        color: scheme.surface.withValues(alpha: 0.72),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(20.w, 4.h, 20.w, 16.h),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Center(
                  child: Container(
                    width: 36.w,
                    height: 4.h,
                    decoration: BoxDecoration(
                      color: scheme.onSurfaceVariant.withValues(alpha: 0.3),
                      borderRadius: BorderRadius.circular(2.r),
                    ),
                  ),
                ),
                SizedBox(height: 10.h),
                Row(
                  children: <Widget>[
                    Icon(
                      Icons.campaign_rounded,
                      size: 20.sp,
                      color: scheme.primary,
                    ),
                    SizedBox(width: 8.w),
                    Text(
                      l10n.announcementTitle,
                      style: TextStyle(
                        fontSize: 16.sp,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                SizedBox(height: 12.h),
                SelectableText(
                  announcement.content,
                  style: TextStyle(
                    fontSize: 13.sp,
                    height: 1.7,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                SizedBox(height: 20.h),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: Text(l10n.announcementClose),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
