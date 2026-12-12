import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import '../../app_version.dart';
import 'release.dart';

Future<void> downloadInstaller(http.Client client, Installer installer,
    File file, void Function(double) progress) async {
  const timeout = Duration(seconds: 30);
  final response =
      await client.send(http.Request('GET', installer.url)).timeout(timeout);
  if (response.statusCode != 200 ||
      (response.contentLength != null &&
          response.contentLength != installer.size)) {
    throw const HttpException('Unexpected installer response');
  }
  final output = await file.open(mode: FileMode.writeOnly);
  var bytes = 0;
  var percent = -1;
  try {
    await for (final chunk in response.stream.timeout(timeout)) {
      bytes += chunk.length;
      if (bytes > installer.size) {
        throw const FormatException('Oversized installer');
      }
      await output.writeFrom(chunk);
      final next = bytes * 100 ~/ installer.size;
      if (next != percent) {
        percent = next;
        progress(bytes / installer.size);
      }
    }
  } finally {
    await output.close();
  }
  if (bytes != installer.size) {
    throw const FormatException('Incomplete installer');
  }
}

Future<void> verifyInstaller(File file, Installer installer) async {
  if (await file.length() != installer.size ||
      (await sha256.bind(file.openRead()).single).toString() !=
          installer.digest) {
    throw const FormatException('Installer failed verification');
  }
}

/// Inno installs a versioned helper so it can replace the app while this
/// helper is still waiting for Setup. Unpacked/dev builds use manual updates.
final helper = File(p.join(p.dirname(Platform.resolvedExecutable),
    'StreamKitUpdate-$appDisplayVersion.exe'));

Future<void> handoff(
    File file, Installer installer, File marker, bool restart) async {
  await Process.start(
      helper.path,
      [
        '$pid',
        file.path,
        installer.digest,
        '${installer.size}',
        marker.path,
        if (restart) 'restart',
      ],
      mode: ProcessStartMode.detached);
}
