import 'package:flutter_test/flutter_test.dart';
import 'package:streamkit_tts/models/chat_target.dart';
import 'package:streamkit_tts/models/enums/message_source.dart';
import 'package:streamkit_tts/services/settings_controller.dart';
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

  testWidgets('temporary disconnect retries only the failed source and stop cancels retries', (
    tester,
  ) async {
    reader.start(tw, 'test');
    chats[tw]!.events.connected();
    reader.start(yt, '12345678901');
    final old = chats[yt]!;
    old.events.failed(SourceProblem.disconnected);
    await tester.pump(const Duration(seconds: 2));
    expect(chats[yt], isNot(old));
    old.events.connected();
    expect(manager[yt].status, SourceStatus.connecting);
    final retry = chats[yt]!;
    retry.events.failed(SourceProblem.disconnected);
    manager.stop(yt);
    await tester.pump(const Duration(seconds: 30));
    expect(chats[yt], retry);
    expect(manager[tw].status, SourceStatus.connected);
  });

  testWidgets('ambiguous failures stop retrying while explicit retry starts a new search', (
    tester,
  ) async {
    final search = reader.start(yt, '@Alice');
    final video = ChatTarget.video('12345678901')!;
    search.events.onResolved!(video);
    // A delayed discovery callback cannot replace the selected broadcast.
    search.events.onResolved!(ChatTarget.video('abcdefghijk')!);
    for (final seconds in [2, 5, 10]) {
      final attempt = chats[yt]!;
      attempt.events.failed(SourceProblem.chatUnavailable, kind: SourceFailure.ambiguous);
      expect(manager[yt].status, SourceStatus.reconnecting);
      await tester.pump(Duration(seconds: seconds));
      expect(attempt.closed, isTrue);
      expect(chats[yt]!.target, same(video));
      expect(manager[yt].target, '@Alice');
    }
    final last = chats[yt]!;
    last.events.failed(SourceProblem.chatUnavailable, kind: SourceFailure.ambiguous);
    await tester.pump(const Duration(minutes: 1));
    expect(manager[yt].status, SourceStatus.failed);
    expect(chats[yt], same(last));
    expect(config.get(Settings.youtube.wasRunning), isFalse);
    manager.retry(yt);
    expect(manager[yt].status, SourceStatus.waiting);
    expect(chats[yt]!.target.needsDiscovery, isTrue);
    expect(config.get(Settings.youtube.wasRunning), isTrue);
    expect(config.current.toJson(), isNot(contains(video.value)));
    manager.stop(yt);
  });

  testWidgets('restart preserves resumable channels and ignores retired callbacks', (
    tester,
  ) async {
    final first = reader.start(tw, ' Alice ');
    expect(first.target.value, 'alice');
    reader.start(yt, '12345678901');
    manager.disconnect();
    first.events.connected();
    first.events.failed(SourceProblem.disconnected);
    expect(manager[tw].status, SourceStatus.idle);
    expect(config.get(Settings.twitch.wasRunning), isTrue);
    manager.resume();
    expect(manager[tw].target, 'alice');
    expect(manager[yt].status, SourceStatus.idle);
    expect(config.current.toJson(), isNot(contains('12345678901')));
    manager.stopAll();
  });

  test('video IDs and invalid channel names can never become channel targets', () {
    expect(ChatTarget.channel(tw, 'not a channel'), isNull);
    expect(ChatTarget.channel(yt, '12345678901'), isNull);
    expect(ChatTarget.video('https://youtu.be/12345678901')?.isVideo, isTrue);
    expect(ChatTarget.video('@someone'), isNull);
  });

  testWidgets('source timeout is scoped and remove cancels reconnection', (tester) async {
    reader.start(yt, '@Alice');
    reader.start(tw, 'alice');
    await tester.pump(const Duration(seconds: 20));
    expect(manager[yt].status, SourceStatus.waiting);
    expect(manager[tw].status, SourceStatus.reconnecting);
    manager.stop(tw, remove: true);
    await tester.pump(const Duration(seconds: 10));
    expect(manager[tw].status, SourceStatus.idle);
    expect(config.get(Settings.twitch.channel), isEmpty);
    manager.stopAll();
  });
}
