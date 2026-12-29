import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart';
import 'package:rxdart/rxdart.dart';
import 'package:streamkit_tts/services/outputs/mp3_player.dart';

// Like just_audio, replay the latest processing state to a new listener.
class _Player extends Fake implements AudioPlayer {
  final states = BehaviorSubject.seeded(ProcessingState.idle);
  final calls = <String>[];
  final requested = Completer<void>();
  Completer<void>? loading;
  Completer<void>? playGate;

  @override
  Stream<ProcessingState> get processingStateStream => states;

  @override
  Future<Duration?> setFilePath(
    String path, {
    Duration? initialPosition,
    bool preload = true,
    dynamic tag,
  }) async {
    calls.add(path);
    await loading?.future;
    return null;
  }

  @override
  Future<Duration?> setAsset(
    String assetPath, {
    String? package,
    bool preload = true,
    Duration? initialPosition,
    dynamic tag,
  }) async {
    calls.add('asset $assetPath');
    return null;
  }

  @override
  Future<void> pause() async => calls.add('pause');

  @override
  Future<void> play() async {
    calls.add('play');
    if (!requested.isCompleted) requested.complete();
    await playGate?.future;
  }

  @override
  Future<void> stop() async => calls.add('stop');

  @override
  Future<void> dispose() async => calls.add('dispose');
}

void main() {
  const silence = 'asset assets/silence.mp3';
  late _Player player;
  late Mp3Player audio;

  void start({bool warmUp = false}) {
    player = _Player();
    audio = Mp3Player(const Stream.empty(), player: player, warmUp: warmUp);
    addTearDown(() async {
      await audio.close();
      expect(player.states.hasListener, isFalse);
      await player.states.close();
    });
  }

  testWidgets('the first message waits for silent warm-up and reuses its decoder', (
    tester,
  ) async {
    start(warmUp: true);
    final speech = audio.playFile('first.mp3');
    player.states.add(ProcessingState.ready);
    await tester.pump();
    expect(player.calls, [silence, 'play']);
    player.states.add(ProcessingState.completed);
    await tester.pump();
    expect(player.calls, [silence, 'play', 'pause', 'first.mp3']);
    player.states.add(ProcessingState.ready);
    await tester.pump();
    player.states.add(ProcessingState.completed);
    await tester.pump();
    await speech;
    expect(player.calls, [silence, 'play', 'pause', 'first.mp3', 'play', 'stop']);
  });

  testWidgets('warm-up failure allows the first message to play', (tester) async {
    start(warmUp: true);
    final speech = audio.playFile('first.mp3');
    await tester.pump();
    await tester.pump(const Duration(seconds: 6));
    expect(player.calls, [silence, 'stop', 'first.mp3']);
    player.states.add(ProcessingState.ready);
    await tester.pump();
    player.states.add(ProcessingState.completed);
    await tester.pump();
    await speech;
    expect(player.calls, [silence, 'stop', 'first.mp3', 'play', 'stop']);
  });

  testWidgets('startup idle and zero-duration completion do not skip speech', (tester) async {
    start();
    final speech = audio.playFile('first.mp3');
    await tester.pump();
    player.states.add(ProcessingState.loading);
    player.states.add(ProcessingState.completed);
    await tester.pump();
    expect(player.calls, ['first.mp3']);
    player.states.add(ProcessingState.ready);
    await tester.pump();
    player.states.add(ProcessingState.idle);
    await tester.pump();
    expect(player.calls, ['first.mp3', 'play']);
    player.states.add(ProcessingState.completed);
    await tester.pump();
    await speech;
    expect(player.calls, ['first.mp3', 'play', 'stop']);
  });

  testWidgets('a short clip may finish before play returns', (tester) async {
    start();
    player.playGate = Completer<void>();
    player.states.add(ProcessingState.ready);
    final speech = audio.playFile('short.mp3');
    await tester.pump();
    player.states.add(ProcessingState.completed);
    player.states.add(ProcessingState.idle);
    await tester.pump();
    player.playGate!.complete();
    await tester.pump();
    await speech;
    expect(player.calls, ['short.mp3', 'play', 'stop']);
  });

  testWidgets('a stalled player releases the device even if it never becomes ready', (
    tester,
  ) async {
    start();
    final result = expectLater(audio.playFile('stalled.mp3'), throwsA(isA<TimeoutException>()));
    await tester.pump();
    await tester.pump(const Duration(seconds: 31));
    await result;
    expect(player.calls, ['stalled.mp3', 'stop']);
    expect(player.states.hasListener, isFalse);
  });

  testWidgets('a load that completes after timeout cannot play over the next message', (
    tester,
  ) async {
    start();
    final loading = player.loading = Completer<void>();
    final result = expectLater(audio.playFile('late.mp3'), throwsA(isA<TimeoutException>()));
    await tester.pump();
    await tester.pump(const Duration(seconds: 31));
    await result;
    player.loading = null;
    final next = audio.playFile('next.mp3');
    player.states.add(ProcessingState.ready);
    loading.complete();
    await tester.pump();
    player.states.add(ProcessingState.completed);
    await tester.pump();
    await next;
    expect(player.calls, ['late.mp3', 'stop', 'next.mp3', 'play', 'stop']);
  });

  test('closing during warm-up cancels the waiting message without an idle event', () async {
    start(warmUp: true);
    final speech = audio.playFile('first.mp3');
    await audio.close();
    await speech.timeout(const Duration(seconds: 1));
    expect(player.calls, [silence, 'stop', 'dispose']);
  });

  test('shutdown interrupts a play request that never returns', () async {
    start();
    player.playGate = Completer<void>();
    player.states.add(ProcessingState.ready);
    final speech = audio.playFile('first.mp3');
    await player.requested.future;
    await audio.close();
    await speech.timeout(const Duration(seconds: 1));
    expect(player.calls, ['first.mp3', 'play', 'stop', 'dispose']);
  });
}
