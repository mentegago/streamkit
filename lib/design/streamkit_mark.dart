import 'package:flutter/material.dart';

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
      StreamKitMark.inline(bodyHeight: StreamKitTheme.brandHeight),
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

/// The same mark is used in the title bar and the Windows icon.
class StreamKitMark extends CustomPainter {
  const StreamKitMark() : _viewBox = const Rect.fromLTWH(0, 0, 26, 26);
  const StreamKitMark._inline() : _viewBox = _inlineBox;

  // The body spans x=1..25 and y=1..21. Let the four-unit tail hang
  // below the baseline and reserve the same space above the bubble.
  static const _inlineBox = Rect.fromLTRB(1, -3, 25, 25);
  final Rect _viewBox;

  static Widget inline({required double bodyHeight}) => CustomPaint(
    size: _inlineBox.size * (bodyHeight / 20),
    painter: const StreamKitMark._inline(),
  );

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / _viewBox.width);
    canvas.translate(-_viewBox.left, -_viewBox.top);
    final bubble = Path()
      ..moveTo(7, 1)
      ..lineTo(19, 1)
      ..quadraticBezierTo(25, 1, 25, 7)
      ..lineTo(25, 15)
      ..quadraticBezierTo(25, 21, 19, 21)
      ..lineTo(12, 21)
      ..lineTo(6, 25)
      ..lineTo(6, 21)
      ..quadraticBezierTo(1, 20, 1, 15)
      ..lineTo(1, 7)
      ..quadraticBezierTo(1, 1, 7, 1);
    canvas.drawPath(bubble, Paint()..color = StreamKitColors.butter);
    final bars = Paint()
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..color = StreamKitColors.ink;
    for (final (i, h) in [1.0, 3.5, 5.5, 2.0, 3.0].indexed) {
      final x = 6 + i * 3.5;
      canvas.drawLine(Offset(x, 11 - h), Offset(x, 11 + h), bars);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(StreamKitMark oldDelegate) => _viewBox != oldDelegate._viewBox;
}
