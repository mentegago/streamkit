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

  testWidgets('painted bubble and type stay aligned at desktop display scales', (tester) async {
    final reader = ReaderFixture();
    addTearDown(reader.dispose);
    await tester.binding.setSurfaceSize(minimumWindowSize);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final frame = GlobalKey();
    await tester.pumpWidget(RepaintBoundary(key: frame, child: reader.app()));
    await tester.pumpAndSettle();
    final boundary = frame.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final label = tester.getRect(find.text('StreamKit Chat Reader'));
    final icon = tester.getRect(
      find.descendant(of: find.byType(ReaderWordmark), matching: find.byType(CustomPaint)),
    );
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
      Rect ink(Rect box) {
        Rect? bounds;
        for (int y = (box.top * scale).floor(); y < box.bottom * scale; y++) {
          for (int x = (box.left * scale).floor(); x < box.right * scale; x++) {
            if (pixels!.getUint8(4 * (y * width + x)) < 120) continue;
            final pixel = Rect.fromLTWH(x / scale, y / scale, 1 / scale, 1 / scale);
            bounds = bounds?.expandToInclude(pixel) ?? pixel;
          }
        }
        return bounds!;
      }

      final mark = ink(icon);
      // The right half contains the bubble body without the lower-left tail.
      final body = ink(Rect.fromLTRB(icon.center.dx, icon.top, icon.right, icon.bottom));
      final text = ink(label);
      final tolerance = 1 / scale;
      expect(mark.left, closeTo(StreamKitTheme.windowInset, tolerance));
      expect(mark.top, closeTo(mark.left, tolerance));
      expect(text.left - mark.right, closeTo(12, tolerance));
      expect(body.center.dy, closeTo(controls.dy, tolerance));
      expect(text.center.dy, closeTo(body.center.dy, tolerance));
    }
  });
}
