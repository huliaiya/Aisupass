import 'package:Aisupass/features/escalation/domain/enums/escalation_mode.dart';

/// 单个提权模式对本机的推荐结论。
///
/// 手写而不用 freezed：[score]/[rank] 每次算分都会变，进生成链只会徒增 codegen
/// 负担；这里是只读值对象，const 构造足够。
class ModeRecommendation {
  const ModeRecommendation({
    required this.mode,
    required this.score,
    required this.rank,
    required this.usable,
    required this.reason,
  });

  final EscalationMode mode;
  final int score;

  /// 1 起排；[usable] 的永远排在不可用前面。
  final int rank;

  /// 本机此刻能否走这条路线。
  final bool usable;

  /// 人话说明：为什么推荐、或为什么不可用。
  final String reason;

  @override
  String toString() =>
      'ModeRecommendation(${mode.id}, score=$score, rank=$rank, '
      'usable=$usable, reason="$reason")';
}
