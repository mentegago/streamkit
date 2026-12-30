import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../app_brand.dart';
import 'streamkit_theme.dart';

/// The family name and product share a baseline, even at large text sizes.
class ReaderWordmark extends StatelessWidget {
  const ReaderWordmark({super.key});

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    spacing: 12,
    children: [
      // Align the eyes with the type. The crest sits slightly above the face.
      const Padding(padding: EdgeInsets.only(bottom: 2), child: ReaderMark()),
      Flexible(
        // Optically center the capitals in Space Grotesk's line box.
        child: Padding(
          padding: const EdgeInsets.only(bottom: 1),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: '${AppBrand.family} ',
                    style: TextStyle(
                      color: context.colors.onSurfaceVariant,
                      fontSize: 20,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const TextSpan(text: AppBrand.product),
                ],
              ),
              style: context.type.titleLarge!.copyWith(
                color: context.colors.onSurface,
                fontSize: 21,
                height: 1,
                letterSpacing: -0.65,
              ),
              maxLines: 1,
              softWrap: false,
            ),
          ),
        ),
      ),
    ],
  );
}

/// The title bar and Windows icon exporter use the same artwork.
class ReaderMark extends StatelessWidget {
  const ReaderMark({super.key, this.size = 32});

  static const source = SvgAssetLoader('assets/images/chat_reader.svg');
  final double size;

  @override
  Widget build(BuildContext context) =>
      SvgPicture(source, width: size, height: size, excludeFromSemantics: true);
}
