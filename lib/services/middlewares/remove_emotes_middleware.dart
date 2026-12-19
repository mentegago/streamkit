import '../../models/enums/message_source.dart';
import 'dart:math';

import 'package:streamkit_tts/models/config_model.dart';
import 'package:streamkit_tts/models/messages/chat_message.dart';
import 'package:streamkit_tts/models/messages/message.dart';
import 'package:streamkit_tts/services/middlewares/middleware.dart';
import 'package:collection/collection.dart';
import 'package:streamkit_tts/utils/clean_message_util.dart';

class RemoveEmotesMiddleware implements Middleware {
  final Config _config;

  RemoveEmotesMiddleware({required config}) : _config = config;

  @override
  Future<Message?> process(Message message) async {
    if (message is! ChatMessage) return message;
    if (!_config.get(Settings.ignoreEmotes)) return message;

    final emoteList = message.source == MessageSource.twitch &&
            _config.get(Settings.ignoreBttvEmotes)
        ? message.emoteList
        : <String>[];

    // Twitch speech is trimmed, but emote offsets refer to the original chat.
    final offset = message.source == MessageSource.twitch
        ? message.rawMessage.length - message.rawMessage.trimLeft().length
        : 0;
    final emotelessMessage = message.emotePositions
        .sorted((a, b) => b.startPosition - a.startPosition)
        .fold(
      message.suggestedSpeechMessage,
      (message, emotePosition) {
        final start = emotePosition.startPosition - offset;
        if (start < 0 || start > message.length) return message;

        return message.replaceRange(
          start,
          min(emotePosition.endPosition + 1 - offset, message.length),
          '',
        );
      },
    ).replaceStrings(emoteList, wholeWord: true);

    return message.copyWith(suggestedSpeechMessage: emotelessMessage);
  }
}
