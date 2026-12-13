import 'package:Aisupass/common/widgets/app_glass.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

/// 毛玻璃对话框：按 Material 3 AlertDialog 的排版自排，底色交给 [AppGlass]。
///
/// 不直接用透明底的 AlertDialog：它的 Material 在 AppGlass 之下时水波纹会被
/// 模糊层遮住，反过来把 AppGlass 塞进 content 又会把标题和按钮留在玻璃外。
class AppGlassDialog extends StatelessWidget {
  const AppGlassDialog({
    super.key,
    this.title,
    this.content,
    this.actions,
    this.scrollable = false,
    this.insetPadding,
  });

  final Widget? title;
  final Widget? content;
  final List<Widget>? actions;
  final bool scrollable;
  final EdgeInsets? insetPadding;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final DialogThemeData dialogTheme = DialogTheme.of(context);

    final Widget titleWidget = title == null
        ? const SizedBox.shrink()
        : DefaultTextStyle(
            style:
                dialogTheme.titleTextStyle ??
                theme.textTheme.headlineSmall ??
                const TextStyle(),
            textAlign: TextAlign.start,
            child: title!,
          );

    final Widget contentWidget = content == null
        ? const SizedBox.shrink()
        : DefaultTextStyle(
            style:
                dialogTheme.contentTextStyle ??
                theme.textTheme.bodyMedium ??
                const TextStyle(),
            child: content!,
          );

    final List<Widget> actionWidgets = actions ?? const <Widget>[];
    final Widget actionsWidget = actionWidgets.isEmpty
        ? const SizedBox.shrink()
        : Padding(
            padding: EdgeInsets.fromLTRB(12.w, 0, 12.w, 12.h),
            child: OverflowBar(
              alignment: MainAxisAlignment.end,
              spacing: 8.w,
              overflowSpacing: 8.h,
              children: actionWidgets,
            ),
          );

    final Widget body = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (title != null)
          Padding(
            padding: EdgeInsets.fromLTRB(24.w, 24.h, 24.w, 0),
            child: titleWidget,
          ),
        if (content != null)
          Padding(
            padding: EdgeInsets.fromLTRB(
              24.w,
              title == null ? 20.h : 16.h,
              24.w,
              actionWidgets.isEmpty ? 24.h : 8.h,
            ),
            child: contentWidget,
          ),
        if (title != null && content == null) SizedBox(height: 20.h),
        actionsWidget,
      ],
    );

    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      shadowColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      insetPadding:
          insetPadding ??
          EdgeInsets.symmetric(horizontal: 40.w, vertical: 24.h),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
      child: AppGlass(
        borderRadius: BorderRadius.circular(20.r),
        child: Material(
          color: Colors.transparent,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * 0.84,
            ),
            child: scrollable ? SingleChildScrollView(child: body) : body,
          ),
        ),
      ),
    );
  }
}
