import 'dart:async';
import 'dart:ui';

import 'package:Aisupass/core/extensions/context_extensions.dart';
import 'package:Aisupass/core/providers/glass_settings_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

/// 全局滚动状态：列表滚动期间关掉所有玻璃卡片的 BackdropFilter。
///
/// Flutter 的 BackdropFilter 在滚动时会按「当前屏幕可见内容」重新采样，卡片
/// 进出视口时采到的明暗不停变化，看起来就是卡片忽明忽暗、甚至变透明
/// （Flutter issue #104769 / #138940，引擎预期行为，无 app 层根治）。
/// 滚动时用户注意力在运动上，用纯半透明色替代模糊完全看不出差别，却能让
/// 画面稳定；停止滚动后再恢复模糊。
final ValueNotifier<bool> glassScrolling = ValueNotifier<bool>(false);
Timer? _resumeTimer;

void markGlassScrolling() {
  glassScrolling.value = true;
  _resumeTimer?.cancel();
  // 停止滚动后再恢复，避免滚动间隙反复开关滤镜造成跳变。
  _resumeTimer = Timer(const Duration(milliseconds: 180), () {
    glassScrolling.value = false;
  });
}

/// 毛玻璃表面。
///
/// 卡片、弹层、导航栏的统一底。做成一圈 [BackdropFilter] 而不是直接调半透明
/// 颜色：没有模糊的半透明只会让下层文字透上来，看起来是脏的。
///
/// 模糊半径与表面不透明度默认跟随 [glassSettingsProvider]：用户在设置里拉的是
/// 同一份参数，写死会让滑块看起来没反应。个别需要固定对比度的区域仍可显式传
/// [blur] / [color] 覆盖。
class AppGlass extends ConsumerWidget {
  const AppGlass({
    super.key,
    required this.child,
    this.borderRadius,
    this.blur,
    this.padding,
    this.margin,
    this.color,
    this.borderColor,
    this.borderWidth = 1,
  });

  final Widget child;

  /// 圆角；传入后同时用来裁剪模糊范围与子节点。
  final BorderRadius? borderRadius;

  /// 模糊半径；不传时读设置里的 [GlassSettings.blurSigma]。
  final double? blur;

  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;

  /// 自定义底色；不传时用主题 surface 叠设置里的 [GlassSettings.surfaceAlpha]。
  final Color? color;

  final Color? borderColor;
  final double borderWidth;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final GlassSettings settings = ref.watch(glassSettingsProvider);
    final ColorScheme scheme = context.colorScheme;
    final BorderRadius radius = borderRadius ?? BorderRadius.circular(16.r);
    final double sigma = blur ?? settings.blurSigma;
    final Color fill =
        color ?? scheme.surface.withValues(alpha: settings.surfaceAlpha);
    final Color stroke =
        borderColor ??
        scheme.outline.withValues(alpha: context.isDark ? 0.18 : 0.12);

    // 贴边的矩形（输入栏、状态条）不是浮起的卡片：投影会糊到屏幕边缘，边缘
    // 高光也没有厚度可依，这两层直接省掉。
    final bool floating = radius != BorderRadius.zero;

    Widget surface = Container(
      decoration: BoxDecoration(
        color: fill,
        borderRadius: radius,
        border: Border.all(color: stroke, width: borderWidth),
      ),
      padding: padding,
      child: child,
    );

    if (floating) {
      // 内描边没法直接写成「上亮下暗」的 Border：带 borderRadius 的描边必须是
      // 均匀的四边同色，非均匀 Border 会把圆角丢掉。改成裁剪内的渐变叠层。
      surface = Stack(
        children: <Widget>[
          surface,
          Positioned.fill(
            child: IgnorePointer(
              child: _GlassEdge(radius: radius, isDark: context.isDark),
            ),
          ),
        ],
      );
    }

    // sigma 为 0 时连 BackdropFilter 一起跳过：没有模糊还每帧做一次全屏采样，
    // 白白掉帧。
    // 滚动期间用 ValueListenableBuilder 切回纯色：跳过 BackdropFilter 那次
    // 「按可见内容重新采样」，卡片就不会忽明忽暗。停下 180ms 后恢复模糊。
    final Widget body = ValueListenableBuilder<bool>(
      valueListenable: glassScrolling,
      builder: (BuildContext context, bool scrolling, Widget? child) {
        if (sigma <= 0 || scrolling) return surface;
        return BackdropFilter(filter: _glassFilter(sigma), child: surface);
      },
    );

