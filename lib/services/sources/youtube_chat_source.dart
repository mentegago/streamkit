import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'source_service.dart';
import 'youtube_parser.dart';

class YouTubeChatSource extends SourceService {
  YouTubeChatSource(super.target, super.events, {http.Client? client})
    : _client = client ?? http.Client();

  static const _timeout = Duration(seconds: 15);
  static const _headers = {'User-Agent': 'Mozilla/5.0'};
  final http.Client _client;
  bool _closed = false;
  Timer? _timer;
  late YouTubeAccess _access;

  @override
  void close() {
    _closed = true;
    _timer?.cancel();
    _client.close();
  }

  bool _usable(http.Response r) {
    if (_closed) return false;
    if (r.statusCode == 200) return true;
    _timer?.cancel();
    if (r.statusCode == 429) {
      events.failed(SourceProblem.rateLimited, kind: SourceFailure.terminal);
    } else if (r.statusCode == 404 || r.statusCode == 403) {
      events.failed(SourceProblem.videoUnavailable, kind: SourceFailure.terminal);
    } else {
      events.failed(
        SourceProblem.unavailable,
        kind: r.statusCode < 500 ? SourceFailure.ambiguous : SourceFailure.transient,
      );
    }
    return false;
  }

  @override
  void connect() {
    if (target.needsDiscovery) {
      // Check at minutes 0–5, then 7, 9, 11 and 13. Never poll past 15.
      _timer = Timer.periodic(const Duration(minutes: 1), (timer) {
        if (timer.tick >= 15) {
          timer.cancel();
          events.failed(SourceProblem.noLiveStream, kind: SourceFailure.ended);
        } else if (timer.tick <= 5 || timer.tick.isOdd) {
          unawaited(_load());
        }
      });
    }
    unawaited(_load());
  }

  Uri get _pageUrl {
    final name = target.value;
    if (target.isVideo) return Uri.https('www.youtube.com', '/watch', {'v': name});
    final path = name.startsWith('@') ? name : 'channel/$name';
    return Uri.https('www.youtube.com', '/$path/live');
  }

  Future<void> _load() async {
    final discovering = target.needsDiscovery;
    try {
      final r = await _client.get(_pageUrl, headers: _headers).timeout(_timeout);
      if (discovering && r.statusCode >= 500) return;
      if (!_usable(r)) return;
      final page = YouTubePage(utf8.decode(r.bodyBytes));
      var video = target;
      if (discovering) {
        final live = page.liveVideo;
        if (live == null) {
          if (page.offlineMetadata case final info?) events.onMetadata?.call(info);
          return;
        }
        _timer?.cancel();
        video = live;
        events.onResolved?.call(video);
        if (_closed) return;
      }

      final access = page.chat;
      if (access == null) {
        events.failed(SourceProblem.chatNotEnabled, kind: SourceFailure.ambiguous);
        return;
      }
      _access = access;
      unawaited(_poll(access.token, first: true));
      if (page.metadataFor(video.value) case final info?) events.onMetadata?.call(info);
    } on TimeoutException {
      if (!_closed && !discovering) events.failed(SourceProblem.timedOut);
    } on http.ClientException {
      if (!_closed && !discovering) events.failed(SourceProblem.unreachable);
    } on FormatException {
      if (!_closed) {
        events.failed(SourceProblem.unexpectedResponse, kind: SourceFailure.ambiguous);
      }
    } catch (_) {
      if (!_closed) events.failed(SourceProblem.unreachable);
    }
  }

  Future<void> _poll(String token, {bool first = false}) async {
    try {
      final r = await _client
          .post(
            Uri.https('www.youtube.com', '/youtubei/v1/live_chat/get_live_chat', {
              'key': _access.apiKey,
            }),
            headers: {..._headers, 'Content-Type': 'application/json'},
            body: jsonEncode({'context': _access.context, 'continuation': token}),
          )
          .timeout(_timeout);
      if (!_usable(r)) return;
      final batch = YouTubeBatch.parse(utf8.decode(r.bodyBytes));
      if (batch.ended) {
        events.failed(SourceProblem.streamEnded, kind: SourceFailure.ended);
        return;
      }
      final next = batch.next;
      if (next == null) {
        events.failed(SourceProblem.chatUnavailable, kind: SourceFailure.ambiguous);
        return;
      }
      // The first response contains history, including after a retry.
      if (first) {
        events.connected();
      } else {
        for (final message in batch.messages) {
          if (_closed) return;
          events.message(message);
        }
      }
      if (!_closed) _timer = Timer(next.delay, () => _poll(next.token));
    } on http.ClientException {
      if (!_closed) events.failed(SourceProblem.disconnected);
    } on TimeoutException {
      if (!_closed) events.failed(SourceProblem.timedOut);
    } catch (_) {
      if (!_closed) {
        events.failed(SourceProblem.unexpectedChatResponse, kind: SourceFailure.ambiguous);
      }
    }
  }
}
