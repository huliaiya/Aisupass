import 'package:Aisupass/common/widgets/app_glass_dialog.dart';
import 'package:Aisupass/core/extensions/context_extensions.dart';
import 'package:Aisupass/features/escalation/domain/models/root_manager.dart';
import 'package:Aisupass/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

/// UHIDRoot 运行前二次确认。
///
/// 返回是否继续；`false` 表示取消。
Future<bool> showUhidRootConfirmDialog(
  BuildContext context, {
  required RootManager manager,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) =>
          _UhidRootConfirmDialog(manager: manager),
    ) ??
    false;

/// 确认弹窗：把这次会做的事摊开。
///
/// UHIDRoot 会往内核里打一份模块并把 KernelSU 接管过去，属于不可逆的改动，
/// 因此要把「用哪个管理器接管」明确写出来再让用户点确认。
class _UhidRootConfirmDialog extends StatelessWidget {
  const _UhidRootConfirmDialog({required this.manager});

  final RootManager manager;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = context.l10n;
    final ThemeData theme = Theme.of(context);

    return AppGlassDialog(
      title: Text(l10n.escalationUhidRootTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            l10n.escalationUhidRootConfirmBody,
            style: theme.textTheme.bodyMedium,
          ),
          SizedBox(height: 12.h),
          Row(
            children: <Widget>[
              Text(
                l10n.escalationUhidRootConfirmManager,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              SizedBox(width: 8.w),
              Expanded(
                child: Text(
                  manager.displayName,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(l10n.aiCancel),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(l10n.escalationUhidRootConfirmAction),
        ),
      ],
    );
  }
}
