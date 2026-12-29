import 'dart:async';

import '../../models/app_settings.dart';
import '../../models/enums/languages_enum.dart';
import '../../models/messages/chat_message.dart';

/// A regular Dart function, method or closure can be a middleware. Only a step
/// that actually needs to wait should return a Future.
typedef Middleware = FutureOr<MiddlewareResult> Function(SpeechContext context);

enum MiddlewareResult {
  /// Continue with the next step, or speak the draft at the end of the chain.
  next,

  /// Discard this message without preparing audio.
  skip,

  /// Send the draft to the output in queue order, bypassing the remaining rules.
  finish,
}

/// Each pipeline invocation owns one draft, even if two chats are processed
/// concurrently. Keep per-message state here and await any asynchronous edits.
final class SpeechContext {
  SpeechContext(this.chat, this.settings) : text = chat.rawMessage;

  final ChatMessage chat;
  final AppSettings settings;

  String text;
  Language? language;

  /// A chain may omit language detection or finish before reaching it.
  Language get speechLanguage => language ?? Language.english;
}
