import 'dart:async';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:streamkit_tts/app/reader_runtime.dart';
import 'package:streamkit_tts/models/chat_target.dart';
import 'package:streamkit_tts/models/enums/message_source.dart';
import 'package:streamkit_tts/models/messages/chat_message.dart';
import 'package:streamkit_tts/models/messages/speech_request.dart';
import 'package:streamkit_tts/services/outputs/speech_output.dart';
import 'package:streamkit_tts/services/settings_controller.dart';
import 'package:streamkit_tts/services/settings_repository.dart';
import 'package:streamkit_tts/services/sources/source_manager.dart';
import 'package:streamkit_tts/services/sources/source_service.dart';
import 'package:streamkit_tts/services/speech/external_config.dart';
import 'package:streamkit_tts/services/speech/speech_pipeline.dart';
import 'package:streamkit_tts/services/speech/speech_queue.dart';
import 'package:streamkit_tts/services/version_check_service.dart';

const tw = MessageSource.twitch, yt = MessageSource.youtube;

class MemorySettings extends SettingsRepository {
  MemorySettings() : super(Directory.current, Directory.current);

  @override
  bool get readOnly => true;
}

class FakeChat extends SourceService {
  FakeChat(super.target, super.events);

  bool closed = false;
  @override
  void connect() {}

  @override
  void close() => closed = true;
}

class FakeOutput implements SpeechOutput {
  final work = <String, Completer<PreparedSpeech>>{};
  final played = <String>[];
  bool closed = false;

  @override
  Future<PreparedSpeech> prepare(SpeechRequest speech) =>
      (work[speech.text] = Completer()).future;

  void finish(ChatMessage message, {Future<void> Function()? play}) {
    final id = message.id;
    work[id]!.complete(() async {
      played.add(id);
      await play?.call();
    });
  }

  @override
  Future<void> close() async {
    closed = true;
  }
}

ChatMessage chat(
  MessageSource source,
  String id, {
  DateTime? sentAt,
  String username = 'test',
}) => ChatMessage(
  source: source,
  sentAt: sentAt ?? DateTime.utc(2026),
  id: id,
  username: username,
  userId: id,
  rawMessage: id,
);

/// Drives real session and queue code without sockets, disk writes or audio.
class ReaderFixture {
  ReaderFixture({VersionCheckService? updates, SettingsRepository? repository})
    : config = SettingsController(repository ?? MemorySettings()) {
    runtime = ReaderRuntime(
      settings: config,
      createSource: (target, events) => chats[target.source] = FakeChat(target, events),
      speech: queue,
      external: ExternalConfig(client: MockClient((_) async => http.Response('', 503))),
      updates: updates ?? VersionCheckService(config.repository.directory, key: ''),
    );
  }

  late final ReaderRuntime runtime;
  final SettingsController config;
  final chats = <MessageSource, FakeChat>{};
  final speech = FakeOutput();
  late final queue = SpeechQueue(
    pipeline: SpeechPipeline(settings: () => config.current, middleware: const []),
    output: speech,
  );
  SourceManager get manager => runtime.sources;

  FakeChat start(MessageSource source, String value) {
    final channel = ChatTarget.channel(source, value);
    manager.start(channel ?? ChatTarget.video(value)!);
    return chats[source]!;
  }

  void dispose() => runtime.dispose();
}
