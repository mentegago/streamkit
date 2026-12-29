// Run with ./tool/test-windows.ps1. This needs the actual Windows engine,
// because flutter_test uses a synthetic dispatcher and window handles.
import 'dart:async';
import 'dart:io';

import 'package:bitsdojo_window/bitsdojo_window.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:just_audio/just_audio.dart';
import 'package:provider/provider.dart';
import 'package:streamkit_tts/app/streamkit_app.dart';
import 'package:streamkit_tts/design/setup_choices.dart';
import 'package:streamkit_tts/design/volume_fader.dart';
import 'package:streamkit_tts/l10n/l10n.dart';
import 'package:streamkit_tts/models/enums/app_theme_mode.dart';
import 'package:streamkit_tts/screens/home/home.dart';
import 'package:streamkit_tts/screens/settings/settings.dart';
import 'package:streamkit_tts/screens/setup/language_picker.dart';
import 'package:streamkit_tts/services/language_detection_service.dart';
import 'package:streamkit_tts/services/outputs/google_tts_output.dart';
import 'package:streamkit_tts/services/outputs/mp3_player.dart';
import 'package:streamkit_tts/services/settings_controller.dart';
import 'package:streamkit_tts/services/settings_repository.dart';
import 'package:win32/win32.dart' as win32;

import 'demo.dart';

Element _find<T extends Widget>([bool Function(T)? matches]) {
  final found = <Element>[];
  void visit(Element element) {
    final widget = element.widget;
    if (widget is T && (matches == null || matches(widget))) found.add(element);
    element.visitChildren(visit);
  }

  visit(WidgetsBinding.instance.rootElement!);
  return found.single;
}

