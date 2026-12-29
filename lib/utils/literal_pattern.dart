/// Match literal input even when it contains punctuation or a regular
/// expression metacharacter. Zero-width boundaries let adjacent words share
/// one separator. Only names can also match immediately after an @.
RegExp literalPattern(
  String text, {
  bool caseSensitive = true,
  bool wholeWord = false,
  bool mentions = false,
}) {
  final escaped = RegExp.escape(text);
  if (!wholeWord) return RegExp(escaped, caseSensitive: caseSensitive);
  final start = mentions ? r'(?<=^|\s|@)' : r'(?<=^|\s)';
  return RegExp(start + escaped + r'(?=\s|[.,!?:;]|$)', caseSensitive: caseSensitive);
}
