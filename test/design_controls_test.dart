import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:streamkit_tts/design/controls.dart';
import 'package:streamkit_tts/design/slider_cap.dart';
import 'package:streamkit_tts/design/streamkit_theme.dart';
import 'package:streamkit_tts/design/volume_fader.dart';
import 'package:streamkit_tts/screens/shared/setting_toggle.dart';
import 'package:streamkit_tts/services/settings_controller.dart';

import 'support/app_fixture.dart';
import 'support/reader_fixture.dart';

void main() {
  late ReaderFixture reader;
  setUp(() => reader = ReaderFixture());
  tearDown(() => reader.dispose());

  double level() => reader.config.get(Settings.volume);
  final fader = find.byType(VolumeFader);
  final speaker = find.byTooltip(RegExp('^Volume ·'));

  Future<Rect> showFader(WidgetTester tester) async {
    Settings.volume.set(reader.config, 50);
    await tester.pumpWidget(reader.app());
    await tester.pumpAndSettle();
    await tester.tap(speaker);
    await tester.pumpAndSettle();
    return tester.getRect(fader);
  }

  testWidgets('the volume panel grows from its key and can reverse without remounting', (
    tester,
  ) async {
    await tester.pumpWidget(reader.app());
    await tester.pumpAndSettle();
    final settings = find.byTooltip('Settings (Ctrl+,)');
    final button = tester.getRect(speaker);
    final neighbor = tester.getRect(settings);
    final panel = find.ancestor(of: fader, matching: find.byType(TapRegion)).first;

    await tester.tap(speaker);
    await tester.pump();
    expect(tester.getRect(panel), rectMoreOrLessEquals(button));
    final control = tester.element(fader);
    await tester.pump(const Duration(milliseconds: 140));
    final halfway = tester.getRect(panel);
    expect(halfway.width, greaterThan(button.width));
    expect(halfway.bottom, lessThan(button.top));
    expect(tester.getRect(settings), neighbor);
    expect(tester.getRect(speaker), button);

    await tester.tap(speaker);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 45));
    expect(tester.getRect(panel).width, lessThan(halfway.width));
    await tester.tap(speaker);
    await tester.pumpAndSettle();
    expect(tester.element(fader), same(control));
    expect(tester.getRect(panel).width, greaterThan(halfway.width));
    expect(tester.getRect(settings), neighbor);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump();
    expect(level(), 99);
    await tester.tap(speaker);
    await tester.pumpAndSettle();
    expect(fader, findsNothing);
    expect(tester.getRect(speaker), button);
  });

  testWidgets('Escape returns keyboard control from the fader to the speaker', (tester) async {
    await showFader(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    expect(level(), 50, reason: 'A dismissing slider must stop handling keys.');
    await tester.pumpAndSettle();
    expect(fader, findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(fader, findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(level(), 51);
  });

  testWidgets('reduced motion opens and dismisses volume immediately', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
      disableAnimations: true,
    );
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pumpWidget(reader.app());
    await tester.pumpAndSettle();
    await tester.tap(speaker);
    await tester.pump();
    expect(fader.hitTestable(), findsOneWidget);
    final open = tester.getRect(fader);
    await tester.pumpAndSettle();
    expect(tester.getRect(fader), open);
    await tester.tap(speaker);
    await tester.pump();
    expect(fader, findsNothing);
  });

  testWidgets('volume follows the horizontal scale at every quarter mark', (tester) async {
    final bounds = await showFader(tester);
    for (final levelAtMark in [0, 25, 50, 75, 100]) {
      final x = bounds.left + 11 + (bounds.width - 22) * levelAtMark / 100;
      await tester.tapAt(Offset(x, bounds.center.dy));
      await tester.pump();
      expect(level(), levelAtMark.toDouble());
    }
  });

  testWidgets('horizontal drag, fine adjustment and wheel input stay within bounds', (
    tester,
  ) async {
    final bounds = await showFader(tester);
    await tester.drag(fader, Offset((bounds.width - 22) / 4, 0));
    await tester.pump();
    expect(level(), 75);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.drag(fader, const Offset(-40, 0));
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pump();
    expect(level(), 70);

    Future<void> wheel(double delta) async {
      await tester.sendEventToBinding(
        PointerScrollEvent(position: bounds.center, scrollDelta: Offset(0, delta)),
      );
      await tester.pump();
      expect(tester.getCenter(fader), bounds.center);
    }

    await wheel(120);
    expect(level(), 68);
    await wheel(-120);
    expect(level(), 70);
    await tester.drag(fader, const Offset(-320, 0));
    await tester.pump();
    expect(level(), 0);
    await wheel(120);
    expect(level(), 0);
    await tester.drag(fader, const Offset(320, 0));
    await tester.pump();
    expect(level(), 100);
    await wheel(-120);
    expect(level(), 100);
  });

  testWidgets('volume exposes one slider and supports keyboard adjustment', (tester) async {
    await showFader(tester);
    await tester.tap(fader);
    await tester.pumpAndSettle();
    for (final (key, expected) in [
      (LogicalKeyboardKey.arrowUp, 51),
      (LogicalKeyboardKey.pageDown, 41),
      (LogicalKeyboardKey.end, 100),
      (LogicalKeyboardKey.arrowLeft, 99),
      (LogicalKeyboardKey.home, 0),
      (LogicalKeyboardKey.pageUp, 10),
    ]) {
      await tester.sendKeyEvent(key);
      await tester.pump();
      expect(level(), expected);
    }
    expect(
      tester.getSemantics(find.bySemanticsLabel('Speech volume')),
      isSemantics(
        isSlider: true,
        value: '10%',
        hasIncreaseAction: true,
        hasDecreaseAction: true,
        increasedValue: '11%',
        decreasedValue: '9%',
      ),
    );
  });

  for (final theme in [StreamKitTheme.light, StreamKitTheme.dark]) {
    testWidgets(
      'switches keep a white ridged thumb and change the track in ${theme.brightness}',
      (tester) async {
        final selected = ValueNotifier(false);
        addTearDown(selected.dispose);
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: Scaffold(
              body: ValueListenableBuilder(
                valueListenable: selected,
                builder: (_, value, _) => ToggleRow(
                  title: 'Read the name',
                  value: value,
                  onChanged: (next) => selected.value = next,
                ),
              ),
            ),
          ),
        );
        final thumb = find.byType(SliderCap);
        final track = find.ancestor(of: thumb, matching: find.byType(DecoratedBox)).first;
        final bounds = tester.getRect(track);
        final off = tester.getRect(thumb);
        final colors = theme.extension<StreamKitColors>()!;
        final surface = find.descendant(of: thumb, matching: find.byType(DecoratedBox));
        final ridges = find.descendant(of: thumb, matching: find.byType(ColoredBox));
        BoxDecoration decoration(Finder finder) =>
            tester.widget<DecoratedBox>(finder).decoration as BoxDecoration;
        final face = decoration(surface);
        expect(face.color, Colors.white);
        expect(ridges, findsNWidgets(3));
        expect(decoration(track).color, colors.inactiveTrack);
        await tester.tap(thumb);
        await tester.pumpAndSettle();
        final on = tester.getRect(thumb);
        expect(tester.getRect(track), bounds);
        expect(on.size, off.size);
        expect(on.center.dy, bounds.center.dy);
        expect(off.center.dx, lessThan(bounds.center.dx));
        expect(off.left - bounds.left, bounds.right - on.right);
        expect(decoration(surface), face);
        expect(ridges, findsNWidgets(3));
        expect(decoration(track).color, colors.activeTrack);
        expect(colors.activeTrack, isNot(colors.inactiveTrack));
      },
    );
  }

  testWidgets('high contrast outlines the grip and reduced motion skips the slide', (
    tester,
  ) async {
    await tester.pumpWidget(
      reader.app(
        child: const MediaQuery(
          data: MediaQueryData(highContrast: true, disableAnimations: true),
          child: SettingToggle(
            title: 'Read the name',
            icon: Icon(Icons.person),
            setting: Settings.readUsername,
          ),
        ),
      ),
    );
    final thumb = find.byType(SliderCap);
    final surface = find.descendant(of: thumb, matching: find.byType(DecoratedBox));
    final face = tester.widget<DecoratedBox>(surface).decoration as BoxDecoration;
    expect(face.color, Colors.white);
    expect(face.boxShadow, contains(const BoxShadow(color: Colors.black, spreadRadius: 1)));
    final start = tester.getCenter(thumb);
    await tester.tap(thumb);
    await tester.pump();
    final firstFrame = tester.getCenter(thumb);
    expect(firstFrame.dx, lessThan(start.dx));
    await tester.pumpAndSettle();
    expect(tester.getCenter(thumb), firstFrame);
  });

  testWidgets('the switch follows the mouse and commits once on release', (tester) async {
    final writes = <bool>[];
    void record() => writes.add(reader.config.get(Settings.readUsername));
    reader.config.addListener(record);
    addTearDown(() => reader.config.removeListener(record));
    await tester.pumpWidget(
      reader.app(
        child: const SettingToggle(
          title: 'Read the name',
          icon: Icon(Icons.person),
          setting: Settings.readUsername,
        ),
      ),
    );
    final thumb = find.byType(SliderCap);
    final start = tester.getCenter(thumb);
    final gesture = await tester.startGesture(start, kind: PointerDeviceKind.mouse);
    await gesture.moveBy(const Offset(-9, 0));
    await tester.pump();
    expect(tester.getCenter(thumb).dx, closeTo(start.dx - 9, 0.01));
    expect(writes, isEmpty);
    await gesture.cancel();
    await tester.pumpAndSettle();
    expect(tester.getCenter(thumb), start);
    expect(writes, isEmpty);
    final drag = await tester.startGesture(start, kind: PointerDeviceKind.mouse);
    await drag.moveBy(const Offset(-16, 0));
    await tester.pump();
    expect(tester.getCenter(thumb).dx, closeTo(start.dx - 16, 0.01));
    expect(writes, isEmpty);
    await drag.up();
    await tester.pumpAndSettle();
    expect(writes, [false]);
    expect(tester.getCenter(thumb).dx, lessThan(start.dx - 16));
  });

  testWidgets('a toggle has one accessible target for the row, cap and keyboard', (
    tester,
  ) async {
    const title = 'Read the name';
    await tester.pumpWidget(
      reader.app(
        child: const SettingToggle(
          title: title,
          icon: Icon(Icons.person),
          setting: Settings.readUsername,
        ),
      ),
    );
    final row = find.byType(ToggleRow);
    void check(bool state) {
      expect(reader.config.get(Settings.readUsername), state);
      expect(
        tester.getSemantics(find.bySemanticsLabel(title)),
        isSemantics(hasToggledState: true, isToggled: state, hasTapAction: true),
      );
    }

    check(true);
    final cap = tester.getRect(row).centerRight - const Offset(28, 0);
    await tester.dragFrom(cap, const Offset(-26, 0));
    await tester.pumpAndSettle();
    check(false);
    await tester.tapAt(cap);
    await tester.pumpAndSettle();
    check(true);
    await tester.tap(find.text(title));
    await tester.pumpAndSettle();
    check(false);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pumpAndSettle();
    check(true);
  });

  testWidgets('choice keys expose the selected value when toggled with the keyboard', (
    tester,
  ) async {
    final mode = ValueNotifier(false);
    addTearDown(mode.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: StreamKitTheme.dark,
        home: Scaffold(
          body: ValueListenableBuilder(
            valueListenable: mode,
            builder: (context, value, _) => ChoiceBar<bool>(
              value: value,
              options: const [Choice(false, 'Dark'), Choice(true, 'Light')],
              onChanged: (next) => mode.value = next,
            ),
          ),
        ),
      ),
    );
    for (final key in [
      LogicalKeyboardKey.tab,
      LogicalKeyboardKey.tab,
      LogicalKeyboardKey.enter,
    ]) {
      await tester.sendKeyEvent(key);
      await tester.pumpAndSettle();
    }
    expect(mode.value, isTrue);
    expect(
      tester.getSemantics(find.text('Light')),
      isSemantics(isSelected: true, isInMutuallyExclusiveGroup: true, hasTapAction: true),
    );
  });
}
