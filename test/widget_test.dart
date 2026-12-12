import 'package:streamkit_tts/screens/settings/user_filter_settings.dart';
import 'package:streamkit_tts/utils/theme_extensions.dart';
import 'package:streamkit_tts/screens/settings/config_group/message_cleanup_config_group.dart';
import 'package:streamkit_tts/screens/settings/config_group/username_config_group.dart';
import 'package:streamkit_tts/screens/settings/rule_editor.dart';
import 'package:streamkit_tts/models/word_filter_rule.dart';
import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:streamkit_tts/models/config_model.dart';
import 'package:streamkit_tts/models/enums/languages_enum.dart';
import 'package:streamkit_tts/screens/settings/config_group/language_detection_config_group.dart';
import 'package:streamkit_tts/services/language_detection_service.dart';
import 'package:streamkit_tts/services/middlewares/forced_language_middleware.dart';
import 'package:streamkit_tts/services/middlewares/language_middleware.dart';
import 'package:streamkit_tts/models/enums/message_source.dart';
import 'package:streamkit_tts/models/messages/chat_message.dart';
import 'package:streamkit_tts/models/messages/message.dart';
import 'package:streamkit_tts/models/messages/prepared_message.dart';
import 'package:streamkit_tts/services/settings_repository.dart';
import 'package:streamkit_tts/services/sources/source_manager.dart';
import 'package:streamkit_tts/services/sources/source_service.dart';
import 'package:streamkit_tts/services/outputs/output_service.dart';
import 'package:streamkit_tts/services/composers/app_composer_service.dart';
import 'package:streamkit_tts/services/middlewares/user_filter_middleware.dart';
import 'package:streamkit_tts/services/middlewares/remove_emotes_middleware.dart';
import 'package:streamkit_tts/screens/home/widgets/main_control.dart';
import 'package:streamkit_tts/screens/chat/chat_view.dart';
import 'package:streamkit_tts/widgets/settings.dart';

const tw = MessageSource.twitch, yt = MessageSource.youtube;

class Memory extends SettingsRepository {
  Memory() : super(Directory.current, Directory.current);
  @override
  void update(AppSettings next, {bool immediate = false}) {
    current = next;
    changed?.call();
  }
}

class FakeChat extends SourceService {
  bool closed = false;
  @override
  void connect(String target) {
    this.target = target;
  }

  String? target;
  @override
  void close() {
    closed = true;
  }
}

class Speech implements OutputService {
  final work = <String, Completer<PreparedMessage>>{};
  final played = <String>[];
  @override
  Future<PreparedMessage> prepareMessage(Message message) =>
      (work[message.id] = Completer()).future;
  @override
  Future<void> playMessage(PreparedMessage preparedMessage) async {
    played.add(preparedMessage.message.id);
  }

  @override
  Future<void> cancelPreparedMessage(PreparedMessage preparedMessage) async {}
  void finish(ChatMessage m) =>
      work[m.id]!.complete(PreparedMessage(message: m));
}

ChatMessage chat(MessageSource source, String id, {DateTime? sentAt}) =>
    ChatMessage(
        source: source,
        sentAt: sentAt ?? DateTime.utc(2026),
        id: id,
        username: 'test',
        userId: id,
        rawMessage: id,
        suggestedSpeechMessage: id);
