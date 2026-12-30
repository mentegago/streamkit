// Run with "flutter test tool/preview.dart" on Windows. This renders the actual
// screens using fake transports, local fonts and an in-memory settings store.
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:streamkit_tts/app/streamkit_app.dart';
import 'package:streamkit_tts/app_version.dart';
import 'package:streamkit_tts/l10n/l10n.dart';
import 'package:streamkit_tts/models/chat_target.dart';
import 'package:streamkit_tts/models/enums/app_theme_mode.dart';
import 'package:streamkit_tts/models/text_rule.dart';
import 'package:streamkit_tts/screens/settings/settings.dart';
import 'package:streamkit_tts/services/rule_editor.dart';
import 'package:streamkit_tts/services/settings_controller.dart';
import 'package:streamkit_tts/services/updates/release.dart';
import 'package:streamkit_tts/services/version_check_service.dart';

import '../test/support/app_fixture.dart';
import '../test/support/reader_fixture.dart';
import '../test/support/update_fixture.dart';

Future<void> _loadFonts() async {
  final folder = '${Platform.environment['WINDIR']}/Fonts';
  for (final entry in const {
    'Segoe UI': ['segoeui.ttf', 'seguisb.ttf', 'segoeuib.ttf'],
    'Cascadia Mono': ['CascadiaMono.ttf', 'consola.ttf'],
    'Noto Sans JP': ['NotoSansJP-VF.ttf'],
  }.entries) {
    final loader = FontLoader(entry.key);
    for (final name in entry.value) {
      final file = File('$folder/$name');
      if (await file.exists()) {
        loader.addFont(file.readAsBytes().then(ByteData.sublistView));
      }
    }
    await loader.load();
  }
  await (FontLoader(
    'Space Grotesk',
  )..addFont(rootBundle.load('assets/fonts/SpaceGrotesk.ttf'))).load();
  await (FontLoader(
    'MaterialIcons',
  )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
}

// Render the actual shadows instead of the solid shapes used by golden tests.
class _PreviewBinding extends AutomatedTestWidgetsFlutterBinding {
  @override
  bool get disableShadows => false;
}

void main() {
  _PreviewBinding();
  final output = Directory('build/previews');
  setUpAll(() async {
    await output.create(recursive: true);
    await _loadFonts();
  });

  Future<Release> fixture(int build, String version) async {
    final data = await signedUpdate(
      build,
      version: version,
      url: 'https://example.org/streamkit.exe',
      payload: const [1, 2, 3],
    );
    return (await Release.parse({'release': data.metadata}, key: data.key))!;
  }

  testWidgets('render offline desktop states', (tester) async {
    tester.platformDispatcher.localesTestValue = const [Locale('en')];
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);
    await tester.binding.setSurfaceSize(initialWindowSize);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final repository = MemorySettings();
    final updates = UpdatePreview(repository.directory);
    final reader = ReaderFixture(repository: repository, updates: updates);
    addTearDown(reader.dispose);
    final frame = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: frame,
        child: reader.app(onChooseLanguage: (_) {}),
      ),
    );

    Future<void> capture(String name, {bool settle = true, double ratio = 1.5}) async {
      if (settle) await tester.pumpAndSettle();
      final boundary = frame.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      await tester.runAsync(() async {
        final image = await boundary.toImage(pixelRatio: ratio);
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        await File('${output.path}/$name.png').writeAsBytes(bytes!.buffer.asUint8List());
        image.dispose();
      });
    }

    Future<void> tap(String label) async {
      await tester.tap(find.text(label).first);
      await tester.pumpAndSettle();
    }

    await capture('language');
    await tester.binding.setSurfaceSize(minimumWindowSize);
    await capture('language-minimum', ratio: 1);
    await tester.binding.setSurfaceSize(initialWindowSize);
    await tester.pumpWidget(RepaintBoundary(key: frame, child: reader.app()));
    await capture('first-launch');
    await tester.binding.setSurfaceSize(const Size(706, 634));
    await capture('first-launch-narrow', ratio: 1);
    reader.config.chooseAppLanguage(AppLanguage.id);
    await capture('first-launch-id', ratio: 1);
    reader.config.chooseAppLanguage(AppLanguage.ja);
    await capture('first-launch-ja', ratio: 1);
    reader.config.chooseAppLanguage(AppLanguage.en);
    await tester.binding.setSurfaceSize(initialWindowSize);
    await tester.pumpAndSettle();
    await tap('YouTube');
    await capture('connect');
    await tap('Cancel');
    final twitch = reader.start(tw, 'mentegagoreng');
    twitch.events.connected();
    twitch.events.onMetadata!((
      channel: 'mentegagoreng',
      isLive: true,
      title: 'chat picks, my arms suffer !bsr',
    ));
    await capture('one-source');
    final youtube = reader.start(yt, '@mentegagoreng');
    await capture('waiting');
    youtube.events.onResolved!(ChatTarget.video('12345678901')!);
    youtube.events.connected();
    youtube.events.onMetadata!((
      channel: 'メンテガ【ねぎの友達】',
      isLive: true,
      title: '【Beat Saber】フルコンまで寝ない',
    ));
    Settings.volume.set(reader.config, 72);
    await capture('twitch-and-youtube');

    // Don't leave a mouse hovering over the reader in later screenshots.
    Future<void> click(Finder control) async {
      final mouse = await tester.startGesture(
        tester.getCenter(control),
        kind: ui.PointerDeviceKind.mouse,
      );
      await mouse.up();
      await mouse.removePointer();
    }

    // Sample the real controls at 60 fps, including Flutter's first layout pass.
    Future<void> record(String name, Finder control) async {
      await capture('$name-000', ratio: 1);
      await click(control);
      await tester.pump();
      for (var frame = 1; frame <= 120; frame++) {
        final number = frame.toString().padLeft(3, '0');
        await capture('$name-$number', settle: false, ratio: 1);
        if (!tester.binding.hasScheduledFrame) return;
        await tester.pump(const Duration(microseconds: 16667));
      }
      fail('$name did not settle within two seconds');
    }

    if (const bool.fromEnvironment('SETTINGS_MOTION')) {
      await record('settings-open', find.byTooltip('Settings (Ctrl+,)'));
      await record('settings-close', find.byTooltip('Back to chat (Esc)'));
    }
    // These previews use the actual Windows fonts, including Japanese fallback.
    List<Rect> sourceButtons(String label) {
      final buttons = find.ancestor(
        of: find.text(label),
        matching: find.byWidgetPredicate((widget) => widget is ButtonStyleButton),
      );
      expect(buttons, findsNWidgets(2));
      return [tester.getRect(buttons.first), tester.getRect(buttons.last)];
    }

    final stops = sourceButtons('Stop');
    final title = find.text('chat picks, my arms suffer !bsr');
    final titleBounds = tester.getRect(title);
    for (final language in [AppLanguage.id, AppLanguage.ja]) {
      reader.config.chooseAppLanguage(language);
      await capture('connected-${language.name}', ratio: 1);
    }
    reader.config.chooseAppLanguage(AppLanguage.en);
    await tester.pumpAndSettle();
    // The fixture has used touch taps so far. Switch back to desktop focus
    // highlights for the speaker and its keyboard-adjustable slider.
    await tester.sendKeyEvent(LogicalKeyboardKey.shiftLeft);
    final speaker = find.byTooltip('Volume · 72%');
    if (const bool.fromEnvironment('VOLUME_MOTION')) {
      await record('volume-open', speaker);
      await record('volume-close', speaker);
    }
    await click(speaker);
    await capture('volume');
    Settings.themeMode.set(reader.config, AppThemeMode.light);
    await capture('volume-light', ratio: 1);
    await tester.sendKeyEvent(LogicalKeyboardKey.home);
    await capture('muted-light', ratio: 1);
    await tap('Unmute');
    Settings.themeMode.set(reader.config, AppThemeMode.dark);
    await tester.pumpAndSettle();
    await tap('Mute');
    await capture('muted', ratio: 1);
    await tap('Unmute');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    await tester.binding.setSurfaceSize(minimumWindowSize);
    await capture('minimum');
    await tester.binding.setSurfaceSize(const Size(800, 600));
    await capture('compact', ratio: 1);
    await tester.binding.setSurfaceSize(const Size(1344, 756));
    await capture('wide', ratio: 1);
    await tester.binding.setSurfaceSize(initialWindowSize);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await capture('large-type', ratio: 1);
    tester.platformDispatcher.clearTextScaleFactorTestValue();
    await tester.pumpAndSettle();

    final current = chat(tw, 'now');
    final next = chat(yt, 'next');
    final playback = Completer<void>();
    twitch.events.message(current);
    youtube.events.message(next);
    reader.speech.finish(current, play: () => playback.future);
    reader.speech.finish(next);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await capture('speaking', settle: false);
    expect(tester.getRect(title), titleBounds);
    expect(sourceButtons('Stop'), stops);
    reader.config.chooseAppLanguage(AppLanguage.id);
    await tester.binding.setSurfaceSize(minimumWindowSize);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    await capture('queue-compact-id', ratio: 1);
    final labels = tester.element(find.byType(Scaffold).first).l10n;
    await tester.tap(find.byTooltip(labels.volumeLevel(72)));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.end);
    await capture('volume-compact-id', ratio: 1);
    await tap(labels.mute);
    await capture('muted-compact-id', ratio: 1);
    await tap(labels.unmute);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    Settings.volume.set(reader.config, 72);
    await tester.pumpAndSettle();
    tester.platformDispatcher.clearTextScaleFactorTestValue();
    reader.config.chooseAppLanguage(AppLanguage.en);
    playback.complete();
    await tester.pumpAndSettle();
    await tester.binding.setSurfaceSize(initialWindowSize);
    await tester.pumpAndSettle();
    await tap('Settings');
    await capture('settings');
    await tester.binding.setSurfaceSize(minimumWindowSize);
    await capture('settings-compact', ratio: 1);
    await tester.binding.setSurfaceSize(const Size(1440, 820));
    await capture('settings-wide', ratio: 1);
    await tester.binding.setSurfaceSize(initialWindowSize);
    await tester.pumpAndSettle();
    List<Rect> sidebar() {
      final strings = tester.element(find.byType(SettingsScreen)).l10n;
      return [
        for (final page in SettingsPage.values)
          tester.getRect(find.widgetWithText(TextButton, page.label(strings))),
      ];
    }

    final speechTab = sidebar();
    Settings.themeMode.set(reader.config, AppThemeMode.light);
    await capture('light-speech', ratio: 1);
    Settings.themeMode.set(reader.config, AppThemeMode.dark);
    await tester.pumpAndSettle();
    await tap('Show more languages');
    await capture('languages', ratio: 1);
    await tap('Show fewer languages');
    reader.config.chooseAppLanguage(AppLanguage.ja);
    await capture('settings-ja', ratio: 1);
    reader.config.chooseAppLanguage(AppLanguage.en);
    await tester.pumpAndSettle();
    reader.config.editUser(tw, value: 'nightbot');
    reader.config.editUser(tw, value: 'streamelements');
    await tap('User filter');
    expect(sidebar(), speechTab);
    await capture('user-filter');
    Settings.themeMode.set(reader.config, AppThemeMode.light);
    await capture('light-block', ratio: 1);
    Settings.themeMode.set(reader.config, AppThemeMode.dark);
    Settings.twitch.whitelist.set(reader.config, true);
    await capture('user-allow', ratio: 1);
    Settings.themeMode.set(reader.config, AppThemeMode.light);
    await capture('light-allow', ratio: 1);
    Settings.themeMode.set(reader.config, AppThemeMode.dark);
    reader.config.chooseAppLanguage(AppLanguage.id);
    await capture('user-filter-id', ratio: 1);
    await tester.binding.setSurfaceSize(const Size(560, 360));
    await capture('user-filter-small-id', ratio: 1);
    await tester.binding.setSurfaceSize(initialWindowSize);
    reader.config.chooseAppLanguage(AppLanguage.en);
    await tester.pumpAndSettle();
    await tap('Word filter');
    await capture('word-filter');
    reader.config.replacements
      ..save(ReplaceStringRule(from: 'gg', to: 'good game', wholeWord: true))
      ..save(ReplaceStringRule(from: 'AFK', to: 'away from keyboard', caseSensitive: true))
      ..save(ReplaceStringRule(from: '!lurk', to: ''));
    await tap('Find & replace');
    await capture('replacements');
    await tap('Add rule');
    await capture('edit-rule');
    await tap('Cancel');
    await tap('General');
    expect(sidebar(), speechTab);
    await capture('general');
    reader.config.chooseAppLanguage(AppLanguage.ja);
    await capture('general-ja', ratio: 1);
    Settings.themeMode.set(reader.config, AppThemeMode.light);
    await tester.pumpAndSettle();
    await tap('読み上げ');
    await capture('light-speech-ja', ratio: 1);
    await tap('一般');
    reader.config.chooseAppLanguage(AppLanguage.en);
    Settings.themeMode.set(reader.config, AppThemeMode.light);
    await capture('light-settings');
    await tester.tap(find.byTooltip('Back to chat (Esc)'));
    await capture('light');
    reader.manager.stopAll();
    await capture('stopped');
    expect(sourceButtons('Start'), stops);

    Settings.themeMode.set(reader.config, AppThemeMode.dark);
    reader.start(tw, 'mentegagoreng').events.connected();
    final upgrade = (await tester.runAsync(() => fixture(appBuildNumber + 1, '0.13')))!;
    final stable = (await tester.runAsync(() => fixture(appBuildNumber - 1, '0.11')))!;
    updates.show(upgrade, UpdatePhase.available);
    await capture('available');
    updates.show(upgrade, UpdatePhase.downloading, fraction: 0.65);
    await capture('downloading');
    updates.show(upgrade, UpdatePhase.failed);
    await capture('retry');
    updates.show(upgrade, UpdatePhase.ready);
    await capture('ready');
    await tap('Restart now');
    await capture('restart');
    await tap('Cancel');
    updates.show(stable, UpdatePhase.available);
    await capture('beta');
    await tap('View stable version');
    await capture('switch');
    await tap('Cancel');
    updates.show(stable, UpdatePhase.ready);
    await capture('stable');
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
