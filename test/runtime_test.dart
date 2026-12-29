import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:streamkit_tts/services/settings_controller.dart';
import 'package:streamkit_tts/services/settings_files.dart';
import 'package:streamkit_tts/services/settings_repository.dart';

import 'support/reader_fixture.dart';

void main() {
  late Directory profile;
  late SettingsRepository repository;

  setUp(() async {
    profile = await Directory.systemTemp.createTemp('streamkit-runtime-');
    repository = SettingsRepository(profile, profile);
    await repository.load();
  });

  tearDown(() => profile.delete(recursive: true));

  test(
    'a failed save preserves the previous file and retries with the latest settings',
    () async {
      final reader = ReaderFixture(repository: repository);
      addTearDown(reader.dispose);
      final settings = reader.config;
      Settings.volume.set(settings, 62);
      await repository.flush();
      final original = await repository.primary.readAsString();
      final blocker = Directory(repository.file('settings.json.tmp').path);
      await blocker.create();
      final changes = <bool>[];
      settings.addListener(() => changes.add(settings.saveFailed));
      Settings.volume.set(settings, 38);
      await repository.flush();
      expect(settings.saveFailed, isTrue);
      expect(await repository.primary.readAsString(), original);
      expect(settings.get(Settings.volume), 38);

      await blocker.rename(repository.file('unblocked').path);
      Settings.volume.set(settings, 17);
      await settings.retrySave();
      expect(settings.saveFailed, isFalse);
      expect(changes, [false, true, true, false]);
      expect(
        AppSettings.fromJson(await repository.primary.readAsString()).get(Settings.volume),
        17,
      );
      expect(await repository.backup.readAsString(), original);
      await reader.runtime.shutdown();
    },
  );

  test('volume subscriptions see the current level and ignore unrelated edits', () async {
    final reader = ReaderFixture(repository: repository);
    addTearDown(reader.dispose);
    final settings = reader.config;
    final readings = settings.watch(Settings.volume).take(3).toList();
    Settings.volume.set(settings, 35);
    Settings.readUsername.set(settings, false);
    Settings.volume.set(settings, 35);
    Settings.volume.set(settings, 42);
    expect(await readings.timeout(const Duration(seconds: 1)), [100, 35, 42]);
    await reader.runtime.shutdown();
  });

  test('one exit flushes the last edit and preserves only resumable chats', () async {
    final reader = ReaderFixture(repository: repository);
    addTearDown(reader.dispose);
    reader.runtime.start();
    final twitch = reader.start(tw, 'streamkit');
    final youtube = reader.start(yt, '12345678901');
    reader.runtime.start();
    expect(reader.chats[tw], same(twitch));

    Settings.volume.set(reader.config, 31);
    final closing = reader.runtime.shutdown();
    expect(reader.runtime.shutdown(restart: true), same(closing));
    await closing;
    expect(twitch.closed, isTrue);
    expect(youtube.closed, isTrue);
    expect(reader.speech.closed, isTrue);
    expect(await repository.primary.readAsString(), isNot(contains('12345678901')));

    final reopened = SettingsRepository(profile, profile);
    await reopened.load();
    final next = ReaderFixture(repository: reopened);
    addTearDown(next.dispose);
    next.runtime.start();
    expect(next.config.get(Settings.volume), 31);
    expect(next.chats.keys, [tw]);
    expect(next.chats[tw]!.target.value, 'streamkit');
    await next.runtime.shutdown();
  });

  test('exports omit session state and refuse to overwrite the current profile', () async {
    final reader = ReaderFixture(repository: repository);
    addTearDown(reader.dispose);
    final files = SettingsFiles(repository);
    reader.start(yt, '@streamkit');
    await repository.flush();
    final original = await repository.primary.readAsString();
    await expectLater(files.exportTo(repository.primary), throwsA(isA<FileSystemException>()));
    expect(await repository.primary.readAsString(), original);

    final destination = await profile.createTemp('exports-');
    final file = File.fromUri(destination.uri.resolve('preferences.json'));
    await files.exportTo(file);
    final raw = await file.readAsString();
    expect(raw, isNot(contains('"session"')));
    final exported = AppSettings.fromJson(raw, importing: true);
    expect(exported.get(Settings.youtube.channel), '@streamkit');
    expect(exported.get(Settings.youtube.wasRunning), isFalse);
    expect(reader.config.get(Settings.youtube.wasRunning), isTrue);
    await reader.runtime.shutdown();
  });
}
