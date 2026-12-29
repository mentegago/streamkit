import 'dart:math';

import 'package:collection/collection.dart';

import '../../models/app_settings.dart';
import '../../models/enums/languages_enum.dart';
import '../../models/enums/message_source.dart';
import '../../utils/literal_pattern.dart';
import 'middleware.dart';

final _urls = RegExp(r'(?:https?://|www\.)\S+', caseSensitive: false);

/// Remove emotes from the end first so earlier offsets stay valid.
MiddlewareResult removeEmotes(SpeechContext context) {
  final settings = context.settings;
  if (!settings.get(Settings.ignoreEmotes)) return MiddlewareResult.next;
  final chat = context.chat;
  var text = context.text;
  for (final emote in chat.emotePositions.sortedBy<num>((e) => -e.startPosition)) {
    final start = emote.startPosition;
    if (start < 0 || start >= text.length || emote.endPosition < start) continue;
    text = text.replaceRange(start, min(emote.endPosition + 1, text.length), '');
  }
  if (chat.source == MessageSource.twitch && settings.get(Settings.ignoreBttvEmotes)) {
    for (final emote in chat.emoteList) {
      if (!text.contains(emote)) continue;
      text = text.replaceAll(literalPattern(emote, wholeWord: true), '');
    }
  }
  context.text = text.trim();
  return MiddlewareResult.next;
}

MiddlewareResult removeUrls(SpeechContext context) {
  if (context.settings.get(Settings.ignoreUrls)) {
    context.text = context.text.replaceAll(_urls, '');
  }
  return MiddlewareResult.next;
}

MiddlewareResult replaceStrings(SpeechContext context) {
  for (final rule in context.settings.get(Settings.replaceStringRules)) {
    context.text = rule.apply(context.text);
  }
  return MiddlewareResult.next;
}

MiddlewareResult cleanSpeech(SpeechContext context) {
  context.text = context.text.replaceAll(RegExp(r'[~_-]'), ' ').trim();
  if (context.settings.get(Settings.disableAKeongFilter)) return MiddlewareResult.next;
  final at = switch (context.speechLanguage) {
    Language.indonesian => 'et',
    Language.japanese => 'アット',
    _ => null,
  };
  if (at != null) {
    context.text = context.text.replaceAllMapped(
      RegExp(r'(?<=^|\s)@+(?=\s|$)'),
      (match) => List.filled(match[0]!.length, at).join(' '),
    );
  }
  return MiddlewareResult.next;
}
