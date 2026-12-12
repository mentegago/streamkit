import '../../models/config_model.dart';
import '../../models/word_filter_rule.dart';
import '../../models/replace_string_rule.dart';

/// Resolve edits against the latest list instead of an index captured when
/// a dialog opened. A replacement keeps its position in the speech pipeline.
class RuleEditor<T> {
  final Config config;
  final SettingKey<List<T>> key;
  final String Function(T) id;
  const RuleEditor(this.config, this.key, this.id);

  void save(T rule) {
    final items = config.get(key).toList();
    final index = items.indexWhere((item) => id(item) == id(rule));
    if (index < 0) {
      items.add(rule);
    } else {
      items[index] = rule;
    }
    key.set(config, items);
  }

  void remove(String ruleId) =>
      key.set(config, config.get(key).where((r) => id(r) != ruleId).toList());
  void move(int from, int to) {
    final items = config.get(key).toList();
    if (to > from) to--;
    items.insert(to, items.removeAt(from));
    key.set(config, items);
  }
}

extension RuleEditors on Config {
  RuleEditor<WordFilterRule> get words =>
      RuleEditor(this, Settings.wordFilterRules, (r) => r.id);
  RuleEditor<ReplaceStringRule> get replacements =>
      RuleEditor(this, Settings.replaceStringRules, (r) => r.id);
}
