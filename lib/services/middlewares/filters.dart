import '../../models/app_settings.dart';
import '../../models/enums/message_source.dart';
import 'middleware.dart';

MiddlewareResult filterUsers(SpeechContext context) {
  final chat = context.chat;
  final settings = context.settings;
  final keys = Settings.forSource(chat.source);
  final youtube = chat.source == MessageSource.youtube;
  final id = youtube ? chat.userId : chat.username.toLowerCase();
  final listed =
      settings.get(keys.users).contains(id) ||
      (youtube && settings.get(Settings.legacyIds).contains(id.toLowerCase()));
  return listed == settings.get(keys.whitelist) ? MiddlewareResult.next : MiddlewareResult.skip;
}

MiddlewareResult filterWords(SpeechContext context) {
  final settings = context.settings;
  final rules = settings.get(Settings.wordFilterRules);
  // An empty word list disables filtering in either mode.
  if (rules.isEmpty) return MiddlewareResult.next;
  final matches = rules.any((rule) => rule.matches(context.chat.rawMessage));
  return matches == settings.get(Settings.isWordlistWhitelist)
      ? MiddlewareResult.next
      : MiddlewareResult.skip;
}

MiddlewareResult skipCommands(SpeechContext context) =>
    context.settings.get(Settings.ignoreExclamationMark) &&
        context.chat.rawMessage.startsWith('!')
    ? MiddlewareResult.skip
    : MiddlewareResult.next;

MiddlewareResult skipEmpty(SpeechContext context) =>
    context.settings.get(Settings.ignoreEmptyMessage) && context.text.trim().isEmpty
    ? MiddlewareResult.skip
    : MiddlewareResult.next;