Future<void> main() async {
  final binding = WidgetsFlutterBinding.ensureInitialized();
  final profile = Directory('build/window-test')..createSync(recursive: true);
  final log = File('${profile.path}/test.log');
  void mark(String stage) =>
      log.writeAsStringSync('$stage\n', mode: FileMode.append, flush: true);
  FlutterError.onError = (details) {
    mark('ERROR ${details.exceptionAsString()}\n${details.stack}');
    FlutterError.presentError(details);
  };
  binding.platformDispatcher.onError = (error, stack) {
    mark('ERROR $error\n$stack');
    return true;
  };
  final repository = SettingsRepository(profile, profile);
  await repository.load();
  repository.update(sampleSettings());
  final controller = SettingsController(repository);
  final fixture = File('silence.mp3');
  final detector = await AppLanguageDetectionService.load();
  final player = await fixture.exists() ? Mp3Player.createAudioPlayer() : null;
  final startup = Stopwatch()..start();
  final warmUp = player?.playerStateStream
      .firstWhere(
        (state) => !state.playing && state.processingState == ProcessingState.completed,
      )
      .then((_) => startup.elapsed);
  final runtime = demoRuntime(
    controller,
    detector,
    output: player == null
        ? null
        : GoogleTtsOutput(
            Mp3Player(
              controller.watch(Settings.volume),
              player: player,
              temporaryDirectory: () async => profile.absolute,
            ),
            client: MockClient(
              (_) async => http.Response.bytes(await fixture.readAsBytes(), 200),
            ),
          ),
  );
  runReader(runtime);
  await binding.endOfFrame;
  if (warmUp != null) {
    final elapsed = await warmUp.timeout(const Duration(seconds: 5));
    mark('Windows decoder warmed and paused in ${elapsed.inMilliseconds} ms');
  }
  final readerHandle = appWindow.handle!;
  Future<void> resizeReader() async {
    final sizes = <Size>{};
    for (final size in const [
      Size(700, 634),
      Size(650, 370),
      Size(900, 601),
      Size(782, 422),
      Size(810, 515),
      Size(668, 383),
      initialWindowSize,
    ]) {
      appWindow.size = size;
      await Future<void>.delayed(const Duration(milliseconds: 70));
      await binding.endOfFrame;
      final view = View.of(_find<ReaderApp>());
      sizes.add(view.physicalSize);
    }
    if (sizes.length < 3) throw StateError('Reader did not resize');
    mark('Resized reader across ${sizes.length} sizes');
  }

  // Ask Flutter's Win32 view for its UI Automation root. This enables
  // the native accessibility bridge, including its AXTree consistency checks.
  final view = win32.GetWindow(readerHandle, win32.GET_WINDOW_CMD.GW_CHILD);
  if (view == 0) throw StateError('Missing native reader view');
  win32.SendMessage(view, win32.WM_GETOBJECT, 0, -25); // UiaRootObjectId
  await Future<void>.delayed(const Duration(milliseconds: 250));
  if (!binding.platformDispatcher.semanticsEnabled) throw StateError('Semantics disabled');
  mark('Native accessibility enabled');
  await resizeReader();
  _find<LanguagePickerScreen>();
  if (runtime.sources.running) throw StateError('Resumed a chat before language selection');
  final english = _find<SetupOption>((option) => option.locale == const Locale('en'));
  (english.widget as SetupOption).onPressed();
  await binding.endOfFrame;
  if (!runtime.sources.running || controller.get(Settings.appLanguage) != AppLanguage.en) {
    throw StateError('Reader did not start with selected language');
  }
  mark('Language selected before restoring saved chats');

  final home = _find<HomeScreen>();
  final readerView = View.of(home);
  final navigator = Navigator.of(home);

  Future<void> expectPage(Element screen) async {
    await binding.endOfFrame;
    final views = binding.platformDispatcher.views;
    if (views.length != 1 ||
        views.single != readerView ||
        View.of(screen) != readerView ||
        appWindow.handle != readerHandle ||
        Navigator.of(screen) != navigator ||
        ModalRoute.of(screen)?.isCurrent != true) {
      throw StateError('Expected ${screen.widget.runtimeType} in the original window');
    }
    if (!identical(screen.read<SettingsController>(), controller)) {
      throw StateError('A page replaced the preferences');
    }
  }

  Future<Element> openSettings() async {
    final size = readerView.physicalSize;
    (home.widget as HomeScreen).onSettings();
    await binding.endOfFrame;
    final editor = _find<SettingsScreen>();
    final route = ModalRoute.of(editor)!;
    while (route.offstage || !route.animation!.isCompleted) {
      await binding.endOfFrame;
    }
    await expectPage(editor);
    if (readerView.physicalSize != size) {
      throw StateError('Opening Settings resized the reader');
    }
    return editor;
  }

  Future<void> backToReader({bool resizeDuringExit = false}) async {
    final route = ModalRoute.of(_find<SettingsScreen>())!;
    await navigator.maybePop();
    if (resizeDuringExit) await resizeReader();
    await route.completed;
    await expectPage(home);
    if (navigator.canPop() || _find<HomeScreen>() != home) {
      throw StateError('Back did not restore the original reader');
    }
  }

  await expectPage(home);
  final tooltip = _find<Tooltip>((t) => t.message?.startsWith('Volume') ?? false);
  ((tooltip as StatefulElement).state as TooltipState).ensureTooltipVisible();
  await binding.endOfFrame;
  mark('Volume tooltip visible');
  await resizeReader();
  Tooltip.dismissAllToolTips();
  final button = (tooltip.widget as Tooltip).child! as OutlinedButton;
  button.onPressed!();
  await binding.endOfFrame;
  _find<VolumeFader>();
  mark('Volume fader open');
  await resizeReader();
  // Open Settings with the fader visible, just like using Ctrl+comma.
  final menu = MenuController.maybeOf(tooltip);
  if (menu == null) throw StateError('Missing speaker menu');
  if (!menu.isOpen) menu.open();
  await binding.endOfFrame;
  _find<VolumeFader>();
  // Wait for a real queue transition, independently of the machine's speed.
  final playing = Completer<void>();
  final firstClip = Stopwatch();
  void onSpeech() {
    if (runtime.speech.speaking && !playing.isCompleted) {
      firstClip.start();
      playing.complete();
    }
  }

  runtime.speech.addListener(onSpeech);
  await playing.future.timeout(const Duration(seconds: 18));
  runtime.speech.removeListener(onSpeech);

  Future<void> expectAudio() async {
    await player!.playerStateStream
        .firstWhere((state) => state.playing && state.processingState == ProcessingState.ready)
        .timeout(const Duration(seconds: 5));
    mark('Playing silent MP3');
  }

  if (player != null) {
    await expectAudio();
    mark('First clip ready and playing in ${firstClip.elapsedMilliseconds} ms');
  }
  mark('Playing offline chat');
  final editor = await openSettings();
  if (menu.isOpen) throw StateError('Volume menu stayed open behind Settings');
  if (player != null) {
    Settings.volume.set(controller, 0);
    await player.volumeStream.firstWhere((v) => v == 0).timeout(const Duration(seconds: 3));
  }
  Settings.themeMode.set(controller, AppThemeMode.light);
  await backToReader();
  if (runtime.sources.connectedCount != 2 || !runtime.speech.speaking) {
    throw StateError('Navigating interrupted chat');
  }
  mark('Playback continued in one window');
  final reopened = await openSettings();
  if (editor == reopened) throw StateError('Old Settings page still mounted');
  if (player != null) {
    await player.processingStateStream
        .firstWhere((state) => state == ProcessingState.completed)
        .timeout(const Duration(seconds: 5));
    if (firstClip.elapsed < const Duration(milliseconds: 1700)) {
      throw StateError('The two-second fixture ended early');
    }
    mark('First clip completed after ${firstClip.elapsedMilliseconds} ms');
    await expectAudio();
  }

  await resizeReader();
  await expectPage(reopened);
  // Leave the window inactive, then return focus to its Flutter child.
  win32.SetFocus(0);
  await Future<void>.delayed(const Duration(milliseconds: 120));
  if (win32.GetFocus() != 0) throw StateError('Reader reclaimed focus while inactive');
  win32.SetActiveWindow(readerHandle);
  win32.SetFocus(view);
  if (win32.GetFocus() != view) throw StateError('Reader could not regain focus');

  for (final (language, theme) in [
    (AppLanguage.id, AppThemeMode.dark),
    (AppLanguage.ja, AppThemeMode.light),
  ]) {
    controller.chooseAppLanguage(language);
    Settings.themeMode.set(controller, theme);
    await Future<void>.delayed(const Duration(milliseconds: 360));
    await binding.endOfFrame;
    final screen = _find<SettingsScreen>();
    final brightness = theme == AppThemeMode.dark ? Brightness.dark : Brightness.light;
    if (Localizations.localeOf(screen) != language.locale ||
        Theme.of(screen).brightness != brightness) {
      throw StateError('Settings has a stale theme or locale');
    }
    await backToReader(resizeDuringExit: language == AppLanguage.id);
    if (Localizations.localeOf(home) != language.locale ||
        Theme.of(home).brightness != brightness) {
      throw StateError('Reader has a stale theme or locale');
    }
    mark('Reader and Settings use ${language.name}, ${theme.name}');
    await openSettings();
  }
  // Close from Settings before the save debounce expires. The parent process
  // verifies exit status and reads back the saved value.
  Settings.volume.set(controller, 37);
  mark('Closing reader from Settings');
  appWindow.close();
}
