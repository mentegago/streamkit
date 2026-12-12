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
      try {
        final twitch = File(p.join(legacy.path, 'config.json'));
        final youtube = File(p.join(legacy.path, 'config_youtube.json'));
        final hasTwitch = await twitch.exists();
        final hasYoutube = await youtube.exists();
        if (!hasTwitch && !hasYoutube) return;
        // Only the preferred file supplies settings. The other just enables its card.
        final data =
            jsonDecode(await (hasTwitch ? twitch : youtube).readAsString())
                as Map<String, dynamic>;
        current = AppSettings.migrate(
            hasTwitch ? data : null, hasTwitch ? null : data);
        if (hasTwitch && hasYoutube) {
          current = Settings.youtubeConfigured.put(current, true);
        }
      } catch (_) {
        // A broken legacy config must not disable saving in the new app.
        current = const AppSettings();
      }
      await flush();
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
    if (readOnly) return _writes;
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
