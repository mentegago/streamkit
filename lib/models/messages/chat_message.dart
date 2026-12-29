import '../enums/message_source.dart';

/// Inclusive UTF-16 offsets into ChatMessage.rawMessage.
class EmotePosition {
  const EmotePosition({required this.startPosition, required this.endPosition});

  final int startPosition;
  final int endPosition;
}

/// Input from a transport. Nothing in the speech pipeline mutates the original.
class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.source,
    required this.sentAt,
    required this.username,
    required this.userId,
    required this.rawMessage,
    this.emotePositions = const [],
    this.emoteList = const [],
  });

  final String id;
  final MessageSource source;
  final DateTime sentAt;
  final String username;
  final String userId;
  final String rawMessage;
  final List<EmotePosition> emotePositions;
  final List<String> emoteList;
}
