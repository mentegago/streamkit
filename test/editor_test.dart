import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:streamkit_tts/models/text_rule.dart';
import 'package:streamkit_tts/screens/settings/editor_pane.dart';
import 'package:streamkit_tts/screens/settings/rule_settings.dart';
import 'package:streamkit_tts/screens/settings/user_filter_settings.dart';
import 'package:streamkit_tts/services/settings_controller.dart';

import 'support/app_fixture.dart';
import 'support/reader_fixture.dart';

void main() {
  late ReaderFixture reader;
  late SettingsController settings;

  setUp(() {
    reader = ReaderFixture();
    settings = reader.config;
  });
  tearDown(() => reader.dispose());

  Future<void> tap(WidgetTester tester, Finder match) async {
    await tester.ensureVisible(match);
    await tester.tap(match);
    await tester.pumpAndSettle();
  }

  testWidgets('word editor validates, saves on Enter and edits in place', (tester) async {
    await tester.pumpWidget(reader.app(child: const WordFilterSettings()));
    await tap(tester, find.text('Block'));
    expect(find.text('Allow only'), findsOneWidget);
    expect(settings.get(Settings.isWordlistWhitelist), isTrue);
    await tap(tester, find.text('Allow word'));
    await tap(tester, find.text('Add'));
    expect(find.text('Enter a word or phrase.'), findsOneWidget);
    await tap(tester, find.text('Case sensitive'));
    await tap(tester, find.text('Whole word only'));
    await tester.enterText(find.byType(TextFormField), 'test');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    final saved = settings.get(Settings.wordFilterRules).single;
    expect(saved.pattern, 'test');
    expect(saved.caseSensitive && saved.wholeWord, isTrue);

    await tap(tester, find.byTooltip('Edit word'));
    await tester.enterText(find.byType(TextFormField), 'edited');
    await tap(tester, find.text('Save'));
    final edited = settings.get(Settings.wordFilterRules).single;
    expect(edited.id, saved.id);
    expect(edited.pattern, 'edited');
    await tap(tester, find.byTooltip('Delete word'));
    expect(settings.get(Settings.wordFilterRules), isEmpty);
  });

  testWidgets('replacement editor allows deletion, cancels drafts and supports drag order', (
    tester,
  ) async {
    await tester.pumpWidget(reader.app(child: const ReplaceStringsSettings()));
    for (final (from, to) in [('cat', 'dog'), ('dog', '')]) {
      await tap(tester, find.text('Add rule'));
      final fields = find.byType(TextFormField);
      await tester.enterText(fields.first, from);
      await tester.enterText(fields.last, to);
      await tap(tester, find.text('Add'));
    }
    final rules = settings.get(Settings.replaceStringRules);
    expect(rules.map((r) => r.to), ['dog', '']);
    await tap(tester, find.byTooltip('Edit rule').first);
    await tester.enterText(find.byType(TextFormField).first, 'skip');
    await tap(tester, find.text('Cancel'));
    expect(settings.get(Settings.replaceStringRules), same(rules));

    final handles = find.byType(ReorderableDragStartListener);
    final offset = tester.getCenter(handles.last) - tester.getCenter(handles.first);
    await tester.timedDrag(handles.first, offset, const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(settings.get(Settings.replaceStringRules).map((r) => r.pattern), ['dog', 'cat']);
    await tap(tester, find.byTooltip('Delete rule').first);
    expect(settings.get(Settings.replaceStringRules).single.id, rules.first.id);
  });

  testWidgets('user editor normalizes Twitch, rejects duplicates and preserves YouTube case', (
    tester,
  ) async {
    await tester.pumpWidget(reader.app(child: const UserFilterSettings()));
    final field = find.byType(TextFormField);
    await tap(tester, find.text('Block user'));
    await tester.enterText(field, ' Alice ');
    await tap(tester, find.text('Save'));
    expect(settings.get(Settings.twitch.users), {'alice'});
    await tap(tester, find.text('Block user'));
    await tester.enterText(field, 'ALICE');
    await tap(tester, find.text('Save'));
    expect(find.text('Already on this list.'), findsOneWidget);
    await tap(tester, find.text('Cancel'));
    await tap(tester, find.text('YouTube'));
    await tap(tester, find.text('Block user'));
    await tester.enterText(field, '@Alice');
    await tap(tester, find.text('Save'));
    expect(find.text('Enter a valid identifier.'), findsOneWidget);
    await tester.enterText(field, 'UCaBc');
    await tap(tester, find.text('Save'));
    expect(settings.get(Settings.youtube.users), {'UCaBc'});
    expect(settings.get(Settings.twitch.users), {'alice'});
    await tap(tester, find.byTooltip('Delete user'));
    expect(settings.get(Settings.youtube.users), isEmpty);
  });

  testWidgets('long rules wrap, and a large list builds only the visible region', (
    tester,
  ) async {
    final rules = List.generate(
      500,
      (index) => ReplaceStringRule(
        from: index == 0 ? 'a very long phrase ' * 12 : 'match $index',
        to: index == 0 ? 'a longer replacement ' * 12 : 'replace $index',
        caseSensitive: true,
        wholeWord: true,
      ),
    );
    Settings.replaceStringRules.set(settings, rules);
    await tester.pumpWidget(reader.app(child: const ReplaceStringsSettings()));
    expect(tester.takeException(), isNull);
    expect(find.byType(EditorRow).evaluate().length, inInclusiveRange(1, 20));
    expect(find.byKey(ValueKey(rules.last.id)), findsNothing);
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -500));
    await tester.pumpAndSettle();
    expect(find.byType(EditorRow).evaluate().length, inInclusiveRange(2, 25));
    expect(tester.takeException(), isNull);
  });
}
