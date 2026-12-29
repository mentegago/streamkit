import 'dart:async';

import 'package:flutter/foundation.dart' show SynchronousFuture;
import 'package:flutter_test/flutter_test.dart';
import 'package:streamkit_tts/models/app_settings.dart';
import 'package:streamkit_tts/models/enums/languages_enum.dart';
import 'package:streamkit_tts/services/middlewares/middleware.dart';
import 'package:streamkit_tts/services/speech/speech_pipeline.dart';
import 'package:streamkit_tts/services/speech/speech_queue.dart';

import 'support/reader_fixture.dart';

void main() {
  test('one draft passes through the registered order and leaves the input intact', () {
    final input = chat(tw, 'hello');
    late SpeechContext first;
    final rules = <Middleware>[
      (context) {
        first = context;
        context.text += ' world';
        return MiddlewareResult.next;
      },
      (context) {
        expect(context, same(first));
        expect(context.chat, same(input));
        expect(context.chat.rawMessage, 'hello');
        context.text = context.text.toUpperCase();
        context.language = Language.french;
        return MiddlewareResult.next;
      },
    ];
    final pipeline = SpeechPipeline(settings: () => const AppSettings(), middleware: rules);
    rules.clear();
    final result = pipeline.process(input);
    // Plain rules produce a synchronous value. A finished request is independent
    // of the mutable draft that the middleware used to produce it.
    first.text = 'changed';
    expect(result, (text: 'HELLO WORLD', language: Language.french));
    expect(input.rawMessage, 'hello');
  });

  test('skip and finish both short-circuit the remaining rules synchronously', () {
    final pipeline = SpeechPipeline(
      settings: () => const AppSettings(),
      middleware: [
        (context) =>
            context.text == 'blocked' ? MiddlewareResult.skip : MiddlewareResult.finish,
        (_) => fail('A later rule ran after a terminal result'),
      ],
    );
    expect(pipeline.process(chat(tw, 'blocked')), isNull);
    expect(pipeline.process(chat(yt, 'done')), (text: 'done', language: Language.english));
  });

  test('interleaved async rules keep their own text, language and settings snapshot', () async {
    var settings = const AppSettings();
    var snapshots = 0;
    final pause = Completer<void>();
    final pipeline = SpeechPipeline(
      settings: () {
        snapshots++;
        return settings;
      },
      middleware: [
        (context) async {
          context.language = context.chat.source == tw ? Language.japanese : Language.french;
          if (context.chat.source == tw) await pause.future;
          context.text += '!';
          return MiddlewareResult.next;
        },
        (context) async {
          if (!context.settings.get(Settings.readUsername)) return MiddlewareResult.finish;
          context.text = '${context.chat.username} ${context.text}';
          return MiddlewareResult.next;
        },
        (context) {
          context.text = context.text.toUpperCase();
          return MiddlewareResult.next;
        },
      ],
    );
    final first = pipeline.process(chat(tw, 'one', username: 'Hana'));
    settings = Settings.readUsername.put(settings, false);
    final second = await pipeline.process(chat(yt, 'two'));
    pause.complete();
    expect(second, (text: 'two!', language: Language.french));
    expect(await first, (text: 'HANA ONE!', language: Language.japanese));
    expect(snapshots, 2);
  });

  testWidgets('an immediately resolved Future can still reach the output', (tester) async {
    final output = FakeOutput();
    final queue = SpeechQueue(
      pipeline: SpeechPipeline(
        settings: () => const AppSettings(),
        middleware: [(_) => SynchronousFuture(MiddlewareResult.next)],
      ),
      output: output,
    );
    addTearDown(queue.dispose);
    final input = chat(tw, 'instant');
    queue.enqueue(input);
    await tester.pump();
    expect(output.work.keys, ['instant']);
    output.finish(input);
    await tester.pump();
    expect(output.played, ['instant']);
  });
}
