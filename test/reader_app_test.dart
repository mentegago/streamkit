import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:streamkit_tts/app/streamkit_app.dart';
import 'package:streamkit_tts/design/streamkit_theme.dart';
import 'package:streamkit_tts/design/volume_fader.dart';
import 'package:streamkit_tts/l10n/l10n.dart';
import 'package:streamkit_tts/models/chat_target.dart';
import 'package:streamkit_tts/models/enums/app_theme_mode.dart';
import 'package:streamkit_tts/screens/home/widgets/source_list.dart';
import 'package:streamkit_tts/screens/settings/settings.dart';
import 'package:streamkit_tts/services/settings_controller.dart';
import 'package:streamkit_tts/services/settings_files.dart';
import 'package:streamkit_tts/services/speech/speech_queue.dart';

import 'support/app_fixture.dart';
import 'support/reader_fixture.dart';

class _Import extends SettingsFiles {
  const _Import(super.repository);

  @override
  Future<AppSettings?> pickSettings() async =>
      Settings.volume.put(Settings.youtube.wasRunning.put(const AppSettings(), true), 17);
}

void main() {
  late ReaderFixture reader;
  setUp(() => reader = ReaderFixture());
  tearDown(() => reader.dispose());

  Future<void> tap(WidgetTester tester, String label) async {
    final button = find.text(label).first;
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();
  }

  testWidgets('chat choices and configured rows stay stacked at the window center', (
    tester,
  ) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(reader.app());
    for (final configured in [false, true]) {
      if (configured) {
        reader.start(tw, 'alice').events.connected();
        reader.start(yt, '12345678901').events.connected();
      }
      for (final (size, scale) in [
        (minimumWindowSize, 1.0),
        (const Size(706, 634), 1.0),
        (initialWindowSize, 1.0),
        (initialWindowSize, 2.0),
        (const Size(1600, 860), 1.0),
      ]) {
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        await tester.binding.setSurfaceSize(size);
        await tester.pumpAndSettle();
        final list = tester.getRect(find.byType(SourceList));
        expect(
          list.center,
          size.center(Offset.zero),
          reason: '$size at $scale, configured=$configured',
        );
        final twitch = tester.getRect(find.byTooltip('Twitch'));
        final youtube = tester.getRect(find.byTooltip('YouTube'));
        expect(twitch.center.dx, youtube.center.dx);
        expect(twitch.bottom, lessThan(youtube.top));
      }
    }
  });

  testWidgets('speech never moves the stream title, source actions or other chat', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(minimumWindowSize);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final twitch = reader.start(tw, 'alice');
    twitch.events
      ..connected()
      ..onMetadata!((channel: 'Alice', isLive: true, title: 'A long title ' * 10));
    reader.start(yt, '12345678901').events
      ..connected()
      ..onMetadata!((channel: 'Other', isLive: true, title: 'Stream'));
    await tester.pumpWidget(reader.app());
    final playing = Completer<void>();
    final message = chat(tw, 'hello');
    final positions = <AppLanguage, List<Rect>>{};
    for (final speaking in [false, true, false]) {
      if (speaking) {
        twitch.events.message(message);
        reader.speech.finish(message, play: () => playing.future);
      } else if (positions.isNotEmpty) {
        playing.complete();
      }
      for (final language in [AppLanguage.en, AppLanguage.id, AppLanguage.ja]) {
        reader.config.chooseAppLanguage(language);
        await tester.pumpAndSettle();
        final strings = tester.element(find.byType(SourceList)).l10n;
        final status = speaking ? strings.speaking : strings.connected;
        expect(find.text(strings.speaking), speaking ? findsOneWidget : findsNothing);
        expect(find.text(strings.connected), findsNWidgets(speaking ? 1 : 2));
        expect(find.text(status).first.hitTestable(), findsOneWidget);
        final buttons = find.widgetWithText(OutlinedButton, strings.stop);
        expect(buttons, findsNWidgets(2));
        final current = [
          tester.getRect(find.text('Alice')),
          tester.getRect(find.textContaining('A long title')),
          tester.getRect(find.text('Other')),
          tester.getRect(find.text('Stream')),
          tester.getRect(buttons.first),
          tester.getRect(buttons.last),
        ];
        expect(current, positions.putIfAbsent(language, () => current));
        expect(current[1].left, current[3].left);
        expect(current[4].left, current[5].left);
      }
    }
  });

  testWidgets('source actions have one consistent target and only announce the visible label', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(initialWindowSize);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    reader.start(tw, 'alice');
    reader.manager.stop(tw);
    reader.start(yt, '12345678901').events.connected();
    await tester.pumpWidget(reader.app());
    await tester.pumpAndSettle();
    Finder button(String label) => find.ancestor(
      of: find.text(label).first,
      matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
    );
    final start = tester.getRect(button('Start'));
    Future<void> check(String label) async {
      await tester.pumpAndSettle();
      final target = button(label);
      expect(
        tester.getSemantics(target),
        isSemantics(label: label, isButton: true, hasTapAction: true),
      );
      expect(tester.getRect(target), start, reason: label);
    }

    await check('Start');
    await tester.tap(find.text('Start'));
    await check('Cancel');
    reader.chats[tw]!.events.connected();
    await check('Stop');
    reader.chats[tw]!.events.onMetadata!((channel: 'Alice', isLive: true, title: 'Title'));
    await check('Stop');
    await tester.tap(find.text('Stop').first);
    await check('Start');
  });

  testWidgets('volume and Settings stay centered with a full or empty queue', (tester) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    reader.start(tw, 'alice').events.connected();
    await tester.pumpWidget(reader.app());
    final messages = List.generate(SpeechQueue.capacity, (i) => chat(tw, 'line $i'));
    for (final language in [AppLanguage.en, AppLanguage.id, AppLanguage.ja]) {
      reader.config.chooseAppLanguage(language);
      for (final (size, scale) in [
        (initialWindowSize, 1.0),
        (minimumWindowSize, 1.0),
        (minimumWindowSize, 2.0),
        (const Size(1440, 720), 1.2),
      ]) {
        await tester.binding.setSurfaceSize(size);
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        await tester.pumpAndSettle();
        final strings = tester.element(find.byType(SourceList)).l10n;
        final volume = find.byTooltip(strings.volumeLevel(100));
        final settings = find.byTooltip(strings.settingsShortcut);
        final clear = find.byTooltip(strings.clearQueue);
        final left = tester.getRect(volume);
        final right = tester.getRect(settings);
        expect((left.left + right.right) / 2, closeTo(size.width / 2, 0.01));
        expect(left.center.dy, right.center.dy);
        expect(left.height, right.height);
        expect(clear, findsNothing);
        messages.forEach(reader.queue.enqueue);
        await tester.pump();
        expect(tester.getRect(volume), left);
        expect(tester.getRect(settings), right);
        expect(tester.getRect(clear).right, lessThan(left.left));
        final action = find.descendant(of: clear, matching: find.byType(TextButton));
        expect(
          tester.getSemantics(action),
          isSemantics(label: strings.clearQueueAction(messages.length), hasTapAction: true),
        );
        await tester.tap(clear);
        messages.forEach(reader.speech.finish);
        await tester.pumpAndSettle();
        expect(clear, findsNothing);
        expect(tester.getRect(volume), left);
        expect(tester.getRect(settings), right);
      }
    }
  });

  testWidgets('queue action appears only when needed and never moves the source controls', (
    tester,
  ) async {
    final source = reader.start(tw, 'alice');
    source.events.connected();
    await tester.pumpWidget(reader.app());
    await tester.pumpAndSettle();
    expect(find.byTooltip('Clear waiting messages'), findsNothing);
    final original = tester.getTopLeft(find.byType(SourceList));
    final a = chat(tw, 'first secret'), b = chat(tw, 'second secret');
    source.events.message(a);
    source.events.message(b);
    await tester.pump();
    expect(find.text('Listening'), findsNothing);
    expect(find.text('2 queued'), findsOneWidget);
    expect(
      tester.getSemantics(find.text('2 queued')),
      isSemantics(label: 'Clear 2 waiting messages', hasTapAction: true),
    );
    final playing = Completer<void>();
    reader.speech.finish(a, play: () => playing.future);
    reader.speech.finish(b);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(reader.queue.speaking, isTrue);
    expect(find.text('1 queued'), findsOneWidget);
    expect(
      tester.getSemantics(find.text('1 queued')),
      isSemantics(label: 'Clear 1 waiting message', hasTapAction: true),
    );
    expect(find.textContaining('secret'), findsNothing);
    expect(tester.getTopLeft(find.byType(SourceList)), original);
    await tester.tap(find.byTooltip('Clear waiting messages'));
    await tester.pump();
    expect(reader.queue.speaking, isTrue);
    expect(find.byTooltip('Clear waiting messages'), findsNothing);
    expect(reader.queue.pendingCount, 0);
    playing.complete();
    await tester.pumpAndSettle();
    expect(find.byTooltip('Clear waiting messages'), findsNothing);
    expect(reader.speech.played, [a.id]);
  });

  testWidgets('volume is transient, focused on open and leaves source controls in place', (
    tester,
  ) async {
    Settings.volume.set(reader.config, 45);
    await tester.pumpWidget(reader.app());
    await tester.pumpAndSettle();
    final speaker = find.byTooltip(RegExp('^Volume ·'));
    expect(
      tester.getSemantics(find.bySemanticsLabel('Volume · 45%')),
      isSemantics(isButton: true, hasTapAction: true),
    );
    final source = tester.getRect(find.byType(SourceList));
    final fader = find.byType(VolumeFader);
    expect(fader, findsNothing);
    await tester.tap(speaker);
    await tester.pumpAndSettle();
    expect(tester.getCenter(fader).dx, closeTo(tester.getCenter(speaker).dx, 0.5));
    expect(tester.getBottomLeft(fader).dy, lessThan(tester.getTopLeft(speaker).dy));
    expect(tester.getSize(fader).height, lessThan(60));
    expect(tester.getSize(fader).width, greaterThan(200));
    expect(tester.getRect(find.byType(SourceList)), source);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pumpAndSettle();
    expect(reader.config.get(Settings.volume), 46);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(fader, findsNothing);
    await tester.tap(speaker);
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(20, 90));
    await tester.pumpAndSettle();
    expect(fader, findsNothing);
    expect(tester.getRect(find.byType(SourceList)), source);
  });

  testWidgets('mute restores the last audible volume and the fader writes to settings', (
    tester,
  ) async {
    Settings.volume.set(reader.config, 65);
    await tester.pumpWidget(reader.app());
    expect(find.byType(VolumeFader), findsNothing);
    await tester.tap(find.byTooltip(RegExp('^Volume ·')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mute'));
    await tester.pumpAndSettle();
    expect(find.text('Unmute'), findsOneWidget);
    expect(reader.config.get(Settings.volume), 0);
    await tester.tap(find.text('Unmute'));
    await tester.pumpAndSettle();
    expect(reader.config.get(Settings.volume), 65);
    final fader = tester.getRect(find.byType(VolumeFader));
    await tester.tapAt(fader.topCenter + const Offset(0, 12));
    await tester.pumpAndSettle();
    expect(reader.config.get(Settings.volume), closeTo(50, 1));
  });

  testWidgets('resizing preserves a channel draft and muted volume', (tester) async {
    await tester.binding.setSurfaceSize(initialWindowSize);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    reader.start(tw, 'alice');
    reader.manager.stop(tw);
    Settings.volume.set(reader.config, 31);
    await tester.pumpWidget(reader.app());
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'draft');
    expect(find.byType(VolumeFader), findsNothing);
    await tester.tap(find.byTooltip(RegExp('^Volume ·')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mute'));
    await tester.pumpAndSettle();
    await tester.binding.setSurfaceSize(const Size(560, 480));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, 'draft');
    if (find.byType(VolumeFader).evaluate().isEmpty) {
      await tester.tap(find.byTooltip('Volume · Muted'));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.text('Unmute'));
    await tester.pumpAndSettle();
    expect(reader.config.get(Settings.volume), 31);
    expect(reader.config.get(Settings.twitch.channel), 'alice');
  });

  testWidgets('keyboard and mouse navigation leave live sessions running', (tester) async {
    final chat = reader.start(yt, '@Alice');
    chat.events.onResolved!(ChatTarget.video('12345678901')!);
    chat.events.connected();
    await tester.pumpWidget(reader.app());
    await tester.pumpAndSettle();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.comma);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(find.byType(SettingsScreen), findsOneWidget);
    await tap(tester, 'Beat Saber');
    await tap(tester, 'Announce !bsr song requests');
    expect(find.text('Read the requested song name'), findsOneWidget);
    expect(reader.config.get(Settings.readBsr), isTrue);
    await tap(tester, 'General');
    await tap(tester, 'Light');
    expect(reader.config.get(Settings.themeMode), AppThemeMode.light);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(SettingsScreen), findsNothing);
    expect(Theme.of(tester.element(find.byType(SourceList))).brightness, Brightness.light);
    await tap(tester, 'Settings');
    final back = await tester.startGesture(
      const Offset(400, 300),
      kind: PointerDeviceKind.mouse,
      buttons: kBackMouseButton,
    );
    await back.up();
    await tester.pumpAndSettle();
    expect(find.byType(SettingsScreen), findsNothing);
    expect(reader.chats[yt], same(chat));
    expect(chat.closed, isFalse);
  });

  testWidgets('import and reset require confirmation and cannot resume a session', (
    tester,
  ) async {
    reader.config.chooseAppLanguage(AppLanguage.en);
    final twitch = reader.start(tw, 'alice');
    final youtube = reader.start(yt, '@Alice');
    twitch.events.connected();
    youtube.events.connected();
    await tester.pumpWidget(reader.app(files: _Import(reader.config.repository)));
    await tap(tester, 'Settings');
    await tap(tester, 'General');
    await tap(tester, 'Reset to defaults');
    await tap(tester, 'Cancel');
    expect(reader.manager.connectedCount, 2);
    await tap(tester, 'Import settings');
    expect(reader.manager.connectedCount, 2);
    await tap(tester, 'Replace');
    expect(reader.manager.running, isFalse);
    expect(twitch.closed && youtube.closed, isTrue);
    expect(reader.config.get(Settings.volume), 17);
    expect(reader.config.get(Settings.appLanguage), AppLanguage.en);
    expect(reader.config.get(Settings.youtube.wasRunning), isFalse);
    await tap(tester, 'Reset to defaults');
    await tap(tester, 'Replace');
    final reset = Settings.appLanguage.put(const AppSettings(), AppLanguage.system);
    expect(reader.config.current.toJson(), reset.toJson());
  });

  testWidgets('sidebar and segments drop the old fill on the very first frame', (tester) async {
    await tester.binding.setSurfaceSize(initialWindowSize);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(reader.app());
    await tap(tester, 'Settings');

    Color? fill(String label) {
      final button = find.widgetWithText(TextButton, label);
      final material = find.descendant(of: button, matching: find.byType(Material)).first;
      return tester.widget<Material>(material).color;
    }

    Future<void> switchTo(String previous, String next, Color expected) async {
      await tester.tap(find.widgetWithText(TextButton, next));
      await tester.pump();
      expect(fill(previous), Colors.transparent);
      expect(fill(next), expected);
      await tester.pump(const Duration(milliseconds: 50));
      expect(fill(previous), Colors.transparent);
      expect(fill(next), expected);
      await tester.pumpAndSettle();
    }

    await switchTo('Speech', 'User filter', StreamKitColors.butter);
    await switchTo('Twitch', 'YouTube', StreamKitColors.youtubeFill);
    await switchTo('YouTube', 'Twitch', StreamKitColors.twitchFill);
  });

  testWidgets('sidebar items and segments keep their geometry on press and selection', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(initialWindowSize);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(reader.app());
    await tap(tester, 'Settings');
    final context = tester.element(find.byType(SettingsScreen));

    Future<void> check(List<String> labels, List<String> targets) async {
      Finder button(String label) => find.widgetWithText(TextButton, label);
      List<Rect> geometry() => [
        for (final label in labels) ...[
          tester.getRect(button(label)),
          tester.getRect(find.descendant(of: button(label), matching: find.text(label))),
          tester.getRect(find.descendant(of: button(label), matching: find.byType(Row)).first),
        ],
      ];
      final original = geometry();
      for (final target in targets) {
        final gesture = await tester.startGesture(tester.getCenter(button(target)));
        await tester.pumpAndSettle();
        expect(geometry(), original, reason: 'Pressing $target');
        await gesture.up();
        await tester.pump();
        expect(geometry(), original, reason: 'Selecting $target');
        await tester.pumpAndSettle();
        expect(geometry(), original, reason: 'Settled on $target');
      }
    }

    await check(
      [for (final page in SettingsPage.values) page.label(context.l10n)],
      ['General', 'Speech', 'Speech', 'User filter'],
    );
    await check(['Twitch', 'YouTube'], ['YouTube', 'YouTube', 'Twitch']);
  });

  testWidgets('initial window keeps every settings destination in reach', (tester) async {
    await tester.binding.setSurfaceSize(initialWindowSize);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(reader.app());
    await tap(tester, 'Settings');
    for (final page in SettingsPage.values) {
      expect(
        find.text(page.label(tester.element(find.byType(SettingsScreen)).l10n)).hitTestable(),
        findsAtLeastNWidgets(1),
      );
      final destination = find.widgetWithText(
        TextButton,
        page.label(tester.element(find.byType(SettingsScreen)).l10n),
      );
      expect(
        tester.getSemantics(destination),
        isSemantics(isSelected: page == SettingsPage.speech, hasTapAction: true),
      );
    }
  });

  testWidgets('minimum window can scroll to both chats with long metadata', (tester) async {
    await tester.binding.setSurfaceSize(minimumWindowSize);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    reader.start(tw, 'test').events
      ..connected()
      ..onMetadata!((
        channel: 'long name ' * 15,
        title: 'long song request ' * 60,
        isLive: true,
      ));
    reader.start(yt, '@Alice').events.onMetadata!((
      channel: 'YouTube ' * 50,
      title: null,
      isLive: false,
    ));
    await tester.pumpWidget(reader.app());
    await tester.pumpAndSettle();
    for (final label in ['Stop', 'Cancel', 'Settings']) {
      await tester.ensureVisible(find.text(label));
      expect(find.text(label).hitTestable(), findsOneWidget);
    }
    expect(tester.takeException(), isNull);
    reader.manager.stopAll();
  });

  testWidgets('compact navigation reaches every settings section at twice the text size', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(reader.app());
    await tap(tester, 'Settings');
    final menu = find.byType(DropdownButton<SettingsPage>);
    for (final page in SettingsPage.values.skip(1)) {
      await tester.tap(menu);
      await tester.pumpAndSettle();
      final item = find.text(page.label(tester.element(find.byType(SettingsScreen)).l10n)).last;
      await tester.ensureVisible(item);
      await tester.pumpAndSettle();
      await tester.tap(item);
      await tester.pumpAndSettle();
      expect(tester.widget<DropdownButton<SettingsPage>>(menu).value, page);
      expect(tester.takeException(), isNull);
    }
    await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
    await tester.pumpAndSettle();
    expect(find.byType(SettingsScreen), findsNothing);
  });

  for (final (size, scale) in [(const Size(800, 600), 1.6), (const Size(560, 480), 1.2)]) {
    testWidgets('large text and narrower windows keep controls reachable ($size x$scale)', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(size);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      reader.start(tw, 'test').events.connected();
      reader.start(yt, '@Alice');
      await tester.pumpWidget(reader.app());
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tap(tester, 'Settings');
      expect(find.byType(SettingsScreen), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      await tap(tester, 'Cancel');
      await tap(tester, 'Stop');
      expect(reader.manager.running, isFalse);
      expect(tester.takeException(), isNull);
    });
  }
}
