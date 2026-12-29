import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:provider/provider.dart';

import '../../design/controls.dart';
import '../../design/dialogs.dart';
import '../../design/panels.dart';
import '../../design/streamkit_theme.dart';
import '../../l10n/l10n.dart';
import '../../models/text_rule.dart';
import '../../services/rule_editor.dart';
import '../shared/settings_binding.dart';
import 'editor_pane.dart';

class WordFilterSettings extends StatelessWidget {
  const WordFilterSettings({super.key});

  @override
  Widget build(BuildContext context) {
    final allow = context.watchSetting(Settings.isWordlistWhitelist);
    final rules = context.watchSetting(Settings.wordFilterRules);
    final editor = context.read<SettingsController>().words;
    return EditorPane(
      mode: const FilterMode(setting: Settings.isWordlistWhitelist, users: false),
      title: context.l10n.wordList,
      action: allow ? context.l10n.allowWord : context.l10n.blockWord,
      onAdd: () => _edit(context, replacement: false),
      count: rules.length,
      empty: EmptyState(
        icon: Icons.short_text_rounded,
        title: context.l10n.noWords,
        description: context.l10n.emptyWordList,
      ),
      itemBuilder: (context, i) => _ruleRow(context, i, rules[i], editor),
    );
  }
}

class ReplaceStringsSettings extends StatelessWidget {
  const ReplaceStringsSettings({super.key});

  @override
  Widget build(BuildContext context) {
    final rules = context.watchSetting(Settings.replaceStringRules);
    final editor = context.read<SettingsController>().replacements;
    return EditorPane(
      title: context.l10n.replacements,
      description: context.l10n.replacementHint,
      action: context.l10n.addRule,
      onAdd: () => _edit(context, replacement: true),
      onReorder: editor.move,
      count: rules.length,
      empty: EmptyState(
        icon: Icons.find_replace_rounded,
        title: context.l10n.noRules,
        description: context.l10n.emptyRules,
      ),
      itemBuilder: (context, i) => _ruleRow(context, i, rules[i], editor),
    );
  }
}

Widget _ruleRow<T extends TextRule>(
  BuildContext context,
  int index,
  T rule,
  RuleEditor<T> editor,
) {
  final replace = rule is ReplaceStringRule;
  return EditorRow(
    key: ValueKey(rule.id),
    index: index,
    editLabel: replace ? context.l10n.editRule : context.l10n.editWord,
    deleteLabel: replace ? context.l10n.deleteRule : context.l10n.deleteWord,
    leading: Icon(replace ? Icons.find_replace : Icons.short_text),
    onEdit: () => _edit(context, replacement: replace, existing: rule),
    onRemove: () => editor.remove(rule.id),
    reorderable: replace,
    content: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (rule is ReplaceStringRule)
          Text.rich(
            TextSpan(
              children: [
                TextSpan(text: context.l10n.quotedText(rule.pattern)),
                TextSpan(
                  text: '   →   ',
                  style: TextStyle(color: context.colors.onSurfaceVariant),
                ),
                TextSpan(
                  text: rule.to.isEmpty
                      ? context.l10n.removeText
                      : context.l10n.quotedText(rule.to),
                  style: rule.to.isEmpty
                      ? context.caption.copyWith(fontStyle: FontStyle.italic)
                      : null,
                ),
              ],
            ),
          )
        else
          Text(rule.pattern),
        if (rule.caseSensitive || rule.wholeWord) ...[
          const SizedBox(height: 4),
          Wrap(
            spacing: 4,
            runSpacing: 4,
            children: [
              if (rule.caseSensitive) Tag(context.l10n.caseSensitive),
              if (rule.wholeWord) Tag(context.l10n.wholeWord),
            ],
          ),
        ],
      ],
    ),
  );
}

Future<void> _edit(
  BuildContext context, {
  required bool replacement,
  TextRule? existing,
}) async {
  final result = await showDialog<TextRule>(
    context: context,
    builder: (_) => _RuleDialog(replacement: replacement, existing: existing),
  );
  if (result == null || !context.mounted) return;
  final settings = context.read<SettingsController>();
  switch (result) {
    case WordFilterRule():
      settings.words.save(result);
    case ReplaceStringRule():
      settings.replacements.save(result);
  }
}

class _RuleDialog extends HookWidget {
  const _RuleDialog({required this.replacement, this.existing});
  final bool replacement;
  final TextRule? existing;

  @override
  Widget build(BuildContext context) {
    final previous = existing;
    final matchCase = useState(previous?.caseSensitive ?? false);
    final whole = useState(previous?.wholeWord ?? false);
    final title = switch ((replacement, previous == null)) {
      (true, true) => context.l10n.addRule,
      (true, false) => context.l10n.editRule,
      (false, true) => context.l10n.addWord,
      (false, false) => context.l10n.editWord,
    };
    late String pattern;
    late String substitute;

    return EditDialog<TextRule>(
      title: Text(title),
      action: previous == null ? context.l10n.add : context.l10n.save,
      fields: (submit) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextFormField(
            autofocus: true,
            initialValue: previous?.pattern,
            decoration: InputDecoration(
              labelText: replacement ? context.l10n.findText : context.l10n.wordOrPhrase,
            ),
            textInputAction: replacement ? TextInputAction.next : TextInputAction.done,
            validator: (input) =>
                input == null || input.isEmpty ? context.l10n.enterWord : null,
            onSaved: (input) => pattern = input!,
            onFieldSubmitted: replacement ? null : (_) => submit(),
          ),
          if (replacement) ...[
            const SizedBox(height: 16),
            TextFormField(
              initialValue: previous is ReplaceStringRule ? previous.to : '',
              decoration: InputDecoration(
                labelText: context.l10n.replaceWith,
                hintText: context.l10n.leaveEmpty,
              ),
              textInputAction: TextInputAction.done,
              onSaved: (input) => substitute = input ?? '',
              onFieldSubmitted: (_) => submit(),
            ),
          ],
          const SizedBox(height: 8),
          ToggleRow(
            title: context.l10n.caseSensitive,
            value: matchCase.value,
            onChanged: (v) => matchCase.value = v,
          ),
          ToggleRow(
            title: context.l10n.wholeWordOnly,
            value: whole.value,
            onChanged: (v) => whole.value = v,
          ),
        ],
      ),
      result: () => replacement
          ? ReplaceStringRule(
              id: previous?.id,
              from: pattern,
              to: substitute,
              caseSensitive: matchCase.value,
              wholeWord: whole.value,
            )
          : WordFilterRule(
              id: previous?.id,
              word: pattern,
              caseSensitive: matchCase.value,
              wholeWord: whole.value,
            ),
    );
  }
}
