import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:cryptography/cryptography.dart';
import 'package:streamkit_tts/services/updates/release.dart';
import 'package:streamkit_tts/services/version_check_service.dart';

/// Each fixture is independent of the signing keys used for real releases.
Future<({String key, Map<String, dynamic> metadata})> signedUpdate(
  int build, {
  required List<int> payload,
  required String url,
  String version = '1.2',
}) async {
  final algorithm = Ed25519();
  final pair = await algorithm.newKeyPair();
  final key = base64Encode((await pair.extractPublicKey()).bytes);
  final hash = sha256.convert(payload).toString();
  final signature = await algorithm.sign(
    utf8.encode(
      jsonEncode(['streamkit-windows-v1', build, version, url, payload.length, hash]),
    ),
    keyPair: pair,
  );
  return (
    key: key,
    metadata: {
      'latestBuildNumber': build,
      'latestVersion': version,
      'downloadUrl': url,
      'fileSize': payload.length,
      'sha256': hash,
      'signature': base64Encode(signature.bytes),
    },
  );
}

/// Display a specific dashboard state without downloading or installing anything.
class UpdatePreview extends VersionCheckService {
  UpdatePreview(super.directory) : super(key: 'preview', installed: true);

  @override
  Release? release;
  @override
  UpdatePhase phase = UpdatePhase.idle;
  @override
  double progress = 0;

  void show(Release value, UpdatePhase next, {double fraction = 0}) {
    release = value;
    phase = next;
    progress = fraction;
    notifyListeners();
  }
}
