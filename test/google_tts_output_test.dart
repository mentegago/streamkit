import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:just_audio/just_audio.dart';
import 'package:streamkit_tts/models/enums/languages_enum.dart';
import 'package:streamkit_tts/services/outputs/google_tts_output.dart';
import 'package:streamkit_tts/services/outputs/mp3_player.dart';

class _Player extends Fake implements AudioPlayer {
  final volumes = <double>[];
  final events = <String>[];
  late File audio;
  bool fail = false;
  final started = Completer<void>();
  final finished = Completer<ProcessingState>();
  bool autoComplete = true;
  List<int>? playedBytes;

  @override
  Future<void> setVolume(double volume) async => volumes.add(volume);

  @override
  Future<Duration?> setFilePath(
    String filePath, {
    Duration? initialPosition,
    bool preload = true,
    dynamic tag,
  }) async {
    audio = File(filePath);
    events.add('load');
    return null;
  }

  @override
  Future<void> play() async {
    events.add('play');
    playedBytes = await audio.readAsBytes();
    started.complete();
    if (autoComplete) finished.complete(ProcessingState.completed);
    if (fail) throw StateError('No playback device');
  }

  @override
  Stream<ProcessingState> get processingStateStream async* {
    yield ProcessingState.ready;
    yield await finished.future;
  }

  @override
  Future<void> stop() async {
    events.add('stop');
    if (!finished.isCompleted) finished.complete(ProcessingState.idle);
  }

  @override
  Future<void> dispose() async => events.add('dispose');
}

void main() {
  late Directory temp;
  late StreamController<double> volume;
  late _Player player;
  late GoogleTtsOutput output;
  late http.Request request;
  late http.Response response;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('streamkit-speech-');
    volume = StreamController(sync: true);
    player = _Player();
    response = http.Response.bytes([1, 2, 3], 200);
    output = GoogleTtsOutput(
      Mp3Player(
        volume.stream,
        player: player,
        warmUp: false,
        temporaryDirectory: () async => temp,
      ),
      client: MockClient((received) async {
        request = received;
        return response;
      }),
    );
  });

  tearDown(() async {
    await output.close();
    expect(volume.hasListener, isFalse);
    expect(player.events.last, 'dispose');
    await volume.close();
    await temp.delete(recursive: true);
  });

  test('encodes speech, keeps Unicode intact and releases the file after playback', () async {
    volume
      ..add(72)
      ..add(0);
    expect(player.volumes, [0.72, 0]);
    final prefix = 'あ&? ${'x' * 115}';
    final audio = await output.prepare((text: '$prefix🎤end', language: Language.japanese));
    expect(request.url.scheme, 'https');
    expect(request.url.host, 'translate.google.com');
    expect(request.url.queryParameters['tl'], 'ja');
    expect(request.url.queryParameters['q'], '$prefix🎤');
    expect(await temp.list().toList(), isEmpty);
    await audio();
    expect(player.events, ['load', 'play', 'stop']);
    expect(player.playedBytes, [1, 2, 3]);
    expect(await player.audio.exists(), isFalse);
  });

  test('an unavailable provider never leaves a file on disk', () async {
    for (final bad in [http.Response('unavailable', 503), http.Response('', 200)]) {
      response = bad;
      await expectLater(
        output.prepare((text: 'hello', language: Language.english)),
        throwsA(isA<HttpException>()),
      );
    }
    expect(await temp.list().toList(), isEmpty);
    expect(player.events, isEmpty);
  });

  test('failed playback stops the player and allows cleanup', () async {
    player.fail = true;
    final prepared = await output.prepare((text: 'hello', language: Language.english));
    await expectLater(prepared(), throwsStateError);
    expect(player.events.last, 'stop');
    expect(await player.audio.exists(), isFalse);
  });

  test('closing while speech is active stops the device before deleting its file', () async {
    player.autoComplete = false;
    final play = await output.prepare((text: 'hello', language: Language.english));
    final done = play();
    await player.started.future;
    expect(await player.audio.exists(), isTrue);
    await output.close();
    await done;
    expect(player.events, ['load', 'play', 'stop', 'dispose']);
    expect(await player.audio.exists(), isFalse);
    await play();
    expect(player.events, ['load', 'play', 'stop', 'dispose']);
  });
}
