import 'dart:io';

import 'package:http/http.dart' as http;

import '../../models/messages/speech_request.dart';
import 'mp3_player.dart';
import 'speech_output.dart';

class GoogleTtsOutput implements SpeechOutput {
  GoogleTtsOutput(this._player, {http.Client? client}) : _client = client ?? http.Client();

  final Mp3Player _player;
  final http.Client _client;

  @override
  Future<PreparedSpeech> prepare(SpeechRequest speech) async {
    final url = Uri.https('translate.google.com', '/translate_tts', {
      'ie': 'UTF-8',
      'client': 'tw-ob',
      'tl': speech.language.google,
      // Do not split a surrogate pair at the provider's length limit.
      'q': String.fromCharCodes(speech.text.runes.take(120)),
    });
    final response = await _client
        .get(url, headers: {'User-Agent': 'Mozilla/5.0'})
        .timeout(const Duration(seconds: 10));
    if (response.statusCode != 200 || response.bodyBytes.isEmpty) {
      throw HttpException('Speech provider returned ${response.statusCode}');
    }
    final bytes = response.bodyBytes;
    return () => _player.play(bytes);
  }

  @override
  Future<void> close() {
    _client.close();
    return _player.close();
  }
}
