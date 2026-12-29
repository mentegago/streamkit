// flutter run -d windows -t tool/demo.dart
// Keep all simulated services out of the production import graph.
import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:streamkit_tts/app/reader_runtime.dart';
import 'package:streamkit_tts/app/streamkit_app.dart';
import 'package:streamkit_tts/models/chat_target.dart';
import 'package:streamkit_tts/models/enums/message_source.dart';
import 'package:streamkit_tts/models/messages/chat_message.dart';
import 'package:streamkit_tts/models/messages/speech_request.dart';
import 'package:streamkit_tts/services/language_detection_service.dart';
import 'package:streamkit_tts/services/middlewares/reader_middleware.dart';
import 'package:streamkit_tts/services/outputs/speech_output.dart';
import 'package:streamkit_tts/services/settings_controller.dart';
import 'package:streamkit_tts/services/settings_repository.dart';
import 'package:streamkit_tts/services/sources/source_service.dart';
import 'package:streamkit_tts/services/speech/external_config.dart';
import 'package:streamkit_tts/services/speech/speech_pipeline.dart';
import 'package:streamkit_tts/services/speech/speech_queue.dart';
import 'package:streamkit_tts/services/version_check_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final directory = Directory('build/demo-profile');
  final repository = SettingsRepository(directory, directory);
  await repository.load();
  if (!await repository.primary.exists()) repository.update(sampleSettings());
  runReader(
    demoRuntime(SettingsController(repository), await AppLanguageDetectionService.load()),
  );
}

AppSettings sampleSettings() => AppSettings.fromJson('''
{
  "schemaVersion": 2,
  "speech": {"volume": 72},
  "sources": {
    "twitch": {"configured": true, "channel": "streamkit_demo"},
    "youtube": {"configured": true, "channel": "@streamkitdemo"}
  },
  "session": {"twitchWasRunning": true, "youtubeWasRunning": true}
}
''');

ReaderRuntime demoRuntime(
  SettingsController settings,
  LanguageDetectionService detector, {
  SpeechOutput? output,
}) {
  final external = ExternalConfig(client: MockClient((_) async => http.Response('', 404)));
  final pipeline = SpeechPipeline(
    settings: () => settings.current,
    middleware: readerMiddleware(
      detector: detector,
      external: external,
      songLookup: (_) async => 'Demo song',
    ),
  );
  return ReaderRuntime(
    settings: settings,
    createSource: _DemoChat.new,
    speech: SpeechQueue(pipeline: pipeline, output: output ?? _SilentOutput()),
    external: external,
    updates: VersionCheckService(settings.repository.directory, key: ''),
  );
}

class _DemoChat extends SourceService {
  _DemoChat(super.target, super.events);
  Timer? _timer;

  @override
  void connect() {
    final source = target.source;
    final twitch = source == MessageSource.twitch;
    _timer = Timer(Duration(milliseconds: twitch ? 500 : 1500), () {
      events.onResolved?.call(ChatTarget.video('12345678901')!);
      events.connected();
      events.onMetadata?.call((
        channel: target.value,
        title: twitch ? 'Offline demo · chat picks the next song' : 'Offline demo · リクエスト受付中',
        isLive: true,
      ));
      _timer = Timer.periodic(const Duration(seconds: 7), (timer) {
        events.message(
          ChatMessage(
            source: source,
            sentAt: DateTime.now().toUtc(),
            id: '${source.name}-${timer.tick}',
            username: twitch ? 'listener' : 'Hana',
            userId: 'sample_user',
            rawMessage: twitch ? 'Hello stream!' : 'こんにちは',
          ),
        );
      });
    });
  }

  @override
  void close() => _timer?.cancel();
}

class _SilentOutput implements SpeechOutput {
  Timer? _timer;
  Completer<void>? _playback;

  @override
  Future<PreparedSpeech> prepare(SpeechRequest speech) async => () {
    final done = _playback = Completer<void>();
    _timer = Timer(const Duration(seconds: 2), done.complete);
    return done.future;
  };

  @override
  Future<void> close() async {
    _timer?.cancel();
    if (_playback?.isCompleted == false) _playback!.complete();
  }
}
