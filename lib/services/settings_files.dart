import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:path/path.dart' as p;
import 'package:url_launcher/url_launcher.dart';

import '../app_brand.dart';
import '../models/app_settings.dart';
import 'settings_repository.dart';

/// Native file picking and file I/O. Import only parses a candidate. The user
/// must confirm in the UI before active sessions or settings are changed.
class SettingsFiles {
  const SettingsFiles(this.repository);

  final SettingsRepository repository;
  static const _types = [
    XTypeGroup(label: 'JSON', extensions: ['json']),
  ];

  Future<void> openFolder() async {
    if (!await launchUrl(repository.directory.absolute.uri)) {
      throw const FileSystemException('Could not open the settings folder');
    }
  }

  Future<bool> export() async {
    final save = await getSaveLocation(
      suggestedName: '${AppBrand.name} settings.json',
      acceptedTypeGroups: _types,
    );
    if (save == null) return false;
    await exportTo(File(save.path));
    return true;
  }

  Future<void> exportTo(File file) async {
    if (p.equals(file.parent.absolute.path, repository.directory.absolute.path)) {
      throw const FileSystemException('Choose a folder outside the settings directory');
    }
    await file.writeAsString(repository.current.toJson(export: true));
  }

  Future<AppSettings?> pickSettings() async {
    final file = await openFile(acceptedTypeGroups: _types);
    if (file == null) return null;
    return AppSettings.fromJson(await file.readAsString(), importing: true);
  }
}
