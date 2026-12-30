import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:streamkit_tts/app/streamkit_app.dart';
import 'package:streamkit_tts/design/streamkit_mark.dart';
import 'package:streamkit_tts/design/streamkit_theme.dart';

import 'support/app_fixture.dart';
import 'support/reader_fixture.dart';

void main() {
  setUpAll(() async {
    await (FontLoader(
      'Space Grotesk',
    )..addFont(rootBundle.load('assets/fonts/SpaceGrotesk.ttf'))).load();
  });

  testWidgets('mascot face and type stay aligned at desktop display scales', (tester) async {
    final reader = ReaderFixture();
    addTearDown(reader.dispose);
    await tester.binding.setSurfaceSize(minimumWindowSize);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final frame = GlobalKey();
    await tester.pumpWidget(RepaintBoundary(key: frame, child: reader.app()));
    await tester.pumpAndSettle();
    final boundary = frame.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final label = tester.getRect(find.text('StreamKit Chat Reader'));
    final icon = tester.getRect(find.byType(ReaderMark));
    final controls = tester.getCenter(find.byIcon(Icons.crop_square));

    // A centered layout box can conceal an off-center shape. Measure the ink
    // of the bundled font and vector mark against the dark title bar.
    for (final scale in [1.0, 1.25, 1.5, 2.0]) {
      final pixels = await tester.runAsync(() async {
        final image = await boundary.toImage(pixelRatio: scale);
        final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
        image.dispose();
        return data!;
      });
      final width = (boundary.size.width * scale).round();
      Rect inkInPixels(Rect box, {bool dark = false}) {
        Rect? bounds;
        for (int y = (box.top * scale).floor(); y < box.bottom * scale; y++) {
          for (int x = (box.left * scale).floor(); x < box.right * scale; x++) {
            final isDark = pixels!.getUint8(4 * (y * width + x)) < 120;
            if (isDark != dark) continue;
            final pixel = Rect.fromLTWH(x.toDouble(), y.toDouble(), 1, 1);
            bounds = bounds?.expandToInclude(pixel) ?? pixel;
          }
        }
        return bounds!;
      }

      final mark = inkInPixels(icon);
      // Within the face, the eyes set the visual center of the wordmark.
      final eyes = inkInPixels(
        Rect.fromPoints(
          icon.topLeft + Offset(icon.width * .2, icon.height * .4),
          icon.topLeft + Offset(icon.width * .8, icon.height * .62),
        ),
        dark: true,
      );
      final text = inkInPixels(label);
      expect(mark.left, closeTo(StreamKitTheme.windowInset * scale, 1));
      expect(mark.width, closeTo(32 * scale, 1));
      expect(mark.height, closeTo(32 * scale, 1));
      expect(eyes.center.dx, closeTo(icon.center.dx * scale, 1));
      expect(text.left - mark.right, closeTo(12 * scale, 1));
      expect(eyes.center.dy, closeTo(controls.dy * scale, 1));
      expect(text.center.dy, closeTo(eyes.center.dy, 1));
    }
  });
}
