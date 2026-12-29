import 'dart:convert';

import 'package:http/http.dart' as http;

Future<String?> lookupSong(String code) async {
  final url = Uri.https('api.beatsaver.com', '/maps/id/$code');
  final response = await http
      .get(url, headers: {'User-Agent': 'MentegaStreamKit'})
      .timeout(const Duration(seconds: 8));
  if (response.statusCode != 200) return null;
  final json = jsonDecode(utf8.decode(response.bodyBytes));
  if (json case {
    'metadata': {
      'songAuthorName': String artist,
      'songName': String name,
      'songSubName': String subtitle,
    },
  }) {
    return '$artist - $name $subtitle';
  }
  return null;
}
