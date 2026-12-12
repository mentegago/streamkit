import 'dart:async';
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart';
import 'package:http/testing.dart';
import 'package:streamkit_tts/models/enums/message_source.dart';
import 'package:streamkit_tts/models/messages/chat_message.dart';
import 'package:streamkit_tts/services/sources/youtube_chat_source.dart';
import 'package:streamkit_tts/utils/youtube_util.dart';

const watchPage = '''
<script>ytInitialData = {"contents":{"twoColumnWatchNextResults":{"conversationBar":{"liveChatRenderer":{"continuations":[{"reloadContinuationData":{"continuation":"start"}}]}}}}};</script>
{"INNERTUBE_API_KEY":"fixture","INNERTUBE_CONTEXT":{},"INNERTUBE_CONTEXT_CLIENT_NAME":1}
''';

Response page(String id) => Response(
    jsonEncode({
      'continuationContents': {
        'liveChatContinuation': {
          'actions': [
            {
              'addChatItemAction': {
                'item': {
                  'liveChatTextMessageRenderer': {
                    'id': id,
                    'timestampUsec': '1700000000123456',
                    'authorName': {'simpleText': '@someone'},
                    'authorExternalChannelId': 'aBc',
                    'message': {
                      'runs': [
                        {'text': 'Hello'}
                      ]
                    }
                  }
                }
              }
            }
          ],
          'continuations': [
            {
              'timedContinuationData': {
                'continuation': 'next',
                'timeoutMs': 500
              }
            }
          ]
        }
      }
    }),
    200);

void main() {
  test('only accept a supported host and a full video ID', () {
    expect('https://youtube.com/live/12345678901?feature=share'.youtubeVideoId,
        '12345678901');
    expect('https://notyoutube.com/watch?v=12345678901'.youtubeVideoId, isNull);
    expect('https://youtu.be/123456789012'.youtubeVideoId, isNull);
  });
  testWidgets('wait for chat, skip history and stop polling on close',
      (tester) async {
    final first = Completer<Response>();
    final received = <ChatMessage>[];
    var polls = 0;
    var connected = false;
    final source = YouTubeChatSource(client: MockClient((request) async {
      if (request.method == 'GET') return Response(watchPage, 200);
      polls++;
      if (polls == 1) return first.future;
      return page('live');
    }));
    source.connected = () {
      connected = true;
    };
    source.message = received.add;
    final errors = <String>[];
    source.failed =
        (reason, {terminal = false, ambiguous = false, ended = false}) {
      errors.add(reason);
    };
    source.connect('12345678901');
    await tester.pump();
    expect(errors, isEmpty);
    expect(connected, false);
    first.complete(page('history'));
    await tester.pump();
    expect(connected, true);
    expect(received, isEmpty);
    await tester.pump(const Duration(milliseconds: 500));
    expect(received.single.copyWith().source, MessageSource.youtube);
    expect(received.single.copyWith().sentAt,
        DateTime.fromMicrosecondsSinceEpoch(1700000000123456, isUtc: true));
    expect(received.single.userId, 'aBc');
    expect(received.single.id, 'live');
    source.close();
    await tester.pump(const Duration(seconds: 5));
    expect(polls, 2);
  });
}
