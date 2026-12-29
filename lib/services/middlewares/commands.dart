import 'dart:async';

import '../../app_brand.dart';
import '../../app_version.dart';
import '../../models/app_settings.dart';
import '../../models/enums/languages_enum.dart';
import '../../models/enums/message_source.dart';
import '../speech/external_config.dart';
import 'middleware.dart';

Middleware developerCommands(ExternalConfig external) => (context) {
  final chat = context.chat;
  if (chat.source != MessageSource.twitch || chat.username.toLowerCase() != 'mentegagoreng') {
    return MiddlewareResult.next;
  }
  switch (chat.rawMessage.trim()) {
    case '!updatenamefixlist':
      unawaited(external.loadNameFixList());
    case '!updatepancilist':
      unawaited(external.loadPanciList());
    case '!updatewordfixlist':
      unawaited(external.loadWordFixList());
    case '!!':
      context.text = 'This user is running ${AppBrand.name} $appDisplayVersion';
      context.language = Language.english;
      return MiddlewareResult.finish;
  }
  return MiddlewareResult.next;
};

Middleware beatSaberRequests(Future<String?> Function(String code) lookup) => (context) {
  if (!context.settings.get(Settings.readBsr)) return MiddlewareResult.next;
  final parts = context.chat.rawMessage.trim().toLowerCase().split(' ');
  if (parts.length < 2 || parts.first != '!bsr') return MiddlewareResult.next;

  return lookup(parts[1]).then((song) {
    if (song == null) return MiddlewareResult.skip;
    final request = context.settings.get(Settings.readBsrSafely) ? 'a song' : song;
    final name = context.chat.username.replaceAll('_', ' ');
    context.text = '$name requested $request';
    context.language = Language.english;
    return MiddlewareResult.finish;
  });
};
