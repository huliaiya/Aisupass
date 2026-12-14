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
import 'package:Aisupass/features/escalation/presentation/providers/escalation_log_provider.dart';
import 'package:Aisupass/features/escalation/presentation/providers/escalation_query_provider.dart';
import 'package:Aisupass/features/escalation/presentation/providers/shark_moto_provider.dart';
import 'package:Aisupass/features/escalation/presentation/providers/uhid_root_provider.dart';
import 'package:Aisupass/features/escalation/presentation/providers/vivo_wired_provider.dart';
import 'package:Aisupass/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
      final EscalationLog log = ref.read(escalationLogProvider.notifier);
      log.append('${mode.displayName} · ${l10n.escalationLogStarted}', mode: mode);

      try {
        switch (mode) {
          case EscalationMode.vivoWired:
            final VivoWiredOutcome outcome = await ref.read(
              runVivoWiredProvider(managerPackage: packageName).future,
            );
            if (!context.mounted) return;
            output.value = outcome.output;
            log.appendBlock(outcome.output, mode: mode);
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
            log.appendBlock(outcome.output, mode: mode);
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
              log.append(l10n.escalationSharkMotoBootCancelled, mode: mode);
              message.value = l10n.escalationSharkMotoBootCancelled;
              phase.value = _Phase.failed;
              return;
            }

            message.value = l10n.escalationSharkMotoBuildProfile;
            SharkMotoProfileResult derived;
            try {
              derived = await datasource.buildProfileFromBoot(boot);
            } on TimeoutException {
              // channel 的 60s 超时：原生再也不回调时给明确终局，不能停在 running。
              if (!context.mounted) return;
              log.append(l10n.escalationSharkMotoTimeout, mode: mode);
              message.value = l10n.escalationSharkMotoTimeout;
              phase.value = _Phase.failed;
              return;
            }
            if (!context.mounted) return;
            if (!derived.success) {
              final String detail = _platformDetail(
                derived.code,
                derived.message,
              );
              message.value = l10n.escalationSharkMotoProfileFailed(
                _sharkMotoReason(l10n, detail),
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
            log.appendBlock(output.value, mode: mode);
            message.value = outcome.success
                ? l10n.escalationSharkMotoSucceeded
                : _sharkMotoReason(l10n, outcome.error);
            phase.value = outcome.success ? _Phase.success : _Phase.failed;

          default:
            return;
        }
      } catch (error) {
        if (!context.mounted) return;
        final String reason = _friendlyFailure(l10n, mode, error);
        log.append(reason, mode: mode);
        message.value = reason;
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

/// 把原生/provider 的错误码翻成人话；未知码只去掉 PlatformException 包装。
String _friendlyFailure(
  AppLocalizations l10n,
  EscalationMode mode,
  Object error,
) {
  final String detail = _errorDetail(error);
  return switch (mode) {
    EscalationMode.vivoWired =>
      _vivoWiredReason(l10n, detail, fallback: _failedText(l10n, mode)),
    EscalationMode.uhidRoot =>
      _uhidRootReason(l10n, detail, fallback: _failedText(l10n, mode)),
    EscalationMode.sharkMoto => _sharkMotoReason(l10n, detail),
    _ => detail,
  };
}

String _vivoWiredReason(
  AppLocalizations l10n,
  String detail, {
  required String fallback,
}) {
  final String code = _errorCode(detail);
  if (code == 'noDevice') return l10n.escalationVivoWiredNoDevice;
  return detail.isEmpty ? fallback : detail;
}

String _uhidRootReason(
  AppLocalizations l10n,
  String detail, {
  required String fallback,
}) {
  final String code = _errorCode(detail);
  if (code == 'noProfile') return l10n.escalationUhidRootProfileUnavailable;
  return detail.isEmpty ? fallback : detail;
}

String _sharkMotoReason(AppLocalizations l10n, String detail) {
  final String code = _errorCode(detail);
  if (code == 'kallsymsUnreadable' ||
      detail.contains('kallsymsUnreadable') ||
      detail.contains('kallsyms')) {
    return l10n.escalationSharkMotoKallsymsUnreadable;
  }
  return detail.isEmpty ? l10n.escalationSharkMotoFailed : detail;
}

/// PlatformException 用类型判断先拆一次；字符串形态兜底按 Dart toString 结构解析。
String _errorDetail(Object error) {
  if (error is PlatformException) {
    return _platformDetail(error.code, error.message);
  }
  final String text = error.toString();
  final RegExpMatch? match = RegExp(
    r'^PlatformException\(([^,]+),\s*(.*),\s*[^,)]*\)$',
    dotAll: true,
  ).firstMatch(text.trim());
  if (match == null) return text;
  return _platformDetail(match.group(1)?.trim(), match.group(2));
}

String _platformDetail(String? code, Object? message) {
  final String? msg = message == null ? null : '$message';
  if (code == null || code.isEmpty) return msg ?? '';
  if (msg == null || msg.isEmpty || msg == 'null') return code;
  return '$code: $msg';
}

/// 错误码取冒号前的第一段，保留原生 message 里的标点和空格。
String _errorCode(String detail) {
  final int colon = detail.indexOf(':');
  return (colon < 0 ? detail : detail.substring(0, colon)).trim();
}
