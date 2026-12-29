import 'dart:convert';

import '../../models/enums/languages_enum.dart';
import '../../utils/literal_pattern.dart';

/// An ordered dictionary. Later entries can match an earlier substitution.
class Pronunciations {
  const Pronunciations._(this._entries);
  const Pronunciations.empty() : _entries = const [];

  final List<({RegExp pattern, Map<Language, String> readings})> _entries;

  factory Pronunciations.fromJson(String json, {bool mentions = false}) {
    final data = jsonDecode(json) as Map<String, dynamic>;
    final entries = (data['names'] as List).cast<Map<String, dynamic>>();
    return Pronunciations._([
      for (final entry in entries)
        if (entry['original'] != '')
          (
            pattern: literalPattern(
              entry['original'] as String,
              wholeWord: true,
              caseSensitive: false,
              mentions: mentions,
            ),
            readings: {
              for (final language in Language.values)
                if (entry[language.forceCode.toLowerCase()] case final String reading)
                  language: reading,
            },
          ),
    ]);
  }

  String apply(String text, Language language) {
    for (final entry in _entries) {
      final replacement = entry.readings[language];
      if (replacement != null) text = text.replaceAll(entry.pattern, replacement).trim();
    }
    return text;
  }
}
