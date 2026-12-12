import '../../models/stream_metadata.dart';
import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import '../../models/messages/chat_message.dart' as streamkit;
import '../../models/enums/message_source.dart';
import '../../utils/youtube_util.dart';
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
    _timer?.cancel();
    if (r.statusCode == 429) {
      failed('YouTube rate limit reached. Try again later.', terminal: true);
    } else if (r.statusCode == 404 || r.statusCode == 403) {
      failed('Video or chat unavailable. Check the link and chat permissions.',
          terminal: true);
    } else {
      failed('YouTube is unavailable.', ambiguous: r.statusCode < 500);
    }
    return false;
  }

  @override
  void connect(String target) {
    final channel = target.youtubeChannel;
    if (channel == null) {
      unawaited(_load(target));
      return;
    }
    // Check at minutes 0–5, then 7, 9, 11 and 13. Never poll past 15.
    _timer = Timer.periodic(const Duration(minutes: 1), (timer) {
      if (timer.tick >= 15) {
        timer.cancel();
        failed('No live stream found.', ended: true);
      } else if (timer.tick <= 5 || timer.tick.isOdd) {
        unawaited(_load(channel, discovering: true));
      }
    });
    unawaited(_load(channel, discovering: true));
  }

  Future<void> _load(String target, {bool discovering = false}) async {
    try {
      final path = target.startsWith('@') ? target : 'channel/$target';
      final url = discovering
          ? Uri.https('www.youtube.com', '/$path/live')
          : Uri.https('www.youtube.com', '/watch', {'v': target});
      final r = await client.get(url, headers: headers).timeout(timeout);
      if (discovering && r.statusCode >= 500) return;
      if (!_usable(r)) return;
      final html = utf8.decode(r.bodyBytes);
      final player = _player(html);
      if (discovering) {
        if (player case {'videoDetails': {'videoId': String id, 'isLive': true}}
            when id.youtubeVideoId == id) {
          _timer?.cancel();
          onVideoResolved?.call(id);
          target = id;
        } else {
          final channel = _offlineChannel(html);
          if (channel != null) {
            onMetadata?.call((channel: channel, isLive: false, title: null));
          }
          return;
        }
      }
      final token = _extractContinuation(_extractInitialData(html));
      if (token == null) {
        failed('Check that the stream is live and chat is enabled.',
            ambiguous: true);
        return;
      }
      _apiKey = _extractApiKey(html)!;
      _context = _extractContext(html)!;
      _poll(token, first: true);
      final metadata = _extractMetadata(player, target);
      if (metadata != null) onMetadata?.call(metadata);
    } on TimeoutException {
      if (!_closed && !discovering) failed('YouTube timed out.');
    } on http.ClientException {
      if (!_closed && !discovering) failed('Unable to reach YouTube.');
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
          final parsed = parseChatMessage(item);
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

  // Read the player data separately from the live chat continuation.
  // A missing or malformed player object must never prevent chat startup.
  dynamic _player(String html) {
    final match = RegExp(
            r'ytInitialPlayerResponse\s*=\s*(\{.*?\})\s*;?\s*</script>',
            dotAll: true)
        .firstMatch(html);
    if (match == null) return null;
    try {
      return jsonDecode(match.group(1)!);
    } on FormatException {
      return null;
    }
  }

  StreamMetadata? _extractMetadata(dynamic player, String target) {
    if (player
        case {
          'videoDetails': {
            'videoId': final videoId,
            'author': String author,
            'title': String title
          }
        }) {
      if (videoId == target &&
          author.trim().isNotEmpty &&
          title.trim().isNotEmpty) {
        return (channel: author.trim(), isLive: true, title: title.trim());
      }
    }
    return null;
  }

  String? _offlineChannel(String html) {
    try {
      if (_extractInitialData(html)
          case {'metadata': {'channelMetadataRenderer': {'title': String name}}}
          when name.trim().isNotEmpty) {
        return name.trim();
      }
    } on FormatException {
      // A missing display name must not interrupt channel discovery.
      return null;
    }
    return null;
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

  static String? _thumbnail(dynamic image) {
    if (image is! Map || image['thumbnails'] is! List) return null;
    for (final item in (image['thumbnails'] as List).reversed) {
      if (item is! Map || item['url'] is! String) continue;
      final uri = Uri.tryParse(item['url']);
      if (uri != null &&
          uri.scheme == 'https' &&
          (uri.host == 'www.youtube.com' ||
              uri.host == 'fonts.gstatic.com' ||
              uri.host.endsWith('.ytimg.com') ||
              uri.host.endsWith('.ggpht.com') ||
              uri.host.endsWith('.googleusercontent.com'))) {
        return uri.toString();
      }
    }
    return null;
  }

  static streamkit.ChatMessage? parseChatMessage(dynamic renderer) {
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
          final id = emoji['emojiId'];
          emotes.add(streamkit.EmotePosition(
              imageUrl: _thumbnail(emoji['image']),
              unicode: emoji['isCustomEmoji'] != true &&
                      id is String &&
                      id.runes.any((r) => r > 127)
                  ? id
                  : null,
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
        avatarUrl: _thumbnail(renderer['authorPhoto']),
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
