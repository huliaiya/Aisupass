import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// 脑子图标：深度思考相关入口与思考过程卡片共用。
///
/// SVG 用描边绘制，按主题色着色；尺寸由调用方按平台换算后传入。
class AppBrainIcon extends StatelessWidget {
  const AppBrainIcon({super.key, required this.size, required this.color});

  /// 图标资源路径。
  static const String asset = 'assets/images/icons/brain.svg';

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SvgPicture.asset(
      asset,
      width: size,
      height: size,
      colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
    );
  }
}
