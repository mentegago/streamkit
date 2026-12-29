import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../models/enums/message_source.dart';
import '../services/language_detection_service.dart';
import '../services/middlewares/reader_middleware.dart';
import '../services/outputs/google_tts_output.dart';
import '../services/outputs/mp3_player.dart';
import '../services/settings_controller.dart';
import '../services/settings_repository.dart';
import '../services/sources/source_manager.dart';
import '../services/sources/source_service.dart';
import '../services/sources/twitch_chat_source.dart';
import '../services/sources/youtube_chat_source.dart';
import '../services/speech/external_config.dart';
import '../services/speech/speech_pipeline.dart';
import '../services/speech/speech_queue.dart';
import '../services/version_check_service.dart';

/// The composition root owns the services it supplies to the widget tree.
/// Opening or rebuilding a screen must never start a second chat session.
class ReaderRuntime {
  ReaderRuntime({
    required this.settings,
    required SourceFactory createSource,
    required this.speech,
    required this.updates,
    required this.external,
  }) : sources = SourceManager(
         settings,
         create: createSource,
         onMessage: speech.enqueue,
         clearPending: speech.clearPending,
       );

  final SettingsController settings;
  final SourceManager sources;
  final SpeechQueue speech;
  final VersionCheckService updates;
  final ExternalConfig external;
  bool _started = false;
  Future<void>? _shutdown;

  static Future<ReaderRuntime> load() async {
    final documents = await getApplicationDocumentsDirectory();
    final repository = SettingsRepository(
      await getApplicationSupportDirectory(),
      Directory(p.join(documents.path, 'Mentega StreamKit', 'Chat Reader')),
    );
    await repository.load();
    final settings = SettingsController(repository);
    final external = ExternalConfig();
    final pipeline = SpeechPipeline(
      settings: () => settings.current,
      middleware: readerMiddleware(
        detector: await AppLanguageDetectionService.load(),
        external: external,
      ),
    );
    final speech = SpeechQueue(
      pipeline: pipeline,
      output: GoogleTtsOutput(Mp3Player(settings.watch(Settings.volume))),
    );
    return ReaderRuntime(
      settings: settings,
      external: external,
      createSource: (target, events) => switch (target.source) {
        MessageSource.twitch => TwitchChatSource(target, events),
        MessageSource.youtube => YouTubeChatSource(target, events),
      },
      speech: speech,
      updates: VersionCheckService(repository.directory),
    );
  }

  void start() {
    if (_started || _shutdown != null) return;
    _started = true;
    unawaited(external.load());
    unawaited(updates.start());
    sources.resume();
  }

  /// The native close button, OS exit and updater may race. Claim the shutdown
  /// once and keep session flags so the next launch can resume the same chats.
  Future<void> shutdown({bool restart = false}) => _shutdown ??= Future.microtask(() async {
    sources.disconnect();
    external.close();
    await Future.wait([
      settings.repository.flush(),
      _closeSpeech(),
      updates.onExit(restart: restart),
    ]);
  });

  Future<void> _closeSpeech() async {
    try {
      await speech.close().timeout(const Duration(seconds: 3));
    } catch (error) {
      debugPrint('Audio shutdown failed (${error.runtimeType})');
    }
  }

  void dispose() {
    sources.dispose();
    speech.dispose();
    if (_shutdown == null) external.close();
    updates.dispose();
    settings.dispose();
  }
}
