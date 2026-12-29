import 'dart:async';

import 'package:twitch_chat/twitch_chat.dart';

import '../../models/messages/chat_message.dart' as streamkit;
import '../twitch_metadata_repository.dart';
import 'source_service.dart';
import 'twitch_message_mapper.dart';

class TwitchChatSource extends SourceService {
  TwitchChatSource(super.target, super.events, {TwitchMetadataRepository? repository})
    : _repository = repository ?? TwitchMetadataRepository();

  final TwitchMetadataRepository _repository;
  final _mapper = TwitchMessageMapper();
  TwitchChat? _twitchChat;
  StreamSubscription<streamkit.ChatMessage>? _messages;

  @override
  void connect() {
    final channel = target.value;
    final twitchChat = TwitchChat(
      channel,
      'justinfan1243',
      '',
      onConnected: events.connected,
      onDone: () => events.failed(SourceProblem.disconnected),
      onError: () => events.failed(SourceProblem.unreachable),
    );
    _twitchChat = twitchChat;
    _messages = twitchChat.chatStream
        .map(_mapper.map)
        .listen(events.message, onError: (_) => events.failed(SourceProblem.disconnected));
    twitchChat.connect();
    _repository.watchStream(channel, (info) => events.onMetadata?.call(info));
    unawaited(_repository.channelEmotes(channel).then(_mapper.addEmotes));
    unawaited(_repository.globalEmotes().then(_mapper.addEmotes));
  }

  @override
  void close() {
    unawaited(_messages?.cancel());
    _twitchChat?.close();
    _repository.close();
  }
}
