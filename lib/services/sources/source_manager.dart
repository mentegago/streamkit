import '../../models/stream_metadata.dart';
import 'dart:async';
import 'package:flutter/foundation.dart';
import '../../models/config_model.dart';
import '../../models/messages/chat_message.dart';
import '../../models/enums/message_source.dart';
import '../../utils/youtube_util.dart';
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
  StreamMetadata? metadata;
  String target = '';
  String? _resolvedVideo;
  String detail = '';
  SourceStatus status = SourceStatus.idle;
  int _retry = 0;
  bool get running => [
        SourceStatus.waiting,
        SourceStatus.connected,
        SourceStatus.connecting,
        SourceStatus.reconnecting
      ].contains(status);
  void _close() {
    _timer?.cancel();
    final old = _attempt;
    _attempt = null;
    metadata = null;
    old?.close();
  }
}

class SourceManager extends ChangeNotifier {
  final history = ChatHistory();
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
        config.get(Settings.twitchWasRunning) &&
        RegExp(r'^[a-zA-Z0-9_]{1,25}$')
            .hasMatch(config.get(Settings.channel))) {
      start(MessageSource.twitch, config.get(Settings.channel));
    } else {
      Settings.twitchWasRunning.set(config, false, immediate: true);
    }
    final channel = config.get(Settings.youtubeChannel).youtubeChannel;
    if (config.get(Settings.youtubeConfigured) &&
        config.get(Settings.youtubeWasRunning) &&
        channel != null) {
      start(MessageSource.youtube, channel);
    }
  }

  void start(MessageSource p, String target) {
    // Keep the completed session readable until the next one starts.
    if (!_sessions.values.any((s) => s.running)) history.clear();
    final s = this[p];
    s._close();
    clearPending(p);
    s.target = target;
    s._resolvedVideo = null;
    s._retry = 0;
    var next = Settings.configured(p).put(config.repository.current, true);
    if (p == MessageSource.twitch) {
      next = Settings.channel.put(next, target);
      next = Settings.twitchWasRunning.put(next, true);
    } else {
      final channel = target.youtubeChannel;
      next = Settings.youtubeWasRunning.put(next, channel != null);
      if (channel != null) next = Settings.youtubeChannel.put(next, channel);
    }
    config.update(next, immediate: true);
    _connect(p);
  }

  void _connect(MessageSource p) {
    final s = this[p];
    final attempt = create(p);
    s._attempt = attempt;
    final target = s._resolvedVideo ?? s.target;
    final waiting = p == MessageSource.youtube && target.youtubeChannel != null;
    s.status = waiting ? SourceStatus.waiting : SourceStatus.connecting;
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
    attempt.onMetadata = (metadata) {
      if (!current() || s.metadata == metadata) return;
      s.metadata = metadata;
      if (s.status == SourceStatus.connected ||
          s.status == SourceStatus.waiting) {
        notifyListeners();
      }
    };
    attempt.message = (m) {
      if (!current() || s.status != SourceStatus.connected) return;
      history.add(m);
      onMessage(m);
    };
    attempt.failed =
        (reason, {terminal = false, ambiguous = false, ended = false}) {
      if (!current()) return;
      s._close();
      s.detail = reason;
      if (waiting && s._resolvedVideo == null ||
          terminal ||
          ended ||
          (ambiguous && s._retry >= 3)) {
        s.status = ended ? SourceStatus.ended : SourceStatus.failed;
        final running = p == MessageSource.twitch
            ? Settings.twitchWasRunning
            : Settings.youtubeWasRunning;
        running.set(config, false, immediate: true);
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
    void armConnectionTimeout() {
      s._timer?.cancel();
      s._timer = Timer(const Duration(seconds: 20),
          () => attempt.failed('Connection timed out.'));
    }

    if (waiting) {
      attempt.onVideoResolved = (id) {
        if (!current()) return;
        // Reconnect to this broadcast only. Never restart channel discovery.
        s._resolvedVideo = id;
        s.metadata = null;
        s.status = SourceStatus.connecting;
        armConnectionTimeout();
        notifyListeners();
      };
    } else {
      armConnectionTimeout();
    }
    try {
      attempt.connect(target);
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
    var next = config.repository.current;
    if (p == MessageSource.twitch) {
      next = Settings.twitchWasRunning.put(next, false);
    } else {
      next = Settings.youtubeWasRunning.put(next, false);
    }
    s._resolvedVideo = null;
    s.target = '';
    if (remove) {
      next = Settings.configured(p).put(next, false);
      next = (p == MessageSource.twitch
              ? Settings.channel
              : Settings.youtubeChannel)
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
    history.dispose();
    for (final s in _sessions.values) {
      s._close();
    }
    super.dispose();
  }
}

class ChatHistory extends ChangeNotifier {
  final _messages = <ChatMessage>[];
  final _bySource = {for (final p in platforms) p: <ChatMessage>[]};
  List<ChatMessage> _list(MessageSource? source) =>
      source == null ? _messages : _bySource[source]!;
  int count(MessageSource? source) => _list(source).length;
  ChatMessage newestAt(MessageSource? source, int index) {
    final list = _list(source);
    return list[list.length - index - 1];
  }

  int get length => _messages.length;

  void add(ChatMessage message) {
    _insert(_messages, message);
    _insert(_bySource[message.source]!, message);
    notifyListeners();
  }

  void _insert(List<ChatMessage> list, ChatMessage message) {
    // YouTube polls can arrive late. Preserve arrival order for ties.
    var index = list.length;
    while (index > 0 && list[index - 1].sentAt.isAfter(message.sentAt)) {
      index--;
    }
    list.insert(index, message);
  }

  void clear() {
    _messages.clear();
    for (final list in _bySource.values) {
      list.clear();
    }
    notifyListeners();
  }
}
