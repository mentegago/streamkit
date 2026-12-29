import 'dart:async';

import '../../models/app_settings.dart';
import '../../models/messages/chat_message.dart';
import '../../models/messages/speech_request.dart';
import '../middlewares/middleware.dart';

/// Runs the supplied steps in order. Synchronous skips stay synchronous so
/// blocked messages never take a queue slot or evict a waiting message.
class SpeechPipeline {
  SpeechPipeline({required this.settings, required Iterable<Middleware> middleware})
    : _middleware = List.unmodifiable(middleware);

  final AppSettings Function() settings;
  final List<Middleware> _middleware;

  /// The queue can withdraw a message while a step waits for I/O. Check that
  /// it still wants the result before resuming any downstream work.
  FutureOr<SpeechRequest?> process(ChatMessage chat, {bool Function()? canResume}) {
    final context = SpeechContext(chat, settings());
    var index = 0;

    FutureOr<SpeechRequest?> advance(MiddlewareResult result) {
      while (result == MiddlewareResult.next && index < _middleware.length) {
        final step = _middleware[index++](context);
        if (step is Future<MiddlewareResult>) {
          return step.then<SpeechRequest?>((action) {
            if (canResume != null && !canResume()) return null;
            return advance(action);
          });
        }
        result = step;
      }
      if (result == MiddlewareResult.skip) return null;
      return (text: context.text, language: context.speechLanguage);
    }

    return advance(MiddlewareResult.next);
  }
}
