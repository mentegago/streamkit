import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:streamkit_tts/services/sources/youtube_parser.dart';
import 'package:streamkit_tts/utils/youtube_util.dart';

YouTubeBatch batch(List<Object?> actions, {int timeoutMs = 1500}) => YouTubeBatch.parse(
  jsonEncode({
    'continuationContents': {
      'liveChatContinuation': {
        'actions': actions,
        'continuations': [
          {'unrecognized': true},
          {
            'invalidationContinuationData': {'continuation': 'next', 'timeoutMs': timeoutMs},
          },
        ],
      },
    },
  }),
);

Map<String, Object> item(Object renderer) => {
  'addChatItemAction': {
    'item': {'liveChatTextMessageRenderer': renderer},
  },
};

void main() {
  test('preserves text and UTF-16 emote offsets while skipping malformed chat entries', () {
    final response = batch([
      null,
      item({'authorName': 4}),
      item({
        'id': 'chat-1',
        'authorName': {'simpleText': 'Hana'},
        'authorExternalChannelId': 'AbC',
        'message': {
          'runs': [
            {'text': '🎤 '},
            {
              'emoji': {
                'shortcuts': [':hello:'],
                'emojiId': 'ignored',
              },
            },
            {
              'emoji': {
                'searchTerms': ['wave'],
              },
            },
            {'text': ' good morning!'},
          ],
        },
      }),
    ]);
    final message = response.messages.single;
    expect(message.rawMessage, '🎤 :hello:wave good morning!');
    expect(message.userId, 'AbC');
    expect(message.emotePositions.clear, throwsUnsupportedError);
    expect(
      message.emotePositions.map(
        (e) => message.rawMessage.substring(e.startPosition, e.endPosition + 1),
      ),
      [':hello:', 'wave'],
    );
    expect(response.next, (token: 'next', delay: const Duration(milliseconds: 1500)));
    expect(response.ended, isFalse);
  });

  test('clamps poll delays and recognizes both stream end events', () {
    expect(batch([], timeoutMs: -1).next!.delay, const Duration(milliseconds: 500));
    expect(batch([], timeoutMs: 100000).next!.delay, const Duration(minutes: 1));
    for (final event in ['liveChatEndedAction', 'showLiveChatReplayAction']) {
      expect(
        batch([
          {event: <String, Object>{}},
        ]).ended,
        isTrue,
      );
    }
    expect(() => YouTubeBatch.parse('{}'), throwsFormatException);
  });

  test('a missing chat token does not invalidate optional stream metadata', () {
    final page = YouTubePage('''
      <script>ytInitialPlayerResponse = {"videoDetails": {
        "videoId": "12345678901", "isLive": true, "author": " Hana ", "title": " On air "
      }};</script>
      <script>ytInitialData = {invalid};</script>
    ''');
    expect(page.chat, isNull);
    expect(page.liveVideo?.value, '12345678901');
    expect(page.metadataFor('12345678901'), (channel: 'Hana', isLive: true, title: 'On air'));
    expect(page.metadataFor('anothervid1'), isNull);
  });

  test('supported video URL forms resolve to the same temporary ID', () {
    const video = 'abcdefghijk';
    for (final link in [
      'youtu.be/$video?t=10',
      'www.youtube.com/watch?v=$video&feature=share',
      'https://www.youtube-nocookie.com/embed/$video',
      'https://studio.youtube.com/video/$video/edit',
      'https://m.youtube.com/live/$video',
    ]) {
      expect(link.youtubeVideoId, video, reason: link);
      expect(link.youtubeChannel, isNull);
    }
    expect('https://youtube.com.example.com/watch?v=$video'.youtubeVideoId, isNull);
  });
}
