import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'pronunciations.dart';

/// Optional pronunciation overrides. A failed refresh keeps the last good data.
class ExternalConfig {
  ExternalConfig({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;
  Set<String> _panciList = const {};
  Pronunciations _names = const Pronunciations.empty();
  Pronunciations _words = const Pronunciations.empty();

  Set<String> get panciList => _panciList;
  Pronunciations get names => _names;
  Pronunciations get words => _words;

  Future<void> load() => Future.wait([loadPanciList(), loadNameFixList(), loadWordFixList()]);

  Future<void> loadPanciList() => _read('panci.txt', (text) {
    _panciList = Set.unmodifiable(
      text.split(',').map((v) => v.trim()).where((v) => v.isNotEmpty),
    );
  });

  Future<void> loadNameFixList() =>
      _read('name-fix.json', (text) => _names = Pronunciations.fromJson(text, mentions: true));

  Future<void> loadWordFixList() =>
      _read('word-fix.json', (text) => _words = Pronunciations.fromJson(text));

  Future<void> _read(String file, void Function(String) parse) async {
    try {
      final url = Uri.https('mentegago.github.io', '/streamkit-config/$file');
      final response = await _client.get(url).timeout(const Duration(seconds: 10));
      if (response.statusCode == 200) parse(utf8.decode(response.bodyBytes));
    } on Exception {
      // Network, timeout and decoding errors must not interrupt live chat.
    } on TypeError {
      // The server may publish an incompatible dictionary.
    }
  }

  void close() => _client.close();
}
