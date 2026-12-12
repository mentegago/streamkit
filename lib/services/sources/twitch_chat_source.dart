import 'dart:async';
import 'dart:convert';
import 'package:collection/collection.dart';
import '../../models/enums/message_source.dart';
import '../../models/messages/chat_message.dart' as streamkit;
import 'source_service.dart';
import 'package:twitch_chat/twitch_chat.dart';
import 'package:http/http.dart' as http;

class TwitchChatSource extends SourceService {
  List<String> _globalBttvEmotes = [];
  List<String> _channelBttvEmotes = [];
  TwitchChat? _twitchChat;
  StreamSubscription? _messages;
  final _client = http.Client();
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
    _fetchChannelBttvEmotes(channel);
    _fetchGlobalBttvEmotes();
  }

  @override
  void close() {
    _messages?.cancel();
    _twitchChat?.close();
    _client.close();
  }

  void _fetchChannelBttvEmotes(String channel) async {
    _channelBttvEmotes = [];

    try {
      final url = Uri.parse(
        "https://decapi.me/bttv/emotes/$channel",
      );
      final response = await _client.get(url);
      if (response.statusCode != 200) return;
      if (!RegExp(r'^[a-zA-Z0-9 ]+$').hasMatch(response.body)) return;

      final emotes = response.body.split(' ');
      _channelBttvEmotes = emotes;
    } catch (_) {
      return; // Optional emote metadata.
    }
  }

  void _fetchGlobalBttvEmotes() async {
    if (_globalBttvEmotes.isNotEmpty) return;

    try {
      final url = Uri.parse("https://api.betterttv.net/3/cached/emotes/global");
      final response = await _client.get(url);
      final List<dynamic> json = jsonDecode(response.body);

      _globalBttvEmotes = json
          .where((emote) => emote['modifier'] == false)
          .map((emote) => emote['code'] as String)
          .toList();
    } catch (_) {
      return; // Optional emote metadata.
    }
  }
}
