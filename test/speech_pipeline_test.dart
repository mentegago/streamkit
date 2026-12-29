import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:streamkit_tts/app_version.dart';
import 'package:streamkit_tts/models/enums/languages_enum.dart';
import 'package:streamkit_tts/models/messages/chat_message.dart';
import 'package:streamkit_tts/models/text_rule.dart';
import 'package:streamkit_tts/services/language_detection_service.dart';
import 'package:streamkit_tts/services/middlewares/reader_middleware.dart';
import 'package:streamkit_tts/services/settings_controller.dart';
import 'package:streamkit_tts/services/speech/external_config.dart';
import 'package:streamkit_tts/services/speech/speech_pipeline.dart';

import 'support/reader_fixture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AppLanguageDetectionService detector;
  late SettingsController settings;
  late ExternalConfig external;
  late SpeechPipeline pipeline;
  late Completer<String?> song;
  late Map<String, String> files;

  setUpAll(() async {
    detector = await AppLanguageDetectionService.load();
  });

  setUp(() {
    settings = SettingsController(MemorySettings());
    files = {
      'panci.txt': 'alice, UCExample',
      'name-fix.json': '{"names":[{"original":"alice","jp":"アリス","en":"Al"}]}',
      'word-fix.json': '{"names":[{"original":"gg","jp":"ジージー","en":"good game"}]}',
    };
    external = ExternalConfig(
      client: MockClient((request) async {
        final body = files[request.url.pathSegments.last];
        return http.Response.bytes(utf8.encode(body ?? ''), body == null ? 404 : 200);
      }),
    );
    song = Completer<String?>();
    pipeline = SpeechPipeline(
      settings: () => settings.current,
      middleware: readerMiddleware(
        detector: detector,
        external: external,
        songLookup: (code) {
          expect(code, '1234');
          return song.future;
        },
      ),
    );
  });

  tearDown(() {
    external.close();
    settings.dispose();
  });

  test('filter before replacement and replace adjacent whole words in order', () async {
    Settings.wordFilterRules.set(settings, [WordFilterRule(word: 'blocked')]);
    Settings.replaceStringRules.set(settings, [
      ReplaceStringRule(from: 'blocked', to: 'allowed'),
      ReplaceStringRule(from: 'CAT', to: 'dog', wholeWord: true),
      ReplaceStringRule(from: 'dog', to: 'fox'),
      ReplaceStringRule(from: 'quiet', to: '', caseSensitive: true),
    ]);
    expect(await pipeline.process(chat(tw, 'blocked')), isNull);
    final result = await pipeline.process(chat(tw, 'cat CAT catalog Quiet quiet'));
    expect(result?.text, 'test, fox fox catalog Quiet');
    Settings.isWordlistWhitelist.set(settings, true);
    expect(await pipeline.process(chat(yt, 'cat')), isNull);
    expect((await pipeline.process(chat(yt, 'blocked')))?.text, 'test, allowed');
  });

  test('word and replacement rules share literal punctuation and case semantics', () {
    final filter = WordFilterRule(word: 'C++', wholeWord: true);
    final replacement = ReplaceStringRule(from: 'C++', to: r'$1', wholeWord: true);
    expect(filter.matches('c++!'), isTrue);
    expect(filter.matches('CCC'), isFalse);
    expect(filter.matches('abc++'), isFalse);
    expect(replacement.apply('C++ c++! C++17'), r'$1 $1! C++17');
    final strict = WordFilterRule(word: 'C++', caseSensitive: true);
    expect(strict.matches('c++'), isFalse);
    expect(strict.matches('C++17'), isTrue);
  });

  test('remove positional and BetterTTV emotes before URLs, then handle empty text', () async {
    final message = ChatMessage(
      source: tw,
      id: '1',
      username: 'Test_User',
      userId: '1',
      sentAt: DateTime.utc(2026),
      rawMessage: 'emote bttv end https://example.org',
      emotePositions: const [
        EmotePosition(startPosition: 0, endPosition: 4),
        EmotePosition(startPosition: 11, endPosition: 13),
      ],
      emoteList: const ['bttv'],
    );
    expect(await pipeline.process(message), isNull);
    Settings.ignoreEmptyMessage.set(settings, false);
    expect((await pipeline.process(message))?.text, 'test user,');
    Settings.ignoreBttvEmotes.set(settings, false);
    expect((await pipeline.process(message))?.text, 'test user, bttv');
  });

  test('language overrides, ordinary greetings, audience reactions and @ readings', () async {
    Settings.readUsername.set(settings, false);
    Settings.languages.set(settings, {Language.english});
    for (final language in Language.values) {
      expect(Language.fromGoogle(language.google), language);
      expect(Language.fromForceCode('?${language.forceCode}'), language);
    }
    expect((await pipeline.process(chat(tw, 'HI friends')))?.text, 'HI friends');
    expect((await pipeline.process(chat(tw, '?HI friends')))?.language, Language.hindi);
    expect((await pipeline.process(chat(yt, 'ID @@ a_b')))?.text, 'et et a b');
    expect((await pipeline.process(chat(tw, 'JP @ 888')))?.text, 'アット パチパチパチ');
    expect((await pipeline.process(chat(tw, 'ｗ')))?.text, 'わら');
  });

  test('pronunciation refresh handles UTF-8, mentions and invalid responses', () async {
    await external.load();
    final message = chat(yt, 'JP @alice gg @gg', username: 'Alice');
    expect((await pipeline.process(message))?.text, 'アリス, @アリス ジージー @gg');
    files['name-fix.json'] = '{bad';
    files.remove('word-fix.json');
    await external.load();
    expect((await pipeline.process(message))?.text, 'アリス, @アリス ジージー @gg');
    final cheer = chat(tw, 'EN 888', username: 'alice');
    expect((await pipeline.process(cheer))?.text, 'Al, panci panci panci');
  });

  test('authorized version command finishes before normal filters', () async {
    const owner = 'mentegagoreng';
    settings.editUser(tw, value: owner);
    expect(
      (await pipeline.process(chat(tw, '!!', username: owner)))?.text,
      'This user is running StreamKit Chat Reader $appDisplayVersion',
    );
    expect(await pipeline.process(chat(yt, '!!', username: owner)), isNull);
    expect(await pipeline.process(chat(tw, '!!')), isNull);
  });

  test('Beat Saber respects user filters, command priority and snapshot privacy', () async {
    final request = chat(tw, '!bsr 1234');
    expect(await pipeline.process(request), isNull);
    Settings.readBsr.set(settings, true);
    settings.editUser(tw, value: 'test');
    expect(await pipeline.process(request), isNull);
    settings.editUser(tw, previous: 'test');
    Settings.readBsrSafely.set(settings, true);
    final result = pipeline.process(request);
    Settings.readBsrSafely.set(settings, false);
    song.complete('Example song');
    expect((await result)?.text, 'test requested a song');
    expect((await pipeline.process(request))?.text, 'test requested Example song');
  });
}
