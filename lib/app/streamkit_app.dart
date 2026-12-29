import 'dart:ui' show AppExitResponse;

import 'package:bitsdojo_window/bitsdojo_window.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app_brand.dart';
import '../design/settings_transition.dart';
import '../design/streamkit_theme.dart';
import '../l10n/l10n.dart';
import '../models/enums/app_theme_mode.dart';
import '../screens/home/home.dart';
import '../screens/settings/settings.dart';
import '../screens/setup/language_picker.dart';
import '../screens/shared/settings_binding.dart';
import '../services/settings_files.dart';
import 'desktop_frame.dart';
import 'reader_runtime.dart';

const initialWindowSize = Size(960, 592);
const minimumWindowSize = Size(640, 360);

/// Show the native desktop window once Flutter and the runtime are ready.
void runReader(ReaderRuntime runtime) {
  runApp(StreamKitApp(runtime: runtime));
  doWhenWindowReady(() {
    appWindow
      ..minSize = minimumWindowSize
      ..size = initialWindowSize
      ..alignment = Alignment.center
      ..show();
  });
}

class StreamKitApp extends StatefulWidget {
  const StreamKitApp({super.key, required this.runtime});

  final ReaderRuntime runtime;

  @override
  State<StreamKitApp> createState() => _StreamKitAppState();
}

class _StreamKitAppState extends State<StreamKitApp> {
  static const _readerClose = 'streamkit/reader/close';
  late final AppLifecycleListener _lifecycle;
  bool _closing = false;
  late bool _choosingLanguage;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onExitRequested: () async {
        await _shutdown();
        return AppExitResponse.exit;
      },
    );
    // Windows can close the reader during playback without an exit request.
    // Hold the native close until pending preferences and audio have finished.
    WidgetsBinding.instance.defaultBinaryMessenger.setMessageHandler(_readerClose, (_) async {
      await _shutdown();
      return null;
    });
    _choosingLanguage = widget.runtime.settings.needsAppLanguage;
    if (!_choosingLanguage) widget.runtime.start();
  }

  void _chooseLanguage(AppLanguage language) {
    if (_closing || !_choosingLanguage) return;
    widget.runtime.settings.chooseAppLanguage(language);
    setState(() => _choosingLanguage = false);
    widget.runtime.start();
  }

  Future<void> _shutdown({bool restart = false}) {
    _closing = true;
    return widget.runtime.shutdown(restart: restart);
  }

  Future<void> _close({bool restart = false}) async {
    await _shutdown(restart: restart);
    appWindow.close();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.defaultBinaryMessenger.setMessageHandler(_readerClose, null);
    _lifecycle.dispose();
    widget.runtime.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ReaderScope(
    runtime: widget.runtime,
    child: WindowBorder(
      color: Colors.transparent,
      child: ReaderApp(
        onClose: _close,
        onRestart: () => _close(restart: true),
        onChooseLanguage: _choosingLanguage ? _chooseLanguage : null,
      ),
    ),
  );
}

/// Exposes a single runtime to all routes. Its owner controls disposal.
class ReaderScope extends StatelessWidget {
  const ReaderScope({super.key, required this.runtime, required this.child, this.files});

  final ReaderRuntime runtime;
  final Widget child;
  final SettingsFiles? files;

  @override
  Widget build(BuildContext context) => MultiProvider(
    providers: [
      ListenableProvider.value(value: runtime.settings),
      ChangeNotifierProvider.value(value: runtime.sources),
      ChangeNotifierProvider.value(value: runtime.speech),
      ChangeNotifierProvider.value(value: runtime.updates),
      Provider.value(value: files ?? SettingsFiles(runtime.settings.repository)),
    ],
    child: child,
  );
}

/// A platform-independent entry point for previews and full navigation tests.
class ReaderApp extends StatelessWidget {
  const ReaderApp({
    super.key,
    required this.onClose,
    required this.onRestart,
    this.onChooseLanguage,
  });

  final VoidCallback onClose;
  final VoidCallback onRestart;
  final ValueChanged<AppLanguage>? onChooseLanguage;

  static void _openSettings(BuildContext context) {
    // Ignore repeat activations while a dialog or Settings covers the reader.
    if (ModalRoute.isCurrentOf(context) != true) return;
    Navigator.of(context).push(
      SettingsRoute(
        reduceMotion: MediaQuery.disableAnimationsOf(context),
        child: const SettingsScreen(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final mode = context.watchSetting(Settings.themeMode);
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      locale: context.watchSetting(Settings.appLanguage).locale,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      title: AppBrand.name,
      theme: StreamKitTheme.light,
      darkTheme: StreamKitTheme.dark,
      themeMode: mode == AppThemeMode.dark ? ThemeMode.dark : ThemeMode.light,
      builder: (context, navigator) => DesktopFrame(onClose: onClose, child: navigator!),
      home: switch (onChooseLanguage) {
        final choose? => LanguagePickerScreen(onSelected: choose),
        null => Builder(
          builder: (context) =>
              HomeScreen(onRestart: onRestart, onSettings: () => _openSettings(context)),
        ),
      },
    );
  }
}
