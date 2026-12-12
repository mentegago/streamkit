import '../enums/message_source.dart';
import 'package:flutter/foundation.dart';
import 'package:streamkit_tts/models/enums/languages_enum.dart';
import 'package:streamkit_tts/models/messages/message.dart';

class EmotePosition {
  final int startPosition;
  final int endPosition;
  final String? imageUrl;
  final String? unicode;

  EmotePosition({
    required this.startPosition,
    required this.endPosition,
    this.imageUrl,
    this.unicode,
  });
}

class ChatMessage extends Message {
  final MessageSource source;
  final DateTime sentAt;
  final String rawMessage;
  final String? avatarUrl;
  final ValueListenable<Map<String, String>>? betterTtv;
  final List<EmotePosition> emotePositions;
  final List<String> emoteList;

  ChatMessage({
    required super.id,
    required this.source,
    required this.sentAt,
    required super.username,
    required super.userId,
    required super.suggestedSpeechMessage,
    super.language,
    super.isSuggestedSpeechMessageFinalized = false,
    required this.rawMessage,
    this.avatarUrl,
    this.betterTtv,
    this.emotePositions = const [],
    this.emoteList = const [],
  });

  @override
  ChatMessage copyWith({
    String? username,
    String? userId,
    String? suggestedSpeechMessage,
    Language? language,
    bool? isSuggestedSpeechMessageFinalized,
    String? rawMessage,
    List<EmotePosition>? emotePositions,
    List<String>? emoteList,
  }) {
    return ChatMessage(
      id: id,
      source: source,
      sentAt: sentAt,
      username: username ?? this.username,
      userId: userId ?? this.userId,
      suggestedSpeechMessage:
          suggestedSpeechMessage ?? this.suggestedSpeechMessage,
      language: language ?? this.language,
      isSuggestedSpeechMessageFinalized: isSuggestedSpeechMessageFinalized ??
          this.isSuggestedSpeechMessageFinalized,
      rawMessage: rawMessage ?? this.rawMessage,
      avatarUrl: avatarUrl,
      betterTtv: betterTtv,
      emotePositions: emotePositions ?? this.emotePositions,
      emoteList: emoteList ?? this.emoteList,
    );
  }
}
