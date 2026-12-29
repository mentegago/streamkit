import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// A monochrome asset that follows the surrounding control's icon theme.
/// The control supplies the accessible label.
class AssetIcon extends StatelessWidget {
  const AssetIcon(this.asset, {super.key, this.size, this.color});

  final String asset;
  final double? size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = IconTheme.of(context);
    final dimension = size ?? theme.size;
    return SvgPicture.asset(
      asset,
      width: dimension,
      height: dimension,
      excludeFromSemantics: true,
      colorFilter: ColorFilter.mode(color ?? theme.color!, BlendMode.srcIn),
    );
  }
}
