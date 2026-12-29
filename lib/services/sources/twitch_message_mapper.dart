import 'package:twitch_chat/twitch_chat.dart' as twitch;

import '../../models/enums/message_source.dart';
import '../../models/messages/chat_message.dart';

/// Keeps Twitch IRC and the package's untyped position lists out of speech.
class TwitchMessageMapper {
  List<String> _emotes = const [];

  // Channel and global emotes arrive independently. Each message keeps the
  // immutable snapshot available when it arrived, without copying it.
  void addEmotes(List<String> codes) {
    if (codes.isNotEmpty) _emotes = List.unmodifiable({..._emotes, ...codes});
  }

  ChatMessage map(twitch.ChatMessage message) {
    final body = message.message.trimLeft();
    return ChatMessage(
      source: MessageSource.twitch,
      sentAt: DateTime.fromMillisecondsSinceEpoch(message.timestamp, isUtc: true),
      id: message.id,
      username: message.username,
      userId: message.authorId,
      rawMessage: body.trimRight(),
      emotePositions: _positions(message, message.message.length - body.length),
      emoteList: _emotes,
    );
  }

  List<EmotePosition> _positions(twitch.ChatMessage message, int leading) {
    if (message.emotes.isEmpty) return const [];
    // IRC indexes Unicode code points. Dart's replaceRange uses UTF-16 code
    // units. Convert before trimming so leading spaces and emoji stay aligned.
    final offsets = [-leading];
    for (final rune in message.message.runes) {
      offsets.add(offsets.last + (rune > 0xffff ? 2 : 1));
    }
    final result = <EmotePosition>[];
    for (final ranges in message.emotes.values) {
      for (final entry in ranges) {
        if (entry case [String from, String through]) {
          final start = int.tryParse(from);
          final end = int.tryParse(through);
          if (start == null ||
              end == null ||
              start < 0 ||
              end < start ||
              end >= offsets.length - 1) {
            continue;
          }
          result.add(
            EmotePosition(startPosition: offsets[start], endPosition: offsets[end + 1] - 1),
          );
        }
      }
    }
    return List.unmodifiable(result);
  }
}
