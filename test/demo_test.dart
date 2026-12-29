import 'package:flutter_test/flutter_test.dart';
import 'package:streamkit_tts/app/streamkit_app.dart';
import 'package:streamkit_tts/services/language_detection_service.dart';
import 'package:streamkit_tts/services/settings_controller.dart';

import '../tool/demo.dart' as demo;
import 'support/reader_fixture.dart';

void main() {
  testWidgets('offline demo runs both chats through the reader and stops during speech', (
    tester,
  ) async {
    final detector = await tester.runAsync(() => AppLanguageDetectionService.load());
    final repository = MemorySettings()..update(demo.sampleSettings());
    final runtime = demo.demoRuntime(SettingsController(repository), detector!);
    addTearDown(runtime.dispose);
    runtime.start();
    await tester.pumpWidget(
      ReaderScope(
        runtime: runtime,
        child: ReaderApp(onClose: () {}, onRestart: () {}),
      ),
    );
    await tester.pump(const Duration(seconds: 2));
    expect(find.textContaining('Offline demo'), findsNWidgets(2));
    expect(runtime.sources.connectedCount, 2);
    await tester.pump(const Duration(seconds: 7));
    expect(runtime.speech.speaking, isTrue);
    expect(runtime.speech.pendingCount, 1);
    await runtime.shutdown();
    await tester.pump();
    expect(runtime.speech.speaking, isFalse);
    expect(runtime.speech.pendingCount, 0);
  });
}
