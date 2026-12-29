import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:streamkit_tts/design/streamkit_theme.dart';
import 'package:streamkit_tts/models/chat_target.dart';
import 'package:streamkit_tts/models/enums/message_source.dart';
import 'package:streamkit_tts/screens/home/widgets/source_list.dart';
import 'package:streamkit_tts/screens/home/widgets/source_row.dart';
import 'package:streamkit_tts/services/settings_controller.dart';
import 'package:streamkit_tts/services/sources/source_manager.dart';
import 'support/app_fixture.dart';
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
  Widget app(Widget child) => reader.app(child: child);

  testWidgets('stopped Twitch saves a valid channel only on Start or Enter', (tester) async {
    reader.start(tw, 'alice');
    manager.stop(tw);
    await tester.pumpWidget(app(const SourceList()));
    final field = find.byType(TextField);
    expect(tester.widget<TextField>(field).controller!.text, 'alice');
    await tester.tap(find.byTooltip('Twitch options'));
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
    expect(config.get(Settings.twitch.channel), 'alice');
    expect(config.get(Settings.twitch.wasRunning), false);
    await tester.tap(find.text('Start'));
    await tester.pump();
    expect(config.get(Settings.twitch.channel), 'bob_1');
    chats[tw]!.events.connected();
    await tester.pump();
    await tester.tap(find.text('Stop'));
    await tester.pump();
    expect(tester.widget<TextField>(field).controller!.text, 'bob_1');
    await tester.enterText(field, 'Charlie');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(config.get(Settings.twitch.channel), 'charlie');
    expect(config.get(Settings.twitch.wasRunning), true);
    final saved = config.repository.current.toJson();
    manager.stop(tw);
    config.update(AppSettings.fromJson(saved));
    manager.resume();
    expect(manager[tw].target, 'charlie');
    expect(manager[tw].running, true);
    manager.stop(tw);
  });

  testWidgets('direct YouTube video IDs are never saved or prefilled', (tester) async {
    reader.start(yt, '12345678901');
    final attempt = chats[yt]!;
    attempt.events.connected();
    Settings.volume.set(config, 42);
    Settings.ignoreUrls.set(config, false);
    expect(config.repository.current.toJson(), isNot(contains('12345678901')));
    expect(chats[yt], same(attempt));
    expect(attempt.closed, false);
    manager.stop(yt);
    await tester.pumpWidget(app(const SourceList()));
    Future<void> checkEmptyVideo() async {
      await tester.tap(find.byTooltip('YouTube options'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Use video ID'));
      await tester.pumpAndSettle();
      expect(tester.widget<TextFormField>(find.byType(TextFormField)).initialValue, isEmpty);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
    }

    await checkEmptyVideo();
    reader.start(yt, 'abcdefghijk');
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
    await tester.pumpWidget(app(const SourceList()));
    await checkEmptyVideo();
    expect(chats, isEmpty);
    manager.stop(yt, remove: true);
    expect(config.get(Settings.youtube.configured), false);
  });

  testWidgets('rows use current metadata only and restore the input on stop', (tester) async {
    reader.start(tw, 'alice');
    reader.start(yt, '12345678901');
    final old = chats[yt]!;
    chats[tw]!.events.connected();
    old.events.connected();
    await tester.pumpWidget(app(const SourceList()));
    expect(find.text('12345678901'), findsOneWidget);
    chats[tw]!.events.onMetadata!((channel: 'alice', isLive: false, title: null));
    await tester.pump();
    expect(find.text('Stream offline'), findsOneWidget);
    expect(find.text('Connected'), findsNWidgets(2));
    final title = 'Live stream title ' * 16;
    old.events.onMetadata!((isLive: true, channel: 'Video channel', title: title));
    chats[tw]!.events.onMetadata!((isLive: true, channel: 'alice', title: 'Twitch title'));
    await tester.pump();
    expect(find.text('Stream offline'), findsNothing);
    expect(find.text('Video channel'), findsOneWidget);
    expect(find.byTooltip(title), findsOneWidget);
    expect(tester.widget<Text>(find.text(title)).overflow, TextOverflow.ellipsis);
    expect(find.text('Twitch title'), findsOneWidget);
    reader.start(yt, 'abcdefghijk');
    chats[yt]!.events.connected();
    old.events.onMetadata!((isLive: true, channel: 'Stale', title: 'Old title'));
    await tester.pump();
    expect(find.text('abcdefghijk'), findsOneWidget);
    expect(find.text('Stale'), findsNothing);
    chats[yt]!.events.onMetadata!((isLive: true, channel: 'New', title: 'Current'));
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
      reader.start(yt, '12345678901');
      manager.stop(yt);
      await tester.pumpWidget(app(const SourceList()));
      await tester.enterText(find.byType(TextField), 'https://youtube.com/@Alice/live');
      await tester.tap(find.text('Start'));
      await tester.pump();
      expect(find.text('@Alice'), findsOneWidget);
      chats[yt]!.events.onMetadata!((channel: 'Alice Music', isLive: false, title: null));
      await tester.pump();
      expect(find.text('Alice Music'), findsOneWidget);
      expect(find.text('Waiting for stream'), findsOneWidget);
      expect(config.get(Settings.youtube.channel), '@Alice');
      expect(config.repository.current.toJson(), isNot(contains('12345678901')));
      final saved = config.repository.current.toJson();
      final first = chats[yt]!;
      await tester.tap(find.text('Cancel'));
      await tester.pump();
      expect(first.closed, true);
      expect(config.get(Settings.youtube.wasRunning), false);
      config.update(AppSettings.fromJson(saved));
      manager.resume();
      expect(manager[yt].status, SourceStatus.waiting);
      chats[yt]!.events.onResolved!(ChatTarget.video('abcdefghijk')!);
      chats[yt]!.events.connected();
      chats[yt]!.events.failed(SourceProblem.unreachable);
      await tester.pump(const Duration(seconds: 2));
      expect(chats[yt]!.target.value, 'abcdefghijk');
      chats[yt]!.events.failed(SourceProblem.streamEnded, kind: SourceFailure.ended);
      await tester.pump();
      expect(config.get(Settings.youtube.wasRunning), false);
      expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, '@Alice');
      reader.start(yt, '12345678901');
      expect(config.get(Settings.youtube.wasRunning), false);
      expect(config.get(Settings.youtube.channel), '@Alice');
      manager.stop(yt);
    },
  );

  testWidgets('adding and removing Twitch preserves the unsaved YouTube channel', (
    tester,
  ) async {
    reader.start(yt, '@Alice');
    manager.stop(yt);
    await tester.pumpWidget(app(const SourceList()));
    expect(find.byType(SourceRow), findsOneWidget);
    expect(find.text('Connect channel'), findsNothing);
    await tester.enterText(find.byType(TextField), '@draft');
    await tester.tap(find.text('Connect Twitch'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), 'bob');
    await tester.tap(find.text('Connect'));
    await tester.pumpAndSettle();
    expect(find.byType(SourceRow), findsNWidgets(2));
    expect(find.text('@draft'), findsOneWidget);
    expect(manager[tw].target, 'bob');
    await tester.tap(find.byTooltip('Twitch options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove source'));
    await tester.pumpAndSettle();
    expect(find.byType(SourceRow), findsOneWidget);
    expect(find.text('Connect Twitch'), findsOneWidget);
    expect(find.text('@draft'), findsOneWidget);
    expect(config.get(Settings.youtube.channel), '@Alice');
  });

  testWidgets('first launch, manual YouTube start and partial failure', (tester) async {
    await tester.pumpWidget(app(const SourceList()));
    expect(find.text('Connect channel'), findsOneWidget);
    expect(find.text('Connect stream'), findsOneWidget);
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
    await tester.enterText(find.byType(TextFormField), 'https://youtu.be/12345678901');
    await tester.tap(find.text('Connect'));
    await tester.pumpAndSettle();
    expect(manager[yt].target, '12345678901');
    expect(find.text('Connect Twitch'), findsOneWidget);
    expect(find.text('Connect channel'), findsNothing);
    expect(find.text('Connect stream'), findsNothing);
    expect(find.text('Cancel'), findsOneWidget);
    chats[yt]!.events.connected();
    reader.start(tw, 'test');
    chats[tw]!.events.connected();
    await tester.pumpAndSettle();
    expect(find.text('Stop all'), findsNothing);
    expect(find.text('Stop'), findsNWidgets(2));
    chats[yt]!.events.failed(SourceProblem.chatUnavailable, kind: SourceFailure.terminal);
    await tester.pumpAndSettle();
    expect(find.text('Retry'), findsOneWidget);
    expect(find.text('Connected'), findsOneWidget);
    manager.stopAll();
    await tester.pumpAndSettle();
    expect(find.text('@handle or channel URL'), findsOneWidget);
    for (final (index, fill) in [
      StreamKitColors.twitchFill,
      StreamKitColors.youtubeFill,
    ].indexed) {
      final button = tester.widget<FilledButton>(
        find.ancestor(
          of: find.text('Start').at(index),
          matching: find.byWidgetPredicate((widget) => widget is FilledButton),
        ),
      );
      expect(button.style?.backgroundColor?.resolve({}), fill);
    }
    manager.stop(tw, remove: true);
    manager.stop(yt, remove: true);
    await tester.pumpAndSettle();
    expect(find.text('Connect channel'), findsOneWidget);
    expect(find.text('Connect stream'), findsOneWidget);
  });
}
