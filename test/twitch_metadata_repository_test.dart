import 'dart:async';
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart';
import 'package:http/testing.dart';
import 'package:streamkit_tts/services/twitch_metadata_repository.dart';

void main() {
  test('live channels with zero viewers still show their UTF-8 title', () async {
    final paths = <String>[];
    final repo = TwitchMetadataRepository(
      client: MockClient((request) async {
        paths.add(request.url.toString());
        if (paths.length == 1) return Response('0', 200);
        return Response.bytes(utf8.encode('  配信 🎵  '), 200);
      }),
    );
    addTearDown(repo.close);
    expect(await repo.streamInfo('alice'), (channel: 'alice', isLive: true, title: '配信 🎵'));
    expect(paths, [
      'https://decapi.me/twitch/viewercount/alice',
      'https://decapi.me/twitch/title/alice',
    ]);
  });

  test('unrecognized and unavailable status never request a stale title', () async {
    for (final response in [
      Response('bob is offline', 200),
      Response('Error from Twitch', 200),
      Response('12', 429),
    ]) {
      final repo = TwitchMetadataRepository(
        client: MockClient((request) async {
          expect(request.url.path, '/twitch/viewercount/alice');
          return response;
        }),
      );
      addTearDown(repo.close);
      expect(await repo.streamInfo('alice'), isNull);
    }
  });

  test('optional data tolerates network failures, timeouts and rate limits', () async {
    final client = MockClient((request) async {
      if (request.url.path.contains('viewercount')) {
        return Response('1234', 200);
      }
      if (request.url.path.contains('title')) {
        return Response('Too many requests', 200);
      }
      if (request.url.host == 'decapi.me') throw ClientException('offline');
      return Completer<Response>().future;
    });
    final repo = TwitchMetadataRepository(
      client: client,
      timeout: const Duration(milliseconds: 50),
    );
    addTearDown(repo.close);
    expect(await repo.streamInfo('alice'), (channel: 'alice', isLive: true, title: null));
    expect(await repo.channelEmotes('alice'), isEmpty);
    expect(await repo.globalEmotes(), isEmpty);
  });

  testWidgets(
    'offline chat detects a live stream without messages and stops polling on close',
    (tester) async {
      var checks = 0;
      var titles = 0;
      final repo = TwitchMetadataRepository(
        client: MockClient((request) async {
          if (request.url.path.contains('viewercount')) {
            checks++;
            if (checks == 3) return Response('Unavailable', 503);
            return Response(checks == 1 || checks == 5 ? 'Alice is offline' : '0', 200);
          }
          titles++;
          return titles == 1 ? Response('Live session', 200) : Response('Unavailable', 503);
        }),
      );
      final updates = <String>[];
      repo.watchStream(
        'alice',
        (info) => updates.add(info.isLive ? info.title ?? 'live' : 'offline'),
      );
      await tester.pump();
      expect(updates, ['offline']);
      expect(titles, 0);
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(minutes: 1));
      }
      expect(updates, ['offline', 'Live session', 'offline']);
      expect(titles, 2);
      repo.close();
      await tester.pump(const Duration(minutes: 2));
      expect(checks, 5);
    },
  );

  test('channel and global emotes keep their distinct response formats', () async {
    final repo = TwitchMetadataRepository(
      client: MockClient((request) async {
        if (request.url.host == 'decapi.me') {
          return Response('wow  Cool_Emote', 200);
        }
        return Response('[{"code":"Hi","modifier":false},{"code":"Hat","modifier":true}]', 200);
      }),
    );
    addTearDown(repo.close);
    expect(await repo.channelEmotes('alice'), ['wow', 'Cool_Emote']);
    expect(await repo.globalEmotes(), ['Hi']);
  });
}
