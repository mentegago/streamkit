import 'dart:collection';

import 'package:flutter/foundation.dart';
import 'enums/message_source.dart';
import 'messages/chat_message.dart';

class ChatHistory extends ChangeNotifier {
  static const limit = 10000;

  final _messages = ListQueue<ChatMessage>();
  final _bySource = <MessageSource, ListQueue<ChatMessage>>{};
  // Message IDs can collide across sources or within the same millisecond.
  final _retained = Set<ChatMessage>.identity();

  ListQueue<ChatMessage>? _list(MessageSource? source) =>
      source == null ? _messages : _bySource[source];

  int count(MessageSource? source) => _list(source)?.length ?? 0;

  ChatMessage newestAt(MessageSource? source, int index) {
    final list = _list(source)!;
    return list.elementAt(list.length - index - 1);
  }

  int get length => _messages.length;

  ChatSnapshot snapshot(MessageSource? source) => ChatSnapshot._(
      ListQueue.of(_list(source) ?? const <ChatMessage>[]), _retained);

  void add(ChatMessage message) {
    if (length == limit) {
      if (message.sentAt.isBefore(_messages.first.sentAt)) return;
      final oldest = _messages.removeFirst();
      _bySource[oldest.source]!.removeFirst();
      _retained.remove(oldest);
    }
    _insert(_messages, message);
    _insert(_bySource.putIfAbsent(message.source, ListQueue.new), message);
    _retained.add(message);
    notifyListeners();
  }

  void _insert(ListQueue<ChatMessage> list, ChatMessage message) {
    // Most messages append in constant time. Move only the newer suffix
    // for a delayed YouTube poll, keeping arrival order for ties.
    if (list.isEmpty || !list.last.sentAt.isAfter(message.sentAt)) {
      list.addLast(message);
      return;
    }
    final newer = <ChatMessage>[];
    while (list.isNotEmpty && list.last.sentAt.isAfter(message.sentAt)) {
      newer.add(list.removeLast());
    }
    list.addLast(message);
    list.addAll(newer.reversed);
  }

  void clear() {
    _messages.clear();
    _bySource.clear();
    _retained.clear();
    notifyListeners();
  }
}

/// The order visible when reading paused. Eviction only removes a prefix,
/// so indexes from the newest end stay stable even as the history fills.
class ChatSnapshot {
  ChatSnapshot._(this._messages, this._retained);
  final ListQueue<ChatMessage> _messages;
  final Set<ChatMessage> _retained;

  int get length {
    while (_messages.isNotEmpty && !_retained.contains(_messages.first)) {
      _messages.removeFirst();
    }
    return _messages.length;
  }

  ChatMessage newestAt(int index) => _messages.elementAt(length - index - 1);
}
