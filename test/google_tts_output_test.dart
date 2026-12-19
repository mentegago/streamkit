import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart';
import 'package:rxdart/rxdart.dart';
import 'package:streamkit_tts/services/outputs/google_tts_output.dart';

class _Player implements AudioPlayer {
  final states = BehaviorSubject.seeded(ProcessingState.idle);
  final calls = <String>[];

  @override
  Stream<ProcessingState> get processingStateStream => states;

  @override
  Future<Duration?> setFilePath(String path,
      {Duration? initialPosition, bool preload = true, dynamic tag}) async {
    calls.add(path);
    return null;
  }

  @override
  Future<Duration?> setAsset(String assetPath,
          {String? package,
          bool preload = true,
          Duration? initialPosition,
          dynamic tag}) =>
      setFilePath(assetPath);

  @override
  Future<void> pause() async => calls.add('pause');

  @override
  Future<void> play() async => calls.add('play');

  @override
  Future<void> stop() async => calls.add('stop');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets('silent warm-up retains the native player', (tester) async {
    final player = _Player();
    addTearDown(player.states.close);
    final warmUp = warmUpAudio(player);
    player.states.add(ProcessingState.ready);
    await tester.pump();
    player.states.add(ProcessingState.completed);
    await tester.pump();
    await warmUp;
    expect(player.calls, ['assets/silence.mp3', 'play', 'pause']);
  });

  testWidgets('warm-up failure allows the first message to play',
      (tester) async {
    final player = _Player();
    addTearDown(player.states.close);
    final warmUp = warmUpAudio(player);
    await tester.pump();
    await tester.pump(const Duration(seconds: 6));
    await warmUp;
    final speech = playAudioFile(player, 'first.mp3');
    player.states.add(ProcessingState.ready);
    await tester.pump();
    player.states.add(ProcessingState.completed);
    await tester.pump();
    await speech;
    expect(player.calls,
        ['assets/silence.mp3', 'stop', 'first.mp3', 'play', 'stop']);
  });

  testWidgets('startup idle and zero-duration completion do not skip speech',
      (tester) async {
    final player = _Player();
    addTearDown(player.states.close);
    final playback = playAudioFile(player, 'first.mp3');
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
    await playback;
    expect(player.calls, ['first.mp3', 'play', 'stop']);
  });

  testWidgets('a stalled load releases the player', (tester) async {
    final player = _Player();
    addTearDown(player.states.close);
    final result = expectLater(
        playAudioFile(player, 'stalled.mp3'), throwsA(isA<TimeoutException>()));
    await tester.pump();
    await tester.pump(const Duration(seconds: 31));
    await result;
    expect(player.calls, ['stalled.mp3', 'stop']);
  });
}
