import 'dart:async';
import 'dart:io';

import 'package:Aisupass/common/widgets/app_glass_dialog.dart';
import 'package:Aisupass/core/extensions/context_extensions.dart';
import 'package:Aisupass/features/escalation/data/datasources/escalation_query_datasource.dart';
import 'package:Aisupass/features/escalation/data/datasources/shark_moto_action_datasource.dart';
import 'package:Aisupass/features/escalation/data/datasources/shark_moto_channel.dart';
import 'package:Aisupass/features/escalation/data/datasources/uhid_root_action_datasource.dart';
import 'package:Aisupass/features/escalation/data/datasources/vivo_wired_action_datasource.dart';
import 'package:Aisupass/features/escalation/domain/enums/escalation_mode.dart';
import 'package:Aisupass/features/escalation/domain/models/root_manager.dart';
import 'package:Aisupass/features/escalation/presentation/providers/escalation_query_provider.dart';
import 'package:Aisupass/features/escalation/presentation/providers/shark_moto_provider.dart';
import 'package:Aisupass/features/escalation/presentation/providers/uhid_root_provider.dart';
import 'package:Aisupass/features/escalation/presentation/providers/vivo_wired_provider.dart';
import 'package:Aisupass/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

/// 手动提权页就地执行对话框。
///
/// 三条曾返回 null 的路线（vivo 有线 / UHIDRoot / Shark-Moto）在这里共用一套
/// 「确认 → 运行中 → 结果」流程：参数准备、执行、记账都复用现成 provider，
/// 对话框只负责把每一步反馈给用户，不再点了没动静。
Future<void> showEscalationRunDialog(
  BuildContext context,
  EscalationMode mode,
) => showDialog<void>(
  context: context,
  // 跑一半关窗会让用户看不到终局，也不利于不可逆操作；只能走按钮关闭。
  barrierDismissible: false,
  builder: (BuildContext dialogContext) => _EscalationRunDialog(mode: mode),
);

enum _Phase { confirm, running, success, failed }

class _EscalationRunDialog extends HookConsumerWidget {
  const _EscalationRunDialog({required this.mode});

  final EscalationMode mode;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = context.l10n;
    final ThemeData theme = Theme.of(context);
    final ValueNotifier<_Phase> phase = useState<_Phase>(_Phase.confirm);
    final ValueNotifier<String> message = useState<String>('');
    final ValueNotifier<String> output = useState<String>('');

    // 管理器在执行前就取好：确认页要显示它，执行也要用它的包名。
    final AsyncValue<RootManager?> managerAsync = ref.watch(
      selectedRootManagerProvider,
    );
    final RootManager? manager = managerAsync.value;

    Future<void> run() async {
      if (manager == null) return;
      phase.value = _Phase.running;
      message.value = _runningText(l10n, mode, manager.displayName);
      output.value = '';
      final String packageName = manager.packageName;

      try {
        switch (mode) {
          case EscalationMode.vivoWired:
            final VivoWiredOutcome outcome = await ref.read(
              runVivoWiredProvider(managerPackage: packageName).future,
            );
            if (!context.mounted) return;
            output.value = outcome.output;
            message.value = outcome.success
                ? l10n.escalationVivoWiredSucceeded
                : l10n.escalationVivoWiredFailed;
            phase.value = outcome.success ? _Phase.success : _Phase.failed;

          case EscalationMode.uhidRoot:
            final UhidRootOutcome outcome = await ref.read(
              runUhidRootProvider(managerPackage: packageName).future,
            );
            if (!context.mounted) return;
            output.value = outcome.output;
            final bool succeeded = outcome.exitCode == 0 && !outcome.timedOut;
            message.value = outcome.timedOut
                ? l10n.escalationUhidRootTimedOut
                : succeeded
                ? l10n.escalationUhidRootSucceeded
                : l10n.escalationUhidRootFailed;
            phase.value = succeeded ? _Phase.success : _Phase.failed;

          case EscalationMode.sharkMoto:
            message.value = l10n.escalationSharkMotoPickBoot;
            final SharkMotoActionDatasource datasource = ref.read(
              sharkMotoActionDatasourceProvider,
            );
            final File? boot = await datasource.pickBootImage();
            if (!context.mounted) return;
            if (boot == null) {
              message.value = l10n.escalationSharkMotoBootCancelled;
              phase.value = _Phase.failed;
              return;
            }

            message.value = l10n.escalationSharkMotoBuildProfile;
            final SharkMotoProfileResult derived = await datasource
                .buildProfileFromBoot(boot);
            if (!context.mounted) return;
            if (!derived.success) {
              message.value = l10n.escalationSharkMotoProfileFailed(
                derived.message ?? derived.code ?? '',
              );
              phase.value = _Phase.failed;
              return;
            }

            final EscalationQueryDatasource query = ref.read(
              escalationQueryDatasourceProvider,
            );
            // 管理器可能改了名或没自带 ksud；空串让原生走自己的兜底扫寻。
            String ksudPath = '';
            try {
              ksudPath = await query.resolveKsudPath(packageName);
            } catch (_) {
              ksudPath = '';
            }
            final String kernelRelease = await ref
                .read(currentDeviceIdentityProvider.future)
                .then((identity) => identity.kernelRelease);
            if (!context.mounted) return;

            final SharkMotoOutcome outcome = await ref.read(
              runSharkMotoProvider(
                managerPackage: packageName,
                ksudPath: ksudPath,
                kernelRelease: kernelRelease,
                profile: derived.profile!.kernelRelease,
              ).future,
            );
            if (!context.mounted) return;
            output.value = <String>[
              outcome.output,
              outcome.error,
            ].where((String part) => part.isNotEmpty).join('\n');
            message.value = outcome.success
                ? l10n.escalationSharkMotoSucceeded
                : l10n.escalationSharkMotoFailed;
            phase.value = outcome.success ? _Phase.success : _Phase.failed;

          default:
            return;
        }
      } catch (error) {
        if (!context.mounted) return;
        message.value = '${_failedText(l10n, mode)}：$error';
        phase.value = _Phase.failed;
      }
    }

