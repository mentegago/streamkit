import '../../models/messages/chat_message.dart';

enum SourceStatus { idle, connecting, connected, reconnecting, failed, ended }

/// Each attempt gets a fresh transport, including retries of the same target.
abstract class SourceService {
  late void Function() connected;
  late void Function(ChatMessage) message;
  late void Function(String reason, {bool terminal, bool ambiguous, bool ended})
      failed;
  void connect(String target);
  void close();
}
