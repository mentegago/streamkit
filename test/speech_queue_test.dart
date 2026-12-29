import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:streamkit_tts/models/enums/message_source.dart';
import 'package:streamkit_tts/services/middlewares/middleware.dart';
import 'package:streamkit_tts/services/sources/source_manager.dart';
import 'package:streamkit_tts/services/speech/speech_pipeline.dart';
import 'package:streamkit_tts/services/speech/speech_queue.dart';
import 'support/reader_fixture.dart';

void main() {
  late ReaderFixture reader;
  late SourceManager manager;
  late FakeOutput speech;
  late Map<MessageSource, FakeChat> chats;
  setUp(() {
    reader = ReaderFixture();
    manager = reader.manager;
    speech = reader.speech;
    chats = reader.chats;
  });
  tearDown(() => reader.dispose());

  testWidgets('a delayed YouTube poll cannot evict newer Twitch messages', (tester) async {
    final now = DateTime.utc(2026, 12, 13, 12);
    final recent = List.generate(
      10,
      (i) => chat(tw, 't$i', sentAt: now.subtract(const Duration(seconds: 5))),
    );
    for (final message in recent) {
      reader.queue.enqueue(message);
    }
    for (var i = 0; i < 20; i++) {
      reader.queue.enqueue(
        chat(yt, 'old$i', sentAt: now.subtract(const Duration(minutes: 30))),
      );
    }
    expect(speech.work.keys, recent.map((m) => m.id));
    for (final message in recent.reversed) {
      speech.finish(message);
    }
    await tester.pump();
    expect(speech.played, recent.map((m) => m.id));
  });

  testWidgets('mixed sources retain the ten newest and play by send time', (tester) async {
    final messages = List.generate(
      11,
      (i) => chat(i.isEven ? tw : yt, '$i', sentAt: DateTime.utc(2026, 1, 1, 0, 0, i)),
    );
    for (final i in [0, 2, 4, 6, 8, 10, 1, 3, 5, 7, 9]) {
      reader.queue.enqueue(messages[i]);
    }
    // Completing an in-flight preparation makes room for the last arrival.
    speech.finish(messages.first);
    await tester.pump();
    for (final message in messages.skip(1).toList().reversed) {
      speech.finish(message);
    }
    await tester.pump();
    expect(speech.played, messages.skip(1).map((m) => m.id));
  });

  testWidgets('a burst only prepares the newest waiting work as capacity frees up', (
    tester,
  ) async {
    final messages = List.generate(200, (i) => chat(tw, 'message-$i'));
    for (final message in messages) {
      reader.queue.enqueue(message);
    }
    expect(speech.work.length, SpeechQueue.capacity);
    expect(reader.queue.pendingCount, SpeechQueue.capacity);
    for (final message in messages.take(SpeechQueue.capacity)) {
      speech.finish(message);
    }
    await tester.pump();
    final kept = messages.skip(messages.length - SpeechQueue.capacity);
    expect(speech.work.length, 2 * SpeechQueue.capacity);
    for (final message in kept) {
      speech.finish(message);
    }
    await tester.pump();
    expect(speech.played, kept.map((m) => m.id));
  });

  testWidgets('blocked chat cannot evict speech or trigger an extra rebuild', (tester) async {
    final queue = SpeechQueue(
      pipeline: SpeechPipeline(
        settings: () => reader.config.current,
        middleware: [
          (context) =>
              context.chat.id == 'blocked' ? MiddlewareResult.skip : MiddlewareResult.next,
        ],
      ),
      output: speech,
    );
    addTearDown(queue.dispose);
    var changes = 0;
    queue.addListener(() => changes++);
    final messages = List.generate(SpeechQueue.capacity, (i) => chat(yt, 'song-$i'));
    messages.forEach(queue.enqueue);
    queue.enqueue(chat(tw, 'blocked'));
    expect(changes, SpeechQueue.capacity);
    expect(queue.pendingCount, SpeechQueue.capacity);
    for (final message in messages.reversed) {
      speech.finish(message);
    }
    await tester.pump();
    expect(speech.played, messages.map((m) => m.id));
  });

  testWidgets('async lookups reserve order and never start audio after stop', (tester) async {
    final first = Completer<MiddlewareResult>();
    final cancelled = Completer<MiddlewareResult>();
    final resumed = <String>[];
    final queue = SpeechQueue(
      pipeline: SpeechPipeline(
        settings: () => reader.config.current,
        middleware: [
          (context) => switch (context.chat.id) {
            'lookup' => first.future,
            'cancel' => cancelled.future,
            _ => MiddlewareResult.next,
          },
          (context) {
            resumed.add(context.chat.id);
            return MiddlewareResult.next;
          },
        ],
      ),
      output: speech,
    );
    addTearDown(queue.dispose);
    final next = chat(yt, 'next');
    queue
      ..enqueue(chat(yt, 'lookup'))
      ..enqueue(next)
      ..enqueue(chat(tw, 'cancel'));
    speech.finish(next);
    await tester.pump();
    expect(speech.played, isEmpty);
    queue.clearPending(tw);
    cancelled.complete(MiddlewareResult.next);
    first.complete(MiddlewareResult.skip);
    await tester.pump();
    expect(speech.played, ['next']);
    expect(speech.work.keys, ['next']);
    expect(resumed, ['next']);
  });

  testWidgets('a thrown or timed out rule cannot stall later audio or resume late', (
    tester,
  ) async {
    final slow = Completer<MiddlewareResult>();
    final reached = <String>[];
    final queue = SpeechQueue(
      pipeline: SpeechPipeline(
        settings: () => reader.config.current,
        middleware: [
          (context) => switch (context.text) {
            'broken' => throw StateError('bad rule'),
            'offline' => Future<MiddlewareResult>.error(StateError('no connection')),
            'slow' => slow.future,
            _ => MiddlewareResult.next,
          },
          (context) {
            reached.add(context.text);
            return MiddlewareResult.next;
          },
        ],
      ),
      output: speech,
    );
    addTearDown(queue.dispose);
    final next = chat(yt, 'next');
    queue
      ..enqueue(chat(tw, 'broken'))
      ..enqueue(chat(tw, 'offline'))
      ..enqueue(chat(tw, 'slow'))
      ..enqueue(next);
    speech.finish(next);
    await tester.pump();
    expect(speech.played, isEmpty);
    await tester.pump(const Duration(seconds: 11));
    expect(speech.played, ['next']);
    slow.complete(MiddlewareResult.next);
    await tester.pump();
    expect(reached, ['next']);
    expect(speech.work.keys, ['next']);
    expect(queue.pendingCount, 0);
  });

  testWidgets('stop all cannot advance a ready message from the other source', (tester) async {
    reader.start(tw, 'test');
    reader.start(yt, '12345678901');
    for (final c in chats.values) {
      c.events.connected();
    }
    final a = chat(tw, 'a'), b = chat(yt, 'b');
    chats[tw]!.events.message(a);
    chats[yt]!.events.message(b);
    speech.finish(b);
    await tester.pump();
    manager.stopAll();
    speech.finish(a);
    await tester.pump();
    expect(speech.played, isEmpty);
  });

  testWidgets('one queue preserves arrival order and skips cancelled work', (tester) async {
    reader.start(tw, 'test');
    reader.start(yt, '12345678901');
    for (final c in chats.values) {
      c.events.connected();
    }
    final a = chat(tw, 'a'), b = chat(yt, 'b'), c = chat(yt, 'c'), d = chat(tw, 'd');
    for (final m in [a, b, c, d]) {
      chats[m.source]!.events.message(m);
    }
    speech.finish(b);
    await tester.pump();
    expect(speech.played, isEmpty);
    speech.finish(a);
    await tester.pump();
    expect(speech.played, ['a', 'b']);
    speech.finish(d);
    manager.stop(yt);
    speech.finish(c);
    await tester.pump();
    expect(speech.played, ['a', 'b', 'd']);
  });

  testWidgets('clearing drops prepared and in-flight work while playback finishes', (
    tester,
  ) async {
    final a = chat(tw, 'a'), b = chat(yt, 'b'), c = chat(tw, 'c');
    final playing = Completer<void>();
    final queue = reader.queue;
    queue
      ..enqueue(a)
      ..enqueue(b)
      ..enqueue(c);
    speech.finish(a, play: () => playing.future);
    speech.finish(b);
    await tester.pump();
    expect(queue.pendingCount, 2);
    expect(queue.speaking, isTrue);
    queue.clearPending();
    expect(queue.pendingCount, 0);
    expect(queue.speaking, isTrue);
    speech.finish(c);
    await tester.pump();
    expect(speech.played, ['a']);
    playing.complete();
    await tester.pump();
    expect(queue.speaking, isFalse);
    expect(speech.played, ['a']);
  });

  testWidgets('late audio is ignored and playback failure advances the queue', (tester) async {
    final a = chat(tw, 'late'), b = chat(tw, 'fails'), c = chat(yt, 'next');
    reader.queue
      ..enqueue(a)
      ..enqueue(b)
      ..enqueue(c);
    speech.finish(b, play: () async => throw StateError('unavailable'));
    speech.finish(c);
    await tester.pump(const Duration(seconds: 11));
    expect(speech.played, ['fails', 'next']);
    speech.finish(a);
    await tester.pump();
    expect(speech.played, ['fails', 'next']);
    expect(reader.queue.pendingCount, 0);
  });

  testWidgets('the speaking source follows actual playback, never preparation', (tester) async {
    final first = chat(tw, 'a'), second = chat(yt, 'b');
    final finishFirst = Completer<void>(), finishSecond = Completer<void>();
    reader.queue
      ..enqueue(first)
      ..enqueue(second);
    speech.finish(second, play: () => finishSecond.future);
    await tester.pump();
    expect(reader.queue.speakingSource, isNull);
    speech.finish(first, play: () => finishFirst.future);
    await tester.pump();
    expect(reader.queue.speakingSource, tw);
    finishFirst.complete();
    await tester.pump();
    expect(reader.queue.speakingSource, yt);
    finishSecond.complete();
    await tester.pump();
    expect(reader.queue.speakingSource, isNull);
  });

  testWidgets('shutdown joins active playback and skips ready audio', (tester) async {
    final first = chat(tw, 'playing'), second = chat(yt, 'ready');
    final end = Completer<void>();
    final queue = reader.queue;
    queue
      ..enqueue(first)
      ..enqueue(second);
    speech.finish(first, play: () => end.future);
    speech.finish(second);
    await tester.pump();
    final closing = queue.close();
    expect(queue.close(), same(closing));
    expect(speech.closed, isTrue);
    end.complete();
    await closing;
    expect(speech.played, ['playing']);
    expect(queue.speaking, isFalse);
  });

  testWidgets('shutdown rejects new messages and late work never plays', (tester) async {
    final message = chat(yt, 'first');
    reader.queue.enqueue(message);
    await reader.queue.close();
    reader.queue.enqueue(chat(tw, 'ignored'));
    speech.finish(message);
    await tester.pump();
    expect(speech.work.keys, ['first']);
    expect(speech.closed, isTrue);
    expect(speech.played, isEmpty);
  });
}
