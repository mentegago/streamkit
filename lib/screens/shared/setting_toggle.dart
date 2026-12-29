import 'package:flutter/material.dart';

import '../../design/controls.dart';
import 'settings_binding.dart';

/// Bind a boolean key without duplicating storage logic in each row.
/// A dependent switch keeps its preference while its parent is off.
class SettingToggle extends StatelessWidget {
  const SettingToggle({
    super.key,
    required this.title,
    required this.icon,
    required this.setting,
    this.subtitle,
    this.dependent,
    this.inverted = false,
  });
  final String title;
  final String? subtitle;
  final Widget icon;
  final SettingKey<bool> setting;
  final Widget? dependent;
  final bool inverted;

  @override
  Widget build(BuildContext context) {
    final checked = context.watchSetting(setting) != inverted;
    final row = ToggleRow(
      title: title,
      subtitle: subtitle,
      leading: icon,
      value: checked,
      onChanged: (value) => context.setSetting(setting, value != inverted),
    );
    if (dependent == null) return row;
    return ControlRows(animateSize: true, children: [row, if (checked) dependent!]);
  }
}
