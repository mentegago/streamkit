import 'package:flutter_test/flutter_test.dart';
import 'package:streamkit_tts/models/app_settings.dart';
import 'package:streamkit_tts/models/messages/chat_message.dart';
import 'package:streamkit_tts/services/middlewares/cleanup.dart';
import 'package:streamkit_tts/services/middlewares/middleware.dart';
import 'package:streamkit_tts/services/sources/twitch_message_mapper.dart';
import 'package:twitch_chat/twitch_chat.dart' as twitch;

class _Message extends Fake implements twitch.ChatMessage {
  _Message(this.message, {this.emotes = const {}});

  @override
  final String message;
  @override
  final Map<String, List<dynamic>> emotes;
  @override
  String get id => 'message-17';
  @override
  String get username => 'listener';
  @override
  String get authorId => 'author-3';
  @override
  int get timestamp => 1700000000123;
}

void main() {
  String withoutEmotes(ChatMessage message, AppSettings settings) {
    final context = SpeechContext(message, settings);
    removeEmotes(context);
    return context.text;
  }

  test('Twitch offsets survive leading spaces and emoji before multiple emotes', () {
    final input = _Message(
      '  🎧 Kappa hi Kappa ',
      emotes: twitch.ChatMessage.parseEmotes({'emotes': '25:4-8,13-17'}),
    );
    final message = TwitchMessageMapper().map(input);
    expect(message.id, input.id);
    expect(message.sentAt.isUtc, isTrue);
    expect(message.sentAt.millisecondsSinceEpoch, input.timestamp);
    expect(message.emotePositions.map((p) => p.startPosition), [3, 12]);
    expect(withoutEmotes(message, const AppSettings()).split(RegExp(r'\s+')), ['🎧', 'hi']);
    final keep = Settings.ignoreEmotes.put(const AppSettings(), false);
    expect(withoutEmotes(message, keep), '🎧 Kappa hi Kappa');
  });

  test('malformed ranges cannot cut valid message text', () {
    final input = _Message(
      'hello',
      emotes: {
        '1': [
          ['0', '50'],
          ['x', '3'],
          ['2', '1'],
          ['2'],
        ],
      },
    );
    expect(TwitchMessageMapper().map(input).emotePositions, isEmpty);
  });

  test('messages share the immutable BetterTTV codes available at arrival', () {
    final input = _Message('One Two');
    final mapper = TwitchMessageMapper()..addEmotes(['One']);
    final first = mapper.map(input);
    expect(mapper.map(input).emoteList, same(first.emoteList));
    mapper.addEmotes(['One', 'Two']);
    final next = mapper.map(input);
    expect(next.emoteList, ['One', 'Two']);
    expect(next.emoteList.clear, throwsUnsupportedError);
    expect(withoutEmotes(first, const AppSettings()), 'Two');
    expect(withoutEmotes(next, const AppSettings()), isEmpty);
  });
}
