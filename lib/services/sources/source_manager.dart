import 'package:flutter/foundation.dart';

import '../../models/chat_target.dart';
import '../../models/enums/message_source.dart';
import '../../models/messages/chat_message.dart';
import '../settings_controller.dart';
import 'source_service.dart';
import 'source_session.dart';

export 'source_service.dart' show SourceFailure, SourceProblem, SourceStatus;
export 'source_session.dart' show Connection, ConnectionDetail, ConnectionState;

/// Coordinates sessions and persists only user intent. Retry and timeout state
/// belongs to each individual SourceSession.
class SourceManager extends ChangeNotifier {
  SourceManager(
    this._settings, {
    required this.onMessage,
    required this.clearPending,
    required this.create,
  });

  final SettingsController _settings;
  final void Function(ChatMessage) onMessage;
  final void Function([MessageSource?]) clearPending;
  final SourceFactory create;
  final _sessions = <MessageSource, SourceSession>{};

  Connection operator [](MessageSource source) => _sessions[source]?.state ?? idleConnection;
  int get connectedCount =>
      _sessions.values.where((s) => s.state.status == SourceStatus.connected).length;
  bool get running => _sessions.values.any((s) => s.state.running);

  void resume() {
    for (final source in MessageSource.values) {
      final keys = Settings.forSource(source);
      if (!_settings.get(keys.wasRunning)) continue;
      final target = ChatTarget.channel(source, _settings.get(keys.channel));
      if (target == null || !_settings.get(keys.configured)) {
        keys.wasRunning.set(_settings, false, immediate: true);
        continue;
      }
      start(target);
    }
  }

  void start(ChatTarget target) {
    final source = target.source;
    final keys = Settings.forSource(source);
    _sessions.remove(source)?.close();
    clearPending(source);

    var next = keys.configured.put(_settings.current, true);
    next = keys.wasRunning.put(next, !target.isVideo);
    if (!target.isVideo) next = keys.channel.put(next, target.value);
    _settings.update(next, immediate: true);

    final session = SourceSession(
      target: target,
      create: create,
      onMessage: onMessage,
      onChanged: notifyListeners,
      onStopped: () => keys.wasRunning.set(_settings, false, immediate: true),
    );
    _sessions[source] = session;
    session.connect();
  }

  void retry(MessageSource source) {
    final session = _sessions[source];
    if (session?.state.status == SourceStatus.failed) start(session!.target);
  }

  void stop(MessageSource source, {bool remove = false}) {
    _sessions.remove(source)?.close();
    clearPending(source);
    final keys = Settings.forSource(source);
    var next = keys.wasRunning.put(_settings.current, false);
    if (remove) {
      next = keys.configured.put(next, false);
      next = keys.channel.put(next, '');
    }
    _settings.update(next, immediate: true);
    notifyListeners();
  }

  /// Apply imported or default settings in a single write, with both chats stopped.
  void stopAll({AppSettings? replacement}) {
    disconnect();
    clearPending();
    var next = replacement ?? _settings.current;
    for (final source in MessageSource.values) {
      next = Settings.forSource(source).wasRunning.put(next, false);
    }
    _settings.update(next, immediate: true);
    notifyListeners();
  }

  /// Closing the app must leave resume preferences untouched.
  void disconnect() {
    for (final session in _sessions.values) {
      session.close();
    }
    _sessions.clear();
  }

  @override
  void dispose() {
    disconnect();
    super.dispose();
  }
}
