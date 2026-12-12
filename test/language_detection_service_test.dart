import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:streamkit_tts/models/enums/languages_enum.dart';
import 'package:streamkit_tts/services/language_detection_service.dart';

class _Models extends CachingAssetBundle {
  final Map<String, List<String>> grams;
  _Models(this.grams);

  @override
  Future<ByteData> load(String key) async {
    final entries = grams[key.split('/').last.split('_').first] ?? [];
    final model = {
      for (var i = 0; i < entries.length; i++) entries[i]: {'position': i},
    };
    return ByteData.sublistView(utf8.encode(jsonEncode(model)));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const en = Language.english;
  const id = Language.indonesian;
  const fr = Language.french;
  const ja = Language.japanese;
  const th = Language.thai;
  final all = Language.values.toSet();
  late AppLanguageDetectionService detector;

  setUpAll(() async {
    detector = await AppLanguageDetectionService.load();
  });

  Language detect(String text, [Set<Language>? allowed]) =>
      detector.getLanguage(
        text,
        whitelistedLanguages: allowed ?? all,
      );

  test('bundled models are usable as soon as load completes', () {
    for (final entry in {
      'what are you playing': en,
      'good night': en,
      'apa kabar': id,
      'aku suka lagu ini': id,
      'wkwkwk': id,
      'ça va': fr,
      'je ne sais pas': fr,
      'merci beaucoup': fr,
    }.entries) {
      expect(detect(entry.key), entry.value, reason: entry.key);
    }
  });

  test('pads both n-gram sizes once and includes the final windows',
      () async {
    final model = await AppLanguageDetectionService.load(
      bundle: _Models({
        'en': ['__a', 'u__'],
        'id': ['ku', 'u_', 'ku_'],
      }),
    );
    expect(model.getLanguage('aku', whitelistedLanguages: {en, id}), id);
    expect(detect('what are you playing'), en);
  });

  test('uses first-seen order for equally frequent grams', () async {
    final model = await AppLanguageDetectionService.load(
      bundle: _Models({
        'en': ['a_', 'ya', '_y', 'ya_', '_ya'],
        'id': ['_y', 'ya', 'a_', '_ya', 'ya_'],
      }),
    );
    expect(model.getLanguage('YA!', whitelistedLanguages: {en, id}), id);
    expect(model.getLanguage('xyz', whitelistedLanguages: {id, en}), en);
  });

  test('one unknown gram does not outweigh several close matches', () async {
    final model = await AppLanguageDetectionService.load(
      bundle: _Models({
        'en': ['_y', 'ya', 'a_', '_ya'],
        'id': ['xx', 'xy', 'xz', 'yx', 'yy', '_y', 'ya', 'a_', '_ya', 'ya_'],
      }),
    );
    expect(model.getLanguage('ya', whitelistedLanguages: {en, id}), en);
  });

  test('normalizes chat punctuation without joining adjacent words', () async {
    final model = await AppLanguageDetectionService.load(
      bundle: _Models({
        'en': ['bc', 'abc'],
        'fr': ['b_c', "c'd", 'ddd'],
      }),
    );
    expect(
        model.getLanguage('ab🤣c’dddddd', whitelistedLanguages: {en, fr}), fr);
    expect(detect('@john_the_streamer apa,kabar https://example.com'), id);
  });

  test('identifies enabled scripts using letters, ignoring punctuation', () {
    for (final entry in {
      'こんにちは': ja,
      '漢字': ja,
      'สวัสดี': th,
      'नमस्ते': Language.hindi,
      'Привет': Language.russian,
      'مرحبا': Language.arabic,
      'hello،': en,
      'hello ١٢٣': en,
      'hello ๑๒๓': en,
    }.entries) {
      expect(detect(entry.key), entry.value, reason: entry.key);
    }
    expect(detect('teeeeeccchhhh', {ja, en}), en);
  });

  test('mixed scripts follow the dominant enabled writing system', () {
    expect(detect('what are you playing あ'), en);
    expect(detect('aku suka lagu ini よ'), id);
    expect(detect('hi こんにちは'), ja);
    expect(detect('あ Привет'), Language.russian);
    expect(detect('مرحبا ありがとう', {ja, en}), ja);
    expect(detect('@long_english_name こんにちは'), ja);
  });

  test('fallback stays within the enabled languages when possible', () {
    expect(detect('hello', {ja, th}), ja);
    expect(detect('🔥123', {fr, ja}), fr);
    expect(detect('', {id, fr}), id);
    expect(detect('🔥', {}), en);
    for (final language in all) {
      expect(detect('hello こんにちは', {language}), language);
    }
  });
}