    final Widget content = switch (phase.value) {
      _Phase.confirm => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(_confirmBody(l10n, mode), style: theme.textTheme.bodyMedium),
          SizedBox(height: 12.h),
          Text(
            l10n.escalationUhidRootConfirmManager,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          SizedBox(height: 4.h),
          Text(
            managerAsync.isLoading
                ? '…'
                : manager == null
                ? l10n.escalationRunNoManager(mode.displayName)
                : manager.displayName,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
      _Phase.running => Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          SizedBox(
            width: 20.w,
            height: 20.w,
            child: CircularProgressIndicator(strokeWidth: 2.w),
          ),
          SizedBox(width: 14.w),
          Expanded(child: Text(message.value, style: theme.textTheme.bodyMedium)),
        ],
      ),
      _Phase.success || _Phase.failed => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(
                phase.value == _Phase.success
                    ? Icons.check_circle_rounded
                    : Icons.error_rounded,
                color: phase.value == _Phase.success
                    ? theme.colorScheme.primary
                    : theme.colorScheme.error,
                size: 20.r,
              ),
              SizedBox(width: 10.w),
              Expanded(
                child: Text(message.value, style: theme.textTheme.bodyMedium),
              ),
            ],
          ),
          if (output.value.isNotEmpty) ...<Widget>[
            SizedBox(height: 14.h),
            Text(
              l10n.escalationRunOutputLabel,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            SizedBox(height: 6.h),
            ConstrainedBox(
              constraints: BoxConstraints(maxHeight: 220.h),
              child: Container(
                width: double.infinity,
                padding: EdgeInsets.all(12.w),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(12.r),
                ),
                child: SingleChildScrollView(
                  child: SelectableText(
                    output.value,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontFamily: 'monospace',
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    };

    final List<Widget> actions = switch (phase.value) {
      _Phase.confirm => <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.aiCancel),
        ),
        FilledButton(
          onPressed: manager == null ? null : () => unawaited(run()),
          child: Text(l10n.escalationUhidRootConfirmAction),
        ),
      ],
      _Phase.running => const <Widget>[],
      _Phase.success || _Phase.failed => <Widget>[
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.escalationRunClose),
        ),
      ],
    };

    return AppGlassDialog(
      title: Text(_title(l10n, mode)),
      content: content,
      actions: actions,
      scrollable: true,
    );
  }
}

String _title(AppLocalizations l10n, EscalationMode mode) => switch (mode) {
  EscalationMode.vivoWired => l10n.escalationVivoWiredTitle,
  EscalationMode.uhidRoot => l10n.escalationUhidRootTitle,
  EscalationMode.sharkMoto => l10n.escalationSharkMotoTitle,
  _ => l10n.escalationRunProgressTitle,
};

String _confirmBody(AppLocalizations l10n, EscalationMode mode) => switch (mode) {
  EscalationMode.vivoWired => l10n.escalationVivoWiredConfirmBody,
  EscalationMode.uhidRoot => l10n.escalationUhidRootConfirmBody,
  EscalationMode.sharkMoto => l10n.escalationSharkMotoConfirmBody,
  _ => '',
};

String _runningText(
  AppLocalizations l10n,
  EscalationMode mode,
  String manager,
) => switch (mode) {
  EscalationMode.vivoWired => l10n.escalationVivoWiredRunning,
  EscalationMode.uhidRoot => l10n.escalationUhidRootRunning(manager),
  EscalationMode.sharkMoto => l10n.escalationSharkMotoRunning,
  _ => l10n.escalationRunProgressTitle,
};

String _failedText(AppLocalizations l10n, EscalationMode mode) => switch (mode) {
  EscalationMode.vivoWired => l10n.escalationVivoWiredFailed,
  EscalationMode.uhidRoot => l10n.escalationUhidRootFailed,
  EscalationMode.sharkMoto => l10n.escalationSharkMotoFailed,
  _ => l10n.escalationRunProgressTitle,
};
