import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:Aisupass/features/chat/domain/models/chat_tool.dart';
import 'package:Aisupass/features/chat/presentation/widgets/chat/tools/tool_schema.dart';
import 'package:Aisupass/features/escalation/domain/models/device_identity.dart';
import 'package:Aisupass/features/escalation/domain/models/escalation_record.dart';
import 'package:Aisupass/features/escalation/presentation/providers/escalation_query_provider.dart';
import 'package:Aisupass/features/escalation/presentation/providers/escalation_record_provider.dart';

/// 「内核 × 路径」成功表的工具。
///
/// 成功与否只看跑完之后能不能复核到 `uid=0`，不看载荷退出码。
List<ChatToolDefinition> escalationRecordTools(Ref ref) => <ChatToolDefinition>[
  ChatToolDefinition(
    name: 'escalation_list_run_records',
    description:
        'List escalation run records grouped by kernel + profile + device. '
        'Each entry reports successCount / failureCount counted only when '
        'uid=0 was observed after the run, plus the last exit code and the '
        'last observed uid.',
    parameters: objectSchema(
      properties: <String, dynamic>{
        'kernel': stringProperty(
          description: 'Only return records for this exact kernel release.',
        ),
        'provenOnly': boolProperty(
          description: 'Only return entries that reached uid=0 at least once.',
        ),
      },
    ),
    execute: (Map<String, dynamic> arguments) async {
      final String kernel = stringArg(arguments, 'kernel');
      final bool provenOnly = boolArg(
        arguments,
        'provenOnly',
        fallback: false,
      );
      final List<EscalationRecord> all = await ref.read(
        escalationRecordsProvider.future,
      );
      final List<EscalationRecord> filtered = all
          .where(
            (EscalationRecord record) =>
                (kernel.isEmpty || record.kernel == kernel) &&
                (!provenOnly || record.proven),
          )
          .toList()
        ..sort(
          (EscalationRecord a, EscalationRecord b) =>
              b.lastAt.compareTo(a.lastAt),
        );
      return jsonEncode(<String, Object?>{
        'total': filtered.length,
        'items': <Map<String, Object?>>[
          for (final EscalationRecord record in filtered) _recordJson(record),
        ],
      });
    },
  ),
  ChatToolDefinition(
    name: 'escalation_record_run',
    description:
        'Record one escalation attempt into the run record table. When verify '
        'is true the tool probes `id -u` through the root shell up to 3 times '
        'with 350ms gaps and counts the attempt as success only if uid=0 is '
        'observed. Use it right after a payload run to make the result '
        'durable across sessions.',
    parameters: objectSchema(
      properties: <String, dynamic>{
        'profile': stringProperty(
          description:
              'Profile identifier of the attempt: payload id, GhostLock '
              'release, or empty string for GhostKey.',
        ),
        'kernel': stringProperty(
          description:
              'Kernel release the attempt ran on. Defaults to the current '
              'device kernel.',
        ),
        'device': stringProperty(
          description: 'Device model code. Defaults to the current model.',
        ),
        'exitCode': intProperty(
          description: 'Exit code reported by the payload, default -1.',
        ),
        'durationMs': intProperty(
          description: 'Wall clock duration of the run, default 0.',
        ),
        'verify': boolProperty(
          description:
              'Probe uid=0 before recording, default true. Set false only '
              'when the run was already verified elsewhere.',
        ),
      },
      required: <String>['profile'],
    ),
    execute: (Map<String, dynamic> arguments) async {
      final String profile = requireString(arguments, 'profile');
      final bool verify = boolArg(arguments, 'verify', fallback: true);
      String kernel = stringArg(arguments, 'kernel');
      String device = stringArg(arguments, 'device');
      if (kernel.isEmpty || device.isEmpty) {
        final DeviceIdentity identity = await ref.read(
          currentDeviceIdentityProvider.future,
        );
        if (kernel.isEmpty) kernel = identity.kernelRelease;
        if (device.isEmpty) device = identity.model;
      }
      final EscalationRecord? record = await ref
          .read(escalationRecordActionsProvider)
          .record(
            kernel: kernel,
            profile: profile,
            device: device,
            exitCode: intArg(arguments, 'exitCode', fallback: -1) ?? -1,
            durationMs: intArg(arguments, 'durationMs', fallback: 0) ?? 0,
            verify: verify,
          );
      if (record == null) {
        return jsonEncode(<String, Object?>{'recorded': false});
      }
      return jsonEncode(<String, Object?>{
        'recorded': true,
        'record': _recordJson(record),
      });
    },
  ),
];

Map<String, Object?> _recordJson(EscalationRecord record) => <String, Object?>{
  'kernel': record.kernel,
  'profile': record.profile,
  'device': record.device,
  'successCount': record.successCount,
  'failureCount': record.failureCount,
  'proven': record.proven,
  'uid0Verified': record.uid0Verified,
  'lastAt': record.lastAt,
  'lastExitCode': record.lastExitCode,
  'lastDurationMs': record.lastDurationMs,
  'lastUid': record.lastUid,
};
