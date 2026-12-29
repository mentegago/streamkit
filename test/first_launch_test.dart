import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:streamkit_tts/app/streamkit_app.dart';
import 'package:streamkit_tts/design/centered_content.dart';
import 'package:streamkit_tts/design/setup_choices.dart';
import 'package:streamkit_tts/l10n/l10n.dart';
import 'package:streamkit_tts/screens/home/home.dart';
import 'package:streamkit_tts/screens/setup/language_picker.dart';
import 'package:streamkit_tts/services/settings_controller.dart';

import 'support/reader_fixture.dart';

/// Reopen serialized snapshots without file I/O in Flutter's fake clock.
class _Profile extends MemorySettings {
  _Profile([AppSettings initial = const AppSettings()]) {
    update(initial, immediate: true);
  }

  late String saved;

  @override
  bool get readOnly => false;

  @override
  Future<void> flush() async => saved = current.toJson();
}

void main() {
  Future<ReaderFixture> launch(WidgetTester tester, _Profile profile) async {
    final reader = ReaderFixture(repository: profile);
    await tester.pumpWidget(StreamKitApp(runtime: reader.runtime));
    await tester.pumpAndSettle();
    return reader;
  }

  for (final language in AppLanguage.values) {
    testWidgets('choosing ${language.name} opens the reader and survives a restart', (
      tester,
    ) async {
      tester.platformDispatcher.localesTestValue = const [Locale('ja', 'JP')];
      addTearDown(tester.platformDispatcher.clearLocalesTestValue);
      final profile = _Profile();
      final first = await launch(tester, profile);
      final picker = find.byType(LanguagePickerScreen);
      final home = find.byType(HomeScreen);
      expect(picker, findsOneWidget);
      expect(home, findsNothing);
      expect(find.text('表示言語を選択'), findsOneWidget);
      expect(find.byType(SetupOption), findsNWidgets(3));
      final initial = tester.element(picker).l10n;
      final option = find.text(language.label(initial));
      expect(tester.getSemantics(option), isSemantics(isButton: true, hasTapAction: true));
      final speech = first.config.get(Settings.languages);
      await tester.tap(option);
      await tester.pumpAndSettle();
      expect(picker, findsNothing);
      expect(home, findsOneWidget);
      expect(first.config.get(Settings.languages), speech);
      final code = language.locale?.languageCode ?? 'ja';
      expect(tester.element(home).l10n.localeName, code);
      final saved = AppSettings.fromJson(profile.saved);
      expect(saved.hasAppLanguage, isTrue);
      expect(saved.get(Settings.appLanguage), language);
      await tester.pumpWidget(const SizedBox.shrink());
      await launch(tester, _Profile(saved));
      expect(picker, findsNothing);
      expect(tester.element(home).l10n.localeName, code);
    });
  }

  testWidgets('setup stays centered and scrolls only if the choices need more room', (
    tester,
  ) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await launch(tester, _Profile());
    final layout = find.byType(CenteredContent);
    final scroll = find.descendant(of: layout, matching: find.byType(Scrollable));
    for (final size in [initialWindowSize, const Size(706, 634), minimumWindowSize]) {
      await tester.binding.setSurfaceSize(size);
      await tester.pumpAndSettle();
      final content = tester.widget<CenteredContent>(layout).content;
      if (size != minimumWindowSize) {
        expect(tester.getCenter(find.byWidget(content)), size.center(Offset.zero));
      }
      expect(tester.state<ScrollableState>(scroll).position.maxScrollExtent, 0);
      for (final name in ['English', 'Bahasa Indonesia', '日本語', 'System default']) {
        expect(find.text(name).hitTestable(), findsOneWidget);
      }
    }
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('System default'));
    await tester.pumpAndSettle();
    expect(find.text('System default').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('an older profile asks once even if the display language defaults to system', (
    tester,
  ) async {
    final older = AppSettings.fromJson('{"schemaVersion":2,"speech":{"volume":37}}');
    expect(older.get(Settings.appLanguage), AppLanguage.system);
    final profile = _Profile(older);
    final reader = await launch(tester, profile);
    expect(find.byType(LanguagePickerScreen), findsOneWidget);
    await reader.runtime.shutdown();
    await tester.pumpWidget(const SizedBox.shrink());
    final unanswered = AppSettings.fromJson(profile.saved);
    expect(unanswered.hasAppLanguage, isFalse);
    final next = _Profile(unanswered);
    await launch(tester, next);
    await tester.tap(find.text('System default'));
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox.shrink());
    final saved = AppSettings.fromJson(next.saved);
    expect(saved.hasAppLanguage, isTrue);
    expect(saved.get(Settings.appLanguage), AppLanguage.system);
    final reopened = await launch(tester, _Profile(saved));
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(reopened.config.get(Settings.volume), 37);
  });

  testWidgets('closing setup leaves a migrated profile pending and chats paused', (
    tester,
  ) async {
    final migrated = AppSettings.migrate({
      'channels': ['alice'],
      'enabled': true,
      'volume': 37,
    }, null);
    final profile = _Profile(migrated);
    final first = await launch(tester, profile);
    expect(first.chats, isEmpty);
    await first.runtime.shutdown();
    await tester.pumpWidget(const SizedBox.shrink());
    final saved = AppSettings.fromJson(profile.saved);
    expect(saved.hasAppLanguage, isFalse);
    expect(saved.get(Settings.twitch.wasRunning), isTrue);
    final next = await launch(tester, _Profile(saved));
    expect(next.chats, isEmpty);
    expect(Focus.of(tester.element(find.text('English'))).hasPrimaryFocus, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    expect(Focus.of(tester.element(find.text('Bahasa Indonesia'))).hasPrimaryFocus, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(next.chats.keys, [tw]);
    expect(next.manager[tw].target, 'alice');
    expect(next.config.get(Settings.volume), 37);
    expect(find.text('Pengaturan'), findsOneWidget);
  });
}