    return Padding(
      padding: margin ?? EdgeInsets.zero,
      child: DecoratedBox(
        // 投影必须画在裁剪之外：ClipRRect 会把阴影一起裁掉，卡片就贴回背景上。
        decoration: BoxDecoration(
          borderRadius: radius,
          boxShadow: floating
              ? <BoxShadow>[
                  BoxShadow(
                    // 深色背景上同样的透明度看不出层次，要更重一点才浮得起来。
                    color: Colors.black.withValues(
                      alpha: context.isDark ? 0.14 : 0.06,
                    ),
                    blurRadius: 20,
                    offset: const Offset(0, 6),
                  ),
                ]
              : null,
        ),
        child: ClipRRect(borderRadius: radius, child: body),
      ),
    );
  }
}

/// 毛玻璃的模糊滤镜。
///
/// 曾经叠了饱和度矩阵想模拟玻璃聚光，但 ColorFilter.matrix 在 saveLayer
/// 边界会加剧滚动时的透明度跳变（Flutter #104769），得不偿失，去掉。
ImageFilter _glassFilter(double sigma) => ImageFilter.blur(
  sigmaX: sigma,
  sigmaY: sigma,
  // 滚动时 backdrop 采样到视口边缘外，clamp 强制用边缘像素，避免采样越界
  // 导致卡片忽明忽暗（Flutter #104769 / #138940）。
  tileMode: TileMode.clamp,
);

/// 玻璃的边缘质感：顶部一道 1px 高光，加一层「上亮下暗」的竖向渐变。
///
/// 真实玻璃的厚度是靠边缘折射读出来的——少了这两层，半透明色块看着就只是
/// 一张磨砂纸。
class _GlassEdge extends StatelessWidget {
  const _GlassEdge({required this.radius, required this.isDark});

  final BorderRadius radius;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: radius,
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: <Color>[
                Colors.white.withValues(alpha: isDark ? 0.10 : 0.16),
                Colors.transparent,
                Colors.black.withValues(alpha: isDark ? 0.12 : 0.04),
              ],
              stops: const <double>[0, 0.22, 1],
            ),
          ),
        ),
        // 高光两端淡出：满强度的白线压在圆角上会露出裁切的锯齿。
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          child: Container(
            height: 1,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: <Color>[
                  Colors.white.withValues(alpha: 0),
                  Colors.white.withValues(alpha: isDark ? 0.16 : 0.22),
                  Colors.white.withValues(alpha: 0),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// 可点按的毛玻璃卡片。
///
/// 单独封一层是为了解决一个问题：`InkWell` 的水波纹画在最近的 [Material] 上，
/// 不会被外层 `Container` 的圆角裁剪——长按时会露出四个灰色方角。这里把
/// [Material] 放在裁剪之内、透明背景，水波纹就只在圆角内可见。
class AppGlassCard extends StatelessWidget {
  const AppGlassCard({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.borderRadius,
    this.padding,
    this.blur,
    this.color,
    this.borderColor,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final BorderRadius? borderRadius;
  final EdgeInsetsGeometry? padding;

  /// 不传时跟随毛玻璃设置；透传给 [AppGlass]。
  final double? blur;

  final Color? color;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    final BorderRadius radius = borderRadius ?? BorderRadius.circular(16.r);
    return AppGlass(
      borderRadius: radius,
      blur: blur,
      color: color,
      borderColor: borderColor,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          onLongPress: onLongPress,
          borderRadius: radius,
          child: padding == null
              ? child
              : Padding(padding: padding!, child: child),
        ),
      ),
    );
  }
}

/// 圆角裁剪的可点按表面；用在已经有底色、只需要修水波纹的场景。
///
/// 与 [AppGlassCard] 的区别是它不加模糊——内容是纯色卡片时，模糊只会额外
/// 消耗一次采样却看不出效果，所以这里也不读毛玻璃设置。
class AppInkCard extends StatelessWidget {
  const AppInkCard({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.borderRadius,
    this.color,
    this.padding,
    this.border,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final BorderRadius? borderRadius;
  final Color? color;
  final EdgeInsetsGeometry? padding;
  final BoxBorder? border;

  @override
  Widget build(BuildContext context) {
    final BorderRadius radius = borderRadius ?? BorderRadius.circular(14.r);
    return Container(
      decoration: BoxDecoration(
        color: color,
        borderRadius: radius,
        border: border,
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          onLongPress: onLongPress,
          borderRadius: radius,
          child: padding == null
              ? child
              : Padding(padding: padding!, child: child),
        ),
      ),
    );
  }
}
