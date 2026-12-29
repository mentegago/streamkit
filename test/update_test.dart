import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:streamkit_tts/app/streamkit_app.dart';
import 'package:streamkit_tts/app_version.dart';
import 'package:streamkit_tts/design/controls.dart';
import 'package:streamkit_tts/design/streamkit_theme.dart';
import 'package:streamkit_tts/l10n/l10n.dart';
import 'package:streamkit_tts/screens/home/widgets/source_list.dart';
import 'package:streamkit_tts/screens/settings/update_settings.dart';
import 'package:streamkit_tts/services/updates/release.dart';
import 'package:streamkit_tts/services/version_check_service.dart';
import 'support/app_fixture.dart';
import 'support/reader_fixture.dart';
import 'support/update_fixture.dart';

void main() {
  late Directory dir;
  late VersionCheckService service;
  late Map<String, dynamic> metadata;
  late Map<String, dynamic> windows;
  late String key;
  late List<int> bytes;
  late int downloads;
  late List<bool> launches;
  final payload = utf8.encode('test setup');

  Future<void> prepare(
    int build, {
    String url = 'https://cdn.example.org/files/windows.exe?version=1.2&source=feed',
  }) async {
    final signed = await signedUpdate(build, payload: payload, url: url);
    key = signed.key;
    metadata = signed.metadata;
    final hash = metadata['sha256'];
    windows = {'release': metadata};
    service = VersionCheckService(
      dir,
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
      },
    );
  }

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('sk-test-');
    bytes = payload;
    downloads = 0;
    launches = [];
    await prepare(appBuildNumber + 1);
  });
  tearDown(() async {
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
      await expectLater(Release.parse({'release': changed}, key: key), throwsFormatException);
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
  test('a higher build is an update even with the same display version', () async {
    final signed = await signedUpdate(
      appBuildNumber + 1,
      version: appDisplayVersion,
      payload: payload,
      url: 'https://cdn.example.org/windows.exe',
    );
    final release = await Release.parse({'release': signed.metadata}, key: signed.key);
    expect(release!.version, appDisplayVersion);
    expect(release.current, isFalse);
    expect(release.beta, isFalse);
  });
  test('even a signed non-HTTPS download is refused', () async {
    await prepare(appBuildNumber + 1, url: 'http://files.example.org/setup.exe');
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
  test('bad hash, truncation and oversize never reach the helper; retry works', () async {
    for (final bad in [
      [...payload]..[0] = 0,
      [1],
      [...payload, 1],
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
  test('checking never downloads or installs without a download request', () async {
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
  test('disposing mid-check ignores a delayed response and disables later checks', () async {
    final response = Completer<http.Response>();
    var checks = 0;
    final delayed = VersionCheckService(
      dir,
      key: key,
      clientFactory: () => MockClient((_) {
        checks++;
        return response.future;
      }),
    );
    final check = delayed.check();
    expect(delayed.phase, UpdatePhase.checking);
    delayed.dispose();
    response.complete(http.Response(jsonEncode({'windows': windows}), 200));
    await check;
    await delayed.check();
    expect(delayed.release, isNull);
    expect(checks, 1);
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
    expect(await dir.list().toList(), isEmpty);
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
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: service,
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          theme: StreamKitTheme.light,
          home: Scaffold(
            body: SizedBox(
              width: 600,
              child: Column(
                children: [
                  ControlGroup(
                    title: 'Preferences',
                    children: [
                      ToggleRow(
                        title: 'Example',
                        leading: const Icon(Icons.settings),
                        value: true,
                        onChanged: (_) {},
                      ),
                    ],
                  ),
                  const UpdateSettings(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    final left = tester.getTopLeft(find.text('Example')).dx;
    for (final label in ['Check for updates', 'Release notes']) {
      expect(tester.getTopLeft(find.text(label)).dx, left);
    }
    expect(find.textContaining('Chat Reader 1.2 is available'), findsOneWidget);
    expect(find.byType(Divider), findsOneWidget);
    expect(find.byType(ToggleRow), findsOneWidget);
  });

  Future<void> pumpHome(WidgetTester tester) {
    final reader = ReaderFixture(updates: service);
    addTearDown(reader.dispose);
    return tester.pumpWidget(reader.app());
  }

  testWidgets('download progress clears the label and cancel button', (tester) async {
    await tester.runAsync(() => service.check());
    service = UpdatePreview(dir)
      ..show(service.release!, UpdatePhase.downloading, fraction: 0.65);
    await pumpHome(tester);
    final label = tester.getRect(find.text('Downloading Chat Reader 1.2 · 65%'));
    final bar = tester.getRect(find.byType(LinearProgressIndicator));
    final cancel = tester.getRect(find.widgetWithText(TextButton, 'Cancel'));
    expect(bar.top - label.bottom, greaterThanOrEqualTo(8));
    expect(cancel.left - bar.right, greaterThanOrEqualTo(20));
  });

  testWidgets('updates fit below two connected chats at the initial window size', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(initialWindowSize);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.runAsync(() => service.check());
    final updates = UpdatePreview(dir);
    final reader = ReaderFixture(updates: updates);
    addTearDown(reader.dispose);
    reader.start(tw, 'streamkit').events.connected();
    reader.start(yt, '12345678901').events.connected();
    await tester.pumpWidget(reader.app());
    final position = tester.getCenter(find.byType(SourceList));
    for (final (phase, action) in [
      (UpdatePhase.available, 'Download'),
      (UpdatePhase.downloading, 'Cancel'),
      (UpdatePhase.ready, 'Restart now'),
    ]) {
      updates.show(service.release!, phase, fraction: 0.4);
      await tester.pumpAndSettle();
      expect(tester.getCenter(find.byType(SourceList)), position);
      expect(find.text(action).hitTestable(), findsOneWidget);
      expect(find.text('Stop').hitTestable(), findsNWidgets(2));
      expect(find.text('Settings').hitTestable(), findsOneWidget);
    }
  });

  testWidgets('ready keeps the source controls in place and has one action', (tester) async {
    await pumpHome(tester);
    final center = tester.getCenter(find.byType(SourceList));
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
    expect(find.text('The update will install when you close Chat Reader.'), findsOneWidget);
    expect(tester.getCenter(find.byType(SourceList)), center);
  });
}
