import 'dart:async';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'dart:ui' show AppExitResponse;
import 'services/settings_repository.dart';
import 'services/sources/source_manager.dart';
import 'screens/chat/chat_window.dart';

import 'dart:io';
import 'package:bitsdojo_window/bitsdojo_window.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:streamkit_tts/models/config_model.dart';
import 'package:streamkit_tts/models/enums/app_theme_mode.dart';
import 'package:streamkit_tts/screens/home/home.dart';
import 'package:streamkit_tts/screens/settings/beat_saber_settings.dart';
import 'package:streamkit_tts/screens/settings/settings.dart';
import 'package:streamkit_tts/screens/settings/replace_strings_settings.dart';
import 'package:streamkit_tts/screens/settings/user_filter_settings.dart';
import 'package:streamkit_tts/screens/settings/word_filter_settings.dart';
import 'package:streamkit_tts/services/middlewares/word_filter_middleware.dart';
import 'package:streamkit_tts/services/composers/app_composer_service.dart';
import 'package:streamkit_tts/services/language_detection_service.dart';
import 'package:streamkit_tts/services/middlewares/bsr_middleware.dart';
import 'package:streamkit_tts/services/middlewares/dev_commands_middleware.dart';
import 'package:streamkit_tts/services/middlewares/forced_language_middleware.dart';
import 'package:streamkit_tts/services/middlewares/language_middleware.dart';
import 'package:streamkit_tts/services/middlewares/message_cleanup_middleware.dart';
import 'package:streamkit_tts/services/middlewares/name_fix_middleware.dart';
import 'package:streamkit_tts/services/middlewares/pachify_middleware.dart';
import 'package:streamkit_tts/services/middlewares/read_username_middleware.dart';
import 'package:streamkit_tts/services/middlewares/remove_emotes_middleware.dart';
import 'package:streamkit_tts/services/middlewares/remove_urls_middleware.dart';
import 'package:streamkit_tts/services/middlewares/replace_strings_middleware.dart';
import 'package:streamkit_tts/services/middlewares/skip_empty_middleware.dart';
import 'package:streamkit_tts/services/middlewares/skip_exclamation_middleware.dart';
import 'package:streamkit_tts/services/middlewares/user_filter_middleware.dart';
import 'package:streamkit_tts/services/middlewares/word_fix_middleware.dart';
import 'package:streamkit_tts/services/outputs/google_tts_output.dart';
import 'package:streamkit_tts/services/server_service.dart';
import 'package:streamkit_tts/services/version_check_service.dart';
import 'package:streamkit_tts/utils/external_config_util.dart';
import 'package:streamkit_tts/utils/misc_tts_util.dart';
import 'package:streamkit_tts/utils/theme_extensions.dart';

bool trakteerFeatureFlag = false;

