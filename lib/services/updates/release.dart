import 'dart:convert';

import 'package:cryptography/cryptography.dart';

import '../../app_version.dart';

const updateKey = String.fromEnvironment('STREAMKIT_UPDATE_KEY');

Uri? _https(Object? value) {
  if (value is! String) return null;
  final uri = Uri.tryParse(value);
  return uri != null &&
          uri.isScheme('https') &&
          uri.host.isNotEmpty &&
          uri.userInfo.isEmpty
      ? uri
      : null;
}

/// Announcements are editable independently. Only signed release fields can
/// authorize an automatic download, regardless of the hosting provider.
class Release {
  final int build;
  final String version;
  final String? announcement;
  final Uri? details;
  final Uri? notes;
  final Installer installer;

  const Release._(this.build, this.version, this.announcement, this.details,
      this.notes, this.installer);

  bool get beta => build < appBuildNumber;
  bool get current => build == appBuildNumber;

  static Future<Release?> parse(Map<String, dynamic> windows,
      {String key = updateKey}) async {
    if (!windows.containsKey('release')) {
      throw const FormatException('Missing release field');
    }
    final data = windows['release'] as Map<String, dynamic>?;
    if (data == null) return null;
    final build = data['latestBuildNumber'] as int;
    final version = data['latestVersion'] as String;
    if (build <= 0 || !RegExp(r'^\d+(\.\d+){1,3}$').hasMatch(version)) {
      throw const FormatException('Invalid release');
    }
    final prefix = build == appBuildNumber
        ? 'upToDate'
        : build > appBuildNumber
            ? 'outOfDate'
            : 'beta';
    final url = data['downloadUrl'];
    final download = _https(url);
    final digest = data['sha256'];
    final size = data['fileSize'];
    final signature = data['signature'];
    if (key.isEmpty ||
        download == null ||
        digest is! String ||
        !RegExp(r'^[0-9a-f]{64}$').hasMatch(digest) ||
        size is! int ||
        size <= 0 ||
        size > 512 * 1024 * 1024 ||
        signature is! String) {
      throw const FormatException('Invalid installer metadata');
    }
    final message = utf8.encode(jsonEncode(
        ['streamkit-windows-v1', build, version, url, size, digest]));
    final publicKey =
        SimplePublicKey(base64Decode(key), type: KeyPairType.ed25519);
    if (!await Ed25519().verify(message,
        signature: Signature(base64Decode(signature), publicKey: publicKey))) {
      throw const FormatException('Invalid release signature');
    }
    return Release._(
        build,
        version,
        windows['${prefix}Announcement'] as String?,
        _https(windows['${prefix}AnnouncementUrl']),
        _https(data['releaseNotesUrl']),
        Installer._(download, size, digest));
  }
}

class Installer {
  final Uri url;
  final int size;
  final String digest;
  const Installer._(this.url, this.size, this.digest);
}
