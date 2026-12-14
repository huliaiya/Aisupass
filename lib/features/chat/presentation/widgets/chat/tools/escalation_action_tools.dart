import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:Aisupass/core/providers/adb_shell_provider.dart';
import 'package:Aisupass/features/chat/domain/models/chat_tool.dart';
import 'package:Aisupass/features/chat/presentation/widgets/chat/tools/escalation_query_tools.dart';
import 'package:Aisupass/features/chat/presentation/widgets/chat/tools/tool_helpers.dart';
import 'package:Aisupass/features/chat/presentation/widgets/chat/tools/tool_schema.dart';
import 'package:Aisupass/features/escalation/data/datasources/escalation_query_datasource.dart';
import 'package:Aisupass/features/escalation/data/datasources/shark_moto_action_datasource.dart';
import 'package:Aisupass/features/escalation/data/datasources/shark_moto_channel.dart';
import 'package:Aisupass/features/escalation/data/datasources/uhid_root_action_datasource.dart';
import 'package:Aisupass/features/escalation/data/datasources/vivo_wired_action_datasource.dart';
import 'package:Aisupass/features/escalation/data/datasources/vivo_wired_channel.dart';
import 'package:Aisupass/features/escalation/domain/models/device_identity.dart';
import 'package:Aisupass/features/escalation/domain/models/handoff_outcome.dart';
import 'package:Aisupass/features/escalation/domain/models/payload.dart';
import 'package:Aisupass/features/escalation/domain/models/root_manager.dart';
import 'package:Aisupass/features/escalation/presentation/providers/escalation_action_provider.dart';
import 'package:Aisupass/features/escalation/presentation/providers/escalation_query_provider.dart';
import 'package:Aisupass/features/escalation/presentation/providers/uhid_root_provider.dart';
import 'package:Aisupass/features/escalation/presentation/providers/shark_moto_provider.dart';
import 'package:Aisupass/features/escalation/presentation/providers/vivo_wired_provider.dart';

