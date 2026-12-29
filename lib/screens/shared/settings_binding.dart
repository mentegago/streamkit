import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../../services/settings_controller.dart';

export '../../services/settings_controller.dart';

extension SettingsBinding on BuildContext {
  T watchSetting<T>(SettingKey<T> key) =>
      select<SettingsController, T>((settings) => settings.get(key));

  void setSetting<T>(SettingKey<T> key, T value) => key.set(read<SettingsController>(), value);
}
