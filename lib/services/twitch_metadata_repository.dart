import 'dart:async';
import 'dart:convert';
import 'dart:io' show IOException;

import 'package:http/http.dart' as http;

import '../models/stream_metadata.dart';

/// Optional Twitch data for one chat connection. The repository owns its
/// client so closing the connection cancels all outstanding lookups together.
class TwitchMetadataRepository {
  TwitchMetadataRepository(
      {http.Client? client, this.timeout = const Duration(seconds: 8)})
      : _client = client ?? http.Client();

  final http.Client _client;
  final Duration timeout;
  Timer? _refresh;
  bool _closed = false;

  void close() {
    _closed = true;
    _refresh?.cancel();
    _client.close();
  }

  Future<String?> _get(Uri url) async {
    if (_closed) return null;
    try {
      final response = await _client.get(url).timeout(timeout);
      if (_closed || response.statusCode != 200) return null;
      final body = utf8.decode(response.bodyBytes).trim();
      return body.isEmpty ? null : body;
    } on TimeoutException {
      return null;
    } on http.ClientException {
      return null;
    } on IOException {
      return null;
    } on FormatException {
      return null;
    }
  }

  Future<String?> _decApi(String endpoint, String channel) async {
    if (!RegExp(r'^[a-zA-Z0-9_]{1,25}$').hasMatch(channel)) return null;
    final text = await _get(Uri.https('decapi.me', '/$endpoint/$channel'));
    // DecAPI also returns plain-text errors with HTTP 200.
    if (text == null ||
        text.contains('\n') ||
        RegExp(r'^(?:<!doctype|<html|\[error|error[: ]|unable to |failed to |could not |too many requests|rate limit)',
                caseSensitive: false)
            .hasMatch(text)) {
      return null;
    }
    return text;
  }

  /// Each repository belongs to one connection. Schedule after the request
  /// completes so slow responses cannot overlap the next check.
  void watchStream(String channel, void Function(StreamMetadata) onChange) {
    StreamMetadata? previous;
    Future<void> refresh() async {
      final next = await streamInfo(channel);
      if (_closed) return;
      // A failed title lookup should not replace a known live title.
      final missingTitle = next?.isLive == true && next?.title == null;
      if (next != null &&
          next != previous &&
          (!missingTitle || previous?.isLive != true)) {
        previous = next;
        onChange(next);
      }
      if (!_closed) _refresh = Timer(const Duration(minutes: 1), refresh);
    }

    unawaited(refresh());
  }

  Future<StreamMetadata?> streamInfo(String channel) async {
    // /title can return the previous broadcast's title while offline.
    // A numeric viewer count (including zero) indicates a live stream.
    final viewers = await _decApi('twitch/viewercount', channel);
    if (viewers?.toLowerCase() == '$channel is offline'.toLowerCase()) {
      return (channel: channel, isLive: false, title: null);
    }
    if (viewers == null || !RegExp(r'^\d+$').hasMatch(viewers)) return null;
    final title = await _decApi('twitch/title', channel);
    return (channel: channel, isLive: true, title: title);
  }

  Future<List<String>> channelEmotes(String channel) async {
    final text = await _decApi('bttv/emotes', channel);
    if (text == null || !RegExp(r'^[a-zA-Z0-9_ ]+$').hasMatch(text)) {
      return const [];
    }
    return text.split(RegExp(r' +'));
  }

  Future<Map<String, String>> channelImages(String roomId) async {
    if (!RegExp(r'^\d+$').hasMatch(roomId)) return const {};
    final body = await _get(
        Uri.https('api.betterttv.net', '/3/cached/users/twitch/$roomId'));
    if (body == null) return const {};
    try {
      final data = jsonDecode(body);
      if (data is! Map) return const {};
      return {
        ..._images(data['sharedEmotes']),
        ..._images(data['channelEmotes']),
      };
    } on FormatException {
      return const {};
    }
  }

  static Map<String, String> _images(dynamic entries) {
    if (entries is! List) return const {};
    return {
      for (final entry in entries)
        if (entry case {'id': String id, 'code': String code}
            when code.isNotEmpty && RegExp(r'^[\w-]+$').hasMatch(id))
          code: 'https://cdn.betterttv.net/emote/$id/2x',
    };
  }

  Future<List<String>> globalEmotes(
      {void Function(Map<String, String>)? onImages}) async {
    final body =
        await _get(Uri.https('api.betterttv.net', '/3/cached/emotes/global'));
    if (body == null) return const [];
    try {
      final data = jsonDecode(body);
      if (data is! List) return const [];
      onImages?.call(_images(data));
      return [
        for (final entry in data)
          if (entry case {'modifier': false, 'code': String code}
              when code.isNotEmpty)
            code,
      ];
    } on FormatException {
      return const [];
    }
  }
}
