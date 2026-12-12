import 'dart:ui';

import 'package:Aisupass/core/extensions/context_extensions.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

/// 毛玻璃表面。
///
/// 卡片、弹层、导航栏的统一底。做成一圈 [BackdropFilter] 而不是直接调半透明
/// 颜色：没有模糊的半透明只会让下层文字透上来，看起来是脏的。
///
/// [blur] 默认 18：再大在低端机上是肉眼看不出的差别，但每帧代价翻倍。
class AppGlass extends StatelessWidget {
  const AppGlass({
    super.key,
    required this.child,
    this.borderRadius,
    this.blur = 18,
    this.padding,
    this.margin,
    this.color,
    this.borderColor,
    this.borderWidth = 1,
  });

  final Widget child;

  /// 圆角；传入后同时用来裁剪模糊范围与子节点。
  final BorderRadius? borderRadius;

  final double blur;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;

  /// 自定义底色；不传时按明暗与主题推导。
  final Color? color;

  final Color? borderColor;
  final double borderWidth;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = context.colorScheme;
    final BorderRadius radius = borderRadius ?? BorderRadius.circular(16.r);
    final Color fill =
        color ??
        scheme.surface.withValues(alpha: context.isDark ? 0.56 : 0.62);

    return Padding(
      padding: margin ?? EdgeInsets.zero,
      child: ClipRRect(
        borderRadius: radius,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
          child: Container(
            decoration: BoxDecoration(
              color: fill,
              borderRadius: radius,
              border: Border.all(
                color:
                    borderColor ??
                    scheme.outline.withValues(alpha: context.isDark ? 0.18 : 0.12),
                width: borderWidth,
              ),
            ),
            padding: padding,
            child: child,
          ),
        ),
      ),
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
    this.blur = 18,
    this.color,
    this.borderColor,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final BorderRadius? borderRadius;
  final EdgeInsetsGeometry? padding;
  final double blur;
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
/// 消耗一次采样却看不出效果。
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
