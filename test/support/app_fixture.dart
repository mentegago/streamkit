import 'package:flutter/material.dart';
import 'package:streamkit_tts/app/streamkit_app.dart';
import 'package:streamkit_tts/design/streamkit_theme.dart';
import 'package:streamkit_tts/l10n/l10n.dart';
import 'package:streamkit_tts/models/enums/app_language.dart';
import 'package:streamkit_tts/services/settings_files.dart';

import 'reader_fixture.dart';

extension AppFixture on ReaderFixture {
  Widget app({
    Widget? child,
    SettingsFiles? files,
    VoidCallback? onClose,
    VoidCallback? onRestart,
    ValueChanged<AppLanguage>? onChooseLanguage,
  }) => ReaderScope(
    runtime: runtime,
    files: files,
    child: child == null
        ? ReaderApp(
            onClose: onClose ?? () {},
            onRestart: onRestart ?? () {},
            onChooseLanguage: onChooseLanguage,
          )
        : MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            theme: StreamKitTheme.dark,
            home: Scaffold(body: child),
          ),
  );
}
