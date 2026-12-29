import 'dart:async';

import '../../models/chat_target.dart';
import '../../models/messages/chat_message.dart';
import '../../models/stream_metadata.dart';
import 'source_service.dart';

typedef ConnectionDetail = ({SourceProblem problem, int? retrySeconds});

/// A value snapshot lets the UI subscribe to a single source with select().
typedef Connection = ({
  SourceStatus status,
  String target,
  StreamMetadata? metadata,
  ConnectionDetail? detail,
});

extension ConnectionState on Connection {
  bool get running => status.running;
}

const Connection idleConnection = (
  status: SourceStatus.idle,
  target: '',
  metadata: null,
  detail: null,
);

/// One user-started session, possibly spanning several short-lived attempts.
class SourceSession {
  SourceSession({
    required this.target,
    required this.create,
    required this.onMessage,
    required this.onChanged,
    required this.onStopped,
  });

  final ChatTarget target;
  final SourceFactory create;
  final void Function(ChatMessage) onMessage;
  final void Function() onChanged;
  final void Function() onStopped;

  SourceService? _attempt;
  Timer? _timer;
  StreamMetadata? _metadata;
  ChatTarget? _resolvedTarget;
  int _retry = 0;
  ConnectionDetail? _detail;
  SourceStatus _status = SourceStatus.idle;

  Connection get state =>
      (status: _status, target: target.value, metadata: _metadata, detail: _detail);

  void close() {
    _timer?.cancel();
    final old = _attempt;
    _attempt = null;
    _metadata = null;
    old?.close();
  }

  void connect() {
    final destination = _resolvedTarget ?? target;
    final discovering = destination.needsDiscovery;
    _status = discovering ? SourceStatus.waiting : SourceStatus.connecting;
    _detail = null;

    late final SourceService attempt;
    bool current() => identical(_attempt, attempt);

    void armTimeout() {
      _timer?.cancel();
      _timer = Timer(const Duration(seconds: 20), () {
        if (current()) _fail(SourceProblem.timedOut);
      });
    }

    final events = SourceEvents(
      connected: () {
        if (!current()) return;
        _timer?.cancel();
        _retry = 0;
        _status = SourceStatus.connected;
        onChanged();
      },
      onMetadata: (metadata) {
        if (!current() || _metadata == metadata) return;
        _metadata = metadata;
        if (_status == SourceStatus.connected || _status == SourceStatus.waiting) onChanged();
      },
      onResolved: discovering
          ? (resolved) {
              if (!current() || _status != SourceStatus.waiting) return;
              assert(resolved.source == target.source && !resolved.needsDiscovery);
              // Retry this broadcast only. Never restart discovery on reconnect.
              _resolvedTarget = resolved;
              _metadata = null;
              _status = SourceStatus.connecting;
              armTimeout();
              onChanged();
            }
          : null,
      message: (chat) {
        if (current() && _status == SourceStatus.connected) onMessage(chat);
      },
      onFailure: (reason, kind) {
        if (current()) _fail(reason, kind);
      },
    );

    try {
      attempt = create(destination, events);
      _attempt = attempt;
      if (!discovering) armTimeout();
      onChanged();
      if (current()) attempt.connect();
    } catch (_) {
      _fail(SourceProblem.couldNotConnect);
    }
  }

  void _fail(SourceProblem reason, [SourceFailure kind = SourceFailure.transient]) {
    close();
    final retry = switch (kind) {
      SourceFailure.transient => true,
      SourceFailure.ambiguous => _retry < 3,
      SourceFailure.terminal || SourceFailure.ended => false,
    };
    if (_status == SourceStatus.waiting || !retry) {
      _detail = (problem: reason, retrySeconds: null);
      _status = kind == SourceFailure.ended ? SourceStatus.ended : SourceStatus.failed;
      onStopped();
    } else {
      const delays = [2, 5, 10, 20, 30];
      final seconds = delays[_retry.clamp(0, delays.length - 1)];
      _retry++;
      _status = SourceStatus.reconnecting;
      _detail = (problem: reason, retrySeconds: seconds);
      _timer = Timer(Duration(seconds: seconds), connect);
    }
    onChanged();
  }
}
