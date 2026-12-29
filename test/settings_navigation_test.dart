import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:streamkit_tts/app/desktop_frame.dart';
import 'package:streamkit_tts/app/streamkit_app.dart';
import 'package:streamkit_tts/design/streamkit_mark.dart';
import 'package:streamkit_tts/design/volume_fader.dart';
import 'package:streamkit_tts/l10n/l10n.dart';
import 'package:streamkit_tts/screens/home/home.dart';
import 'package:streamkit_tts/screens/settings/settings.dart';
import 'package:streamkit_tts/services/settings_controller.dart';

import 'support/app_fixture.dart';
import 'support/reader_fixture.dart';

void main() {
  late ReaderFixture reader;
  setUp(() => reader = ReaderFixture());
  tearDown(() => reader.dispose());

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  final settings = find.byTooltip('Settings (Ctrl+,)');
  final back = find.byTooltip('Back to chat (Esc)');
  final home = find.byType(HomeScreen);
  final editor = find.byType(SettingsScreen);

  testWidgets('one readable product name stays in the caption on every page and locale', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(minimumWindowSize);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(reader.app());
    const name = 'StreamKit Chat Reader';
    final mark = find.byType(ReaderWordmark);
    final title = find.text(name);
    for (final language in [AppLanguage.en, AppLanguage.id, AppLanguage.ja]) {
      reader.config.chooseAppLanguage(language);
      await tester.pumpAndSettle();
      final strings = tester.element(home).l10n;
      final initial = tester.getRect(mark);
      expect(tester.widget<MaterialApp>(find.byType(MaterialApp)).title, name);
      void expectCaption() {
        expect(title, findsOneWidget);
        expect(tester.getRect(mark), initial);
        for (final label in [name, strings.minimize, strings.maximizeRestore, strings.close]) {
          expect(find.bySemanticsLabel(label), findsOneWidget);
        }
      }

      expectCaption();
      expect(
        tester.getTopRight(title).dx,
        lessThan(tester.getTopLeft(find.byIcon(Icons.remove)).dx),
      );
      await tap(tester, find.byTooltip(strings.settingsShortcut));
      expectCaption();
      await tap(tester, find.byTooltip(strings.backToChat));
      expectCaption();
    }
  });

  testWidgets('Settings is one page in the same frame even on rapid repeat activation', (
    tester,
  ) async {
    await tester.pumpWidget(reader.app());
    await tester.pumpAndSettle();
    final frame = tester.element(find.byType(DesktopFrame));
    final navigator = Navigator.of(tester.element(home));
    final open = tester.widget<HomeScreen>(home).onSettings;
    open();
    open();
    await tester.pumpAndSettle();
    expect(find.byType(SettingsScreen, skipOffstage: false), findsOneWidget);
    expect(home, findsNothing);
    expect(tester.element(find.byType(DesktopFrame)), same(frame));
    expect(Navigator.of(tester.element(editor)), same(navigator));
    expect(tester.element(editor).read<SettingsController>(), same(reader.config));
    await tap(tester, back);
    expect(navigator.canPop(), isFalse);
    expect(home, findsOneWidget);
    expect(editor, findsNothing);
  });

  testWidgets('Escape reverses an opening panel without a flash or a moving caption', (
    tester,
  ) async {
    await tester.pumpWidget(reader.app());
    await tester.pumpAndSettle();
    final mark = find.byType(ReaderWordmark);
    final position = tester.getRect(mark);
    final button = tester.getRect(settings);
    await tester.tap(settings);
    await tester.pump();
    // The reader must still be painted while the sidebar is measured offstage.
    final readerOpacity = find.ancestor(of: home, matching: find.byType(Opacity));
    expect(tester.widgetList<Opacity>(readerOpacity).map((o) => o.opacity), everyElement(1));
    final route = ModalRoute.of(
      tester.element(find.byType(SettingsScreen, skipOffstage: false)),
    )!;
    await tester.pump(route.transitionDuration ~/ 2);
    expect(route.animation!.value, inExclusiveRange(0, 1));
    expect(tester.getRect(mark), position);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(route.animation!.status, AnimationStatus.reverse);
    expect(tester.getRect(mark), position);
    await tester.pumpAndSettle();
    expect(editor, findsNothing);
    expect(tester.getRect(settings.hitTestable()), button);
    await tap(tester, settings);
    expect(back.hitTestable(), findsOneWidget);
  });

  testWidgets('the sidebar keeps its scroll position as it folds back into the button', (
    tester,
  ) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(960, 360));
    await tester.pumpWidget(reader.app());
    await tap(tester, settings);
    final sidebar = find.byType(ListView);
    double offset() => tester
        .state<ScrollableState>(find.descendant(of: sidebar, matching: find.byType(Scrollable)))
        .position
        .pixels;
    await tester.drag(sidebar, const Offset(0, -240));
    await tester.pumpAndSettle();
    final before = offset();
    expect(before, greaterThan(0));
    await tester.tap(back);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 32));
    expect(offset(), before);
    await tester.pumpAndSettle();
    expect(settings.hitTestable(), findsOneWidget);
  });

  testWidgets('motion preferences skip both halves of the Settings transition', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
      disableAnimations: true,
    );
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pumpWidget(reader.app());
    await tester.pumpAndSettle();
    await tester.tap(settings);
    await tester.pump();
    final route = ModalRoute.of(tester.element(editor))!;
    expect(route.animation!.isCompleted, isTrue);
    expect(route.transitionDuration, Duration.zero);
    expect(route.reverseTransitionDuration, Duration.zero);
    expect(back.hitTestable(), findsOneWidget);
    await tester.tap(back);
    await tester.pump();
    expect(settings.hitTestable(), findsOneWidget);
  });

  testWidgets('changing layouts mid-transition leaves no stale sidebar or missing button', (
    tester,
  ) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(initialWindowSize);
    await tester.pumpWidget(reader.app());
    await tester.pumpAndSettle();
    await tester.tap(settings);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    await tester.binding.setSurfaceSize(minimumWindowSize);
    await tester.pumpAndSettle();
    expect(find.byType(DropdownButton<SettingsPage>), findsOneWidget);
    await tap(tester, back);
    expect(settings.hitTestable(), findsOneWidget);
    await tester.binding.setSurfaceSize(initialWindowSize);
    await tester.pumpAndSettle();
    await tap(tester, settings);
    await tester.tap(back);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 90));
    await tester.binding.setSurfaceSize(minimumWindowSize);
    await tester.pumpAndSettle();
    expect(editor, findsNothing);
    expect(settings.hitTestable(), findsOneWidget);
  });

  testWidgets('Escape dismisses a dialog before leaving Settings and preserves the chat', (
    tester,
  ) async {
    final chat = reader.start(tw, 'alice');
    chat.events.connected();
    await tester.pumpWidget(reader.app(onClose: () => fail('Reader closed')));
    await tap(tester, settings);
    await tap(tester, find.text('General'));
    await tap(tester, find.text('Light'));
    expect(Theme.of(tester.element(editor)).brightness, Brightness.light);
    await tap(tester, find.text('Reset to defaults'));
    expect(find.text('Replace settings?'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('Replace settings?'), findsNothing);
    expect(editor, findsOneWidget);
    expect(find.text('Reset to defaults'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(editor, findsNothing);
    expect(Theme.of(tester.element(home)).brightness, Brightness.light);
    expect(reader.chats[tw], same(chat));
    expect(chat.closed, isFalse);
    expect(reader.config.get(Settings.twitch.channel), 'alice');
  });

  testWidgets('resizing across the sidebar breakpoint preserves the current settings page', (
    tester,
  ) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(initialWindowSize);
    await tester.pumpWidget(reader.app());
    await tap(tester, settings);
    await tap(tester, find.text('User filter'));
    await tap(tester, find.text('YouTube'));
    expect(find.text('YouTube users'), findsOneWidget);
    await tester.binding.setSurfaceSize(minimumWindowSize);
    await tester.pumpAndSettle();
    final selector = find.byType(DropdownButton<SettingsPage>);
    expect(tester.widget<DropdownButton<SettingsPage>>(selector).value, SettingsPage.users);
    expect(find.text('YouTube users'), findsOneWidget);
    expect(back.hitTestable(), findsOneWidget);
    await tester.binding.setSurfaceSize(initialWindowSize);
    await tester.pumpAndSettle();
    expect(find.text('YouTube users'), findsOneWidget);
    await tap(tester, back);
    expect(home, findsOneWidget);
  });

  testWidgets('the volume popup stays closed after a Settings round trip', (tester) async {
    await tester.pumpWidget(reader.app());
    await tester.pumpAndSettle();
    await tap(tester, find.byTooltip('Volume · 100%'));
    expect(find.byType(VolumeFader), findsOneWidget);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.comma);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(editor, findsOneWidget);
    expect(find.byType(VolumeFader), findsNothing);
    await tap(tester, back);
    expect(home, findsOneWidget);
    expect(find.byType(VolumeFader), findsNothing);
    expect(settings.hitTestable(), findsOneWidget);
  });
}
