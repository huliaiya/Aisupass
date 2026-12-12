import 'package:Aisupass/common/widgets/app_brain_icon.dart';
import 'package:Aisupass/core/extensions/context_extensions.dart';
import 'package:Aisupass/core/utils/platform.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

/// 思考过程。
///
/// 与工具步骤同款单行样式：图标 + 摘要 + 展开箭头，
/// 不填充、不描边，避免抢占对话正文的视觉重心。
///
/// 折叠态固定露出两行预览，不随思考状态变化：早期版本在 [active] 时
/// 直接全量展开、思考结束又自动收回，列表会在生成过程中反复跳动，
/// 长思考也会把正文顶到屏幕外。需要全文时点一下即可展开。
class ChatReasoningCard extends HookWidget {
  const ChatReasoningCard({
    super.key,
    required this.reasoning,
    this.active = false,
  });

  /// 折叠态露出的行数。
  static const int collapsedLines = 2;

  final String reasoning;

  /// 模型仍处于思考阶段（尚未输出正文）。
  final bool active;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = context.colorScheme;
    final bool isDesktop = isDesktopPlatform;
    final Color muted = colors.onSurfaceVariant.withValues(alpha: 0.6);

    // 一律从折叠态开始：展开与否只由用户点击决定，不受 [active] 影响。
    final ValueNotifier<bool> expanded = useState(false);
    final ObjectRef<Stopwatch?> stopwatch = useRef<Stopwatch?>(null);
    final ValueNotifier<Duration?> elapsed = useState<Duration?>(null);

    // 思考进行中用呼吸式明暗变化代替转圈：图标保持脑子，动画只表示「还在想」。
    final AnimationController pulse = useAnimationController(
      duration: const Duration(milliseconds: 900),
    );
    useEffect(() {
      if (active) {
        pulse.repeat(reverse: true);
        return null;
      }
      pulse.stop();
      pulse.value = 1;
      return null;
    }, <Object?>[active]);

    // 本地计时：首次进入思考阶段开始，结束思考时冻结。
    useEffect(() {
      if (active) {
        stopwatch.value ??= Stopwatch()..start();
        return null;
      }
      final Stopwatch? watch = stopwatch.value;
      if (watch != null && watch.isRunning) {
        watch.stop();
        elapsed.value = watch.elapsed;
      }
      return null;
    }, <Object?>[active]);

    final String title = active
        ? context.l10n.chatThinking
        : (elapsed.value == null
              ? context.l10n.chatThought
              : context.l10n.chatThoughtFor(_formatSeconds(elapsed.value!)));
    final String text = active ? '$reasoning▌' : reasoning;

    final TextStyle bodyStyle = TextStyle(
      fontSize: isDesktop ? 12.5 : 12.5.sp,
      height: 1.55,
      color: colors.onSurfaceVariant,
    );

    return Padding(
      padding: EdgeInsets.only(bottom: isDesktop ? 2 : 2.h),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          InkWell(
            onTap: () => expanded.value = !expanded.value,
            borderRadius: BorderRadius.circular(isDesktop ? 6 : 6.r),
            child: Padding(
              padding: EdgeInsets.symmetric(
                vertical: isDesktop ? 5 : 5.h,
                horizontal: isDesktop ? 2 : 2.w,
              ),
              child: Row(
                children: <Widget>[
                  SizedBox(
                    width: isDesktop ? 16 : 16.w,
                    height: isDesktop ? 16 : 16.w,
                    child: Center(
                      child: FadeTransition(
                        opacity: Tween<double>(begin: 0.4, end: 1).animate(
                          CurvedAnimation(parent: pulse, curve: Curves.easeInOut),
                        ),
                        child: AppBrainIcon(
                          size: isDesktop ? 15 : 15.sp,
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
                  SizedBox(width: isDesktop ? 8 : 8.w),
                  Expanded(
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: isDesktop ? 12.5 : 12.5.sp,
                        height: 1.3,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                  SizedBox(width: isDesktop ? 4 : 4.w),
                  SizedBox(
                    width: isDesktop ? 15 : 15.w,
                    height: isDesktop ? 15 : 15.w,
                    child: Icon(
                      expanded.value
                          ? Icons.expand_less_rounded
                          : Icons.expand_more_rounded,
                      size: isDesktop ? 15 : 15.sp,
                      color: muted,
                    ),
                  ),
                ],
              ),
            ),
          ),
          Container(
            margin: EdgeInsets.only(
              left: isDesktop ? 8 : 8.w,
              bottom: isDesktop ? 4 : 4.h,
            ),
            padding: EdgeInsets.only(
              left: isDesktop ? 10 : 10.w,
              top: isDesktop ? 2 : 2.h,
              bottom: isDesktop ? 2 : 2.h,
            ),
            decoration: BoxDecoration(
              border: Border(
                left: BorderSide(
                  color: colors.outlineVariant.withValues(alpha: 0.6),
                ),
              ),
            ),
            // 折叠态用 Text 才能拿到省略号；展开态换成可选中的全文。
            child: expanded.value
                ? SelectableText(text, style: bodyStyle)
                : Text(
                    text,
                    maxLines: collapsedLines,
                    overflow: TextOverflow.ellipsis,
                    style: bodyStyle,
                  ),
          ),
        ],
      ),
    );
  }
}

/// 只保留秒数部分，交给 l10n 拼接单位。
String _formatSeconds(Duration duration) {
  final int ms = duration.inMilliseconds;
  if (ms < 1000) return (ms / 1000).toStringAsFixed(1);
  final double seconds = ms / 1000;
  return seconds.toStringAsFixed(seconds >= 10 ? 0 : 1);
}
