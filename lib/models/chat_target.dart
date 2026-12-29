import '../utils/youtube_util.dart';
import 'enums/message_source.dart';

/// Channels can be resumed. A direct video is deliberately session-only.
class ChatTarget {
  const ChatTarget._(this.source, this.value, {this.isVideo = false});

  final MessageSource source;
  final String value;
  final bool isVideo;

  /// Discovery has its own polling deadline. Direct chat connections use
  /// the session's much shorter timeout.
  bool get needsDiscovery => source == MessageSource.youtube && !isVideo;

  static final _twitchName = RegExp(r'^[a-zA-Z0-9_]{1,25}$');

  static ChatTarget? channel(MessageSource source, String input) {
    final raw = input.trim();
    final value = switch (source) {
      MessageSource.twitch => _twitchName.hasMatch(raw) ? raw.toLowerCase() : null,
      MessageSource.youtube => raw.youtubeChannel,
    };
    return value == null ? null : ChatTarget._(source, value);
  }

  static ChatTarget? video(String input) {
    final id = input.trim().youtubeVideoId;
    return id == null ? null : ChatTarget._(MessageSource.youtube, id, isVideo: true);
  }
}
