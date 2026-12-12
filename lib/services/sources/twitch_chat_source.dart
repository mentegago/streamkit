import 'dart:async';
import 'package:flutter/foundation.dart';
import '../twitch_metadata_repository.dart';
import '../../models/enums/message_source.dart';
import '../../models/messages/chat_message.dart' as streamkit;
import 'source_service.dart';
import 'package:twitch_chat/twitch_chat.dart';

class TwitchChatSource extends SourceService {
  List<String> _speechEmotes = const [];
  final _images = ValueNotifier<Map<String, String>>(const {});
  bool _requestedChannel = false;
  TwitchChat? _twitchChat;
  StreamSubscription? _messages;
  final TwitchMetadataRepository _repository;
  TwitchChatSource({TwitchMetadataRepository? repository})
      : _repository = repository ?? TwitchMetadataRepository();

  static List<streamkit.EmotePosition> parseEmotes(
      String text, Map<String, List> tags) {
    if (tags.isEmpty) return const [];
    // IRC counts Unicode code points. Dart indexes UTF-16 code units.
    final offsets = [0];
    for (final rune in text.runes) {
      offsets.add(offsets.last + (rune > 0xffff ? 2 : 1));
    }
    final result = <streamkit.EmotePosition>[];
    for (final entry in tags.entries) {
      if (!RegExp(r'^[\w-]+$').hasMatch(entry.key)) continue;
      for (final pair in entry.value) {
        if (pair is! List || pair.length != 2) continue;
        final start = int.tryParse('${pair.first}');
        final end = int.tryParse('${pair.last}');
        if (start == null ||
            end == null ||
            start < 0 ||
            end < start ||
            end >= offsets.length - 1) {
          continue;
        }
        result.add(streamkit.EmotePosition(
          startPosition: offsets[start],
          endPosition: offsets[end + 1] - 1,
          imageUrl:
              'https://static-cdn.jtvnw.net/emoticons/v2/${entry.key}/default/dark/2.0',
        ));
      }
    }
    return result..sort((a, b) => a.startPosition.compareTo(b.startPosition));
  }

  @override
  void connect(String channel) {
    final twitchChat = TwitchChat(channel, 'justinfan1243', '',
        onConnected: () => connected(),
        onDone: () => failed('Chat disconnected.'),
        onError: () => failed('Unable to reach Twitch.'));
    _twitchChat = twitchChat;
    _messages = twitchChat.chatStream.map((message) {
      if (!_requestedChannel) {
        final tags = message.rawData.split(' ').first;
        final roomId =
            RegExp(r'(?:@|;)room-id=(\d+)(?:;|$)').firstMatch(tags)?.group(1);
        if (roomId != null) {
          _requestedChannel = true;
          _repository.channelImages(roomId).then((channel) {
            _images.value = {..._images.value, ...channel};
          });
        }
      }
      final rawMessage = message.message;
      final emotePositions = parseEmotes(message.message, message.emotes);

      return streamkit.ChatMessage(
        source: MessageSource.twitch,
        sentAt:
            DateTime.fromMillisecondsSinceEpoch(message.timestamp, isUtc: true),
        id: DateTime.now().millisecondsSinceEpoch.toString(),
        username: message.username,
        userId: message.authorId,
        suggestedSpeechMessage: rawMessage.trim(),
        rawMessage: rawMessage,
        emotePositions: emotePositions,
        betterTtv: _images,
        emoteList: _speechEmotes,
      );
    }).listen(message, onError: (_) => failed('Chat disconnected.'));
    twitchChat.connect();
    _repository.watchStream(channel, (info) => onMetadata?.call(info));
    _repository
        .channelEmotes(channel)
        .then((emotes) => _speechEmotes = [..._speechEmotes, ...emotes]);
    _repository.globalEmotes(onImages: (global) {
      _images.value = {...global, ..._images.value};
    }).then((emotes) => _speechEmotes = [...emotes, ..._speechEmotes]);
  }

  @override
  void close() {
    _messages?.cancel();
    _twitchChat?.close();
    _repository.close();
  }
}
