import 'dart:io';

import 'package:Aisupass/core/extensions/context_extensions.dart';
import 'package:Aisupass/core/providers/glass_settings_provider.dart';
import 'package:Aisupass/core/themes/app_colors.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

/// 全屏背景层，铺在 [MaterialApp] 的最底下。
///
/// 只做一件事：给上层的毛玻璃提供「有内容的东西去模糊」。模糊一块纯色得到的
/// 还是同一块纯色，所以以前的不透明底色让玻璃看起来跟普通半透明色块没区别。
class AppBackground extends HookConsumerWidget {
  const AppBackground({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final GlassSettings settings = ref.watch(glassSettingsProvider);
    final Size size = MediaQuery.sizeOf(context);

    // 只按文件名重新解析：换图时文件名会变，其余参数变化不该触发一次磁盘 IO。
    final AsyncSnapshot<File?> background = useFuture(
      useMemoized(
        () => resolveGlassBackground(settings.backgroundPath),
        <Object?>[settings.backgroundPath],
      ),
      initialData: null,
    );

    final File? image = background.data;
    final bool isDark = context.isDark;

    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        ColoredBox(
          color: isDark ? AppColors.darkScaffold : AppColors.lightScaffold,
        ),
        if (image == null)
          ..._glows(context, size)
        else
          _photoLayer(context, image, settings.backgroundOpacity, isDark),
      ],
    );
  }

  /// 默认背景：几团低透明度彩色光斑。
  ///
  /// 光斑本身几乎看不见，它的作用是被上层玻璃模糊、放大成一块有明暗过渡的
  /// 色域。中心位置用屏幕宽高的比例表示，换机型时相对位置不变，不会错位。
  List<Widget> _glows(BuildContext context, Size size) {
    final bool isDark = context.isDark;
    final ColorScheme scheme = context.colorScheme;
    final double short = size.shortestSide;

    final List<_Glow> glows = <_Glow>[
      // 左上：主色，压住标题区，玻璃卡片浮上来时最明显。
      _Glow(
        center: const Offset(-0.05, -0.02),
        extent: 1.05,
        color: scheme.primary,
        alpha: isDark ? 0.42 : 0.32,
      ),
      // 右下：第三色，与左上形成对角张力。
      _Glow(
        center: const Offset(1.02, 0.92),
        extent: 1.15,
        color: scheme.tertiary,
        alpha: isDark ? 0.36 : 0.28,
      ),
      // 右上偏中：第二色，填补上中部的纯色空档。
      _Glow(
        center: const Offset(0.92, 0.16),
        extent: 0.80,
        color: scheme.secondary,
        alpha: isDark ? 0.30 : 0.22,
      ),
      // 左下：主色的小一团，避免底部整片死平。
      _Glow(
        center: const Offset(0.16, 0.88),
        extent: 0.72,
        color: scheme.primary,
        alpha: isDark ? 0.28 : 0.20,
      ),
    ];

    return glows.map((_Glow glow) {
      final double diameter = short * glow.extent;
      return Positioned(
        left: size.width * glow.center.dx - diameter / 2,
        top: size.height * glow.center.dy - diameter / 2,
        width: diameter,
        height: diameter,
        child: IgnorePointer(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                // 中段再压一次透明度，边缘收得比纯线性更自然。
                colors: <Color>[
                  glow.color.withValues(alpha: glow.alpha),
                  glow.color.withValues(alpha: glow.alpha * 0.5),
                  glow.color.withValues(alpha: 0),
                ],
                stops: const <double>[0, 0.45, 1],
              ),
            ),
          ),
        ),
      );
    }).toList();
  }

  /// 自定义背景图：铺满屏幕，再叠一层径向暗角。
  ///
  /// 暗角是为了对比度：用户很可能选一张亮色照片，四周如果不压暗，白底卡片
  /// 压上去就只剩一条淡淡的边，玻璃的层次完全消失。
  Widget _photoLayer(
    BuildContext context,
    File image,
    double opacity,
    bool isDark,
  ) {
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        Opacity(
          opacity: opacity.clamp(0, 1),
          child: Image.file(
            image,
            fit: BoxFit.cover,
            alignment: Alignment.center,
            // 重建时不闪白：同一文件路径重新走一遍解码会先绘制空帧。
            gaplessPlayback: true,
            errorBuilder: (BuildContext context, Object error, StackTrace? st) =>
                const SizedBox.shrink(),
          ),
        ),
        IgnorePointer(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                radius: 0.95,
                colors: <Color>[
                  Colors.transparent,
                  Colors.black.withValues(alpha: isDark ? 0.50 : 0.30),
                ],
                stops: const <double>[0.45, 1],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// 把背景垫在路由内容之下的外壳。
///
/// 放在 [MaterialApp.builder] 里而不是每个页面的 Scaffold 里：页面一多就漏，
/// 而且弹层、抽屉也要能透出同一张背景。
class AppBackgroundShell extends StatelessWidget {
  const AppBackgroundShell({super.key, required this.child});

  final Widget? child;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        const AppBackground(),
        if (child != null) child!,
      ],
    );
  }
}

/// 一团径向光斑：[center] 是屏幕宽高的比例坐标，[extent] 是直径相对屏幕
/// 最短边的倍数。
class _Glow {
  const _Glow({
    required this.center,
    required this.extent,
    required this.color,
    required this.alpha,
  });

  final Offset center;
  final double extent;
  final Color color;
  final double alpha;
}
