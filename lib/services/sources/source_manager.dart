import 'dart:async';
import 'package:flutter/foundation.dart';
import '../../models/config_model.dart';
import '../../models/messages/chat_message.dart';
import '../../models/enums/message_source.dart';
import 'source_service.dart';
import 'twitch_chat_source.dart';
import 'youtube_chat_source.dart';

const platforms = [MessageSource.twitch, MessageSource.youtube];

extension PlatformName on MessageSource {
  String get label => this == MessageSource.youtube ? 'YouTube' : 'Twitch';
}

class Connection {
  SourceService? _attempt;
  Timer? _timer;
  String target = '';
  String detail = '';
  SourceStatus status = SourceStatus.idle;
  int _retry = 0;
  bool get running => [
        SourceStatus.connected,
        SourceStatus.connecting,
        SourceStatus.reconnecting
      ].contains(status);
  void _close() {
    _timer?.cancel();
    final old = _attempt;
    _attempt = null;
    old?.close();
  }
}

class SourceManager extends ChangeNotifier {
  final Config config;
  final SourceService Function(MessageSource) create;
  final _sessions = {for (final p in platforms) p: Connection()};
  Connection operator [](MessageSource p) => _sessions[p]!;
  int get connectedCount =>
      _sessions.values.where((s) => s.status == SourceStatus.connected).length;
  late void Function(ChatMessage) onMessage;
  late void Function(MessageSource?) clearPending;
  SourceManager(this.config, {this.create = _create});
  static SourceService _create(MessageSource p) =>
      p == MessageSource.twitch ? TwitchChatSource() : YouTubeChatSource();

  void resume() {
    if (config.get(Settings.twitchConfigured) &&
        config.get(Settings.resumeOnLaunch) &&
        config.get(Settings.twitchWasRunning) &&
        RegExp(r'^[a-zA-Z0-9_]{1,25}$')
            .hasMatch(config.get(Settings.channel))) {
      start(MessageSource.twitch, config.get(Settings.channel));
    } else {
      Settings.twitchWasRunning.set(config, false, immediate: true);
    }
  }

  void start(MessageSource p, String target) {
    final s = this[p];
    s._close();
    clearPending(p);
    s.target = target;
    s._retry = 0;
    var next = Settings.configured(p).put(config.repository.current, true);
    if (p == MessageSource.twitch) {
      next = Settings.channel.put(next, target);
      next = Settings.twitchWasRunning.put(next, true);
    } else {
      next = Settings.lastVideo
          .put(next, config.get(Settings.rememberLastVideo) ? target : '');
    }
    config.update(next, immediate: true);
    _connect(p);
  }

  void _connect(MessageSource p) {
    final s = this[p];
    final attempt = create(p);
    s._attempt = attempt;
    s.status = SourceStatus.connecting;
    s.detail = '';
    notifyListeners();
    bool current() => identical(s._attempt, attempt);
    attempt.connected = () {
      if (!current()) return;
      s._timer?.cancel();
      s._retry = 0;
      s.status = SourceStatus.connected;
      notifyListeners();
    };
    attempt.message = (m) {
      if (current() && s.status == SourceStatus.connected) onMessage(m);
    };
    attempt.failed =
        (reason, {terminal = false, ambiguous = false, ended = false}) {
      if (!current()) return;
      s._close();
      s.detail = reason;
      if (terminal || ended || (ambiguous && s._retry >= 3)) {
        s.status = ended ? SourceStatus.ended : SourceStatus.failed;
        if (p == MessageSource.twitch) {
          Settings.twitchWasRunning.set(config, false, immediate: true);
        }
      } else {
        const delays = [2, 5, 10, 20, 30];
        final seconds = delays[s._retry.clamp(0, delays.length - 1)];
        s._retry++;
        s.status = SourceStatus.reconnecting;
        s.detail = '$reason Retrying in ${seconds}s.';
        s._timer = Timer(Duration(seconds: seconds), () => _connect(p));
      }
      notifyListeners();
    };
    s._timer = Timer(const Duration(seconds: 20),
        () => attempt.failed('Connection timed out.'));
    try {
      attempt.connect(s.target);
    } catch (_) {
      attempt.failed('Could not connect.');
    }
  }

  void stop(MessageSource p, {bool remove = false}) {
    final s = this[p];
    s._close();
    clearPending(p);
    s.status = SourceStatus.idle;
    s.detail = '';
    s.target = '';
    var next = config.repository.current;
    if (p == MessageSource.twitch) {
      next = Settings.twitchWasRunning.put(next, false);
    }
    if (remove) {
      next = Settings.configured(p).put(next, false);
      next = (p == MessageSource.twitch ? Settings.channel : Settings.lastVideo)
          .put(next, '');
    }
    if (next != config.repository.current) config.update(next, immediate: true);
    notifyListeners();
  }

  void stopAll() {
    clearPending(null);
    for (final p in platforms) {
      stop(p);
    }
  }

  @override
  void dispose() {
    for (final s in _sessions.values) {
      s._close();
    }
    super.dispose();
  }
}
