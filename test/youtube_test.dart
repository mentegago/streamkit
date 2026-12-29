import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart';
import 'package:http/testing.dart';
import 'package:streamkit_tts/models/chat_target.dart';
import 'package:streamkit_tts/models/enums/message_source.dart';
import 'package:streamkit_tts/models/messages/chat_message.dart';
import 'package:streamkit_tts/models/stream_metadata.dart';
import 'package:streamkit_tts/services/sources/source_service.dart';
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
                      {'text': 'Hello'},
                    ],
                  },
                },
              },
            },
          },
        ],
        'continuations': [
          {
            'timedContinuationData': {'continuation': 'next', 'timeoutMs': 500},
          },
        ],
      },
    },
  }),
  200,
);

SourceEvents events({
  void Function()? connected,
  void Function(ChatMessage)? message,
  void Function(SourceProblem reason, SourceFailure kind)? failed,
  void Function(ChatTarget)? onResolved,
  void Function(StreamMetadata)? onMetadata,
}) => SourceEvents(
  connected: connected ?? () => fail('Unexpected connection'),
  message: message ?? (_) => fail('Unexpected message'),
  onFailure: failed ?? (reason, _) => fail(reason.name),
  onMetadata: onMetadata,
  onResolved: onResolved,
);

void main() {
  test('channel input stays distinct from video input', () {
    expect(' @Alice '.youtubeChannel, '@Alice');
    expect('youtube.com/@Alice/streams?x=1'.youtubeChannel, '@Alice');
    expect(
      'https://youtube.com/channel/UCBR8-60-B28hp2BmDPdntcQ/live'.youtubeChannel,
      'UCBR8-60-B28hp2BmDPdntcQ',
    );
    expect('https://notyoutube.com/@Alice'.youtubeChannel, isNull);
    expect('https://youtube.com/watch?v=12345678901'.youtubeChannel, isNull);
    expect('12345678901'.youtubeChannel, isNull);
  });

  testWidgets('channel waits at most 15 minutes with slower checks after five', (tester) async {
    final times = <int>[];
    final urls = <String>{};
    var minute = 0;
    int? stopped;
    SourceProblem? detail;
    final source = YouTubeChatSource(
      ChatTarget.channel(MessageSource.youtube, '@Alice')!,
      events(
        failed: (reason, kind) {
          detail = reason;
          if (kind == SourceFailure.ended) stopped = minute;
        },
      ),
      client: MockClient((request) async {
        urls.add(request.url.toString());
        times.add(minute);
        return Response('<script>ytInitialData = {invalid};</script>', minute == 1 ? 503 : 200);
      }),
    );
    source.connect();
    await tester.pump();
    for (minute = 1; minute <= 17; minute++) {
      await tester.pump(const Duration(minutes: 1));
    }
    expect(times, [0, 1, 2, 3, 4, 5, 7, 9, 11, 13]);
    expect(urls, {'https://www.youtube.com/@Alice/live'});
    expect(detail, SourceProblem.noLiveStream);
    expect(stopped, 15);
    source.close();
  });

  testWidgets('live channel reuses the page for chat and stops searching', (tester) async {
    final calls = <String>[];
    String? id;
    var connected = false;
    final updates = <String>[];
    final source = YouTubeChatSource(
      ChatTarget.channel(MessageSource.youtube, '@Alice')!,
      events(
        onMetadata: (info) => updates.add(info.title ?? info.channel),
        onResolved: (target) => id = target.value,
        connected: () => connected = true,
      ),
      client: MockClient((request) async {
        calls.add(request.method);
        if (request.method == 'POST') return page('first');
        if (calls.length == 1) {
          return Response(
            '<script>var ytInitialData = {"metadata":{"channelMetadataRenderer":{"title":"Alice Music"}}};</script>',
            200,
          );
        }
        return Response(
          '$watchPage<script>var ytInitialPlayerResponse = {"videoDetails":{"videoId":"12345678901","isLive":true,"author":"Alice Music","title":"Concert"}};</script>',
          200,
        );
      }),
    );
    source.connect();
    await tester.pump();
    expect(connected, false);
    expect(updates, ['Alice Music']);
    await tester.pump(const Duration(minutes: 1));
    expect(updates, ['Alice Music', 'Concert']);
    expect(id, '12345678901');
    expect(connected, true);
    source.close();
    await tester.pump(const Duration(minutes: 20));
    expect(calls, ['GET', 'GET', 'POST']);
  });

  testWidgets('rate limits and cancellation stop channel polling', (tester) async {
    for (final cancel in [false, true]) {
      var calls = 0;
      var failures = 0;

      final source = YouTubeChatSource(
        ChatTarget.channel(MessageSource.youtube, '@Alice')!,
        events(
          failed: (reason, kind) {
            failures += kind == SourceFailure.terminal ? 1 : -1;
          },
        ),
        client: MockClient((request) async {
          calls++;
          return Response('slow down', cancel ? 200 : 429);
        }),
      );
      source.connect();
      await tester.pump();
      if (cancel) source.close();
      await tester.pump(const Duration(minutes: 20));
      expect(calls, 1);
      expect(failures, cancel ? 0 : 1);
      if (!cancel) source.close();
    }
  });
  test('only accept a supported host and a full video ID', () {
    expect('https://youtube.com/live/12345678901?feature=share'.youtubeVideoId, '12345678901');
    expect('https://notyoutube.com/watch?v=12345678901'.youtubeVideoId, isNull);
    expect('https://youtu.be/123456789012'.youtubeVideoId, isNull);
  });
  testWidgets('player metadata is optional and uses the existing watch request', (
    tester,
  ) async {
    for (final player in [
      '{"videoDetails":{"videoId":"12345678901","author":"Alice","title":"Live session"}}',
      '{"videoDetails":{"videoId":"wrong","author":"Bob","title":"Other"}}',
      '{malformed}',
    ]) {
      final calls = <String>[];
      final results = <String>[];
      var connected = false;
      final source = YouTubeChatSource(
        ChatTarget.video('12345678901')!,
        events(
          onMetadata: (m) => results.add('${m.channel} / ${m.title}'),
          connected: () => connected = true,
        ),
        client: MockClient((request) async {
          calls.add(request.method);
          if (request.method == 'GET') {
            return Response(
              '$watchPage<script>var ytInitialPlayerResponse = $player;</script>',
              200,
            );
          }
          return page('initial');
        }),
      );
      source.connect();
      await tester.pump();
      expect(connected, true);
      expect(calls, ['GET', 'POST']);
      expect(results, player.contains('Alice') ? ['Alice / Live session'] : isEmpty);
      source.close();
    }
  });

  testWidgets('wait for chat, skip history and stop polling on close', (tester) async {
    final first = Completer<Response>();
    final received = <ChatMessage>[];
    var polls = 0;
    var connected = false;
    final errors = <SourceProblem>[];
    final source = YouTubeChatSource(
      ChatTarget.video('12345678901')!,
      events(
        connected: () => connected = true,
        message: received.add,
        failed: (reason, kind) {
          errors.add(reason);
        },
      ),
      client: MockClient((request) async {
        if (request.method == 'GET') return Response(watchPage, 200);
        polls++;
        if (polls == 1) return first.future;
        return page('live');
      }),
    );
    source.connect();
    await tester.pump();
    expect(errors, isEmpty);
    expect(connected, false);
    first.complete(page('history'));
    await tester.pump();
    expect(connected, true);
    expect(received, isEmpty);
    await tester.pump(const Duration(milliseconds: 500));
    expect(received.single.source, MessageSource.youtube);
    expect(
      received.single.sentAt,
      DateTime.fromMicrosecondsSinceEpoch(1700000000123456, isUtc: true),
    );
    expect(received.single.userId, 'aBc');
    expect(received.single.id, 'live');
    source.close();
    await tester.pump(const Duration(seconds: 5));
    expect(polls, 2);
  });
}