void main() async {
  enableChatWindowing();
  WidgetsFlutterBinding.ensureInitialized();

  final externalConfigUtil = ExternalConfig();
  final documents = await getApplicationDocumentsDirectory();

  final repository = SettingsRepository(await getApplicationSupportDirectory(),
      Directory(p.join(documents.path, 'Mentega StreamKit', 'Chat Reader')));
  await repository.load();
  final config = Config(repository);
  final sources = SourceManager(config);
  final versionCheckService = VersionCheckService(config);
  AppLifecycleListener(onExitRequested: () async {
    await versionCheckService.onExit();
    return AppExitResponse.exit;
  });
  final languageDetectionService = await AppLanguageDetectionService.load();

  unawaited(versionCheckService.start());

  final serverService = ServerService(baseUrl: "https://streamkit-api.nnt.gg");

  AppComposerService(
    sources: sources,
    middlewares: [
      // Filter and command handler middlewares
      DevCommandsMiddleware(externalConfigUtil),
      UserFilterMiddleware(config: config),
      WordFilterMiddleware(config: config),
      BsrMiddleware(config: config),
      SkipExclamationMiddleware(config: config),

      // Message clean-up middlewares
      RemoveEmotesMiddleware(config: config),
      RemoveUrlsMiddleware(config: config),
      ReplaceStringsMiddleware(config: config),

      ForcedLanguageMiddleware(),
      PachifyMiddleware(
        externalConfig: externalConfigUtil,
        miscTtsUtil: MiscTts(),
      ),
      LanguageMiddleware(
        config: config,
        languageDetectionService: languageDetectionService,
      ),
      SkipEmptyMiddleware(config: config),
      ReadUsernameMiddleware(config: config),
      NameFixMiddleware(externalConfig: externalConfigUtil),
      WordFixMiddleware(externalConfig: externalConfigUtil),
      MessageCleanupMiddleware(config: config),
    ],
    outputService: GoogleTtsOutput(config: config),
  );

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: config),
        ChangeNotifierProvider.value(value: sources),
        ChangeNotifierProvider.value(value: sources.history),
        ChangeNotifierProvider.value(value: sources.betterTtv),
        ChangeNotifierProvider(create: (_) => versionCheckService),
        Provider(create: (_) => serverService),
      ],
      child: const MyApp(),
    ),
  );

  doWhenWindowReady(() {
    const initialSize = Size(800, 600);
    appWindow.minSize = initialSize;
    appWindow.size = initialSize;
    appWindow.alignment = Alignment.center;
    appWindow.show();
  });
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  // This widget is the root of your application.
  @override
  Widget build(BuildContext context) {
    final themeMode = context.select(
      (Config config) => config.get(Settings.themeMode),
    );

    final baseTheme = ThemeData(
      colorScheme: ColorScheme.fromSeed(
        seedColor: const Color.fromARGB(255, 170, 42, 255),
        brightness: Brightness.light,
        surfaceContainerHighest: Colors.white,
        surfaceContainerLow: Colors.white,
      ),
      useMaterial3: true,
      extensions: const [CustomColors.light],
    );
    final darkTheme = ThemeData(
      colorScheme: ColorScheme.fromSeed(
        seedColor: const Color.fromARGB(255, 170, 42, 255),
        brightness: Brightness.dark,
      ),
      useMaterial3: true,
      extensions: const [CustomColors.dark],
    );

    return WindowBorder(
      color: baseTheme.primaryColor,
      child: MaterialApp(
        title: 'StreamKit Chat Reader',
        theme: baseTheme.copyWith(
          iconTheme: baseTheme.iconTheme.copyWith(
            size: 24,
            color: baseTheme.colorScheme.onSurface,
          ),
        ),
        darkTheme: darkTheme.copyWith(
          iconTheme: darkTheme.iconTheme.copyWith(
            size: 24,
            color: darkTheme.colorScheme.onSurface,
          ),
        ),
        themeMode:
            themeMode == AppThemeMode.dark ? ThemeMode.dark : ThemeMode.light,
        builder: (context, child) {
          final failed =
              context.select<Config, bool>((c) => c.repository.failed);
          return Column(children: [
            if (failed)
              Material(
                  child: ListTile(
                      title: const Text(
                          'Changes are active but could not be saved.'),
                      trailing: TextButton(
                          onPressed: () =>
                              context.read<Config>().repository.flush(),
                          child: const Text('Retry')))),
            Expanded(child: child!)
          ]);
        },
        initialRoute: '/',
        routes: {
          '/': (context) => const HomeScreen(),
          '/settings/beat_saber': (context) => const BeatSaberSettingsScreen(),
          '/settings': (context) => const SettingsScreen(),
          '/settings/user_filter': (context) =>
              const UserFilterSettingsScreen(),
          '/settings/replace_strings': (context) =>
              const ReplaceStringsSettingsScreen(),
          '/settings/word_filter': (context) =>
              const WordFilterSettingsScreen(),
        },
        debugShowCheckedModeBanner: false,
      ),
    );
  }
}
