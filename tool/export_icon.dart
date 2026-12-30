// flutter test tool/export_icon.dart
// Frame the shared title bar mascot for the Windows app and installer.
// Review the export under build/ before copying it into the runner.
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:streamkit_tts/design/streamkit_mark.dart';

void _paintTile(Canvas canvas, double side) {
  // Preserve clear corners and a visible edge even at 16 px.
  final tile = RSuperellipse.fromRectAndRadius(
    Rect.fromLTWH(0, 0, side, side),
    Radius.circular(math.max(4.5, side * .24)),
  );
  final start = Offset(side * .25, 0);
  final end = Offset(side * .65, side);
  final rim = math.max(.75, side * .006);
  // Two filled shapes keep the highlight inside the continuous corners.
  canvas
    ..drawRSuperellipse(
      tile,
      Paint()
        ..shader = Gradient.linear(
          start,
          end,
          const [Color(0xFF696E88), Color(0xFF3C4058), Color(0xFF28293C)],
          const [0, .5, 1],
        ),
    )
    ..drawRSuperellipse(
      tile.deflate(rim),
      Paint()
        ..shader = Gradient.linear(start, end, const [Color(0xFF373E60), Color(0xFF14152A)]),
    );
}

Future<Uint8List> _render(PictureInfo mark, int size, {bool framed = false}) async {
  final recorder = PictureRecorder();
  final canvas = Canvas(recorder);
  final side = size.toDouble();
  var width = side * .95;
  if (framed) {
    _paintTile(canvas, side);
    // Give the face more pixels in the smallest shell icons.
    width = side * (size <= 24 ? .80 : .71);
  }

  final inset = (side - width) / 2;
  // Center the eyes in the tile, leaving a little more room below the tail.
  canvas
    ..translate(inset, framed ? inset - side * .014 : inset)
    ..scale(width / mark.size.width);
  canvas.drawPicture(mark.picture);
  final picture = recorder.endRecording();
  final image = await picture.toImage(size, size);
  picture.dispose();
  final data = await image.toByteData(format: ImageByteFormat.png);
  image.dispose();
  return data!.buffer.asUint8List();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('export multi-resolution Windows icon', () async {
    const sizes = [16, 20, 24, 32, 40, 48, 64, 128, 256];
    final mark = await vg.loadPicture(ReaderMark.source, null);
    addTearDown(mark.picture.dispose);
    final folder = await Directory('build/previews').create(recursive: true);
    // An ICO header, one directory entry per size, then the PNG payloads.
    final header = ByteData(6 + 16 * sizes.length)
      ..setUint16(2, 1, Endian.little)
      ..setUint16(4, sizes.length, Endian.little);
    final payload = BytesBuilder(copy: false);
    for (final (index, size) in sizes.indexed) {
      final png = await _render(mark, size, framed: true);
      final entry = 6 + index * 16;
      final dimension = size == 256 ? 0 : size;
      header
        ..setUint8(entry, dimension)
        ..setUint8(entry + 1, dimension)
        ..setUint16(entry + 4, 1, Endian.little)
        ..setUint16(entry + 6, 32, Endian.little)
        ..setUint32(entry + 8, png.length, Endian.little)
        ..setUint32(entry + 12, header.lengthInBytes + payload.length, Endian.little);
      payload.add(png);
    }
    final icon = BytesBuilder(copy: false)
      ..add(header.buffer.asUint8List())
      ..add(payload.takeBytes());
    await File('${folder.path}/app_icon.ico').writeAsBytes(icon.takeBytes());
    final largeIcon = await _render(mark, 1024, framed: true);
    await File('${folder.path}/app_icon.png').writeAsBytes(largeIcon);
    await File('${folder.path}/mark.png').writeAsBytes(await _render(mark, 256));
    await File('${folder.path}/chat-reader.png').writeAsBytes(await _render(mark, 1024));
  });
}
