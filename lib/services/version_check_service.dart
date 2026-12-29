import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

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
  installing,
}

class VersionCheckService extends ChangeNotifier {
  VersionCheckService(
    this.directory, {
    this.clientFactory = http.Client.new,
    this.key = updateKey,
    this.launch = handoff,
    bool? installed,
  }) : installed = installed ?? (Platform.isWindows && helper.existsSync());

  final Directory directory;
  final http.Client Function() clientFactory;
  final String key;
  final bool installed;
  final Future<void> Function(File, Installer, File, bool) launch;
  File get _failedInstall => File(p.join(directory.path, 'update.pending'));
  Release? _release;
  UpdatePhase _phase = UpdatePhase.idle;
  double _progress = 0;
  bool _dismissed = false;

  Release? get release => _release;
  UpdatePhase get phase => _phase;
  double get progress => _progress;
  bool get dismissed => _dismissed;
  bool get busy => _client != null || phase == UpdatePhase.installing;
  bool get scheduled => phase == UpdatePhase.ready;
  http.Client? _client;
  File? _file;
  Future<void> _cleanup = Future.value();
  Future<void>? _exit;
  bool _disposed = false;
  bool get _closing => _exit != null || _disposed;

  void _set(UpdatePhase value) {
    _phase = value;
    if (!_disposed) notifyListeners();
  }

  Future<void> start() async {
    if (!Platform.isWindows || key.isEmpty) return;
    await check();
  }

  Future<void> check() async {
    if (busy || _closing) return;
    _dismissed = false;
    if (phase == UpdatePhase.ready) {
      notifyListeners();
      return;
    }
    final client = _client = clientFactory();
    _set(UpdatePhase.checking);
    try {
      final response = await client
          .get(Uri.parse('https://mentegago.github.io/streamkit-config/app.json'))
          .timeout(const Duration(seconds: 15));
      if (response.statusCode != 200) {
        throw const HttpException('Update check failed');
      }
      final next = await Release.parse(
        jsonDecode(utf8.decode(response.bodyBytes))['windows'],
        key: key,
      );
      if (_client != client || _closing) return;
      _release = next;
      if (next == null) {
        _client = null;
        _set(UpdatePhase.unpublished);
        return;
      }
      // A helper crash, declined UAC prompt or failed final check must never
      // cause an unattended retry on the next exit.
      final pending = await _failedInstall.exists();
      final retry =
          pending && !next.current && await _failedInstall.readAsString() == '${next.build}';
      if (pending && !retry) await _clearFailure();
      if (_client != client || _closing) return;
      _client = null;
      _set(retry ? UpdatePhase.failed : UpdatePhase.available);
    } catch (error) {
      if (!_closing && _client == client) {
        debugPrint('Update check failed: $error');
        _client = null;
        _release = null;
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
    _progress = 0;
    _set(UpdatePhase.downloading);
    File? file;
    var staged = false;
    try {
      final staging = await directory.createTemp('update-');
      file = File(p.join(staging.path, 'Setup.exe'));
      if (_client != client) return;
      await downloadInstaller(client, target.installer, file, (value) {
        if (_client != client) throw const HttpException('Cancelled');
        _progress = value;
        notifyListeners();
      });
      if (_client != client) return;
      _set(UpdatePhase.verifying);
      await verifyInstaller(file, target.installer);
      if (_client != client) return;
      _file = file;
      staged = true;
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
      if (file != null && !staged) await _discard(file);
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
    // An immediate exit must not race with the deletion of a staged installer.
    _cleanup = Future.wait([
      _cleanup,
      if (file != null) _discard(file),
      if (release?.beta == true) _clearFailure(),
    ]);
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
    if (_closing) return;
    _dismissed = true;
    notifyListeners();
  }

  // The title bar and the OS can both request the same shutdown.
  Future<void> onExit({bool restart = false}) =>
      _exit ??= Future.microtask(() => _finishExit(restart));

  Future<void> _finishExit(bool restart) async {
    _client?.close();
    _client = null;
    await _cleanup;
    final file = _file;
    if (file == null) return;
    _set(UpdatePhase.installing);
    try {
      await _failedInstall.writeAsString('${release!.build}', flush: true);
      await launch(file, release!.installer, _failedInstall, restart);
    } catch (error) {
      debugPrint('Update handoff failed: $error');
      await _discard(file);
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _client?.close();
    _client = null;
    super.dispose();
  }
}
