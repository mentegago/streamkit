import 'dart:convert';

import '../../models/chat_target.dart';
import '../../models/enums/message_source.dart';
import '../../models/messages/chat_message.dart';
import '../../models/stream_metadata.dart';

typedef ChatContinuation = ({String token, Duration delay});
typedef YouTubeAccess = ({String apiKey, Map<String, dynamic> context, String token});

/// Map platform-specific page data into values the transport can use. A missing
/// stream title or broken player section must never block a working chat.
class YouTubePage {
  YouTubePage(String html)
    : _html = html,
      _player = _read(_playerPattern, html),
      _initial = _read(_initialPattern, html);

  static final _playerPattern = RegExp(
    r'ytInitialPlayerResponse\s*=\s*(\{.*?\})\s*;?\s*</script>',
    dotAll: true,
  );
  static final _initialPattern = RegExp(
    r'ytInitialData\s*=\s*(\{.*?\})\s*;?\s*</script>',
    dotAll: true,
  );
  static final _keyPattern = RegExp(r'"INNERTUBE_API_KEY"\s*:\s*"([^"]+)"');
  static final _contextPattern = RegExp(
    r'"INNERTUBE_CONTEXT"\s*:\s*(\{.*?\})\s*,\s*"INNERTUBE_CONTEXT_CLIENT_NAME"',
    dotAll: true,
  );

  final String _html;
  final Object? _player;
  final Object? _initial;

  static Object? _read(RegExp pattern, String html) {
    final encoded = pattern.firstMatch(html)?.group(1);
    if (encoded == null) return null;
    try {
      return jsonDecode(encoded);
    } on FormatException {
      return null;
    }
  }

  ChatTarget? get liveVideo {
    if (_player case {'videoDetails': {'videoId': String id, 'isLive': true}}) {
      final video = ChatTarget.video(id);
      return video?.value == id ? video : null;
    }
    return null;
  }

  StreamMetadata? get offlineMetadata {
    if (_initial case {
      'metadata': {'channelMetadataRenderer': {'title': String name}},
    } when name.trim().isNotEmpty) {
      return (channel: name.trim(), isLive: false, title: null);
    }
    return null;
  }

  StreamMetadata? metadataFor(String target) {
    if (_player case {
      'videoDetails': {'videoId': String id, 'author': String author, 'title': String title},
    } when id == target && author.trim().isNotEmpty && title.trim().isNotEmpty) {
      return (channel: author.trim(), isLive: true, title: title.trim());
    }
    return null;
  }

  YouTubeAccess? get chat {
    if (_initial case {
      'contents': {
        'twoColumnWatchNextResults': {
          'conversationBar': {'liveChatRenderer': {'continuations': List<dynamic> entries}},
        },
      },
    }) {
      final next = _continuation(entries);
      final key = _keyPattern.firstMatch(_html)?.group(1);
      final context = _read(_contextPattern, _html);
      if (key != null && context is Map<String, dynamic> && next != null) {
        return (apiKey: key, context: context, token: next.token);
      }
    }
    return null;
  }
}

ChatContinuation? _continuation(List<dynamic> entries) {
  for (final entry in entries.whereType<Map<String, dynamic>>()) {
    for (final name in const [
      'invalidationContinuationData',
      'timedContinuationData',
      'reloadContinuationData',
    ]) {
      final value = entry[name];
      if (value case {'continuation': String token} when token.isNotEmpty) {
        final timeout = value['timeoutMs'];
        return (
          token: token,
          delay: Duration(milliseconds: timeout is int ? timeout.clamp(500, 60000) : 5000),
        );
      }
    }
  }
  return null;
}

/// The first batch contains history. Parse its continuation but leave message
/// decoding lazy so those messages never enter the speech queue.
class YouTubeBatch {
  const YouTubeBatch._(this._actions, this.next);

  factory YouTubeBatch.parse(String json) {
    if (jsonDecode(json) case {
      'continuationContents': {'liveChatContinuation': Map<String, dynamic> chat},
    }) {
      final actions = chat['actions'];
      final continuations = chat['continuations'];
      return YouTubeBatch._(
        actions is List<dynamic> ? actions : const [],
        continuations is List<dynamic> ? _continuation(continuations) : null,
      );
    }
    throw const FormatException('Missing live chat data');
  }

  final List<dynamic> _actions;
  final ChatContinuation? next;

  bool get ended => _actions.any(
    (action) =>
        action is Map<String, dynamic> &&
        (action['showLiveChatReplayAction'] != null || action['liveChatEndedAction'] != null),
  );

  Iterable<ChatMessage> get messages sync* {
    for (final action in _actions) {
      if (action case {
        'addChatItemAction': {
          'item': {
            'liveChatTextMessageRenderer':
                final Map<String, dynamic> renderer &&
                {
                  'id': String id,
                  'authorName': {'simpleText': String username},
                  'message': {'runs': List<dynamic> runs},
                },
          },
        },
      }) {
        final message = StringBuffer();
        final emotes = <EmotePosition>[];
        for (final run in runs) {
          if (run case {'text': String text}) {
            message.write(text);
          } else if (run case {'emoji': Map<String, dynamic> emoji}) {
            final label = _emojiLabel(emoji);
            emotes.add(
              EmotePosition(
                startPosition: message.length,
                endPosition: message.length + label.length - 1,
              ),
            );
            message.write(label);
          }
        }

        final micros = int.tryParse(renderer['timestampUsec'].toString());
        final userId = renderer['authorExternalChannelId'];
        yield ChatMessage(
          source: MessageSource.youtube,
          sentAt: micros != null && micros > 0 && micros <= 8640000000000000000
              ? DateTime.fromMicrosecondsSinceEpoch(micros, isUtc: true)
              : DateTime.now().toUtc(),
          id: id,
          username: username,
          userId: userId is String ? userId : '',
          rawMessage: message.toString(),
          emotePositions: emotes.isEmpty ? const [] : List.unmodifiable(emotes),
        );
      }
    }
  }

  static String _emojiLabel(Map<String, dynamic> emoji) {
    for (final key in const ['shortcuts', 'searchTerms']) {
      if (emoji[key] case [String label, ...] when label.isNotEmpty) return label;
    }
    final id = emoji['emojiId'];
    return id is String && id.isNotEmpty ? id : 'unknown_emoji';
  }
}
