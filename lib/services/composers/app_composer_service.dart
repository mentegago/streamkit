import '../../models/config_model.dart';
import '../../models/enums/message_source.dart';
import '../../models/messages/chat_message.dart';
import '../../models/messages/message.dart';
import '../../models/messages/prepared_message.dart';
import '../middlewares/middleware.dart';
import '../outputs/output_service.dart';
import '../sources/source_manager.dart';

class _Slot {
  final MessageSource source;
  final DateTime sentAt;
  PreparedMessage? audio;
  _Slot(this.source, this.sentAt);
}

class AppComposerService {
  final SourceManager sources;
  final List<Middleware> middlewares;
  final OutputService outputService;
  final List<_Slot> _pending = [];
  static const _capacity = 10;
  bool _playing = false;
  static const timeout = Duration(seconds: 10);

  AppComposerService(
      {required this.sources,
      required this.middlewares,
      required this.outputService}) {
    sources.onMessage = _enqueue;
    sources.clearPending = (source) {
      for (final slot in _pending
          .where((s) => source == null || s.source == source)
          .toList()) {
        _discard(slot);
      }
      _play();
    };
  }

  void _discard(_Slot slot) {
    _pending.remove(slot);
    if (slot.audio != null) outputService.cancelPreparedMessage(slot.audio!);
  }

  void _enqueue(ChatMessage incoming) async {
    // A delayed poll must not displace newer messages already waiting.
    final slot = _Slot(incoming.source, incoming.sentAt);
    if (_pending.length == _capacity &&
        slot.sentAt.isBefore(_pending.first.sentAt)) {
      return;
    }
    // Insert after equal timestamps to preserve arrival order for ties.
    final later = _pending.indexWhere((s) => s.sentAt.isAfter(slot.sentAt));
    _pending.insert(later == -1 ? _pending.length : later, slot);
    if (_pending.length > _capacity) {
      _discard(_pending.first);
      _play();
    }
    final mode = sources.config.get(Settings.announce);
    final announce = mode == Announcement.always ||
        (mode == Announcement.multiple && sources.connectedCount > 1);
    try {
      Message? message = incoming;
      for (final middleware in middlewares) {
        if (!_pending.contains(slot) || message == null) return;
        if (message.isSuggestedSpeechMessageFinalized) break;
        message = await middleware.process(message).timeout(timeout);
      }
      if (!_pending.contains(slot) || message == null) return;
      if (announce && message is ChatMessage) {
        message = message.copyWith(
            suggestedSpeechMessage:
                '${incoming.source.label}, ${message.suggestedSpeechMessage}');
      }
      final future = outputService.prepareMessage(message);
      final audio = await future.timeout(timeout, onTimeout: () {
        future.then(outputService.cancelPreparedMessage, onError: (_) {});
        throw StateError('Audio preparation timed out');
      });
      if (!_pending.contains(slot)) {
        await outputService.cancelPreparedMessage(audio);
        return;
      }
      slot.audio = audio;
    } catch (_) {
      // A failed message must not block the next ready slot.
    } finally {
      if (slot.audio == null) _pending.remove(slot);
      _play();
    }
  }

  void _play() async {
    if (_playing) return;
    _playing = true;
    try {
      while (_pending.isNotEmpty && _pending.first.audio != null) {
        final audio = _pending.removeAt(0).audio!;
        try {
          await outputService.playMessage(audio);
        } catch (_) {
          await outputService.cancelPreparedMessage(audio);
        }
      }
    } finally {
      _playing = false;
    }
  }
}
