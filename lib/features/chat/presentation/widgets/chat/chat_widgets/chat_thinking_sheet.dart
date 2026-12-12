import 'package:Aisupass/common/widgets/app_brain_icon.dart';
import 'package:Aisupass/common/widgets/app_glass.dart';
import 'package:Aisupass/core/extensions/context_extensions.dart';
import 'package:Aisupass/core/providers/chat_thinking_level_provider.dart';
import 'package:Aisupass/core/utils/platform.dart';
import 'package:Aisupass/features/chat/domain/enums/chat_thinking_level.dart';
import 'package:Aisupass/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

/// 打开深度思考等级选择弹层；选中即落盘并关闭。
Future<void> showChatThinkingSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    builder: (BuildContext _) => const _ChatThinkingSheet(),
  );
}

class _ChatThinkingSheet extends ConsumerWidget {
  const _ChatThinkingSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = context.l10n;
    final ColorScheme scheme = context.colorScheme;
    final bool isDesktop = isDesktopPlatform;
    final ChatThinkingLevel current = ref.watch(chatThinkingLevelProvider);
    final double radius = isDesktop ? 16 : 22.r;

    void select(ChatThinkingLevel level) {
      ref.read(chatThinkingLevelProvider.notifier).setLevel(level);
      Navigator.of(context).pop();
    }

    return Align(
      alignment: Alignment.bottomCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: isDesktop ? 560 : double.infinity),
        // AppGlass 自带 ClipRRect + BackdropFilter，外层不能再套带底色的 Material，
        // 否则模糊层被完全遮住。里层这层透明 Material 是给条目水波纹用的：
        // 弹层路由自己的 Material 在 AppGlass 之下，水波纹画上去会被盖住。
        child: AppGlass(
          borderRadius: BorderRadius.vertical(top: Radius.circular(radius)),
          child: Material(
            color: Colors.transparent,
            child: SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  SizedBox(height: 8.h),
                  Container(
                    width: 36.w,
                    height: 4.h,
                    decoration: BoxDecoration(
                      color: scheme.onSurfaceVariant.withValues(alpha: 0.3),
                      borderRadius: BorderRadius.circular(2.r),
                    ),
                  ),
                  Padding(
                    padding: EdgeInsets.fromLTRB(20.w, 10.h, 8.w, 4.h),
                    child: Row(
                      children: <Widget>[
                        AppBrainIcon(size: 18.sp, color: scheme.primary),
                        SizedBox(width: 8.w),
                        Expanded(
                          child: Text(
                            l10n.chatThinkingLevel,
                            style: TextStyle(
                              fontSize: 16.sp,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        IconButton(
                          onPressed: () => Navigator.of(context).pop(),
                          icon: Icon(Icons.close_rounded, size: 20.sp),
                          visualDensity: VisualDensity.compact,
                        ),
                      ],
                    ),
                  ),
                  // 矮屏或大字号下四条等级放不下，滚动而不是溢出。
                  Flexible(
                    child: SingleChildScrollView(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          for (final ChatThinkingLevel level
                              in ChatThinkingLevel.values)
                            _ThinkingLevelTile(
                              level: level,
                              selected: level == current,
                              onTap: () => select(level),
                            ),
                        ],
                      ),
                    ),
                  ),
                  SizedBox(height: 12.h),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 单条等级：左脑子图标，中间名称 + 说明，右侧选中对勾。
class _ThinkingLevelTile extends StatelessWidget {
  const _ThinkingLevelTile({
    required this.level,
    required this.selected,
    required this.onTap,
  });

  final ChatThinkingLevel level;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = context.l10n;
    final ColorScheme scheme = context.colorScheme;
    final bool isDesktop = isDesktopPlatform;
    final Color accent = selected ? scheme.primary : scheme.onSurfaceVariant;

    return Padding(
      padding: EdgeInsets.symmetric(horizontal: 10.w),
      child: Material(
        color: selected
            ? scheme.primary.withValues(alpha: 0.08)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(12.r),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12.r),
          child: Padding(
            padding: EdgeInsets.fromLTRB(10.w, 10.h, 10.w, 10.h),
            child: Row(
              children: <Widget>[
                AppBrainIcon(size: isDesktop ? 16 : 16.sp, color: accent),
                SizedBox(width: 10.w),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        _label(l10n, level),
                        style: TextStyle(
                          fontSize: isDesktop ? 13.5 : 13.5.sp,
                          fontWeight: FontWeight.w600,
                          color: selected ? scheme.primary : scheme.onSurface,
                        ),
                      ),
                      SizedBox(height: 3.h),
                      Text(
                        _hint(l10n, level),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: isDesktop ? 11.5 : 11.5.sp,
                          height: 1.4,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                if (selected)
                  Icon(
                    Icons.check_rounded,
                    size: isDesktop ? 18 : 18.sp,
                    color: scheme.primary,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

String _label(AppLocalizations l10n, ChatThinkingLevel level) {
  return switch (level) {
    ChatThinkingLevel.off => l10n.chatThinkingLevelOff,
    ChatThinkingLevel.low => l10n.chatThinkingLevelLow,
    ChatThinkingLevel.medium => l10n.chatThinkingLevelMedium,
    ChatThinkingLevel.high => l10n.chatThinkingLevelHigh,
  };
}

String _hint(AppLocalizations l10n, ChatThinkingLevel level) {
  return switch (level) {
    ChatThinkingLevel.off => l10n.chatThinkingLevelOffHint,
    ChatThinkingLevel.low => l10n.chatThinkingLevelLowHint,
    ChatThinkingLevel.medium => l10n.chatThinkingLevelMediumHint,
    ChatThinkingLevel.high => l10n.chatThinkingLevelHighHint,
  };
}
