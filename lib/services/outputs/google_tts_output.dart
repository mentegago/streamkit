import 'package:uuid/uuid.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:path/path.dart' as p;
import 'dart:io';
import 'dart:math';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:just_audio/just_audio.dart';
import 'package:streamkit_tts/models/config_model.dart';
import 'package:streamkit_tts/models/enums/languages_enum.dart';
import 'package:streamkit_tts/models/messages/message.dart';
import 'package:streamkit_tts/models/messages/prepared_message.dart';
import 'package:streamkit_tts/services/outputs/output_service.dart';

class GoogleTtsOutputPreparedMessage extends PreparedMessage {
  final File audioFile;
  GoogleTtsOutputPreparedMessage(
      {required this.audioFile, required super.message});
}

class GoogleTtsOutput implements OutputService {
  // On Windows the initial session activation can lose the first play
  // request after the native player has already reported ready.
  final AudioPlayer _audioPlayer = AudioPlayer(
    handleAudioSessionActivation: !Platform.isWindows,
  );
  late final Future<void> _warmUp;
  final _tempAudioDir = getTemporaryDirectory().then((dir) =>
      Directory(p.join(dir.path, 'StreamKit')).create(recursive: true));

  final _maxMessageLength = 120; // Important for Google TTS limit.
  final _audioPrepareTimeout = const Duration(seconds: 10);

  GoogleTtsOutput({required Config config}) {
    config
        .watch(Settings.volume)
        .listen((volume) => _audioPlayer.setVolume(volume / 100));
    // Start the Windows MP3 decoder and audio device before chat arrives.
    _warmUp =
        Platform.isWindows ? warmUpAudio(_audioPlayer) : Future<void>.value();
  }
  @override
  Future<PreparedMessage> prepareMessage(Message message) async {
    try {
      final String langCode = (message.language ?? Language.english).google;
      final String text = Uri.encodeComponent(
        message.suggestedSpeechMessage.substring(
          0,
          min(
            message.suggestedSpeechMessage.length,
            _maxMessageLength,
          ),
        ),
      );
      final String url =
          'https://translate.google.com/translate_tts?ie=UTF-8&client=tw-ob&tl=$langCode&q=$text';

      final response = await http.get(
        Uri.parse(url),
        headers: {
          'User-Agent': 'Mozilla/5.0', // Google requires a user-agent header
        },
      ).timeout(
        _audioPrepareTimeout,
        onTimeout: () => http.Response("", 500),
      );

      if (response.statusCode == 200) {
        // Get the temporary directory
        final tempDir = await _tempAudioDir;
        final file = File(p.join(tempDir.path, '${const Uuid().v4()}.mp3'));

        // Write the audio data to the file
        await file.writeAsBytes(response.bodyBytes);

        return GoogleTtsOutputPreparedMessage(
          audioFile: file,
          message: message,
        );
      } else {
        throw 'Failed to download audio: ${response.statusCode}';
      }
    } catch (e) {
      throw 'Failed to prepare audio: $e';
    }
  }

  @override
  Future<void> playMessage(PreparedMessage preparedMessage) async {
    try {
      if (preparedMessage is! GoogleTtsOutputPreparedMessage) {
        return;
      }
      final file = preparedMessage.audioFile;

      if (!await file.exists()) {
        throw Exception('Audio file does not exist.');
      }

      await _warmUp;
      await playAudioFile(_audioPlayer, file.path);

      // Delete the audio file after playback
      await cancelPreparedMessage(preparedMessage);
    } catch (e) {
      throw 'Error in playAudio: $e';
    }
  }

  @override
  Future<void> cancelPreparedMessage(PreparedMessage preparedMessage) async {
    if (preparedMessage is! GoogleTtsOutputPreparedMessage) {
      return;
    }
    try {
      await preparedMessage.audioFile.delete();
    } catch (_) {}
  }
}

@visibleForTesting
Future<void> warmUpAudio(AudioPlayer player) async {
  try {
    await playAudioFile(player, 'assets/silence.mp3', warmUp: true);
  } catch (_) {
    // A missing device at launch must not prevent subsequent chat playback.
  }
}

@visibleForTesting
Future<void> playAudioFile(AudioPlayer player, String path,
    {bool warmUp = false}) async {
  final timeout = Duration(seconds: warmUp ? 5 : 30);

  try {
    final load = warmUp ? player.setAsset(path) : player.setFilePath(path);
    await load.timeout(timeout);
    // Windows can acknowledge loading while the native player is still idle.
    final states = player.processingStateStream.timeout(timeout);
    await states.firstWhere((state) => state == ProcessingState.ready);
    await player.play().timeout(timeout);
    // play() can return immediately. just_audio replays the latest state
    // even when a short clip completed before play() returned.
    await states.firstWhere((state) => state == ProcessingState.completed);
    // Keep the initialized native player for the first real message.
    if (warmUp) await player.pause();
  } catch (_) {
    await player.stop();
    rethrow;
  }
  if (!warmUp) await player.stop();
}
