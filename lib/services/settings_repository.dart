import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../models/app_settings.dart';

enum SettingsIssue { newerVersion, recovered, backup, invalid, unreadable }

class SettingsNotice {
  const SettingsNotice(this.issue, {this.keys = const []});

  final SettingsIssue issue;
  final List<String> keys;
}

/// Owns the active snapshot and its serialized writes. Only [update] replaces
/// the snapshot after startup, so every observer sees the same change.
class SettingsRepository extends ChangeNotifier {
  SettingsRepository(this.directory, this.legacy);

  final Directory directory;
  final Directory legacy;
  File file(String name) => File(p.join(directory.path, name));
  File get primary => file('settings.json');
  File get backup => file('settings.json.bak');

  AppSettings _current = const AppSettings();
  SettingsNotice? _notice;
  bool _readOnly = false;
  bool _failed = false;
  Timer? _timer;
  Future<void> _writes = Future.value();

  AppSettings get current => _current;
  SettingsNotice? get notice => _notice;
  bool get readOnly => _readOnly;
  bool get failed => _failed;

  Future<void> load() async {
    try {
      await directory.create(recursive: true);
      for (final f in [primary, backup]) {
        if (!await f.exists()) continue;
        try {
          final raw = await f.readAsString();
          final data = jsonDecode(raw);
          if (data is Map && data['schemaVersion'] is num && data['schemaVersion'] > 2) {
            _readOnly = true;
            _notice = const SettingsNotice(SettingsIssue.newerVersion);
            return;
          }
          final invalid = <String>[];
          _current = AppSettings.fromJson(raw, invalid: invalid.add);
          if (invalid.isNotEmpty) {
            await f.rename('${f.path}.invalid-${DateTime.now().microsecondsSinceEpoch}');
            _notice = SettingsNotice(SettingsIssue.recovered, keys: List.unmodifiable(invalid));
            await flush();
            return;
          }
          if (f.path == backup.path) {
            _notice = const SettingsNotice(SettingsIssue.backup);
            await flush();
          }
          return;
        } on FileSystemException {
          rethrow;
        } catch (_) {
          await f.rename('${f.path}.invalid-${DateTime.now().microsecondsSinceEpoch}');
          _notice = const SettingsNotice(SettingsIssue.invalid);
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
        _current = AppSettings.migrate(hasTwitch ? data : null, hasTwitch ? null : data);
        if (hasTwitch && hasYoutube) {
          _current = Settings.youtube.configured.put(current, true);
        }
      } catch (_) {
        // A broken legacy config must not disable saving in the new app.
        _current = const AppSettings();
      }
      await flush();
    } catch (_) {
      _readOnly = true;
      _notice = const SettingsNotice(SettingsIssue.unreadable);
    }
  }

  void update(AppSettings next, {bool immediate = false}) {
    _current = next;
    _timer?.cancel();
    if (!readOnly) {
      if (immediate) {
        unawaited(flush());
      } else {
        _timer = Timer(const Duration(milliseconds: 500), flush);
      }
    }
    notifyListeners();
  }

  Future<void> flush() {
    _timer?.cancel();
    if (readOnly) return _writes;
    final snapshot = current;
    return _writes = _writes.then((_) async {
      try {
        await _write(snapshot);
        _setFailed(false);
      } catch (_) {
        _setFailed(true);
      }
    });
  }

  Future<void> _write(AppSettings snapshot) async {
    final json = snapshot.toJson();
    if (await primary.exists()) {
      final previous = await primary.readAsString();
      if (previous == json) return;
      // Never replace a working backup with an invalid primary.
      AppSettings.fromJson(previous);
      final copy = file('settings.bak.tmp');
      await copy.writeAsString(previous, flush: true);
      await copy.rename(backup.path);
    }
    final tmp = file('settings.json.tmp');
    await tmp.writeAsString(json, flush: true);
    AppSettings.fromJson(await tmp.readAsString());
    await tmp.rename(primary.path);
  }

  void _setFailed(bool value) {
    if (_failed == value) return;
    _failed = value;
    if (hasListeners) notifyListeners();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}
