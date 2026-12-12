import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:cryptography/cryptography.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:streamkit_tts/app_version.dart';
import 'package:streamkit_tts/models/config_model.dart';
import 'package:streamkit_tts/screens/home/home.dart';
import 'package:streamkit_tts/screens/home/widgets/main_control.dart';
import 'package:streamkit_tts/screens/settings/config_group/update_config_group.dart';
import 'package:streamkit_tts/services/settings_repository.dart';
import 'package:streamkit_tts/services/sources/source_manager.dart';
import 'package:streamkit_tts/services/updates/release.dart';
import 'package:streamkit_tts/services/version_check_service.dart';
import 'package:streamkit_tts/widgets/config_container.dart';
import 'package:streamkit_tts/widgets/switch_settings.dart';

void main() {
  late Directory dir;
  late Config config;
  late VersionCheckService service;
  late Map<String, dynamic> metadata;
  late Map<String, dynamic> windows;
  late String key;
  late List<int> bytes;
  late int downloads;
  late List<bool> launches;
  final payload = utf8.encode('test setup');
  final algorithm = Ed25519();

  Future<void> prepare(int build,
      {String url =
          'https://cdn.example.org/files/windows.exe?version=1.2&source=feed'}) async {
    final pair = await algorithm.newKeyPair();
    key = base64Encode((await pair.extractPublicKey()).bytes);
    final hash = sha256.convert(payload).toString();
    final signature = await algorithm.sign(
        utf8.encode(jsonEncode(
            ['streamkit-windows-v1', build, '1.2', url, payload.length, hash])),
        keyPair: pair);
    metadata = {
      'latestBuildNumber': build,
      'latestVersion': '1.2',
      'downloadUrl': url,
      'fileSize': payload.length,
      'sha256': hash,
      'signature': base64Encode(signature.bytes)
    };
    windows = {'release': metadata};
    service = VersionCheckService(config,
        installed: true,
        key: key,
        clientFactory: () => MockClient((request) async {
              if (request.url.path == '/streamkit-config/app.json') {
                return http.Response(jsonEncode({'windows': windows}), 200);
              }
              expect(request.url.toString(), url);
              downloads++;
              return http.Response.bytes(bytes, 200);
            }),
        launch: (file, installer, marker, restart) async {
          expect(await marker.exists(), isTrue);
          expect(await file.readAsBytes(), payload);
          expect(installer.digest, hash);
          launches.add(restart);
        });
  }

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('sk-test-');
    config = Config(SettingsRepository(dir, dir));
    bytes = payload;
    downloads = 0;
    launches = [];
    await prepare(appBuildNumber + 1);
  });
  tearDown(() async {
    await config.repository.flush();
    await dir.delete(recursive: true);
  });

  test('only exact, signed release fields can authorize execution', () async {
    for (final entry in <String, dynamic>{
      'latestBuildNumber': appBuildNumber + 2,
      'fileSize': 5,
      'downloadUrl': 'https://example.org/setup.exe',
      'sha256': '0' * 64,
      'signature': null,
    }.entries) {
      final changed = {...metadata, entry.key: entry.value};
      await expectLater(
          Release.parse({'release': changed}, key: key), throwsFormatException);
    }
    await expectLater(Release.parse(windows, key: ''), throwsFormatException);
    metadata.remove('sha256');
    await service.check();
    expect(service.release, isNull);
    expect(service.phase, UpdatePhase.offline);
    expect(downloads, 0);
  });
  test('empty feed has no release or download', () async {
    windows['release'] = null;
    await service.check();
    expect(service.phase, UpdatePhase.unpublished);
    expect(service.release, isNull);
    expect(downloads, 0);
  });
  test('even a signed non-HTTPS download is refused', () async {
    await prepare(appBuildNumber + 1,
        url: 'http://files.example.org/setup.exe');
    await service.check();
    expect(service.release, isNull);
    expect(downloads, 0);
  });
  for (final restart in [false, true]) {
    test('verified handoff only once, restart=$restart', () async {
      await service.check();
      expect(downloads, 0);
      await service.download();
      expect(service.phase, UpdatePhase.ready);
      expect(service.scheduled, isTrue);
      await service.onExit(restart: restart);
      await service.onExit();
      expect(launches, [restart]);
      await prepare(appBuildNumber + 1);
      await service.check();
      expect(service.phase, UpdatePhase.failed);
      expect(downloads, 1);
    });
  }
  test('bad hash, truncation and oversize never reach the helper; retry works',
      () async {
    for (final bad in [
      [...payload]..[0] = 0,
      [1],
      [...payload, 1]
    ]) {
      bytes = bad;
      await service.check();
      await service.download();
      expect(service.phase, UpdatePhase.failed);
      expect(await dir.list().toList(), isEmpty);
    }
    bytes = payload;
    await service.download();
    expect(service.phase, UpdatePhase.ready);
    expect(launches, isEmpty);
  });
  test('checking never downloads or installs without a download request',
      () async {
    if (Platform.isWindows) {
      await service.start();
      expect(service.phase, UpdatePhase.available);
      expect(downloads, 0);
    }
    await service.check();
    expect(service.phase, UpdatePhase.available);
    expect(downloads, 0);
    await service.onExit();
    expect(launches, isEmpty);
  });
  test('explicit restart takes precedence over concurrent exit', () async {
    await service.check();
    await service.download();
    await Future.wait([service.onExit(restart: true), service.onExit()]);
    expect(launches, [true]);
  });
  test('switch to stable uses the same verified handoff', () async {
    await prepare(appBuildNumber - 1);
    await service.check();
    await service.download(switchToStable: true);
    await service.onExit();
    expect(launches, [false]);
  });
  test('current build keeps announcement and never downloads', () async {
    await prepare(appBuildNumber);
    windows['upToDateAnnouncement'] = 'New survey';
    windows['upToDateAnnouncementUrl'] = 'https://example.org/survey';
    await service.check();
    expect(service.release!.announcement, 'New survey');
    expect(service.release!.details!.host, 'example.org');
    expect(downloads, 0);
  });
  test('beta requires consent and cancellation revokes installation', () async {
    await prepare(appBuildNumber - 1);
    await service.check();
    await service.download();
    expect(downloads, 0);
    await service.download(switchToStable: true);
    expect(service.scheduled, isTrue);
    service.cancel();
    expect(service.scheduled, isFalse);
    await service.onExit();
    expect(launches, isEmpty);
  });
  test('cancel during download cannot schedule an install', () async {
    service.addListener(() {
      if (service.phase == UpdatePhase.downloading && service.progress > 0) {
        service.cancel();
      }
    });
    await service.check();
    await service.download();
    expect(downloads, 1);
    expect(service.phase, UpdatePhase.available);
    await service.onExit();
    expect(launches, isEmpty);
  });
  testWidgets('update actions align with settings switches', (tester) async {
    metadata['releaseNotesUrl'] = 'https://example.org/notes';
    await tester.runAsync(() => service.check());
    await tester.pumpWidget(ChangeNotifierProvider.value(
      value: service,
      child: MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 600,
            child: Column(children: [
              ConfigContainer(title: 'Preferences', children: [
                SwitchSettings(
                  title: 'Example',
                  left: const Icon(Icons.settings),
                  isChecked: true,
                  onChanged: (_) {},
                )
              ]),
              const UpdateConfigGroup(),
            ]),
          ),
        ),
      ),
    ));
    final left = tester.getTopLeft(find.text('Example')).dx;
    for (final label in ['Check for updates', 'Release notes']) {
      expect(tester.getTopLeft(find.text(label)).dx, left);
    }
    expect(find.textContaining('StreamKit 1.2 is available.'), findsOneWidget);
    expect(find.byType(Divider), findsOneWidget);
    expect(find.byType(Switch), findsOneWidget);
  });

  Future<void> pumpHome(WidgetTester tester) =>
      tester.pumpWidget(MultiProvider(providers: [
        ChangeNotifierProvider.value(value: config),
        ChangeNotifierProvider.value(value: SourceManager(config)),
        ChangeNotifierProvider.value(value: service),
      ], child: const MaterialApp(home: Scaffold(body: HomeContent()))));

  testWidgets('download progress clears the label and cancel button',
      (tester) async {
    await tester.runAsync(() => service.check());
    service
      ..phase = UpdatePhase.downloading
      ..progress = 0.65;
    await pumpHome(tester);
    final label = tester.getRect(find.text('Downloading StreamKit 1.2 · 65%'));
    final bar = tester.getRect(find.byType(LinearProgressIndicator));
    final cancel = tester.getRect(find.widgetWithText(TextButton, 'Cancel'));
    expect(bar.top - label.bottom, greaterThanOrEqualTo(8));
    expect(cancel.left - bar.right, greaterThanOrEqualTo(20));
  });

  testWidgets('ready floats without shifting the controls and has one action',
      (tester) async {
    await pumpHome(tester);
    final center = tester.getCenter(find.byType(MainControl));
    await tester.runAsync(() => service.check());
    await tester.pump();
    expect(find.text('Download'), findsOneWidget);
    expect(downloads, 0);
    await tester.runAsync(() async {
      final ready = Completer<void>();
      service.addListener(() {
        if (service.phase == UpdatePhase.ready) ready.complete();
      });
      await tester.tap(find.text('Download'));
      await ready.future.timeout(const Duration(seconds: 5));
    });
    await tester.pump();
    expect(downloads, 1);
    expect(find.text('Restart now'), findsOneWidget);
    expect(find.text('Cancel'), findsNothing);
    expect(find.text('The update will install when you close StreamKit.'),
        findsOneWidget);
    expect(tester.getCenter(find.byType(MainControl)), center);
  });
}
