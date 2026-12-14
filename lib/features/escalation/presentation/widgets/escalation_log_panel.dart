import 'package:Aisupass/core/extensions/context_extensions.dart';
import 'package:Aisupass/features/escalation/presentation/providers/escalation_log_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

/// 手动提权页下半部分的执行日志。
///
/// 常驻显示，跨页面存活：终端页执行完回到这里仍能看到刚才的输出。
class EscalationLogPanel extends HookConsumerWidget {
  const EscalationLogPanel({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final List<EscalationLogLine> lines = ref.watch(escalationLogProvider).lines;
    final ThemeData theme = Theme.of(context);

    return Container(
      margin: EdgeInsets.fromLTRB(16.w, 0, 16.w, 12.h),
      padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 8.h),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(16.r),
        border: Border.all(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.4),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(Icons.article_outlined, size: 18.r),
              SizedBox(width: 8.w),
              Text(
                context.l10n.escalationLogTitle,
                style: theme.textTheme.titleSmall,
              ),
              const Spacer(),
              if (lines.isNotEmpty)
                IconButton(
                  tooltip: context.l10n.escalationLogClear,
                  icon: Icon(Icons.delete_outline, size: 18.r),
                  onPressed: () =>
                      ref.read(escalationLogProvider.notifier).clear(),
                ),
            ],
          ),
          if (lines.isEmpty)
            Padding(
              padding: EdgeInsets.symmetric(vertical: 16.h),
              child: Text(
                context.l10n.escalationLogEmpty,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                textAlign: TextAlign.center,
              ),
            )
          else
            SizedBox(
              height: 180.h,
              child: ListView.builder(
                reverse: true,
                padding: EdgeInsets.zero,
                itemCount: lines.length,
                itemBuilder: (BuildContext context, int index) {
                  // reverse 列表里 index 0 是最新的，倒着取回时间顺序展示。
                  final EscalationLogLine line =
                      lines[lines.length - 1 - index];
                  final String time =
                      '${line.time.hour.toString().padLeft(2, '0')}:'
                      '${line.time.minute.toString().padLeft(2, '0')}:'
                      '${line.time.second.toString().padLeft(2, '0')}';
                  final String prefix = line.mode == null
                      ? '[$time]'
                      : '[$time ${line.mode!.displayName}]';
                  return SelectableText(
                    '$prefix ${line.text}',
                    // 不指定 monospace：Android 的 monospace 字族没有中文字形，
                    // 日志里的中文会变成方框。系统默认字体中文正常。
                    style: theme.textTheme.bodySmall,
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}
