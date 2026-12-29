import '../../models/messages/speech_request.dart';

/// A deferred playback command. Preparation may run in parallel and the queue
/// can drop this command at any time. Acquire and release resources in play.
typedef PreparedSpeech = Future<void> Function();

abstract interface class SpeechOutput {
  Future<PreparedSpeech> prepare(SpeechRequest speech);

  /// Interrupt active playback and stop accepting work.
  Future<void> close();
}
