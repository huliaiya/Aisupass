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

    // 键盘/底部面板弹出时 viewInsets 会变大；壁纸必须按完整屏幕布局，
    // 否则会被键盘一起顶上去。这里把 viewInsets/viewPadding 剥掉，只保留
    // 屏幕物理尺寸，背景永远铺满整个窗口。
    final MediaQueryData mq = MediaQuery.of(context);
    final Size size = MediaQueryData(
      size: mq.size,
      devicePixelRatio: mq.devicePixelRatio,
    ).size;

    return MediaQuery.removeViewInsets(
      context: context,
      removeBottom: true,
      child: MediaQuery.removeViewPadding(
        context: context,
        removeBottom: true,
        child: Stack(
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
        ),
      ),
    );
  }

  /// 默认背景：几团低透明度彩色光斑。
  ///
  /// 光斑要足够明显：它们是被上层玻璃模糊、放大成色域的素材，太淡的话
  /// 背景接近纯灰，玻璃压上去就是一张白纸。中心位置用屏幕宽高的比例表示，
  /// 换机型时相对位置不变，不会错位。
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
        alpha: isDark ? 0.52 : 0.50,
      ),
      // 右下：第三色，与左上形成对角张力。
      _Glow(
        center: const Offset(1.02, 0.92),
        extent: 1.15,
        color: scheme.tertiary,
        alpha: isDark ? 0.46 : 0.44,
      ),
      // 右上偏中：第二色，填补上中部的纯色空档。
      _Glow(
        center: const Offset(0.92, 0.16),
        extent: 0.80,
        color: scheme.secondary,
        alpha: isDark ? 0.40 : 0.36,
      ),
      // 左下：主色的小一团，避免底部整片死平。
      _Glow(
        center: const Offset(0.16, 0.88),
        extent: 0.72,
        color: scheme.primary,
        alpha: isDark ? 0.36 : 0.32,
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

  /// 自定义背景图：铺满屏幕，盖一层与主题同调的遮罩，再叠径向暗角。
  ///
  /// 遮罩是关键：壁纸明暗是用户随便选的，可能与当前主题完全相反
  /// （浅色主题配一张暗壁纸）。不统一基调，白卡压在暗图上、黑字落在暗区，
  /// 就会一半透明一半实心、还看不清。遮罩把壁纸整体拉到主题的明度，
  /// 保留图案但让所有前景重新一致。
  Widget _photoLayer(
    BuildContext context,
    File image,
    double opacity,
    bool isDark,
  ) {
    final double alpha = opacity.clamp(0, 1);
    final Color base = isDark
        ? AppColors.darkScaffold
        : AppColors.lightScaffold;
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        // 用叠色而不是 Opacity 包图片：Opacity 会开一个 saveLayer，而它上层
        // 还有 BackdropFilter，两个临时缓冲叠在一起会在重绘时闪。
        Image.file(
          image,
          key: ValueKey<String>(image.path),
          fit: BoxFit.cover,
          alignment: Alignment.center,
          // 重建时不闪白：同一文件路径重新走一遍解码会先绘制空帧。
          gaplessPlayback: true,
          errorBuilder: (BuildContext context, Object error, StackTrace? st) =>
              const SizedBox.shrink(),
        ),
        // 主题色遮罩：壁纸可能是高对比动漫图（黑发+亮高光），遮罩必须够重
        // 才能压平对比度，否则卡片底下的深色块会让黑字完全看不清。
        // 浅色 68% / 深色 72%，壁纸图案仍在，但只剩淡淡的层次。
        IgnorePointer(
          child: ColoredBox(
            color: base.withValues(alpha: isDark ? 0.72 : 0.68),
          ),
        ),
        if (alpha < 1)
          IgnorePointer(
            child: ColoredBox(color: base.withValues(alpha: 1 - alpha)),
          ),
        IgnorePointer(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                radius: 0.95,
                colors: <Color>[
                  Colors.transparent,
                  Colors.black.withValues(alpha: isDark ? 0.30 : 0.10),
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
        // 背景层单独成一个 layer：它下面的内容不会变，上层滚动时不该让它
        // 跟着重绘。不加这层的话，每次列表滚动背景都要重新合成一遍。
        const RepaintBoundary(child: AppBackground()),
        ?child,
      ],
    );
  }
}

/// 给单个路由垫一层壁纸。路由自带不透明背景，侧滑返回时才不会透出下层路由。
class AppRouteBackground extends StatelessWidget {
  const AppRouteBackground({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        const RepaintBoundary(child: AppBackground()),
        child,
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
