import 'package:flag/flag_widget.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:streamkit_tts/design/controls.dart';
import 'package:streamkit_tts/design/streamkit_theme.dart';
import 'package:streamkit_tts/models/enums/languages_enum.dart';
import 'package:streamkit_tts/models/enums/message_source.dart';
import 'package:streamkit_tts/screens/settings/editor_pane.dart';
import 'package:streamkit_tts/screens/settings/rule_settings.dart';
import 'package:streamkit_tts/screens/settings/speech_settings.dart';
import 'package:streamkit_tts/screens/settings/user_filter_settings.dart';
import 'package:streamkit_tts/screens/shared/setting_toggle.dart';
import 'package:streamkit_tts/services/language_detection_service.dart';
import 'package:streamkit_tts/services/middlewares/reader_middleware.dart';
import 'package:streamkit_tts/services/settings_controller.dart';
import 'package:streamkit_tts/services/speech/external_config.dart';
import 'package:streamkit_tts/services/speech/speech_pipeline.dart';
import 'support/app_fixture.dart';
import 'support/reader_fixture.dart';

void main() {
  late ReaderFixture reader;
  late SettingsController config;
  late Map<MessageSource, FakeChat> chats;
  setUp(() {
    reader = ReaderFixture();
    config = reader.config;
    chats = reader.chats;
  });
  tearDown(() => reader.dispose());
  Widget app(Widget child) => reader.app(child: child);
  Widget filterScreen() => app(const UserFilterSettings());

  testWidgets('language settings apply to both sources and respect overrides', (tester) async {
    final detector = await tester.runAsync(() => AppLanguageDetectionService.load());
    final external = ExternalConfig();
    addTearDown(external.close);
    final pipeline = SpeechPipeline(
      settings: () => config.current,
      middleware: readerMiddleware(detector: detector!, external: external),
    );
    Future<Language?> languageFor(MessageSource source, String text) async =>
        (await pipeline.process(chat(source, text)))?.language;
    await tester.pumpWidget(app(const LanguageSettings()));
    expect(await languageFor(tw, 'apa kabar'), Language.indonesian);
    await tester.tap(find.text('Indonesian'));
    await tester.pumpAndSettle();
    expect(await languageFor(yt, 'apa kabar'), Language.english);
    expect(await languageFor(tw, 'ID apa kabar'), Language.indonesian);
  });

  testWidgets(
    'user filter opens on the only connected platform and respects manual selection',
    (tester) async {
      Settings.twitch.configured.set(config, true);
      reader.start(yt, '12345678901');
      chats[yt]!.events.connected();
      await tester.pumpWidget(filterScreen());
      ChoiceBar<MessageSource> selector() =>
          tester.widget(find.byType(ChoiceBar<MessageSource>));
      expect(selector().value, yt);
      expect(selector().fill, StreamKitColors.youtubeFill);
      await tester.tap(find.text('Twitch'));
      await tester.pumpAndSettle();
      expect(selector().value, tw);
      expect(selector().fill, StreamKitColors.twitchFill);
      config.editUser(tw, value: 'alice');
      await tester.pumpAndSettle();
      expect(selector().value, tw);
    },
  );

  testWidgets('YouTube-only setup opens its filter before starting a stream', (tester) async {
    Settings.youtube.configured.set(config, true);
    config.editUser(yt, value: 'UCExample');
    await tester.pumpWidget(filterScreen());
    expect(find.text('UCExample'), findsOneWidget);
  });

  testWidgets('platform selector stays above the list while switching users', (tester) async {
    config.editUser(tw, value: 'alice');
    config.editUser(yt, value: 'UCExample');
    await tester.pumpWidget(filterScreen());
    expect(
      tester.getBottomLeft(find.text('Twitch')).dy,
      lessThan(tester.getTopLeft(find.text('Twitch users')).dy),
    );
    expect(find.text('alice'), findsOneWidget);
    final selectorPosition = tester.getCenter(find.text('YouTube'));
    await tester.tap(find.text('YouTube'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    final entering = tester.getTopLeft(find.text('UCExample'));
    expect(tester.getCenter(find.text('YouTube')), selectorPosition);
    await tester.pumpAndSettle();
    expect(entering, tester.getTopLeft(find.text('UCExample')));
    expect(find.text('UCExample'), findsOneWidget);
    await tester.tap(find.text('Twitch'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    final returning = tester.getTopLeft(find.text('alice'));
    await tester.pumpAndSettle();
    expect(returning, tester.getTopLeft(find.text('alice')));
    expect(find.text('alice'), findsOneWidget);
  });

  testWidgets('flags replace chat codes and expansion keeps enabled languages visible', (
    tester,
  ) async {
    await tester.pumpWidget(app(const LanguageSettings()));
    await tester.pumpAndSettle();
    expect(find.byType(Flag), findsNWidgets(3));
    expect(find.textContaining(RegExp(r'\?[A-Z]{2}')), findsNothing);
    final group = find.byType(LanguageSettings);
    final collapsed = tester.getSize(group).height;
    await tester.tap(find.text('Show more languages'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 90));
    final opening = tester.getSize(group).height;
    await tester.pumpAndSettle();
    final full = tester.getSize(group).height;
    expect(opening, inExclusiveRange(collapsed, full));
    expect(find.byType(Flag), findsNWidgets(Language.values.length));
    await tester.tap(find.text('Russian'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Show fewer languages'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 90));
    final closing = tester.getSize(group).height;
    await tester.pumpAndSettle();
    expect(closing, inExclusiveRange(tester.getSize(group).height, full));
    expect(find.byType(Flag), findsNWidgets(4));
    expect(find.text('Russian'), findsOneWidget);
    expect(find.text('French'), findsNothing);
    expect(config.get(Settings.languages), contains(Language.russian));
  });

  testWidgets('language expansion honors reduced motion', (tester) async {
    await tester.pumpWidget(
      app(
        const MediaQuery(
          data: MediaQueryData(disableAnimations: true),
          child: LanguageSettings(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Show more languages'));
    await tester.pump();
    final firstFrame = tester.getSize(find.byType(LanguageSettings));
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byType(LanguageSettings)), firstFrame);
    expect(find.text('Russian').hitTestable(), findsOneWidget);
  });

  for (final (page, key) in [
    (const UserFilterSettings(), Settings.twitch.whitelist),
    (const WordFilterSettings(), Settings.isWordlistWhitelist),
  ]) {
    testWidgets('${key.path} changes the mode of a single list with one switch', (
      tester,
    ) async {
      await tester.pumpWidget(app(page));
      final mode = find.byType(FilterMode);
      final toggle = find.descendant(of: mode, matching: find.byType(ToggleRow));
      expect(find.byType(ChoiceBar<bool>), findsNothing);
      expect(toggle, findsOneWidget);
      final context = tester.element(mode);
      for (final allow in [false, true]) {
        final control = tester.widget<ToggleRow>(toggle);
        expect(control.title, allow ? 'Allow only' : 'Block');
        expect(control.accent, allow ? context.accents.connected : context.colors.error);
        expect(config.get(key), allow);
        final semantics = tester.getSemantics(toggle);
        expect(semantics.label, startsWith('Allow only'));
        expect(
          semantics,
          isSemantics(hasToggledState: true, isToggled: allow, hasTapAction: true),
        );
        await tester.tap(toggle);
        await tester.pumpAndSettle();
      }
      expect(config.get(key), false);
    });
  }

  testWidgets('dependent rows only animate their height', (tester) async {
    Settings.readUsername.set(config, false);
    await tester.pumpWidget(app(const NameSettings()));
    final animation = find.descendant(
      of: find.byType(NameSettings),
      matching: find.byType(AnimatedSize),
    );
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
    await tester.pumpWidget(app(const Column(children: [CleanupSettings(), NameSettings()])));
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
          .every(
            (d) =>
                d.indent ==
                ControlLayout.textInset(tester.element(find.byType(ControlGroup).first)),
          ),
      isTrue,
    );
  });

  testWidgets('an independent switch updates its other instance', (tester) async {
    await tester.pumpWidget(
      app(
        const Column(
          children: [
            SettingToggle(
              title: 'Emotes',
              icon: Icon(Icons.chat),
              setting: Settings.ignoreEmotes,
            ),
            SettingToggle(
              title: 'Other',
              icon: Icon(Icons.chat),
              setting: Settings.ignoreEmotes,
              dependent: SettingToggle(
                title: 'BetterTTV',
                icon: Icon(Icons.chat),
                setting: Settings.ignoreBttvEmotes,
              ),
            ),
          ],
        ),
      ),
    );
    expect(find.byType(ToggleRow), findsNWidgets(3));
    await tester.tap(find.byType(ToggleRow).first);
    await tester.pumpAndSettle();
    expect(find.byType(ToggleRow), findsNWidgets(2));
    expect(tester.widgetList<ToggleRow>(find.byType(ToggleRow)).every((s) => !s.value), true);
    expect(config.get(Settings.ignoreBttvEmotes), true);
  });
}
