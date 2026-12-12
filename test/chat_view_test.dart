import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart';
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:streamkit_tts/models/better_ttv_catalog.dart';
import 'package:streamkit_tts/models/chat_history.dart';
import 'package:streamkit_tts/models/enums/message_source.dart';
import 'package:streamkit_tts/models/messages/chat_message.dart';
import 'package:streamkit_tts/screens/chat/chat_view.dart';
import 'package:streamkit_tts/services/sources/source_manager.dart';
import 'package:streamkit_tts/services/sources/twitch_chat_source.dart';
import 'package:streamkit_tts/services/sources/youtube_chat_source.dart';
import 'package:streamkit_tts/services/twitch_metadata_repository.dart';

void main() {
  Widget app(ChatHistory history, BetterTtvCatalog catalog) => MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: history),
          ChangeNotifierProvider.value(value: catalog),
        ],
        child: const MaterialApp(home: ChatView()),
      );
  test('YouTube preserves adjacent emoji, custom images and raw shortcuts', () {
    final message = YouTubeChatSource.parseChatMessage({
      'id': 'video-chat',
      'authorName': {'simpleText': '@ミックス'},
      'message': {
        'runs': [
          {'text': '🎉 '},
          {
            'emoji': {
              'emojiId': '🌱',
              'shortcuts': [':seedling:']
            }
          },
          {
            'emoji': {
              'emojiId': 'custom',
              'isCustomEmoji': true,
              'shortcuts': [':dance:'],
              'image': {
                'thumbnails': [
                  {'url': 'https://yt3.ggpht.com/emote'}
                ]
              }
            }
          },
          {'text': '!'}
        ]
      }
    })!;
    expect(message.rawMessage, '🎉 :seedling::dance:!');
    expect(message.emotePositions.first.unicode, '🌱');
    final custom = message.emotePositions.last;
    expect(custom.imageUrl, 'https://yt3.ggpht.com/emote');
    expect(
        message.rawMessage
            .substring(custom.startPosition, custom.endPosition + 1),
        ':dance:');
  });

  test('BetterTTV includes shared and channel emotes with channel priority',
      () async {
    final repository =
        TwitchMetadataRepository(client: MockClient((request) async {
      expect(request.url.path, '/3/cached/users/twitch/42');
      return Response(
          '{"sharedEmotes":[{"code":"wow","id":"1"},{"code":"hey","id":"2"}],"channelEmotes":[{"code":"wow","id":"3"}]}',
          200);
    }));
    addTearDown(repository.close);
    expect(await repository.channelImages('42'), {
      'wow': 'https://cdn.betterttv.net/emote/3/2x',
      'hey': 'https://cdn.betterttv.net/emote/2/2x',
    });
  });

  testWidgets(
      'raw chat renders native and late BetterTTV emotes at minimum width',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 480));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final history = ChatHistory();
    final catalog = BetterTtvCatalog();
    const text = '  🌱 Kappa Hey HeyDay Hey';
    final positions = TwitchChatSource.parseEmotes(text, {
      '25': [
        ['4', '8'],
        ['0', '99']
      ]
    });
    expect(positions.single.startPosition, 5);
    expect(positions.single.imageUrl, contains('/25/'));
    history.add(ChatMessage(
        id: 't',
        source: MessageSource.twitch,
        username: 'user',
        userId: '1',
        sentAt: DateTime.utc(2026),
        rawMessage: text,
        suggestedSpeechMessage: 'edited speech',
        emotePositions: positions,
        roomId: '42'));
    history.add(ChatMessage(
        id: 'y',
        source: MessageSource.youtube,
        username: '@ミックス',
        userId: '2',
        sentAt: DateTime.utc(2026),
        rawMessage: '!original',
        suggestedSpeechMessage: 'edited speech'));
    await tester.pumpWidget(app(history, catalog));
    expect(find.text('!original'), findsOneWidget);
    expect(find.text('edited speech'), findsNothing);
    expect(find.byTooltip('Kappa'), findsOneWidget);
    catalog.update('99', {'Hey': 'https://cdn.betterttv.net/emote/2/2x'});
    await tester.pump();
    expect(find.byTooltip('Hey'), findsNothing);
    catalog.update('42', {'Hey': 'https://cdn.betterttv.net/emote/1/2x'});
    await tester.pump();
    expect(find.byTooltip('Hey'), findsNWidgets(2));
    await tester.tap(find.text('YouTube'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Kappa'), findsNothing);
    expect(find.text('!original'), findsOneWidget);
    expect(find.byTooltip('Compact view'), findsNothing);
    expect(find.byType(CircleAvatar), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Twitch IRC line endings do not add height to chat rows',
      (tester) async {
    final history = ChatHistory();
    for (final source in platforms) {
      final raw = source == MessageSource.twitch ? 'Hello\r\n' : 'Hello';
      history.add(ChatMessage(
          id: source.name,
          source: source,
          username: 'user',
          userId: '1',
          sentAt: DateTime.utc(2026),
          rawMessage: raw,
          suggestedSpeechMessage: 'edited'));
    }
    await tester.pumpWidget(app(history, BetterTtvCatalog()));
    expect(find.text('Hello'), findsNWidgets(2));
    Size row(MessageSource source) =>
        tester.getSize(find.byKey(ObjectKey(history.newestAt(source, 0))));
    expect(row(MessageSource.twitch), row(MessageSource.youtube));
    expect(history.newestAt(MessageSource.twitch, 0).rawMessage, 'Hello\r\n');
  });
}
