import '../../models/enums/message_source.dart';
import 'package:streamkit_tts/models/config_model.dart';
import 'package:streamkit_tts/models/messages/chat_message.dart';
import 'package:streamkit_tts/models/messages/message.dart';
import 'package:streamkit_tts/services/middlewares/middleware.dart';

class UserFilterMiddleware implements Middleware {
  final Config _config;

  UserFilterMiddleware({required config}) : _config = config;

  @override
  Future<Message?> process(Message message) async {
    if (message is! ChatMessage) return message;

    final source = message.source;
    final youtube = source == MessageSource.youtube;
    final id = youtube ? message.userId : message.username.toLowerCase();
    final matched = _config.get(Settings.users(source)).contains(id) ||
        (youtube && _config.get(Settings.legacyIds).contains(id.toLowerCase()));
    return matched == _config.get(Settings.whitelist(source)) ? message : null;
  }
}