void main() {
  late Config config;
  late SourceManager manager;
  late Map<MessageSource, FakeChat> chats;
  late Speech speech;
  setUp(() {
    config = Config(Memory());
    chats = {};
    manager = SourceManager(config, create: (p) => chats[p] = FakeChat());
    speech = Speech();
    AppComposerService(
        sources: manager, middlewares: [], outputService: speech);
  });
  tearDown(() {
    manager.dispose();
    config.dispose();
  });
  Widget app(Widget child) => MultiProvider(providers: [
        ChangeNotifierProvider.value(value: config),
        ChangeNotifierProvider.value(value: manager.history),
        ChangeNotifierProvider.value(value: manager.betterTtv),
        ChangeNotifierProvider.value(value: manager)
      ], child: MaterialApp(home: Scaffold(body: child)));

  testWidgets('language settings apply to both sources and respect overrides',
      (tester) async {
    final detector = await tester.runAsync(() => AppLanguageDetectionService.load());
    final middleware = LanguageMiddleware(
      config: config,
      languageDetectionService: detector!,
    );

    Future<Language?> languageFor(MessageSource source, String text) async {
      final message = await ForcedLanguageMiddleware().process(chat(source, text));
      return (await middleware.process(message!))!.language;
    }

    await tester.pumpWidget(app(const LanguageDetectionConfigGroup()));
    expect(await languageFor(tw, 'apa kabar'), Language.indonesian);
    await tester.tap(find.text('Indonesian'));
    await tester.pumpAndSettle();
    expect(await languageFor(yt, 'apa kabar'), Language.english);
    expect(await languageFor(tw, 'ID apa kabar'), Language.indonesian);
  });

  test('emote updates respect room overrides and stop with the session', () {
    manager.start(tw, 'channel');
    final attempt = chats[tw]!;
    attempt.connected();
    attempt.onEmoteImages!('42', {'Hey': 'local'});
    attempt.onEmoteImages!(null, {'Hey': 'global'});
    expect(manager.betterTtv.imageFor('42', 'Hey'), 'local');
    expect(manager.betterTtv.imageFor('99', 'Hey'), 'global');
    manager.stop(tw);
    expect(manager.betterTtv.imageFor('42', 'Hey'), 'local');
    manager.start(tw, 'another');
    attempt.onEmoteImages!('42', {'Hey': 'stale'});
    expect(manager.betterTtv.imageFor('42', 'Hey'), isNull);
    manager.stop(tw);
  });

  testWidgets('session chat merges history and live messages before speech',
      (tester) async {
    manager.onMessage = (_) {};
    manager.start(tw, 'channel');
    chats[tw]!.connected();
    chats[tw]!.message(chat(tw, '!command', sentAt: DateTime.utc(2026, 2)));
    manager.start(yt, '12345678901');
    chats[yt]!.connected();
    await tester.pumpWidget(app(const ChatView()));
    expect(find.text('!command'), findsOneWidget);
    chats[yt]!.message(chat(yt, 'earlier'));
    await tester.pump();
    expect(find.text('Twitch'), findsOneWidget);
    expect(find.text('YouTube'), findsOneWidget);
    expect(tester.getTopLeft(find.text('earlier')).dy,
        lessThan(tester.getTopLeft(find.text('!command')).dy));
    manager.stopAll();
    chats[tw]!.message(chat(tw, 'stale'));
    expect(manager.history.length, 2);
    manager.start(tw, 'another');
    chats[tw]!.connected();
    await tester.pump();
    expect(find.text('Waiting for Twitch or YouTube chat…'), findsOneWidget);
  });

  test('speech removes emotes without changing the original chat', () async {
    final original = chat(tw, '  Kappa hello').copyWith(
        suggestedSpeechMessage: 'Kappa hello',
        emotePositions: [EmotePosition(startPosition: 2, endPosition: 6)]);
    final spoken = await RemoveEmotesMiddleware(config: config).process(original);
    expect(spoken!.suggestedSpeechMessage.trim(), 'hello');
    expect(original.rawMessage, '  Kappa hello');
  });

  testWidgets('a delayed YouTube poll cannot evict newer Twitch messages',
      (tester) async {
    final now = DateTime.utc(2026, 12, 13, 12);
    final recent = List.generate(
        10,
        (i) =>
            chat(tw, 't$i', sentAt: now.subtract(const Duration(seconds: 5))));
    for (final message in recent) {
      manager.onMessage(message);
    }
    for (var i = 0; i < 20; i++) {
      manager.onMessage(
          chat(yt, 'old$i', sentAt: now.subtract(const Duration(minutes: 30))));
    }
    expect(speech.work.keys, recent.map((m) => m.id));
    for (final message in recent.reversed) {
      speech.finish(message);
    }
    await tester.pump();
    expect(speech.played, recent.map((m) => m.id));
  });

  testWidgets('mixed sources retain the ten newest and play by send time',
      (tester) async {
    final messages = List.generate(
        11,
        (i) => chat(i.isEven ? tw : yt, '$i',
            sentAt: DateTime.utc(2026, 1, 1, 0, 0, i)));
    for (final i in [0, 2, 4, 6, 8, 10, 1, 3, 5, 7, 9]) {
      manager.onMessage(messages[i]);
    }
    for (final m in messages.reversed) {
      speech.finish(m);
    }
    await tester.pump();
    expect(speech.played, messages.skip(1).map((m) => m.id));
  });

  test(
      'first launch keeps Twitch settings and shows YouTube without importing its video',
      () async {
    final dir = await Directory.systemTemp.createTemp('streamkit_legacy');
    addTearDown(() => dir.delete(recursive: true));
    final repo = SettingsRepository(dir, dir);
    await repo.file('config.json').writeAsString(
        '{"channels":["test"],"enabled":true,"volume":42,"filteredUsernames":["TEST"]}');
    await repo.file('config_youtube.json').writeAsString(
        '{"youtubeVideoId":"12345678901","volume":15,"ignoreUrls":false,"filteredUsernames":["abc"],"isWhitelistingFilter":true}');
    await repo.load();
    final s = AppSettings.fromJson(await repo.primary.readAsString());
    config.update(s);
    expect(s.get(Settings.volume), 42);
    expect(s.get(Settings.ignoreUrls), Settings.ignoreUrls.fallback);
    expect(s.toJson(), isNot(contains('12345678901')));
    expect(s.get(Settings.youtubeUsers), isEmpty);
    expect(s.get(Settings.legacyIds), isEmpty);
    expect(s.get(Settings.youtubeWhitelist), false);
    expect(s.get(Settings.twitchWasRunning), true);
    expect(s.get(Settings.youtubeConfigured), true);
    expect(
        AppSettings.fromJson(s.toJson(export: true))
            .get(Settings.twitchWasRunning),
        false);
    final filter = UserFilterMiddleware(config: config);
    expect(await filter.process(chat(tw, 'AbC')), isNull);
    manager.resume();
    expect(chats.keys, [tw]);
    manager.stop(tw);
    expect(config.get(Settings.twitchWasRunning), false);
  });

  test('YouTube-only migration preserves settings and legacy filter matching',
      () async {
    config.update(AppSettings.migrate(null, {
      'volume': 15,
      'filteredUsernames': ['abc'],
      'isWhitelistingFilter': true
    }));
    expect(config.get(Settings.volume), 15);
    expect(config.get(Settings.youtubeWhitelist), true);
    final filter = UserFilterMiddleware(config: config);
    expect(await filter.process(chat(yt, 'AbC')), isNotNull);
    config.editUser(yt, previous: 'abc', value: 'AbC');
    expect(await filter.process(chat(yt, 'abc')), isNull);
    expect(await filter.process(chat(yt, 'AbC')), isNotNull);
  });

  test('rule edits use stable IDs and survive export', () {
    final rule = WordFilterRule(word: 'original');
    config.words.save(rule);
    config.words.save(rule.copyWith(word: 'edited'));
    final loaded = AppSettings.fromJson(
        config.repository.current.toJson(export: true),
        importing: true);
    expect(loaded.get(Settings.wordFilterRules).single.word, 'edited');
    config.words.remove(rule.id);
    expect(config.get(Settings.wordFilterRules), isEmpty);
    expect(config.validateUser(tw, 'two words', null), isNotNull);
  });

  test('invalid preferences are isolated and manual start stays manual',
      () async {
    final dir = await Directory.systemTemp.createTemp('streamkit_bad_field');
    addTearDown(() => dir.delete(recursive: true));
    final repo = SettingsRepository(dir, dir);
    await repo.primary.writeAsString(
        '{"schemaVersion":2,"speech":{"volume":37,"readUsername":123}}');
    await repo.load();
    expect(repo.current.get(Settings.volume), 37);
    expect(repo.current.get(Settings.readUsername), true);
    expect(repo.notice, contains('readUsername'));
    config.update(AppSettings.migrate(
        null, {'enabled': true, 'youtubeVideoId': '12345678901'}));
    manager.resume();
    expect(chats, isEmpty);
    expect(config.get(Settings.youtubeConfigured), true);
    expect(config.repository.current.toJson(), isNot(contains('12345678901')));
  });

  testWidgets('stopped Twitch saves a valid channel only on Start or Enter',
      (tester) async {
    manager.start(tw, 'alice');
    manager.stop(tw);
    await tester.pumpWidget(app(const MainControl()));
    final field = find.byType(TextField);
    expect(tester.widget<TextField>(field).controller!.text, 'alice');
    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
    expect(find.text('Remove source'), findsOneWidget);
    expect(find.text('Edit channel'), findsNothing);
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    await tester.enterText(field, 'bad name');
    await tester.tap(find.text('Start'));
    await tester.pump();
    expect(find.text('Enter a valid Twitch username.'), findsOneWidget);
    expect(manager[tw].running, false);
    await tester.enterText(field, ' Bob_1 ');
    expect(config.get(Settings.channel), 'alice');
    expect(config.get(Settings.twitchWasRunning), false);
    await tester.tap(find.text('Start'));
    await tester.pump();
    expect(config.get(Settings.channel), 'bob_1');
    chats[tw]!.connected();
    await tester.pump();
    await tester.tap(find.text('Stop'));
    await tester.pump();
    expect(tester.widget<TextField>(field).controller!.text, 'bob_1');
    await tester.enterText(field, 'Charlie');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(config.get(Settings.channel), 'charlie');
    expect(config.get(Settings.twitchWasRunning), true);
    final saved = config.repository.current.toJson();
    manager.stop(tw);
    config.update(AppSettings.fromJson(saved));
    manager.resume();
    expect(manager[tw].target, 'charlie');
    expect(manager[tw].running, true);
    manager.stop(tw);
  });

  testWidgets('direct YouTube video IDs are never saved or prefilled',
      (tester) async {
    manager.start(yt, '12345678901');
    final attempt = chats[yt]!;
    attempt.connected();
    Settings.volume.set(config, 42);
    Settings.ignoreUrls.set(config, false);
    expect(config.repository.current.toJson(), isNot(contains('12345678901')));
    expect(chats[yt], same(attempt));
    expect(attempt.closed, false);
    manager.stop(yt);
    await tester.pumpWidget(app(const MainControl()));
    Future<void> checkEmptyVideo() async {
      await tester.tap(find.byType(PopupMenuButton<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Use video ID'));
      await tester.pumpAndSettle();
      expect(
          tester.widget<TextFormField>(find.byType(TextFormField)).initialValue,
          isEmpty);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
    }

    await checkEmptyVideo();
    manager.start(yt, 'abcdefghijk');
    expect(config.repository.current.toJson(), isNot(contains('abcdefghijk')));
    await tester.pump();
    manager.stopAll();
    await tester.pump();
    await checkEmptyVideo();
    final saved = config.repository.current.toJson();
    await tester.pumpWidget(const SizedBox.shrink());
    chats.clear();
    config.update(AppSettings.fromJson(saved));
    manager.resume();
    await tester.pumpWidget(app(const MainControl()));
    await checkEmptyVideo();
    expect(chats, isEmpty);
    manager.stop(yt, remove: true);
    expect(config.get(Settings.youtubeConfigured), false);
  });

  test('previously saved video IDs are dropped without losing the channel', () {
    final old = AppSettings.fromJson(
        '{"schemaVersion":2,"sources":{"youtube":{"channel":"@Alice"}},"session":{"lastVideo":"12345678901"}}');
    expect(old.get(Settings.youtubeChannel), '@Alice');
    expect(old.toJson(), isNot(contains('lastVideo')));
    expect(old.toJson(), isNot(contains('12345678901')));
  });

  test('failed legacy migration starts fresh and keeps settings writable',
      () async {
    for (final (file, raw) in [
      ('config.json', '{"channels":"alice","volume":12}'),
      (
        'config.json',
        '{"channels":["alice"],"enabled":true,"filteredUsernames":[42]}'
      ),
      ('config_youtube.json', '{"filteredUsernames":[null]}'),
      ('config.json', '{invalid'),
    ]) {
      final dir = await Directory.systemTemp.createTemp('streamkit_bad_legacy');
      addTearDown(() => dir.delete(recursive: true));
      final repo = SettingsRepository(dir, dir);
      final original = repo.file(file);
      await original.writeAsString(raw);
      await repo.load();
      expect(repo.readOnly, false);
      expect(repo.current.toJson(), const AppSettings().toJson());
      expect(await repo.primary.readAsString(), const AppSettings().toJson());
      repo.update(Settings.volume.put(repo.current, 37));
      await repo.flush();
      final reopened = SettingsRepository(dir, dir);
      await reopened.load();
      expect(reopened.current.get(Settings.volume), 37);
      expect(await original.readAsString(), raw);
    }
  });

  test('invalid secondary YouTube file cannot block Twitch migration',
      () async {
    final dir = await Directory.systemTemp.createTemp('streamkit_secondary');
    addTearDown(() => dir.delete(recursive: true));
    final repo = SettingsRepository(dir, dir);
    await repo.file('config.json').writeAsString('{"channels":["alice"]}');
    await repo.file('config_youtube.json').writeAsString('{invalid');
    await repo.load();
    expect(repo.current.get(Settings.channel), 'alice');
    expect(repo.current.get(Settings.youtubeConfigured), true);
  });

  test('backup recovery and future schema protection', () async {
    final dir = await Directory.systemTemp.createTemp('streamkit_test');
    addTearDown(() => dir.delete(recursive: true));
    final repo = SettingsRepository(dir, dir);
    await repo.load();
    repo.update(Settings.volume.put(repo.current, 45));
    await repo.flush();
    repo.update(Settings.volume.put(repo.current, 78));
    await repo.flush();
    await repo.flush();
    expect(repo.failed, false);
    await repo.primary.writeAsString('{');
    final loaded = SettingsRepository(dir, dir);
    await loaded.load();
    expect(loaded.current.get(Settings.volume), 45);
    await repo.primary.writeAsString('{"schemaVersion":99}');
    final future = SettingsRepository(dir, dir);
    await future.load();
    await future.flush();
    expect(future.readOnly, true);
    expect(await future.primary.readAsString(), '{"schemaVersion":99}');
  });

  testWidgets('stop all cannot advance a ready message from the other source',
      (tester) async {
    manager.start(tw, 'test');
    manager.start(yt, '12345678901');
    for (final c in chats.values) {
      c.connected();
    }
    final a = chat(tw, 'a'), b = chat(yt, 'b');
    chats[tw]!.message(a);
    chats[yt]!.message(b);
    speech.finish(b);
    await tester.pump();
    manager.stopAll();
    speech.finish(a);
    await tester.pump();
    expect(speech.played, isEmpty);
  });

  test('previous platform and resume preferences are ignored', () {
    config.update(AppSettings.fromJson(
        '{"schemaVersion":2,"speech":{"announce":"always"},"sources":{"twitch":{"configured":true,"channel":"test","resumeOnLaunch":false}},"session":{"twitchWasRunning":true}}'));
    manager.resume();
    expect(chats.keys, [tw]);
    expect(config.repository.current.toJson(), isNot(contains('announce')));
    expect(
        config.repository.current.toJson(), isNot(contains('resumeOnLaunch')));
    manager.stop(tw);
  });

  Widget filterScreen() => MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: config),
            ChangeNotifierProvider.value(value: manager),
          ],
          child: MaterialApp(
            theme: ThemeData(extensions: const [CustomColors.light]),
            home: const Scaffold(
                body: SizedBox(
                    width: 600,
                    child: Wrap(
                        runSpacing: 24,
                        children: [Text('User Filter'), UserFilterContent()]))),
          ));

  testWidgets(
      'user filter opens on the only connected platform and respects manual selection',
      (tester) async {
    Settings.twitchConfigured.set(config, true);
    manager.start(yt, '12345678901');
    chats[yt]!.connected();
    await tester.pumpWidget(filterScreen());
    SegmentedButton<MessageSource> selector() =>
        tester.widget(find.byType(SegmentedButton<MessageSource>));
    Color? highlight() =>
        selector().style!.backgroundColor!.resolve({WidgetState.selected});
    expect(selector().selected, {yt});
    expect(selector().showSelectedIcon, false);
    expect(highlight(), const Color(0xFFCC0000));
    await tester.tap(find.text('Twitch'));
    await tester.pumpAndSettle();
    expect(selector().selected, {tw});
    expect(highlight(), const Color(0xFF772CE8));
    config.editUser(tw, value: 'alice');
    await tester.pumpAndSettle();
    expect(selector().selected, {tw});
  });

  testWidgets('YouTube-only setup opens its filter before starting a stream',
      (tester) async {
    Settings.youtubeConfigured.set(config, true);
    config.editUser(yt, value: 'UCExample');
    await tester.pumpWidget(filterScreen());
    expect(find.text('UCExample'), findsOneWidget);
  });

  testWidgets('platform selector sits below the title and switches user lists',
      (tester) async {
    config.editUser(tw, value: 'alice');
    config.editUser(yt, value: 'UCExample');
    await tester.pumpWidget(filterScreen());
    expect(tester.getTopLeft(find.text('Twitch')).dy,
        greaterThan(tester.getBottomLeft(find.text('User Filter')).dy));
    expect(find.text('alice'), findsOneWidget);
    final selectorPosition = tester.getCenter(find.text('YouTube'));
    await tester.tap(find.text('YouTube'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    final entering = tester.getTopLeft(find.text('UCExample'));
    expect(tester.getCenter(find.text('YouTube')), selectorPosition);
    await tester.pumpAndSettle();
    expect(
        entering.dx, greaterThan(tester.getTopLeft(find.text('UCExample')).dx));
    expect(find.text('UCExample'), findsOneWidget);
    await tester.tap(find.text('Twitch'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    final returning = tester.getTopLeft(find.text('alice'));
    await tester.pumpAndSettle();
    expect(returning.dx, lessThan(tester.getTopLeft(find.text('alice')).dx));
    expect(find.text('alice'), findsOneWidget);
  });

  testWidgets('dependent rows only animate their height', (tester) async {
    Settings.readUsername.set(config, false);
    await tester.pumpWidget(app(const UsernameConfig()));
    final animation = find.descendant(
        of: find.byType(ReadEmptyNameSetting),
        matching: find.byType(AnimatedSize));
    final closed = tester.getRect(animation);
    Settings.readUsername.set(config, true);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    final during = tester.getRect(animation);
    await tester.pumpAndSettle();
    final open = tester.getRect(animation);
    expect(closed.width, open.width);
    expect(during.width, open.width);
    expect(during.left, open.left);
    expect(during.height, greaterThan(0));
    expect(during.height, lessThan(open.height));
  });

  testWidgets('settings dividers follow the visible rows', (tester) async {
    await tester.pumpWidget(app(
        const Column(children: [MessageCleanUpConfig(), UsernameConfig()])));
    await tester.pumpAndSettle();
    expect(find.byType(Divider), findsNWidgets(4));
    expect(find.text('Announce platform'), findsNothing);
    Settings.ignoreEmotes.set(config, false);
    Settings.readUsername.set(config, false);
    await tester.pumpAndSettle();
    expect(find.byType(Divider), findsNWidgets(2));
    expect(
        tester
            .widgetList<Divider>(find.byType(Divider))
            .every((d) => d.indent == 50),
        isTrue);
  });

  testWidgets('an independent switch updates its other instance',
      (tester) async {
    await tester.pumpWidget(app(const Column(children: [
      RemoveEmotesSetting(),
      RemoveEmotesSetting(),
      RemoveBttvEmotesSetting()
    ])));
    expect(find.byType(Switch), findsNWidgets(3));
    await tester.tap(find.byType(Switch).first);
    await tester.pumpAndSettle();
    expect(find.byType(Switch), findsNWidgets(2));
    expect(
        tester.widgetList<Switch>(find.byType(Switch)).every((s) => !s.value),
        true);
    expect(config.get(Settings.ignoreBttvEmotes), true);
  });

  testWidgets('cards use current metadata only and restore the input on stop',
      (tester) async {
    manager.start(tw, 'alice');
    manager.start(yt, '12345678901');
    final old = chats[yt]!;
    chats[tw]!.connected();
    old.connected();
    await tester.pumpWidget(app(const MainControl()));
    expect(find.text('12345678901'), findsOneWidget);
    chats[tw]!.onMetadata!((channel: 'alice', isLive: false, title: null));
    await tester.pump();
    expect(find.text('Stream offline'), findsOneWidget);
    expect(find.text('Connected'), findsNWidgets(2));
    final title = 'Live stream title ' * 16;
    old.onMetadata!((isLive: true, channel: 'Video channel', title: title));
    chats[tw]!
        .onMetadata!((isLive: true, channel: 'alice', title: 'Twitch title'));
    await tester.pump();
    expect(find.text('Stream offline'), findsNothing);
    expect(find.text('Video channel'), findsOneWidget);
    expect(find.byTooltip(title), findsOneWidget);
    expect(
        tester.widget<Text>(find.text(title)).overflow, TextOverflow.ellipsis);
    expect(find.text('Twitch title'), findsOneWidget);
    manager.start(yt, 'abcdefghijk');
    chats[yt]!.connected();
    old.onMetadata!((isLive: true, channel: 'Stale', title: 'Old title'));
    await tester.pump();
    expect(find.text('abcdefghijk'), findsOneWidget);
    expect(find.text('Stale'), findsNothing);
    chats[yt]!.onMetadata!((isLive: true, channel: 'New', title: 'Current'));
    manager.stop(yt);
    await tester.pump();
    expect(config.repository.current.toJson(), isNot(contains('abcdefghijk')));
    expect(find.text('@handle or channel URL'), findsOneWidget);
    expect(find.text('Twitch title'), findsOneWidget);
    manager.stopAll();
  });

  testWidgets(
      'channel wait can be cancelled, resumed and retried only for the resolved video',
      (tester) async {
    manager.start(yt, '12345678901');
    manager.stop(yt);
    await tester.pumpWidget(app(const MainControl()));
    await tester.enterText(
        find.byType(TextField), 'https://youtube.com/@Alice/live');
    await tester.tap(find.text('Start'));
    await tester.pump();
    expect(find.text('@Alice'), findsOneWidget);
    chats[yt]!
        .onMetadata!((channel: 'Alice Music', isLive: false, title: null));
    await tester.pump();
    expect(find.text('Alice Music'), findsOneWidget);
    expect(find.text('Waiting for stream'), findsOneWidget);
    expect(config.get(Settings.youtubeChannel), '@Alice');
    expect(config.repository.current.toJson(), isNot(contains('12345678901')));
    final saved = config.repository.current.toJson();
    final first = chats[yt]!;
    await tester.tap(find.text('Cancel'));
    await tester.pump();
    expect(first.closed, true);
    expect(config.get(Settings.youtubeWasRunning), false);
    config.update(AppSettings.fromJson(saved));
    manager.resume();
    expect(manager[yt].status, SourceStatus.waiting);
    chats[yt]!.onVideoResolved!('abcdefghijk');
    chats[yt]!.connected();
    chats[yt]!.failed('Network');
    await tester.pump(const Duration(seconds: 2));
    expect(chats[yt]!.target, 'abcdefghijk');
    chats[yt]!.failed('Stream ended.', ended: true);
    await tester.pump();
    expect(config.get(Settings.youtubeWasRunning), false);
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text,
        '@Alice');
    manager.start(yt, '12345678901');
    expect(config.get(Settings.youtubeWasRunning), false);
    expect(config.get(Settings.youtubeChannel), '@Alice');
    manager.stop(yt);
  });

  testWidgets('first launch, manual YouTube start and partial failure',
      (tester) async {
    await tester.pumpWidget(app(const MainControl()));
    expect(find.text('Connect your chat'), findsOneWidget);
    expect(find.textContaining('Choose a platform'), findsNothing);
    await tester.tap(find.text('Twitch'));
    await tester.pumpAndSettle();
    expect(find.text('Channel name'), findsOneWidget);
    expect(find.textContaining('reconnect'), findsNothing);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('YouTube'));
    await tester.pumpAndSettle();
    expect(find.text('@handle or channel URL'), findsOneWidget);
    await tester.tap(find.byType(PopupMenuButton<bool>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Use video ID'));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.byType(TextFormField), 'https://youtu.be/12345678901');
    await tester.tap(find.text('Connect'));
    await tester.pumpAndSettle();
    expect(manager[yt].target, '12345678901');
    expect(find.text('StreamKit Chat Reader'), findsOneWidget);
    chats[yt]!.connected();
    manager.start(tw, 'test');
    chats[tw]!.connected();
    await tester.pumpAndSettle();
    expect(find.text('Stop all'), findsNothing);
    expect(find.text('Stop'), findsNWidgets(2));
    chats[yt]!.failed('No chat', terminal: true);
    await tester.pumpAndSettle();
    expect(find.text('Retry'), findsOneWidget);
    expect(find.text('Connected'), findsOneWidget);
    manager.stopAll();
    await tester.pumpAndSettle();
    expect(find.text('@handle or channel URL'), findsOneWidget);
    final buttons = tester
        .widgetList<FilledButton>(find.widgetWithText(FilledButton, 'Start'));
    expect(buttons.map((b) => b.style?.backgroundColor?.resolve({})),
        [const Color(0xFF7228D9), const Color(0xFFC01F30)]);
    manager.stop(tw, remove: true);
    manager.stop(yt, remove: true);
    await tester.pumpAndSettle();
    expect(find.text('Connect your chat'), findsOneWidget);
  });

  testWidgets(
      'temporary disconnect retries only the failed source and stop cancels retries',
      (tester) async {
    manager.start(tw, 'test');
    chats[tw]!.connected();
    manager.start(yt, '12345678901');
    final old = chats[yt]!;
    old.failed('Offline');
    await tester.pump(const Duration(seconds: 2));
    expect(chats[yt], isNot(old));
    old.connected();
    expect(manager[yt].status, SourceStatus.connecting);
    final retry = chats[yt]!;
    retry.failed('Offline');
    manager.stop(yt);
    await tester.pump(const Duration(seconds: 30));
    expect(chats[yt], retry);
    expect(manager[tw].status, SourceStatus.connected);
  });

  testWidgets('one queue preserves arrival order and skips cancelled work',
      (tester) async {
    manager.start(tw, 'test');
    manager.start(yt, '12345678901');
    for (final c in chats.values) {
      c.connected();
    }
    final a = chat(tw, 'a'),
        b = chat(yt, 'b'),
        c = chat(yt, 'c'),
        d = chat(tw, 'd');
    for (final m in [a, b, c, d]) {
      chats[m.source]!.message(m);
    }
    speech.finish(b);
    await tester.pump();
    expect(speech.played, isEmpty);
    speech.finish(a);
    await tester.pump();
    expect(speech.played, ['a', 'b']);
    speech.finish(d);
    manager.stop(yt);
    speech.finish(c);
    await tester.pump();
    expect(speech.played, ['a', 'b', 'd']);
  });
}
