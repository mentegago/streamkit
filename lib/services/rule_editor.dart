import '../models/text_rule.dart';
import 'settings_controller.dart';

/// Resolve edits against the latest list instead of an index captured when
/// a dialog opened. A replacement keeps its position in the speech pipeline.
class RuleEditor<T extends TextRule> {
  final SettingsController config;
  final SettingKey<List<T>> key;
  const RuleEditor(this.config, this.key);

  void save(T rule) {
    final items = List<T>.of(config.get(key));
    final index = items.indexWhere((item) => item.id == rule.id);
    if (index < 0) {
      items.add(rule);
    } else {
      items[index] = rule;
    }
    key.set(config, items);
  }

  void remove(String ruleId) =>
      key.set(config, config.get(key).where((r) => r.id != ruleId).toList());
  void move(int from, int to) {
    final items = List<T>.of(config.get(key));
    if (to > from) to--;
    items.insert(to, items.removeAt(from));
    key.set(config, items);
  }
}

extension RuleEditors on SettingsController {
  RuleEditor<WordFilterRule> get words => RuleEditor(this, Settings.wordFilterRules);
  RuleEditor<ReplaceStringRule> get replacements =>
      RuleEditor(this, Settings.replaceStringRules);
}
