import '../../models/app_settings.dart';
import '../../models/enums/languages_enum.dart';
import '../../models/enums/message_source.dart';
import '../language_detection_service.dart';
import '../speech/external_config.dart';
import '../speech/pronunciations.dart';
import 'middleware.dart';

MiddlewareResult forceLanguage(SpeechContext context) {
  final parts = context.text.trim().split(' ');
  if (parts.length > 1) {
    final forced = Language.fromForceCode(parts.first);
    if (forced != null) {
      context.language = forced;
      context.text = parts.skip(1).join(' ');
    }
  }
  return MiddlewareResult.next;
}

Middleware detectLanguage(LanguageDetectionService detector) => (context) {
  context.language ??= detector.getLanguage(
    context.text,
    whitelistedLanguages: context.settings.get(Settings.languages),
  );
  return MiddlewareResult.next;
};

MiddlewareResult readUsername(SpeechContext context) {
  if (context.settings.get(Settings.readUsername)) {
    final name = context.chat.username.toLowerCase().replaceAll('_', ' ');
    context.text = '$name, ${context.text}';
  }
  return MiddlewareResult.next;
}

/// Resolve the dictionary at use time so a refresh affects new messages.
Middleware applyPronunciations(Pronunciations Function() dictionary) => (context) {
  context.text = dictionary().apply(context.text, context.speechLanguage);
  return MiddlewareResult.next;
};

Middleware readReactions(ExternalConfig external) => (context) {
  final chat = context.chat;
  final user = chat.source == MessageSource.youtube ? chat.userId : chat.username;
  context.text = _warafy(_pachify(context.text, user: user, panciList: external.panciList));
  return MiddlewareResult.next;
};

String _pachify(String text, {required String user, required Set<String> panciList}) {
  const defaultUsernameList = {
    'ngeq',
    'amikarei',
    'bagusnl',
    'ozhy27',
    'kalamuspls',
    'seiki_ryuuichi',
    'cepp18_',
    'sodiumtaro',
    'mentegagoreng',
  };

  final usernameList = panciList.isEmpty ? defaultUsernameList : panciList;

  // Imported lists may contain lowercase Twitch names or exact YouTube IDs.
  String pachiReplacement = 'パチパチパチ';
  if (usernameList.contains(user.toLowerCase()) || usernameList.contains(user)) {
    pachiReplacement = 'panci panci panci';
  }

  return text.replaceAll(RegExp(r'(8|８){3,}'), pachiReplacement);
}

String _warafy(String text) {
  if (text == "w" || text == "ｗ") return "わら";
  return text
      .replaceAll(RegExp(r'(( |^|\n|\r)(w|ｗ){2,}( |$|\n|\r))'), 'わらわら')
      .replaceAllMapped(RegExp(r'([一-龯ぁ-んァ-ン？！?!])(w|ｗ)+( |$|\n|\r)'), (m) => "${m[1]}わら");
}
