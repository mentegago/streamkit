import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:streamkit_tts/models/enums/message_source.dart';
import 'package:streamkit_tts/models/text_rule.dart';
import 'package:streamkit_tts/services/middlewares/filters.dart';
import 'package:streamkit_tts/services/middlewares/middleware.dart';
import 'package:streamkit_tts/services/rule_editor.dart';
import 'package:streamkit_tts/services/settings_controller.dart';
import 'package:streamkit_tts/services/settings_repository.dart';
import 'package:streamkit_tts/services/sources/source_manager.dart';
import 'support/reader_fixture.dart';

void main() {
  late ReaderFixture reader;
  late SettingsController config;
  late SourceManager manager;
  late Map<MessageSource, FakeChat> chats;
  setUp(() {
    reader = ReaderFixture();
    config = reader.config;
    manager = reader.manager;
    chats = reader.chats;
  });
  tearDown(() => reader.dispose());

  test(
    'first launch keeps Twitch settings and shows YouTube without importing its video',
    () async {
      final dir = await Directory.systemTemp.createTemp('streamkit_legacy');
      addTearDown(() => dir.delete(recursive: true));
      final repo = SettingsRepository(dir, dir);
      await repo
          .file('config.json')
          .writeAsString(
            '{"channels":["test"],"enabled":true,"volume":42,"language":"ja","filteredUsernames":["TEST"]}',
          );
      await repo
          .file('config_youtube.json')
          .writeAsString(
            '{"youtubeVideoId":"12345678901","volume":15,"ignoreUrls":false,"filteredUsernames":["abc"],"isWhitelistingFilter":true}',
          );
      await repo.load();
      final s = AppSettings.fromJson(await repo.primary.readAsString());
      config.update(s);
      expect(s.hasAppLanguage, isFalse);
      expect(s.get(Settings.volume), 42);
      expect(s.get(Settings.ignoreUrls), Settings.ignoreUrls.fallback);
      expect(s.toJson(), isNot(contains('12345678901')));
      expect(s.get(Settings.youtube.users), isEmpty);
      expect(s.get(Settings.legacyIds), isEmpty);
      expect(s.get(Settings.youtube.whitelist), false);
      expect(s.get(Settings.twitch.wasRunning), true);
      expect(s.get(Settings.youtube.configured), true);
      expect(
        AppSettings.fromJson(s.toJson(export: true)).get(Settings.twitch.wasRunning),
        false,
      );

      expect(
        filterUsers(SpeechContext(chat(tw, 'AbC'), config.current)),
        MiddlewareResult.skip,
      );
      manager.resume();
      expect(chats.keys, [tw]);
      manager.stop(tw);
      expect(config.get(Settings.twitch.wasRunning), false);
    },
  );

  test('only an explicit language choice completes setup on disk', () async {
    final dir = await Directory.systemTemp.createTemp('streamkit_language');
    addTearDown(() => dir.delete(recursive: true));
    Future<SettingsController> open() async {
      final repo = SettingsRepository(dir, dir);
      addTearDown(repo.dispose);
      await repo.load();
      return SettingsController(repo);
    }

    final first = await open();
    expect(first.needsAppLanguage, isTrue);
    Settings.volume.set(first, 37);
    await first.repository.flush();
    final pending = await open();
    expect(pending.needsAppLanguage, isTrue);
    pending.chooseAppLanguage(AppLanguage.system);
    await pending.repository.flush();
    final saved = await open();
    expect(saved.needsAppLanguage, isFalse);
    expect(saved.get(Settings.appLanguage), AppLanguage.system);
    expect(saved.get(Settings.volume), 37);
    saved.chooseAppLanguage(AppLanguage.ja);
    await saved.repository.flush();
    final changed = await open();
    expect(changed.needsAppLanguage, isFalse);
    expect(changed.get(Settings.appLanguage), AppLanguage.ja);
    expect(changed.get(Settings.volume), 37);
  });

  test('YouTube-only migration preserves settings and legacy filter matching', () async {
    config.update(
      AppSettings.migrate(null, {
        'volume': 15,
        'filteredUsernames': ['abc'],
        'isWhitelistingFilter': true,
      }),
    );
    expect(config.get(Settings.volume), 15);
    expect(config.get(Settings.youtube.whitelist), true);

    expect(filterUsers(SpeechContext(chat(yt, 'AbC'), config.current)), MiddlewareResult.next);
    config.editUser(yt, previous: 'abc', value: 'AbC');
    expect(filterUsers(SpeechContext(chat(yt, 'abc'), config.current)), MiddlewareResult.skip);
    expect(filterUsers(SpeechContext(chat(yt, 'AbC'), config.current)), MiddlewareResult.next);
  });

  test('typed edits take immutable snapshots and keep unchanged rules', () {
    final first = WordFilterRule(word: 'first');
    final rules = [first];
    Settings.wordFilterRules.set(config, rules);
    rules.clear();
    config.words.save(WordFilterRule(word: 'second'));
    final saved = config.get(Settings.wordFilterRules);
    expect(saved.first, same(first));
    expect(saved.length, 2);
    expect(saved.clear, throwsUnsupportedError);
    expect(() => Settings.wordFilterRules.set(config, [first, first]), throwsFormatException);

    final users = {'alice'};
    Settings.twitch.users.set(config, users);
    users.clear();
    expect(config.get(Settings.twitch.users), {'alice'});
    expect(config.get(Settings.twitch.users).clear, throwsUnsupportedError);
    expect(config.get(Settings.languages).clear, throwsUnsupportedError);
    Settings.volume.set(config, 125);
    expect(config.get(Settings.volume), 100);
  });

  test('rule edits use stable IDs and survive export', () {
    final rule = WordFilterRule(word: 'original');
    config.words.save(rule);
    config.words.save(WordFilterRule(id: rule.id, word: 'edited'));
    final loaded = AppSettings.fromJson(
      config.repository.current.toJson(export: true),
      importing: true,
    );
    expect(loaded.get(Settings.wordFilterRules).single.pattern, 'edited');
    config.words.remove(rule.id);
    expect(config.get(Settings.wordFilterRules), isEmpty);
    expect(config.validateUser(tw, 'two words', null), isNotNull);
  });

  test('invalid preferences are isolated and manual start stays manual', () async {
    final dir = await Directory.systemTemp.createTemp('streamkit_bad_field');
    addTearDown(() => dir.delete(recursive: true));
    final repo = SettingsRepository(dir, dir);
    await repo.primary.writeAsString(
      '{"schemaVersion":2,"speech":{"volume":37,"readUsername":123}}',
    );
    await repo.load();
    expect(repo.current.get(Settings.volume), 37);
    expect(repo.current.get(Settings.readUsername), true);
    expect(repo.notice?.keys, contains('speech.readUsername'));
    config.update(
      AppSettings.migrate(null, {'enabled': true, 'youtubeVideoId': '12345678901'}),
    );
    manager.resume();
    expect(chats, isEmpty);
    expect(config.get(Settings.youtube.configured), true);
    expect(config.repository.current.toJson(), isNot(contains('12345678901')));
  });

  test('previously saved video IDs are dropped without losing the channel', () {
    final old = AppSettings.fromJson(
      '{"schemaVersion":2,"sources":{"youtube":{"channel":"@Alice"}},"session":{"lastVideo":"12345678901"}}',
    );
    expect(old.get(Settings.youtube.channel), '@Alice');
    expect(old.toJson(), isNot(contains('lastVideo')));
    expect(old.toJson(), isNot(contains('12345678901')));
  });

  test('failed legacy migration starts fresh and keeps settings writable', () async {
    for (final (file, raw) in [
      ('config.json', '{"channels":"alice","volume":12}'),
      ('config.json', '{"channels":["alice"],"enabled":true,"filteredUsernames":[42]}'),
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

  test('invalid secondary YouTube file cannot block Twitch migration', () async {
    final dir = await Directory.systemTemp.createTemp('streamkit_secondary');
    addTearDown(() => dir.delete(recursive: true));
    final repo = SettingsRepository(dir, dir);
    await repo.file('config.json').writeAsString('{"channels":["alice"]}');
    await repo.file('config_youtube.json').writeAsString('{invalid');
    await repo.load();
    expect(repo.current.get(Settings.twitch.channel), 'alice');
    expect(repo.current.get(Settings.youtube.configured), true);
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
    expect(SettingsController(future).needsAppLanguage, isFalse);
    expect(await future.primary.readAsString(), '{"schemaVersion":99}');
  });

  test('previous platform and resume preferences are ignored', () {
    config.update(
      AppSettings.fromJson(
        '{"schemaVersion":2,"speech":{"announce":"always"},"sources":{"twitch":{"configured":true,"channel":"test","resumeOnLaunch":false}},"session":{"twitchWasRunning":true}}',
      ),
    );
    manager.resume();
    expect(chats.keys, [tw]);
    expect(config.repository.current.toJson(), isNot(contains('announce')));
    expect(config.repository.current.toJson(), isNot(contains('resumeOnLaunch')));
    manager.stop(tw);
  });

  test('malformed groups leave unrelated preferences intact', () {
    final invalid = <String>[];
    final settings = AppSettings.fromJson(
      '{"schemaVersion":2,"speech":{"volume":48},"cleanup":false}',
      invalid: invalid.add,
    );
    expect(settings.get(Settings.volume), 48);
    expect(invalid, contains(Settings.ignoreUrls.path));
  });

  test('invalid or duplicate rule IDs cannot corrupt an imported editor', () {
    for (final raw in [
      '[{"id":"same","word":"a"},{"id":"same","word":"b"}]',
      '[{"word":""}]',
    ]) {
      expect(
        () => AppSettings.fromJson(
          '{"schemaVersion":2,"filters":{"wordFilterRules":$raw}}',
          importing: true,
        ),
        throwsFormatException,
      );
    }
  });

  test('edits preserve replacement order and an empty replacement across export', () {
    final first = ReplaceStringRule(from: 'first', to: '1');
    final second = ReplaceStringRule(from: 'second', to: '2');
    config.replacements
      ..save(first)
      ..save(second)
      ..move(0, 2);
    config.replacements.save(ReplaceStringRule(id: second.id, from: 'second', to: ''));
    final rules = AppSettings.fromJson(
      config.current.toJson(export: true),
    ).get(Settings.replaceStringRules);
    expect(rules.map((r) => r.id), [second.id, first.id]);
    expect(rules.first.to, isEmpty);
  });
}
