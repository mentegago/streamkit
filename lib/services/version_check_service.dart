import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

import '../models/config_model.dart';
import 'updates/release.dart';
import 'updates/windows_update.dart';

enum UpdatePhase {
  idle,
  checking,
  offline,
  unpublished,
  available,
  downloading,
  verifying,
  ready,
  failed,
  installing
}

class VersionCheckService extends ChangeNotifier {
  VersionCheckService(
    this.config, {
    this.clientFactory = http.Client.new,
    this.key = updateKey,
    this.launch = handoff,
    bool? installed,
  }) : installed = installed ?? (Platform.isWindows && helper.existsSync());

  final Config config;
  final http.Client Function() clientFactory;
  final String key;
  final bool installed;
  final Future<void> Function(File, Installer, File, bool) launch;
  File get _failedInstall => config.repository.file('update.pending');
  Release? release;
  UpdatePhase phase = UpdatePhase.idle;
  double progress = 0;
  bool dismissed = false;
  bool manual = false;
  bool get busy => _client != null || phase == UpdatePhase.installing;
  bool get scheduled =>
      phase == UpdatePhase.ready &&
      (release!.beta || config.get(Settings.installOnExit));
  http.Client? _client;
  File? _file;
  Future<void>? _exit;
  bool get _closing => _exit != null;

  void _set(UpdatePhase value) {
    phase = value;
    notifyListeners();
  }

  Future<void> start() async {
    if (!Platform.isWindows || key.isEmpty) return;
    if (config.get(Settings.checkUpdates) || await _failedInstall.exists()) {
      await check(automatic: true);
    }
  }

  Future<void> check({bool automatic = false}) async {
    if (busy || _closing) return;
    dismissed = false;
    manual = !automatic;
    if (phase == UpdatePhase.ready) {
      notifyListeners();
      return;
    }
    final client = _client = clientFactory();
    _set(UpdatePhase.checking);
    try {
      final response = await client
          .get(Uri.parse(
              'https://mentegago.github.io/streamkit-config/app.json'))
          .timeout(const Duration(seconds: 15));
      if (response.statusCode != 200) {
        throw const HttpException('Update check failed');
      }
      final next = await Release.parse(
          jsonDecode(utf8.decode(response.bodyBytes))['windows'],
          key: key);
      if (_closing) return;
      release = next;
      if (next == null) {
        _client = null;
        _set(UpdatePhase.unpublished);
        return;
      }
      // A helper crash, declined UAC prompt or failed final check must never
      // cause an unattended retry on the next exit.
      final pending = await _failedInstall.exists();
      final retry = pending &&
          !next.current &&
          await _failedInstall.readAsString() == '${next.build}';
      if (pending && !retry) await _clearFailure();
      if (_closing) return;
      _client = null;
      if (retry) {
        _set(UpdatePhase.failed);
      } else if (!next.beta &&
          !next.current &&
          installed &&
          config.get(Settings.downloadUpdates)) {
        await download();
      } else {
        _set(UpdatePhase.available);
      }
    } catch (error) {
      debugPrint('Update check failed: $error');
      if (!_closing) {
        _client = null;
        release = null;
        _set(UpdatePhase.offline);
      }
    } finally {
      if (_client == client) _client = null;
      client.close();
    }
  }

  Future<void> download({bool switchToStable = false}) async {
    final target = release;
    if (busy ||
        _closing ||
        !installed ||
        target == null ||
        target.current ||
        target.beta != switchToStable ||
        phase == UpdatePhase.ready) {
      return;
    }
    final client = _client = clientFactory();
    progress = 0;
    _set(UpdatePhase.downloading);
    File? file;
    try {
      final directory = await config.repository.directory.createTemp('update-');
      file = File(p.join(directory.path, 'Setup.exe'));
      if (_client != client) return;
      await downloadInstaller(client, target.installer, file, (value) {
        if (_client != client) throw const HttpException('Cancelled');
        progress = value;
        notifyListeners();
      });
      if (_client != client) return;
      _set(UpdatePhase.verifying);
      await verifyInstaller(file, target.installer);
      if (_client != client) return;
      _file = file;
      _client = null;
      _set(UpdatePhase.ready);
    } catch (error) {
      if (_client == client) {
        debugPrint('Update failed: $error');
        _client = null;
        _set(UpdatePhase.failed);
      }
    } finally {
      client.close();
      if (file != null && _file != file) await _discard(file);
    }
  }

  Future<void> _discard(File file) async {
    try {
      if (await file.exists()) await file.delete();
      await file.parent.delete();
    } on FileSystemException catch (e) {
      debugPrint('Update cleanup: $e');
    }
  }

  void cancel() {
    if (_closing) return;
    _client?.close();
    _client = null;
    final file = _file;
    _file = null;
    if (file != null) unawaited(_discard(file));
    if (release?.beta == true) unawaited(_clearFailure());
    _set(UpdatePhase.available);
  }

  Future<void> _clearFailure() async {
    try {
      if (await _failedInstall.exists()) await _failedInstall.delete();
    } on FileSystemException catch (e) {
      debugPrint('Update retry: $e');
    }
  }

  void dismiss() {
    dismissed = true;
    notifyListeners();
  }

  // The title bar and the OS can both request the same shutdown.
  Future<void> onExit({bool restart = false}) =>
      _exit ??= Future.microtask(() => _finishExit(restart));

  Future<void> _finishExit(bool restart) async {
    _client?.close();
    _client = null;
    await config.repository.flush();
    final file = _file;
    if (file == null) return;
    if (!restart && !scheduled) {
      await _discard(file);
      return;
    }
    _set(UpdatePhase.installing);
    try {
      await _failedInstall.writeAsString('${release!.build}', flush: true);
      await launch(file, release!.installer, _failedInstall, restart);
    } catch (error) {
      debugPrint('Update handoff failed: $error');
      await _discard(file);
    }
  }
}
