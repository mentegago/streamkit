import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

/// Plays one clip at a time. Only the active clip needs a local file on Windows.
class Mp3Player {
  Mp3Player(
    Stream<double> volume, {
    AudioPlayer? player,
    bool? warmUp,
    Future<Directory> Function() temporaryDirectory = getTemporaryDirectory,
  }) : _player = player ?? createAudioPlayer(),
       _temporaryDirectory = temporaryDirectory {
    _volume = volume.listen((level) => unawaited(_setVolume(level)));
    _startup = (warmUp ?? Platform.isWindows) ? _warmUp() : Future<void>.value();
  }

  // Automatic session activation can swallow the first Windows play request
  // even after the native decoder has reported ready.
  static AudioPlayer createAudioPlayer() =>
      AudioPlayer(handleAudioSessionActivation: !Platform.isWindows);

  final AudioPlayer _player;
  final Future<Directory> Function() _temporaryDirectory;
  late final StreamSubscription<double> _volume;
  late final _directory = _temporaryDirectory().then(
    (dir) => Directory(p.join(dir.path, 'StreamKit')).create(recursive: true),
  );
  late final Future<void> _startup;
  Completer<void>? _interrupt;
  Future<void>? _closing;

  Future<void> _setVolume(double percent) async {
    try {
      await _player.setVolume(percent / 100);
    } catch (error) {
      debugPrint('Could not change speech volume (${error.runtimeType})');
    }
  }

  Future<void> _warmUp() async {
    try {
      await _playClip('assets/silence.mp3', warmUp: true);
    } catch (error) {
      // A missing device at launch must not disable later speech.
      debugPrint('Could not warm up speech audio (${error.runtimeType})');
    }
  }

  Future<void> play(Uint8List bytes) async {
    if (_closing != null) return;
    final directory = await _directory;
    if (_closing != null) return;
    final file = File(p.join(directory.path, '${const Uuid().v4()}.mp3'));
    try {
      await file.writeAsBytes(bytes);
      await playFile(file.path);
    } finally {
      if (await file.exists()) await file.delete();
    }
  }

  /// Play an existing file. Its owner may delete it once playback returns.
  Future<void> playFile(String path) async {
    await _startup;
    if (_closing == null) await _playClip(path);
  }

  Future<void> _playClip(String path, {bool warmUp = false}) async {
    if (_interrupt != null) throw StateError('Audio playback must be serial');
    final interrupted = _interrupt = Completer<void>();
    final timeout = Duration(seconds: warmUp ? 5 : 30);
    StreamIterator<ProcessingState>? states;

    Future<void> playWhenReady() async {
      if (warmUp) {
        await _player.setAsset(path);
      } else {
        await _player.setFilePath(path);
      }
      if (interrupted.isCompleted) return;
      // Loading can finish while Windows is still idle. Listen across play()
      // so we also catch a short clip that finishes before play() returns.
      final events = states = StreamIterator(_player.processingStateStream);
      var started = false;
      while (await events.moveNext()) {
        if (interrupted.isCompleted) return;
        if (!started && events.current == ProcessingState.ready) {
          started = true;
          await _player.play();
        } else if (started && events.current == ProcessingState.completed) {
          if (warmUp) await _player.pause(); // Retain the initialized decoder.
          return;
        }
      }
      if (!interrupted.isCompleted) throw StateError('Audio state stream ended');
    }

    var keepWarm = false;
    try {
      // A device can hang during load, play, or either state transition. The
      // whole clip shares one deadline and shutdown can interrupt any step.
      await Future.any([playWhenReady(), interrupted.future]).timeout(timeout);
      keepWarm = warmUp && !interrupted.isCompleted;
    } finally {
      if (!interrupted.isCompleted) interrupted.complete();
      // Detach from just_audio's broadcast stream immediately. Its listener
      // cleanup is independent of stopping or reusing the native decoder.
      unawaited(states?.cancel());
      _interrupt = null;
      if (!keepWarm) await (_closing ?? _player.stop());
    }
  }

  Future<void> close() => _closing ??= _finish();

  Future<void> _finish() async {
    final active = _interrupt;
    if (active != null && !active.isCompleted) active.complete();
    await _volume.cancel();
    try {
      await _player.stop();
    } finally {
      await _player.dispose();
    }
  }
}
