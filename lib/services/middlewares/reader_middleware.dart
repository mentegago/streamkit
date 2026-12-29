import '../language_detection_service.dart';
import '../speech/beat_saver.dart';
import '../speech/external_config.dart';
import 'cleanup.dart';
import 'commands.dart';
import 'filters.dart';
import 'middleware.dart';
import 'speech.dart';

/// The reader and offline demo share this order. Register a rule here, keeping
/// provider details and feature-specific conditions out of the runner.
List<Middleware> readerMiddleware({
  required LanguageDetectionService detector,
  required ExternalConfig external,
  Future<String?> Function(String code) songLookup = lookupSong,
}) => [
  developerCommands(external),
  filterUsers,
  filterWords,
  // Enabled song requests are allowed even when ordinary !commands are skipped.
  beatSaberRequests(songLookup),
  skipCommands,

  // Emote offsets refer to the original text, before any replacements.
  removeEmotes,
  removeUrls,
  replaceStrings,

  forceLanguage,
  readReactions(external),
  skipEmpty,
  detectLanguage(detector),
  readUsername,
  applyPronunciations(() => external.names),
  applyPronunciations(() => external.words),
  cleanSpeech,
];
