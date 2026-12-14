import '../../models/stream_metadata.dart';
import '../../models/messages/chat_message.dart';

enum SourceStatus {
  idle,
  waiting,
  connecting,
  connected,
  reconnecting,
  failed,
  ended
}

/// Each attempt gets a fresh transport, including retries of the same target.
abstract class SourceService {
  late void Function() connected;
  void Function(String videoId)? onVideoResolved;
  void Function(StreamMetadata)? onMetadata;
  void Function(String? roomId, Map<String, String> images)? onEmoteImages;
  late void Function(ChatMessage) message;
  late void Function(String reason, {bool terminal, bool ambiguous, bool ended})
      failed;
  void connect(String target);
  void close();
}
