import 'dart:async';
import '../twitch_metadata_repository.dart';
import 'package:collection/collection.dart';
import '../../models/enums/message_source.dart';
import '../../models/messages/chat_message.dart' as streamkit;
import 'source_service.dart';
import 'package:twitch_chat/twitch_chat.dart';

class TwitchChatSource extends SourceService {
  List<String> _globalBttvEmotes = [];
  List<String> _channelBttvEmotes = [];
  TwitchChat? _twitchChat;
  StreamSubscription? _messages;
  final TwitchMetadataRepository _repository;
  TwitchChatSource({TwitchMetadataRepository? repository})
      : _repository = repository ?? TwitchMetadataRepository();

  @override
  void connect(String channel) {
    final twitchChat = TwitchChat(channel, 'justinfan1243', '',
        onConnected: () => connected(),
        onDone: () => failed('Chat disconnected.'),
        onError: () => failed('Unable to reach Twitch.'));
    _twitchChat = twitchChat;
    _messages = twitchChat.chatStream.map((message) {
      final rawMessage = message.message.trim();
      final emotePositions = message.emotes.values.flattened
          .map((positions) {
            if (positions is! List<dynamic>) return null;
            if (positions.length != 2) return null;

            final startPosition = int.tryParse(positions.first.toString());
            final endPosition = int.tryParse(positions.last.toString());

            if (startPosition == null || endPosition == null) return null;

            return streamkit.EmotePosition(
              startPosition: startPosition,
              endPosition: endPosition,
            );
          })
          .nonNulls
          .toList();

      final thirdPartyEmotes = [..._globalBttvEmotes, ..._channelBttvEmotes];

      return streamkit.ChatMessage(
        source: MessageSource.twitch,
        sentAt:
            DateTime.fromMillisecondsSinceEpoch(message.timestamp, isUtc: true),
        id: DateTime.now().millisecondsSinceEpoch.toString(),
        username: message.username,
        userId: message.authorId,
        suggestedSpeechMessage: rawMessage,
        rawMessage: rawMessage,
        emotePositions: emotePositions,
        emoteList: thirdPartyEmotes,
      );
    }).listen(message, onError: (_) => failed('Chat disconnected.'));
    twitchChat.connect();
    _repository.watchStream(channel, (info) => onMetadata?.call(info));
    _repository
        .channelEmotes(channel)
        .then((emotes) => _channelBttvEmotes = emotes);
    _repository.globalEmotes().then((emotes) => _globalBttvEmotes = emotes);
  }

  @override
  void close() {
    _messages?.cancel();
    _twitchChat?.close();
    _repository.close();
  }
}
