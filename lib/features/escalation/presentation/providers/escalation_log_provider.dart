import 'package:flutter/foundation.dart';

import 'package:Aisupass/features/escalation/domain/enums/escalation_mode.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'escalation_log_provider.g.dart';

/// 提权执行日志的一行。
///
/// 模式为空表示这段输出没归属于某条具体路线（例如纯终端会话），此时界面省略
/// 模式标签，只显示时间和内容。
@immutable
class EscalationLogLine {
  const EscalationLogLine({
    required this.time,
    required this.mode,
    required this.text,
  });

  final DateTime time;
  final EscalationMode? mode;
  final String text;
}

/// 手动提权页下半部分的实时日志的状态。
///
/// 常驻内存、跨页面存活：终端页执行完回到手动页时日志还在。只留最近若干行，
/// 防止一次长跑把内存撑起来。`activeMode` 由发起执行的页面设置，之后终端
/// 输出自动归到这条路线名下。
@immutable
class EscalationLogState {
  const EscalationLogState({
    this.lines = const <EscalationLogLine>[],
    this.activeMode,
  });

  final List<EscalationLogLine> lines;
  final EscalationMode? activeMode;
}

@Riverpod(keepAlive: true)
class EscalationLog extends _$EscalationLog {
  static const int _maxLines = 500;

  @override
  EscalationLogState build() => const EscalationLogState();

  /// 执行前标定本轮路线；终端输出据此打上模式标签。
  void setActiveMode(EscalationMode? mode) {
    state = EscalationLogState(lines: state.lines, activeMode: mode);
  }

  /// 附加一行；超出上限时丢掉最旧的行。
  void append(String text, {EscalationMode? mode}) {
    if (text.isEmpty) return;
    final List<EscalationLogLine> lines = <EscalationLogLine>[
      ...state.lines,
      EscalationLogLine(
        time: DateTime.now(),
        mode: mode ?? state.activeMode,
        text: text,
      ),
    ];
    final EscalationMode? active = state.activeMode;
    state = lines.length > _maxLines
        ? EscalationLogState(
            lines: lines.sublist(lines.length - _maxLines),
            activeMode: active,
          )
        : EscalationLogState(lines: lines, activeMode: active);
  }

  /// 把一整块输出按行拆开追加；pty 原生块常带 `\r\n`，统一按换行切。
  void appendBlock(String block, {EscalationMode? mode}) {
    for (final String part in block.split(RegExp(r'\r?\n'))) {
      append(part, mode: mode);
    }
  }

  void clear() => state = const EscalationLogState();
}
