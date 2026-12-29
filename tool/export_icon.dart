// flutter test tool/export_icon.dart
// The Windows runner and title bar use one vector drawing. The export stays
// under build/ until it has been reviewed and copied into the runner.
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:streamkit_tts/design/streamkit_mark.dart';

Future<Uint8List> _render(int size) async {
  final recorder = PictureRecorder();
  const StreamKitMark().paint(Canvas(recorder), Size.square(size.toDouble()));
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
    final folder = await Directory('build/previews').create(recursive: true);
    // An ICO header, one directory entry per size, then the PNG payloads.
    final header = ByteData(6 + 16 * sizes.length)
      ..setUint16(2, 1, Endian.little)
      ..setUint16(4, sizes.length, Endian.little);
    final payload = BytesBuilder(copy: false);
    for (final (index, size) in sizes.indexed) {
      final png = await _render(size);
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
      if (size == 256) await File('${folder.path}/mark.png').writeAsBytes(png);
    }
    final icon = BytesBuilder(copy: false)
      ..add(header.buffer.asUint8List())
      ..add(payload.takeBytes());
    await File('${folder.path}/app_icon.ico').writeAsBytes(icon.takeBytes());
  });
}
