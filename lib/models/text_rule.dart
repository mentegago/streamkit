import 'package:uuid/uuid.dart';

import '../utils/literal_pattern.dart';

/// Both editors match literal text, but retain their distinct JSON formats.
sealed class TextRule {
  TextRule({
    String? id,
    required this.pattern,
    this.caseSensitive = false,
    this.wholeWord = false,
  }) : id = id ?? const Uuid().v4();

  final String id;
  final String pattern;
  final bool caseSensitive;
  final bool wholeWord;
  late final _matcher = literalPattern(
    pattern,
    caseSensitive: caseSensitive,
    wholeWord: wholeWord,
  );

  Map<String, Object> toMap() => {
    'id': id,
    'caseSensitive': caseSensitive,
    'wholeWord': wholeWord,
  };
}

final class WordFilterRule extends TextRule {
  WordFilterRule({super.id, required String word, super.caseSensitive, super.wholeWord})
    : super(pattern: word);

  bool matches(String text) => _matcher.hasMatch(text);

  factory WordFilterRule.fromMap(Map<String, dynamic> map) => WordFilterRule(
    id: map['id'] as String?,
    word: map['word'] as String,
    caseSensitive: map['caseSensitive'] as bool? ?? false,
    wholeWord: map['wholeWord'] as bool? ?? false,
  );

  @override
  Map<String, Object> toMap() => {...super.toMap(), 'word': pattern};
}

final class ReplaceStringRule extends TextRule {
  ReplaceStringRule({
    super.id,
    required String from,
    required this.to,
    super.caseSensitive,
    super.wholeWord,
  }) : super(pattern: from);

  factory ReplaceStringRule.fromMap(Map<String, dynamic> map) => ReplaceStringRule(
    id: map['id'] as String?,
    from: map['from'] as String,
    to: map['to'] as String,
    caseSensitive: map['caseSensitive'] as bool? ?? false,
    wholeWord: map['wholeWord'] as bool? ?? false,
  );

  /// Empty means deletion.
  final String to;

  String apply(String text) => text.replaceAll(_matcher, to).trim();

  @override
  Map<String, Object> toMap() => {...super.toMap(), 'from': pattern, 'to': to};
}
