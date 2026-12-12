import 'package:Aisupass/common/widgets/loading.dart';
import 'package:Aisupass/core/extensions/context_extensions.dart';
import 'package:Aisupass/core/providers/device_info_provider.dart';
import 'package:Aisupass/features/escalation/domain/enums/escalation_mode.dart';
import 'package:Aisupass/features/escalation/presentation/providers/escalation_query_provider.dart';
import 'package:Aisupass/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

/// 选择提权模式。
///
/// 返回选中的模式；取消返回 `null`。[current] 是当前已选的模式，用于标出选中项。
Future<EscalationMode?> showEscalationModeDialog(
  BuildContext context, {
  required EscalationMode? current,
}) => showDialog<EscalationMode>(
  context: context,
  builder: (BuildContext dialogContext) =>
      _EscalationModeDialog(current: current),
);

/// 模式选择弹窗：七条路线按枚举顺序单选。
///
/// 未接入与 API 等级不够的行都留在列表里，只置灰并写出原因——用户需要知道
/// 有哪些路线、以及为什么现在不能选。
class _EscalationModeDialog extends HookConsumerWidget {
  const _EscalationModeDialog({required this.current});

  final EscalationMode? current;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = context.l10n;
    final Set<EscalationMode> proven =
        ref.watch(provenModesProvider).value ?? const <EscalationMode>{};

    final AsyncValue<DeviceSnapshot> snapshot = ref.watch(
      deviceSnapshotProvider,
    );
    // 快照没回来时先转圈；采集失败按 API 0 处理，宁可把要版本的模式灰掉，
    // 也不放行一条本机跑不了的路线。
    final int? sdkInt = snapshot.hasValue
        ? _sdkIntOf(snapshot.requireValue)
        : snapshot.hasError
        ? 0
        : null;

    return AlertDialog(
      title: Text(l10n.escalationModeDialogTitle),
      content: SizedBox(
        width: 320.w,
        child: sdkInt == null
            ? SizedBox(height: 200.h, child: const Loading())
            : SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    for (final EscalationMode mode in EscalationMode.values)
                      _ModeRow(
                        mode: mode,
                        selected: mode == current,
                        proven: proven.contains(mode),
                        sdkInt: sdkInt,
                        onTap: () => Navigator.of(context).pop(mode),
                      ),
                  ],
                ),
              ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.aiCancel),
        ),
      ],
    );
  }
}

/// 一条模式：左侧圆点表示选中，名称后面挂「已有成功记录」，不可选时补原因。
class _ModeRow extends StatelessWidget {
  const _ModeRow({
    required this.mode,
    required this.selected,
    required this.proven,
    required this.sdkInt,
    required this.onTap,
  });

  final EscalationMode mode;
  final bool selected;
  final bool proven;
  final int sdkInt;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = context.l10n;
    final ColorScheme scheme = context.colorScheme;
    final bool selectable = mode.selectableOn(sdkInt);
    final String? reason = selectable
        ? null
        : mode.available
        ? l10n.escalationModeSdkTooLow(_androidVersionOf(mode.minSdk))
        : l10n.escalationModeUnavailable;

    return Padding(
      padding: EdgeInsets.symmetric(vertical: 1.h),
      child: Material(
        color: selected
            ? scheme.primaryContainer.withValues(alpha: 0.45)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(10.r),
        child: InkWell(
          onTap: selectable ? onTap : null,
          borderRadius: BorderRadius.circular(10.r),
          child: Padding(
            padding: EdgeInsets.symmetric(vertical: 8.h, horizontal: 8.w),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Icon(
                  selected
                      ? Icons.radio_button_checked_rounded
                      : Icons.radio_button_unchecked_rounded,
                  size: 16.sp,
                  color: selectable
                      ? (selected ? scheme.primary : scheme.onSurfaceVariant)
                      : scheme.onSurface.withValues(alpha: 0.30),
                ),
                SizedBox(width: 8.w),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          Flexible(
                            child: Text(
                              mode.displayName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 13.sp,
                                fontWeight: selected
                                    ? FontWeight.w600
                                    : FontWeight.w400,
                                color: selectable
                                    ? (selected
                                          ? scheme.primary
                                          : scheme.onSurface)
                                    : scheme.onSurface.withValues(alpha: 0.38),
                              ),
                            ),
                          ),
                          if (proven) ...<Widget>[
                            SizedBox(width: 6.w),
                            Text(
                              l10n.escalationModeProven,
                              style: TextStyle(
                                fontSize: 11.sp,
                                color: scheme.primary,
                              ),
                            ),
                          ],
                        ],
                      ),
                      if (reason != null) ...<Widget>[
                        SizedBox(height: 2.h),
                        Text(
                          reason,
                          style: TextStyle(
                            fontSize: 11.sp,
                            color: scheme.onSurfaceVariant.withValues(
                              alpha: 0.72,
                            ),
                          ),
                        ),
                      ],
                    ],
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

/// 从设备快照里取 API 等级；桌面端没有这个字段，按 0 处理。
int _sdkIntOf(DeviceSnapshot snapshot) {
  for (final DeviceInfoItem item in snapshot.items) {
    if (item.field == DeviceInfoField.apiLevel) {
      return int.tryParse(item.value) ?? 0;
    }
  }
  return 0;
}

/// API 等级到 Android 版本名，只覆盖当前模式表用到的门槛。
String _androidVersionOf(int sdk) => switch (sdk) {
  31 => '12',
  _ => 'API $sdk',
};
