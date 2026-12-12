import 'package:streamkit_tts/screens/settings/rule_editor.dart';
import 'package:streamkit_tts/models/word_filter_rule.dart';
import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:streamkit_tts/models/config_model.dart';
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
import 'package:streamkit_tts/screens/home/widgets/main_control.dart';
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
  void connect(String target) {}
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
        ChangeNotifierProvider.value(value: manager)
      ], child: MaterialApp(home: Scaffold(body: child)));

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

  test('legacy merge retains both filters, session is excluded from export',
      () async {
    config.update(AppSettings.migrate({
      'channels': ['test'],
      'enabled': true,
      'filteredUsernames': ['TEST']
    }, {
      'enabled': true,
      'filteredUsernames': ['abc'],
      'isWhitelistingFilter': true
    }));
    final s = AppSettings.fromJson(config.repository.current.toJson());
    expect(s.get(Settings.twitchWasRunning), true);
    expect(s.get(Settings.youtubeConfigured), true);
    expect(
        AppSettings.fromJson(s.toJson(export: true))
            .get(Settings.twitchWasRunning),
        false);
    final filter = UserFilterMiddleware(config: config);
    expect(await filter.process(chat(tw, 'AbC')), isNull);
    expect(await filter.process(chat(yt, 'AbC')), isNotNull);
    config.editUser(yt, previous: 'abc', value: 'AbC');
    expect(await filter.process(chat(yt, 'abc')), isNull);
    expect(await filter.process(chat(yt, 'AbC')), isNotNull);
    manager.resume();
    expect(chats.keys, [tw]);
    manager.stop(tw);
    expect(config.get(Settings.twitchWasRunning), false);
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
  });

  testWidgets(
      'preferences do not restart connections and video memory is optional',
      (tester) async {
    manager.start(yt, '12345678901');
    final attempt = chats[yt]!;
    attempt.connected();
    Settings.volume.set(config, 42);
    Settings.ignoreUrls.set(config, false);
    expect(config.get(Settings.lastVideo), isEmpty);
    expect(chats[yt], same(attempt));
    expect(attempt.closed, false);
    Settings.rememberLastVideo.set(config, true);
    manager.start(yt, 'abcdefghijk');
    expect(config.get(Settings.lastVideo), 'abcdefghijk');
    Settings.rememberLastVideo.set(config, false);
    expect(config.get(Settings.lastVideo), isEmpty);
    manager.stopAll();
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

  testWidgets('first launch, manual YouTube start and partial failure',
      (tester) async {
    await tester.pumpWidget(app(const MainControl()));
    expect(find.text('Connect your chat'), findsOneWidget);
    await tester.tap(find.text('YouTube'));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.byType(TextFormField), 'https://youtu.be/12345678901');
    await tester.tap(find.text('Connect'));
    await tester.pumpAndSettle();
    expect(manager[yt].target, '12345678901');
    chats[yt]!.connected();
    manager.start(tw, 'test');
    chats[tw]!.connected();
    await tester.pumpAndSettle();
    expect(find.text('Stop all'), findsOneWidget);
    chats[yt]!.failed('No chat', terminal: true);
    await tester.pumpAndSettle();
    expect(find.text('Retry'), findsOneWidget);
    expect(find.text('Connected'), findsOneWidget);
    manager.stopAll();
    await tester.pumpAndSettle();
    expect(find.text('Paste video URL or ID'), findsOneWidget);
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
