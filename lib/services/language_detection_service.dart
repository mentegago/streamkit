import 'dart:convert';
import 'dart:math' as math;

import 'package:collection/collection.dart';
import 'package:flutter/services.dart';
import 'package:streamkit_tts/models/enums/languages_enum.dart';

abstract class LanguageDetectionService {
  Language getLanguage(
    String text, {
    required Set<Language> whitelistedLanguages,
  });
}

class AppLanguageDetectionService implements LanguageDetectionService {
  static const _assets = {
    Language.english: 'assets/en_ngram_model.json',
    Language.indonesian: 'assets/id_ngram_model.json',
    Language.french: 'assets/fr_ngram_model.json',
  };

  final Map<Language, Map<String, int>> _ranks;

  AppLanguageDetectionService._(this._ranks);

  // Publish a complete, instance-local set of ranks before chat can arrive.
  static Future<AppLanguageDetectionService> load({AssetBundle? bundle}) async {
    final assets = bundle ?? rootBundle;
    final models = await Future.wait(_assets.entries.map((asset) async {
      final source = await assets.loadString(asset.value);
      final model = jsonDecode(source) as Map<String, dynamic>;
      final ranks =
          model.map((gram, entry) => MapEntry(gram, entry['position'] as int));
      return MapEntry(asset.key, ranks);
    }));
    return AppLanguageDetectionService._(Map.fromEntries(models));
  }

  static final _noise = RegExp(
    r'(?:https?://|www\.)\S+|\S+@\S+|@\w+',
    caseSensitive: false,
  );
  static final _letters = RegExp(r'\p{Letter}', unicode: true);
  static final _latin = RegExp(r'\p{Script=Latin}', unicode: true);
  static final _scripts = {
    Language.japanese: RegExp(
      r'[\p{Script=Han}\p{Script=Hiragana}\p{Script=Katakana}]',
      unicode: true,
    ),
    Language.thai: RegExp(r'\p{Script=Thai}', unicode: true),
    Language.hindi: RegExp(r'\p{Script=Devanagari}', unicode: true),
    Language.russian: RegExp(r'\p{Script=Cyrillic}', unicode: true),
    Language.arabic: RegExp(r'\p{Script=Arabic}', unicode: true),
  };

  @override
  Language getLanguage(
    String text, {
    required Set<Language> whitelistedLanguages,
  }) {
    final enabled = whitelistedLanguages;
    if (enabled.isEmpty) return Language.english;
    if (enabled.length == 1) return enabled.single;

    final input = text.replaceAll(_noise, ' ');
    final candidates = _ranks.keys.where(enabled.contains).toList();
    final fallback = candidates.isEmpty ? enabled.first : candidates.first;
    final scripts = _scripts.entries.where((s) => enabled.contains(s.key));
    if (scripts.isNotEmpty) {
      // Only letters vote. Digits, marks, emoji and punctuation are neutral.
      final counts = <Language, int>{};
      var latin = 0;
      for (final match in _letters.allMatches(input)) {
        final letter = match[0]!;
        if (_latin.hasMatch(letter)) {
          if (candidates.isNotEmpty) latin++;
          continue;
        }
        for (final script in scripts) {
          if (script.value.hasMatch(letter)) {
            counts.update(script.key, (n) => n + 1, ifAbsent: () => 1);
            break;
          }
        }
      }
      // On equal counts prefer Latin, then the existing script priority.
      Language? dominant;
      var highest = latin;
      for (final script in scripts) {
        final count = counts[script.key] ?? 0;
        if (count > highest) {
          dominant = script.key;
          highest = count;
        }
      }
      if (dominant != null) return dominant;
      if (latin == 0) return fallback;
    }

    if (candidates.length < 2) return fallback;
    final profile = _profile(input);
    if (profile.isEmpty) return fallback;

    var best = fallback;
    var bestDistance = double.infinity;
    for (final language in candidates) {
      final distance = _distance(profile, _ranks[language]!);
      if (distance < bestDistance) {
        best = language;
        bestDistance = distance;
      }
    }
    return best;
  }

  // Compare relative distances across exports of different sizes. An unknown
  // gram costs at most one rank list, just beyond the worst possible match.
  static double _distance(List<String> profile, Map<String, int> model) {
    final missing = math.max(model.length, profile.length);
    var distance = 0;
    for (var i = 0; i < profile.length; i++) {
      final rank = model[profile[i]];
      distance += rank == null ? missing : (rank - i).abs();
    }
    return distance / missing;
  }

  static final _separator = RegExp(
    r"[^a-z'àâäæáãåāèéêëęėēîïīįíìôōøõóòöœùûüūúÿçćčńñ]+",
  );
  static final _edges = RegExp(r'^_|_$');
  static final _repeated = RegExp(r'(.)\1{3,}');

  static List<String> _profile(String input) {
    final normalized = input
        .toLowerCase()
        .replaceAll('’', "'")
        .replaceAll(_separator, '_')
        .replaceAll(_edges, '')
        .replaceAllMapped(_repeated, (match) => match[1]! * 3);
    if (normalized.isEmpty) return const [];

    // Both n-gram sizes use one boundary on each side.
    final padded = '_${normalized}_';
    final counts = <String, int>{};
    for (final n in [2, 3]) {
      for (var i = 0; i + n <= padded.length; i++) {
        final gram = padded.substring(i, i + n);
        counts[gram] = (counts[gram] ?? 0) + 1;
      }
    }
    // Preserve first-seen order when frequencies tie.
    final order = counts.keys.toList();
    mergeSort(order, compare: (a, b) => counts[b]!.compareTo(counts[a]!));
    return order;
  }
}
