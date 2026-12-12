import 'package:flutter/foundation.dart';
import 'enums/message_source.dart';
import 'messages/chat_message.dart';

class ChatHistory extends ChangeNotifier {
  final _messages = <ChatMessage>[];
  final _bySource = <MessageSource, List<ChatMessage>>{};
  List<ChatMessage> _list(MessageSource? source) =>
      source == null ? _messages : (_bySource[source] ?? const []);
  int count(MessageSource? source) => _list(source).length;
  ChatMessage newestAt(MessageSource? source, int index) {
    final list = _list(source);
    return list[list.length - index - 1];
  }

  int get length => _messages.length;

  void add(ChatMessage message) {
    _insert(_messages, message);
    _insert(_bySource.putIfAbsent(message.source, () => []), message);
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
    _bySource.clear();
    notifyListeners();
  }
}
