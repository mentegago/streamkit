import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:streamkit_tts/app/streamkit_app.dart';
import 'package:streamkit_tts/l10n/l10n.dart';
import 'package:streamkit_tts/models/enums/languages_enum.dart';
import 'package:streamkit_tts/screens/home/home.dart';
import 'package:streamkit_tts/screens/settings/settings.dart';
import 'package:streamkit_tts/services/settings_controller.dart';
import 'package:streamkit_tts/services/sources/source_service.dart';

import 'support/app_fixture.dart';
import 'support/reader_fixture.dart';

void main() {
  test('every offered locale has a complete catalog and preserves parameters', () {
    Map<String, dynamic> catalog(String code) {
      final raw = File('lib/l10n/app_$code.arb').readAsStringSync();
      final data = jsonDecode(raw) as Map<String, dynamic>;
      expect(data['@@locale'], code);
      return data;
    }

    final offered = AppLanguage.values.map((language) => language.locale).nonNulls;
    expect(AppLocalizations.supportedLocales, unorderedEquals(offered));
    expect(AppLocalizations.supportedLocales.first, const Locale('en'));
    final english = catalog('en');
    final keys = english.keys.where((key) => !key.startsWith('@')).toSet();
    for (final locale in offered) {
      final entries = catalog(locale.languageCode);
      expect(entries.keys.where((key) => !key.startsWith('@')), unorderedEquals(keys));
      for (final key in keys) {
        final text = entries[key] as String;
        expect(text.trim(), isNotEmpty, reason: '$locale.$key');
        final parameters = english['@$key']?['placeholders'] as Map<String, dynamic>?;
        for (final name in parameters?.keys ?? const <String>[]) {
          expect(text, contains('{$name'), reason: '$locale.$key is missing $name');
        }
      }
    }
  });

  test('app language round-trips through files independently of speech languages', () {
    final old = AppSettings.fromJson('{"schemaVersion":2,"speech":{"volume":50}}');
    expect(old.get(Settings.appLanguage), AppLanguage.system);
    expect(old.hasAppLanguage, isFalse);
    expect(AppSettings.fromJson(old.toJson()).hasAppLanguage, isFalse);
    final selected = Settings.languages.put(old, {Language.hindi});
    for (final language in AppLanguage.values) {
      final json = Settings.appLanguage.put(selected, language).toJson(export: true);
      final imported = AppSettings.fromJson(json, importing: true);
      expect(imported.hasAppLanguage, isTrue);
      expect(imported.get(Settings.appLanguage), language);
      expect(imported.get(Settings.languages), {Language.hindi});
    }
    final invalid = <String>[];
    final recovered = AppSettings.fromJson(
      '{"schemaVersion":2,"appearance":{"language":"missing"},"speech":{"volume":77}}',
      invalid: invalid.add,
    );
    expect(invalid, ['appearance.language']);
    expect(recovered.hasAppLanguage, isFalse);
    expect(recovered.get(Settings.appLanguage), AppLanguage.system);
    expect(recovered.get(Settings.volume), 77);
  });

  late ReaderFixture reader;
  setUp(() => reader = ReaderFixture());
  tearDown(() => reader.dispose());

  testWidgets('system language honors regional locales and falls back to English', (
    tester,
  ) async {
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);
    await tester.pumpWidget(reader.app());
    for (final (locale, label) in const [
      (Locale('id', 'ID'), 'Pengaturan'),
      (Locale('ja', 'JP'), '設定'),
      (Locale('de', 'DE'), 'Settings'),
    ]) {
      tester.platformDispatcher.localesTestValue = [locale];
      await tester.pumpAndSettle();
      expect(find.text(label), findsOneWidget);
    }
  });

  testWidgets('discovery and reconnecting statuses fit around the compact breakpoint', (
    tester,
  ) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    reader.start(yt, '@streamkit').events.onMetadata!((
      channel: 'A very long channel name ' * 10,
      isLive: false,
      title: null,
    ));
    reader.start(tw, 'alice').events
      ..connected()
      ..failed(SourceProblem.disconnected);
    await tester.pumpWidget(reader.app());
    for (final language in [AppLanguage.en, AppLanguage.id, AppLanguage.ja]) {
      reader.config.chooseAppLanguage(language);
      for (final scale in [1.0, 1.08, 1.1, 2.0]) {
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        await tester.binding.setSurfaceSize(minimumWindowSize);
        await tester.pump();
        final strings = tester.element(find.byType(HomeScreen)).l10n;
        expect(find.text(strings.reconnecting), findsOneWidget);
        expect(find.text(strings.waitingForStream), findsOneWidget);
        expect(find.text(strings.cancel), findsNWidgets(2));
        expect(tester.takeException(), isNull, reason: '$language at $scale');
      }
    }
    reader.manager.stopAll();
  });

  for (final language in [AppLanguage.id, AppLanguage.ja]) {
    testWidgets('${language.name} controls fit in compact windows with 200% text', (
      tester,
    ) async {
      reader.config.chooseAppLanguage(language);
      final strings = await AppLocalizations.delegate.load(language.locale!);
      await tester.binding.setSurfaceSize(minimumWindowSize);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(reader.app());
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip(strings.volumeLevel(100)));
      await tester.pumpAndSettle();
      final percentage = find.text('100%');
      final text = tester.renderObject<RenderParagraph>(percentage);
      final boxes = text.getBoxesForSelection(
        const TextSelection(baseOffset: 0, extentOffset: 4),
      );
      expect(boxes.map((box) => box.top).toSet(), hasLength(1));
      expect(tester.getTopLeft(percentage).dx, greaterThanOrEqualTo(0));
      expect(
        tester.getTopRight(percentage).dx,
        lessThan(tester.getTopLeft(find.text(strings.mute)).dx),
      );
      await tester.tap(find.text(strings.mute));
      await tester.pumpAndSettle();
      expect(find.text(strings.unmute), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Twitch'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(strings.connect));
      await tester.pumpAndSettle();
      expect(find.text(strings.invalidTwitchName), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      reader.start(tw, 'twitch_demo').events.connected();
      reader.start(yt, '@youtube_demo');
      await tester.pumpAndSettle();
      expect(find.text(strings.connected), findsOneWidget);
      expect(find.text(strings.waitingForStream), findsOneWidget);
      await tester.tap(find.byTooltip(strings.settingsShortcut));
      await tester.pumpAndSettle();
      final menu = find.byType(DropdownButton<SettingsPage>);
      for (final page in SettingsPage.values.skip(1)) {
        await tester.tap(menu);
        await tester.pumpAndSettle();
        final choice = find.text(page.label(strings)).last;
        await tester.ensureVisible(choice);
        await tester.pumpAndSettle();
        await tester.tap(choice);
        await tester.pumpAndSettle();
        expect(tester.widget<DropdownButton<SettingsPage>>(menu).value, page);
      }
    });
  }

  testWidgets('language changes apply to Settings and the preserved chat draft and error', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(initialWindowSize);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    tester.platformDispatcher.localesTestValue = const [Locale('en')];
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);
    reader.start(tw, 'alice');
    reader.manager.stop(tw);
    final chat = reader.start(yt, '12345678901');
    chat.events.failed(SourceProblem.videoUnavailable, kind: SourceFailure.terminal);
    final speechLanguages = reader.config.get(Settings.languages);
    await tester.pumpWidget(reader.app());
    await tester.enterText(find.byType(TextField), 'unsaved');
    final picker = find.byType(DropdownButton<AppLanguage>);
    for (final (language, label) in [
      (AppLanguage.id, 'Bahasa Indonesia'),
      (AppLanguage.ja, '日本語'),
      (AppLanguage.en, 'English'),
      (AppLanguage.system, 'System default'),
    ]) {
      final previous = tester.element(find.byType(HomeScreen)).l10n;
      await tester.tap(find.byTooltip(previous.settingsShortcut));
      await tester.pumpAndSettle();
      await tester.tap(find.text(previous.general));
      await tester.pumpAndSettle();
      await tester.tap(picker);
      await tester.pumpAndSettle();
      await tester.tap(find.text(label).last);
      await tester.pumpAndSettle();
      expect(reader.config.get(Settings.appLanguage), language);
      final locale = language.locale ?? const Locale('en');
      final strings = await AppLocalizations.delegate.load(locale);
      void checkLocale(Type screen) {
        final context = tester.element(find.byType(screen));
        expect(context.l10n.localeName, locale.languageCode);
        expect(Localizations.localeOf(context), locale);
        expect(MaterialLocalizations.of(context).cancelButtonLabel, isNotEmpty);
      }

      checkLocale(SettingsScreen);
      expect(find.text(strings.appLanguage), findsOneWidget);
      await tester.tap(find.byTooltip(strings.backToChat));
      await tester.pumpAndSettle();
      checkLocale(HomeScreen);
      expect(find.text(strings.videoUnavailable), findsOneWidget);
      expect(find.text('unsaved'), findsOneWidget);
      expect(reader.config.get(Settings.languages), speechLanguages);
      expect(reader.chats[yt], same(chat));
    }
  });
}