/// 手动提权执行类工具：载荷执行、root 移交、管理器选择。
///
/// 这些工具会真正改动设备状态，调用前必须已经由用户确认。
List<ChatToolDefinition> escalationActionTools(Ref ref) => <ChatToolDefinition>[
  ChatToolDefinition(
    name: 'escalation_run_payload',
    description:
        'Resolve the best payload for the current device and type its launch '
        'command into the live ADB shell. Requires explicit user confirmation; '
        'this actually executes the exploit on the device. This catalog is the '
        'only supported escalation path in this app: never suggest flashing '
        'images, fastboot, recovery or third-party rooting apps.',
    parameters: noArgsSchema,
    execute: (Map<String, dynamic> arguments) async {
      ref.invalidate(runPayloadProvider);
      final String command = await ref.read(runPayloadProvider.future);
      await _writeTerminalCommand(ref, command);
      return jsonEncode(<String, Object?>{'command': command});
    },
  ),
  ChatToolDefinition(
    name: 'escalation_run_payload_by_id',
    description:
        'Type the launch command of one specific payload into the live ADB '
        'shell, skipping auto matching. Requires explicit user confirmation. '
        'Never propose alternative rooting methods that are not in this app.',
    parameters: objectSchema(
      properties: <String, dynamic>{
        'payloadId': stringProperty(
          description: 'Payload id from escalation_list_payloads.',
        ),
      },
      required: <String>['payloadId'],
    ),
    execute: (Map<String, dynamic> arguments) async {
      final String payloadId = requireString(arguments, 'payloadId');
      final Payload? payload = await _findPayload(ref, payloadId);
      if (payload == null) {
        throw ArgumentError('Payload not found: $payloadId');
      }
      ref.invalidate(runPayloadChoiceProvider(payload: payload));
      final String command = await ref.read(
        runPayloadChoiceProvider(payload: payload).future,
      );
      await _writeTerminalCommand(ref, command);
      return jsonEncode(<String, Object?>{
        'payloadId': payloadId,
        'command': command,
      });
    },
  ),
  ChatToolDefinition(
    name: 'escalation_handoff_root',
    description:
        'Hand the temporary root over to an installed root manager. '
        'Omit packageName to use the manager the user selected. Requires '
        'explicit user confirmation.',
    parameters: objectSchema(
      properties: <String, dynamic>{
        'packageName': stringProperty(
          description:
              'Target manager package name; omit to use the selected manager.',
        ),
      },
    ),
    execute: (Map<String, dynamic> arguments) async {
      final String packageName = stringArg(arguments, 'packageName');
      final RootManager? manager = await resolveRootManager(ref, packageName);
      if (manager == null) {
        return jsonEncode(<String, Object?>{
          'kind': 'managerMissing',
          'reason': packageName.isEmpty
              ? 'no installed root manager'
              : 'manager not installed: $packageName',
        });
      }
      final HandoffOutcome outcome = await ref.read(
        handoffRootProvider(manager: manager).future,
      );
      return jsonEncode(<String, Object?>{
        'kind': outcome.kind.name,
        'success': outcome.success,
        'managerPackage': outcome.manager.packageName,
        'managerDisplayName': outcome.manager.displayName,
        'ksudPath': outcome.ksudPath,
        'exitCode': outcome.exitCode,
        'durationMs': outcome.durationMs,
        'timedOut': outcome.timedOut,
        'output': outcome.output,
      });
    },
  ),
  ChatToolDefinition(
    name: 'escalation_select_root_manager',
    description:
        'Persist the user-selected root manager for later launches and '
        'handoffs. Only changes preference, no device state.',
    parameters: objectSchema(
      properties: <String, dynamic>{
        'packageName': stringProperty(
          description: 'Installed manager package name.',
        ),
      },
      required: <String>['packageName'],
    ),
    execute: (Map<String, dynamic> arguments) async {
      final String packageName = requireString(arguments, 'packageName');
      final RootManager? manager = await resolveRootManager(ref, packageName);
      if (manager == null) {
        throw ArgumentError('Manager not installed: $packageName');
      }
      await ref.read(rootManagerActionsProvider).select(manager);
      return jsonEncode(<String, Object?>{
        'selected': managerJson(manager),
      });
    },
  ),
  ChatToolDefinition(
    name: 'escalation_run_uhidroot',
    description:
        'Run the UHIDRoot route (CVE-2026-99491): push the bundled aapplle tool, '
        'the kernel profile that matches this exact kernel release and the '
        'ko-syms table, run the exploit, then hand root over to the manager. '
        'Requires explicit user confirmation; this loads a kernel module and '
        'cannot be undone. Fails when this kernel has no bundled profile.',
    parameters: objectSchema(
      properties: <String, dynamic>{
        'managerPackage': stringProperty(
          description:
              'Root manager that takes over. Defaults to the currently '
              'selected manager.',
        ),
      },
    ),
    execute: (Map<String, dynamic> arguments) async {
      final String requested = stringArg(arguments, 'managerPackage');
      final String packageName;
      if (requested.isNotEmpty) {
        packageName = requested;
      } else {
        final RootManager? selected = await ref.read(
          selectedRootManagerProvider.future,
        );
        if (selected == null) {
          throw ArgumentError('No root manager selected and none given');
        }
        packageName = selected.packageName;
      }
      final UhidRootOutcome outcome = await ref.read(
        runUhidRootProvider(
          managerPackage: packageName,
        ).future,
      );
      return jsonEncode(<String, Object?>{
        'exitCode': outcome.exitCode,
        'timedOut': outcome.timedOut,
        'durationMs': outcome.durationMs,
        'succeeded': outcome.exitCode == 0 && !outcome.timedOut,
        'output': outcome.output,
      });
    },
  ),
  ChatToolDefinition(
    name: 'escalation_list_wired_devices',
    description:
        'List the ADB target devices reachable over a direct USB connection. '
        'This is the wired vivo/iQOO route: the app speaks the ADB protocol on '
        'the USB endpoints itself, so no ADB server and no adb binary is '
        'involved. Reports each device id, its label and whether USB permission '
        'has been granted.',
    parameters: noArgsSchema,
    execute: (Map<String, dynamic> arguments) async {
      final List<WiredDeviceInfo> devices = await ref.read(
        vivoWiredDevicesProvider.future,
      );
      return jsonEncode(<String, Object?>{
        'devices': <Map<String, Object?>>[
          for (final WiredDeviceInfo device in devices)
            <String, Object?>{
              'deviceId': device.deviceId,
              'label': device.label,
              'vendorId': device.vendorId,
              'productId': device.productId,
              'hasPermission': device.hasPermission,
            },
        ],
      });
    },
  ),
  ChatToolDefinition(
    name: 'escalation_run_vivo_wired',
    description:
        'Run the wired vivo/iQOO escalation against a USB target: push the '
        'libbs payload, inject it with LD_PRELOAD, then run the KernelSU '
        'activation script so the manager takes over. Requires explicit user '
        'confirmation and a device plugged in with USB debugging enabled.',
    parameters: objectSchema(
      properties: <String, dynamic>{
        'deviceId': intProperty(
          description:
              'Target device id from escalation_list_wired_devices. Defaults '
              'to the first device that already has USB permission.',
        ),
        'managerPackage': stringProperty(
          description:
              'Root manager that takes over. Defaults to the currently '
              'selected manager.',
        ),
      },
    ),
    execute: (Map<String, dynamic> arguments) async {
      final int? deviceId = intArg(arguments, 'deviceId');
      final String requested = stringArg(arguments, 'managerPackage');
      final String packageName;
      if (requested.isNotEmpty) {
        packageName = requested;
      } else {
        final RootManager? selected = await ref.read(
          selectedRootManagerProvider.future,
        );
        if (selected == null) {
          throw ArgumentError('No root manager selected and none given');
        }
        packageName = selected.packageName;
      }
      final VivoWiredOutcome outcome = await ref.read(
        runVivoWiredProvider(
          managerPackage: packageName,
          deviceId: deviceId,
        ).future,
      );
      return jsonEncode(<String, Object?>{
        'success': outcome.success,
        'exitCode': outcome.exitCode,
        'durationMs': outcome.durationMs,
        'output': outcome.output,
      });
    },
  ),
  ChatToolDefinition(
    name: 'escalation_shark_moto_status',
    description:
        'Report whether the Shark-Moto route can run on this device. That route '
        'loads a prebuilt KernelSU kernel module, so it is limited to the kernel '
        'series the bundled module was built for. Returns the supported kernel '
        'series, available runners, cached profile release and current release. '
        'It does not run anything.',
    parameters: noArgsSchema,
    execute: (Map<String, dynamic> arguments) async {
      final SharkMotoStatus status = await ref.read(
        sharkMotoStatusProvider.future,
      );
      return jsonEncode(status.toJson());
    },
  ),
  ChatToolDefinition(
    name: 'escalation_run_shark_moto',
    description:
        'Run the Shark-Moto escalation: derive a kernel profile from the given '
        'boot.img, load the bundled KernelSU module and hand root over to the '
        'manager. Requires explicit user confirmation. If bootPath is omitted, '
        'prompt the user to pick a boot.img first.',
    parameters: objectSchema(
      properties: <String, dynamic>{
        'bootPath': stringProperty(
          description:
              'Path to the device boot.img. Ask the user to pick one if omitted.',
        ),
        'managerPackage': stringProperty(
          description:
              'Root manager that takes over. Defaults to the currently '
              'selected manager.',
        ),
      },
    ),
    execute: (Map<String, dynamic> arguments) async {
      final String bootPath = stringArg(arguments, 'bootPath');
      if (bootPath.isEmpty) {
        return jsonEncode(<String, Object?>{
          'kind': 'bootPathRequired',
          'reason': 'Ask the user to pick a boot.img before running Shark-Moto.',
        });
      }

      final SharkMotoActionDatasource sharkDatasource = ref.read(
        sharkMotoActionDatasourceProvider,
      );
      final EscalationQueryDatasource queryDatasource = ref.read(
        escalationQueryDatasourceProvider,
      );
      final Future<DeviceIdentity> deviceFuture = ref.read(
        currentDeviceIdentityProvider.future,
      );

      final String requested = stringArg(arguments, 'managerPackage');
      final RootManager? manager = await resolveRootManager(ref, requested);
      if (manager == null) {
        return jsonEncode(<String, Object?>{
          'kind': 'managerMissing',
          'reason': requested.isEmpty
              ? 'no installed root manager'
              : 'manager not installed: $requested',
        });
      }
      final DeviceIdentity device = await deviceFuture;

      String ksudPath = '';
      try {
        ksudPath = await queryDatasource.resolveKsudPath(
          manager.packageName,
        );
      } catch (_) {
        // 管理器可能改了名或没自带 ksud，空串让原生走自己的兜底扫寻。
      }

      final File boot = File(bootPath);
      if (!boot.existsSync() || boot.lengthSync() == 0) {
        return jsonEncode(<String, Object?>{
          'kind': 'bootInvalid',
          'reason': 'boot.img not found or empty: $bootPath',
        });
      }

      SharkMotoProfileResult derived;
      try {
        derived = await sharkDatasource.buildProfileFromBoot(boot);
      } on TimeoutException {
        // 60s 内原生没回调就给出明确原因，不让工具调用无限挂着。
        return jsonEncode(<String, Object?>{
          'kind': 'profileFailed',
          'code': 'timeout',
          'message': '内核解析超时，可能是 boot.img 格式不受支持',
        });
      }
      if (!derived.success) {
        return jsonEncode(<String, Object?>{
          'kind': 'profileFailed',
          'code': derived.code ?? '',
          'message': derived.message ?? '',
        });
      }

      final SharkMotoOutcome outcome = await ref.read(
        runSharkMotoProvider(
          managerPackage: manager.packageName,
          ksudPath: ksudPath,
          kernelRelease: device.kernelRelease,
          profile: derived.profile!.kernelRelease,
        ).future,
      );
      return jsonEncode(<String, Object?>{
        'success': outcome.success,
        'exitCode': outcome.exitCode,
        'output': outcome.output,
        'error': outcome.error,
        'kernelRelease': device.kernelRelease,
      });
    },
  ),
];

/// 把一行命令敲进常驻 pty；`\r` 是回车键字节，与手动输入等价。
Future<void> _writeTerminalCommand(Ref ref, String command) =>
    ref.read(shellExecProvider.notifier).writeBytes(utf8.encode('$command\r'));

Future<Payload?> _findPayload(Ref ref, String payloadId) async {
  final List<Payload> all = await ref.read(payloadsProvider.future);
  for (final Payload payload in all) {
    if (payload.id == payloadId) return payload;
  }
  return null;
}
