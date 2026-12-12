import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import '../../models/messages/chat_message.dart' as streamkit;
import '../../models/enums/message_source.dart';
import 'source_service.dart';

class YouTubeChatSource extends SourceService {
  final http.Client client;
  YouTubeChatSource({http.Client? client}) : client = client ?? http.Client();
  bool _closed = false;
  Timer? _timer;
  late String _apiKey;
  late Map<String, dynamic> _context;
  static const timeout = Duration(seconds: 15);
  static const headers = {'User-Agent': 'Mozilla/5.0'};
  @override
  void close() {
    _closed = true;
    _timer?.cancel();
    client.close();
  }

  bool _usable(http.Response r) {
    if (_closed) return false;
    if (r.statusCode == 200) return true;
    if (r.statusCode == 404 || r.statusCode == 403) {
      failed('Video or chat unavailable. Check the link and chat permissions.',
          terminal: true);
    } else {
      failed('YouTube is unavailable.',
          ambiguous: r.statusCode < 500 && r.statusCode != 429);
    }
    return false;
  }

  @override
  void connect(String target) async {
    try {
      final r = await client
          .get(Uri.https('www.youtube.com', '/watch', {'v': target}),
              headers: headers)
          .timeout(timeout);
      if (!_usable(r)) return;
      final html = utf8.decode(r.bodyBytes);
      final token = _extractContinuation(_extractInitialData(html));
      if (token == null) {
        failed('Check that the stream is live and chat is enabled.',
            ambiguous: true);
        return;
      }
      _apiKey = _extractApiKey(html)!;
      _context = _extractContext(html)!;
      _poll(token, first: true);
    } on FormatException {
      failed('Unexpected YouTube response.', ambiguous: true);
    } on TypeError {
      failed('Cannot read YouTube chat.', ambiguous: true);
    } catch (_) {
      if (!_closed) failed('Unable to reach YouTube.');
    }
  }

  void _poll(String token, {bool first = false}) async {
    try {
      final r = await client
          .post(
              Uri.https('www.youtube.com',
                  '/youtubei/v1/live_chat/get_live_chat', {'key': _apiKey}),
              headers: {...headers, 'Content-Type': 'application/json'},
              body: jsonEncode({'context': _context, 'continuation': token}))
          .timeout(timeout);
      if (!_usable(r)) return;
      final data = jsonDecode(utf8.decode(r.bodyBytes));
      final chat = data['continuationContents']?['liveChatContinuation'];
      final actions = chat?['actions'] as List? ?? [];
      if (actions.any((a) =>
          a['showLiveChatReplayAction'] != null ||
          a['liveChatEndedAction'] != null)) {
        failed('Stream ended.', ended: true);
        return;
      }
      final entry = (chat?['continuations'] as List?)?.firstOrNull;
      final next = entry?['invalidationContinuationData'] ??
          entry?['timedContinuationData'] ??
          entry?['reloadContinuationData'];
      if (next?['continuation'] is! String) {
        failed('Live chat unavailable. Check whether the stream has ended.',
            ambiguous: true);
        return;
      }
      // The first response contains history, including after a retry.
      if (first) {
        connected();
      } else {
        for (final action in actions) {
          final item = action['addChatItemAction']?['item']
              ?['liveChatTextMessageRenderer'];
          if (item == null) continue;
          final parsed = _parseChatMessage(item);
          if (parsed != null) message(parsed);
        }
      }
      final delay = (next['timeoutMs'] as int? ?? 5000).clamp(500, 60000);
      if (!_closed) {
        _timer = Timer(
            Duration(milliseconds: delay), () => _poll(next['continuation']));
      }
    } on http.ClientException {
      if (!_closed) failed('YouTube disconnected.');
    } on TimeoutException {
      failed('YouTube timed out.');
    } catch (_) {
      if (!_closed) failed('Unexpected live chat response.', ambiguous: true);
    }
  }

  dynamic _extractInitialData(String html) {
    final regex =
        RegExp(r'ytInitialData\s*=\s*(\{.*?\});<\/script>', dotAll: true);
    final match = regex.firstMatch(html);

    if (match != null) {
      final jsonData = match.group(1);
      if (jsonData != null) {
        return jsonDecode(jsonData);
      }
    }

    return null;
  }

  String? _extractApiKey(String html) {
    final regex = RegExp(r'"INNERTUBE_API_KEY":"(.*?)"');
    final match = regex.firstMatch(html);
    if (match != null) {
      return match.group(1);
    }
    return null;
  }

  Map<String, dynamic>? _extractContext(String html) {
    final regex = RegExp(
        r'"INNERTUBE_CONTEXT":({.*?}),"INNERTUBE_CONTEXT_CLIENT_NAME"',
        dotAll: true);
    final match = regex.firstMatch(html);
    if (match != null) {
      final contextJson = match.group(1);
      if (contextJson != null) {
        return jsonDecode(contextJson);
      }
    }
    return null;
  }

  String? _extractContinuation(dynamic initialData) {
    try {
      final continuations = initialData['contents']['twoColumnWatchNextResults']
              ['conversationBar']['liveChatRenderer']['continuations']
          as List<dynamic>;

      for (var continuation in continuations) {
        if (continuation['reloadContinuationData'] != null) {
          return continuation['reloadContinuationData']['continuation'];
        } else if (continuation['invalidationContinuationData'] != null) {
          return continuation['invalidationContinuationData']['continuation'];
        } else if (continuation['timedContinuationData'] != null) {
          return continuation['timedContinuationData']['continuation'];
        }
      }
    } catch (e) {
      // Handle exception
    }
    return null;
  }

  streamkit.ChatMessage? _parseChatMessage(dynamic renderer) {
    try {
      final authorName = renderer['authorName']['simpleText'];
      final authorExternalChannelId =
          renderer['authorExternalChannelId'] is String
              ? renderer['authorExternalChannelId']
              : '';
      final messageRuns = renderer['message']['runs'] as List<dynamic>;

      String rawMessage = '';
      final emotes = <streamkit.EmotePosition>[];

      for (var run in messageRuns) {
        if (run['text'] != null) {
          rawMessage += run['text'];
        } else if (run['emoji'] != null) {
          final emoji = run['emoji'];
          final emojiShortcuts = emoji['shortcuts'] as List<dynamic>?;

          final text = emojiShortcuts?.firstOrNull ??
              (emoji['searchTerms'] as List?)?.firstOrNull ??
              emoji['emojiId'] ??
              'unknown_emoji';
          if (text is! String || text.isEmpty) continue;
          emotes.add(streamkit.EmotePosition(
              startPosition: rawMessage.length,
              endPosition: rawMessage.length + text.length - 1));
          rawMessage += text;
        }
      }

      final micros = int.tryParse('${renderer['timestampUsec']}');
      return streamkit.ChatMessage(
        source: MessageSource.youtube,
        sentAt: micros != null && micros > 0 && micros <= 8640000000000000000
            ? DateTime.fromMicrosecondsSinceEpoch(micros, isUtc: true)
            : DateTime.now().toUtc(),
        id: renderer['id'],
        username: authorName,
        userId: authorExternalChannelId,
        suggestedSpeechMessage: rawMessage,
        rawMessage: rawMessage,
        emotePositions: emotes,
      );
    } catch (e) {
      // Handle exception
    }
    return null;
  }
}
