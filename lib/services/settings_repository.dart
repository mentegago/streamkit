import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:path/path.dart' as p;
import '../models/chat_to_speech_config_model.dart';

class SettingsRepository {
  final Directory directory;
  final Directory legacy;
  SettingsRepository(this.directory, this.legacy);
  File file(String name) => File(p.join(directory.path, name));
  File get primary => file('settings.json');
  File get backup => file('settings.json.bak');
  AppSettings current = const AppSettings();
  AppSettings? alternate;
  String? notice;
  bool readOnly = false;
  Timer? _timer;
  Future<void> _writes = Future.value();
  void Function()? changed;
  bool failed = false;

  Future<void> load() async {
    try {
      await directory.create(recursive: true);
      for (final f in [primary, backup]) {
        if (!await f.exists()) continue;
        try {
          final raw = await f.readAsString();
          final data = jsonDecode(raw);
          if (data is Map &&
              data['schemaVersion'] is num &&
              data['schemaVersion'] > 2) {
            readOnly = true;
            notice =
                'Settings require a newer version. Changes will only apply to this session.';
            return;
          }
          final invalid = <String>[];
          current = AppSettings.fromJson(raw, invalid: invalid.add);
          if (invalid.isNotEmpty) {
            await f.rename(
                '${f.path}.invalid-${DateTime.now().microsecondsSinceEpoch}');
            notice =
                'Recovered settings. Reset invalid fields: ${invalid.join(", ")}.';
            await flush();
            return;
          }
          if (f.path == backup.path) {
            notice = 'Recovered settings from backup.';
            await flush();
          }
          return;
        } on FileSystemException {
          rethrow;
        } catch (_) {
          await f.rename(
              '${f.path}.invalid-${DateTime.now().microsecondsSinceEpoch}');
          notice = 'Invalid settings preserved. Using defaults.';
        }
      }
      if (notice != null) return;
      Future<Map<String, dynamic>?> old(String name) async {
        final f = File(p.join(legacy.path, name));
        if (!await f.exists()) return null;
        try {
          return jsonDecode(await f.readAsString()) as Map<String, dynamic>;
        } catch (_) {
          notice = 'Could not read $name. Original preserved.';
          return null;
        }
      }

      final t = await old('config.json'), y = await old('config_youtube.json');
      current = AppSettings.migrate(t, y);
      if (t != null && y != null) {
        final other = AppSettings.migrate(t, y, preferYoutube: true);
        if (other.toJson() != current.toJson()) alternate = other;
      }
      if (alternate == null && (t != null || y != null)) await flush();
    } catch (_) {
      readOnly = true;
      notice =
          'Could not load settings. Changes will only apply to this session.';
    }
  }

  void update(AppSettings next, {bool immediate = false}) {
    current = next;
    _timer?.cancel();
    if (immediate) {
      flush();
    } else {
      _timer = Timer(const Duration(milliseconds: 500), flush);
    }
    changed?.call();
  }

  Future<void> flush() {
    _timer?.cancel();
    if (readOnly || alternate != null) return _writes;
    final snapshot = current;
    return _writes = _writes.then((_) async {
      try {
        final tmp = file('settings.json.tmp');
        final json = snapshot.toJson();

        if (await primary.exists()) {
          final previous = await primary.readAsString();
          if (previous == json) {
            if (failed) {
              failed = false;
              changed?.call();
            }
            return;
          }
          AppSettings.fromJson(previous);
          final copy = file('settings.bak.tmp');
          await copy.writeAsString(previous, flush: true);
          await copy.rename(backup.path);
        }
        await tmp.writeAsString(json, flush: true);
        AppSettings.fromJson(await tmp.readAsString());
        await tmp.rename(primary.path);
        if (failed) {
          failed = false;
          changed?.call();
        }
      } catch (_) {
        failed = true;
        changed?.call();
      }
    });
  }
}
