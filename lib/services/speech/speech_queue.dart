import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../models/enums/message_source.dart';
import '../../models/messages/chat_message.dart';
import '../../models/messages/speech_request.dart';
import '../outputs/speech_output.dart';
import 'speech_pipeline.dart';

class _Slot {
  _Slot(this.source, this.sentAt);

  final MessageSource source;
  final DateTime sentAt;
  SpeechRequest? waiting;
  PreparedSpeech? audio;
}

/// Prepare concurrently but play serially, in send order across both chats.
class SpeechQueue extends ChangeNotifier {
  SpeechQueue({required this.pipeline, required this.output});

  final SpeechPipeline pipeline;
  final SpeechOutput output;
  static const capacity = 10;
  static const _timeout = Duration(seconds: 10);
  final _pending = <_Slot>[];
  int _preparing = 0;
  ({MessageSource source, Future<void> done})? _playing;
  Future<void>? _closing;
  (int, MessageSource?) _lastState = (0, null);

  int get pendingCount => _pending.length;
  bool get speaking => _playing != null;
  MessageSource? get speakingSource => _playing?.source;

  void enqueue(ChatMessage chat) {
    if (_closing != null) return;
    // An old poll must never displace newer work.
    if (_pending.length == capacity && chat.sentAt.isBefore(_pending.first.sentAt)) return;

    // Reject ordinary blocked messages before they can evict a valid one.
    _Slot? slot;
    final FutureOr<SpeechRequest?> request;
    try {
      // A cached lookup can complete inline, before we reserve a slot.
      request = pipeline.process(
        chat,
        canResume: () => slot == null || _pending.contains(slot),
      );
    } catch (error) {
      _report(error);
      return;
    }
    if (request == null) return;

    slot = _Slot(chat.source, chat.sentAt);
    // Insert after equal timestamps to preserve arrival order for ties.
    final later = _pending.indexWhere((s) => s.sentAt.isAfter(chat.sentAt));
    _pending.insert(later < 0 ? _pending.length : later, slot);
    if (_pending.length > capacity) _pending.removeAt(0);
    if (request is Future<SpeechRequest?>) {
      // Reserve the position before waiting for e.g. a BeatSaver lookup.
      unawaited(_resolve(slot, request));
    } else {
      slot.waiting = request;
    }
    _advance();
  }

  Future<void> _resolve(_Slot slot, Future<SpeechRequest?> request) async {
    try {
      slot.waiting = await request.timeout(_timeout);
    } catch (error) {
      _report(error);
    }
    if (slot.waiting == null) _pending.remove(slot);
    _advance();
  }

  /// Leave the active playback alone. Stop-all removes every waiting slot
  /// before trying to advance, so another source cannot slip through.
  void clearPending([MessageSource? source]) {
    _pending.removeWhere((slot) => source == null || slot.source == source);
    _advance();
  }

  void _advance() {
    if (_closing != null) return;
    // Eviction cannot cancel an existing download. Limit work in flight too,
    // so a burst never becomes an unbounded backlog of discarded requests.
    while (_preparing < capacity) {
      final next = _pending.where((slot) => slot.waiting != null).firstOrNull;
      if (next == null) break;
      final request = next.waiting!;
      next.waiting = null;
      _preparing++;
      unawaited(_prepare(next, request));
    }
    if (!speaking && _pending.firstOrNull?.audio != null) {
      final next = _pending.removeAt(0);
      _playing = (
        source: next.source,
        done: _play(next.audio!).whenComplete(() {
          _playing = null;
          _advance();
        }),
      );
    }
    final state = (pendingCount, speakingSource);
    if (_lastState == state) return;
    _lastState = state;
    notifyListeners();
  }

  Future<void> _prepare(_Slot slot, SpeechRequest request) async {
    try {
      final audio = await output.prepare(request).timeout(_timeout);
      if (_pending.contains(slot)) slot.audio = audio;
    } catch (error) {
      _pending.remove(slot);
      _report(error);
    } finally {
      _preparing--;
      _advance();
    }
  }

  Future<void> _play(PreparedSpeech audio) async {
    try {
      await audio();
    } catch (error) {
      _report(error);
    }
  }

  void _report(Object error) {
    // Chat text can be embedded in provider URLs and exception messages.
    if (_closing == null) debugPrint('Speech failed (${error.runtimeType})');
  }

  Future<void> close() => _closing ??= _finish();

  Future<void> _finish() async {
    _pending.clear();
    await Future.wait([output.close(), if (_playing case final playback?) playback.done]);
  }

  @override
  void dispose() {
    unawaited(close());
    super.dispose();
  }
}
