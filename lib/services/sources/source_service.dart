import '../../models/chat_target.dart';
import '../../models/messages/chat_message.dart';
import '../../models/stream_metadata.dart';

enum SourceStatus {
  idle,
  waiting,
  connecting,
  connected,
  reconnecting,
  failed,
  ended;

  bool get running => switch (this) {
    waiting || connecting || connected || reconnecting => true,
    idle || failed || ended => false,
  };

  bool get editable => this == idle || this == ended;
}

typedef SourceFactory = SourceService Function(ChatTarget target, SourceEvents events);

/// The transport describes the failure. The session owns retry policy.
enum SourceFailure { transient, ambiguous, terminal, ended }

/// The UI translates the reason when it renders a connection. The retry
/// decision is separate because the same problem can be temporary or final.
enum SourceProblem {
  disconnected,
  unreachable,
  timedOut,
  couldNotConnect,
  rateLimited,
  videoUnavailable,
  unavailable,
  noLiveStream,
  chatNotEnabled,
  unexpectedResponse,
  streamEnded,
  chatUnavailable,
  unexpectedChatResponse,
}

/// Handlers are installed as a unit before the transport can receive data.
class SourceEvents {
  const SourceEvents({
    required this.connected,
    required this.message,
    required this.onFailure,
    this.onResolved,
    this.onMetadata,
  });

  final void Function() connected;
  final void Function(ChatMessage) message;
  final void Function(SourceProblem reason, SourceFailure kind) onFailure;
  final void Function(ChatTarget)? onResolved;
  final void Function(StreamMetadata)? onMetadata;

  void failed(SourceProblem reason, {SourceFailure kind = SourceFailure.transient}) =>
      onFailure(reason, kind);
}

/// Each attempt gets a fresh transport, including retries of the same target.
abstract class SourceService {
  SourceService(this.target, this.events);

  final ChatTarget target;
  final SourceEvents events;
  void connect();
  void close();
}
