import 'dart:async';
import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';
import 'package:collection/collection.dart';
import '../services/settings_repository.dart';
import 'chat_to_speech_config_model.dart';
import 'enums/languages_enum.dart';
import 'enums/message_source.dart';
export 'chat_to_speech_config_model.dart';

class Config extends ChangeNotifier {
  final SettingsRepository repository;
  Config(this.repository) {
    repository.changed = notifyListeners;
  }
  T get<T>(SettingKey<T> key) => repository.current.get(key);
  Stream<T> watch<T>(SettingKey<T> key) => Stream<T>.multi((sink) {
        void emit() => sink.add(get(key));
        addListener(emit);
        sink.onCancel = () => removeListener(emit);
        emit();
      }).distinct(const DeepCollectionEquality().equals);
  void update(AppSettings next, {bool immediate = false}) =>
      repository.update(next, immediate: immediate);

  void setLanguage(Language language, {required bool enabled}) {
    final next = {...get(Settings.languages)};
    if (enabled) {
      next.add(language);
    } else {
      next.remove(language);
    }
    Settings.languages.set(this, next);
  }

  String normalizeUser(MessageSource source, String input) =>
      source == MessageSource.youtube
          ? input.trim()
          : input.trim().toLowerCase();

  String? validateUser(MessageSource source, String input, String? previous) {
    final id = normalizeUser(source, input);
    if (id.isEmpty ||
        id.contains(RegExp(r'\s')) ||
        (source == MessageSource.youtube && id.startsWith('@'))) {
      return 'Enter a valid identifier.';
    }
    if (id != previous && get(Settings.users(source)).contains(id)) {
      return 'Already on this list.';
    }
    return null;
  }

  void editUser(MessageSource source, {String? previous, String? value}) {
    final key = Settings.users(source);
    final users = {...get(key)}..remove(previous);
    if (value != null) {
      users.add(normalizeUser(source, value));
    }
    var next = key.put(repository.current, users);
    if (previous != null && source == MessageSource.youtube) {
      next = Settings.legacyIds
          .put(next, {...get(Settings.legacyIds)}..remove(previous));
    }
    update(next);
  }

  @override
  void dispose() {
    repository.changed = null;
    super.dispose();
  }
}

extension WriteSetting<T> on SettingKey<T> {
  void set(Config config, T value, {bool immediate = false}) {
    if (const DeepCollectionEquality().equals(config.get(this), value)) return;
    var next = put(config.repository.current, value);
    if (this == Settings.rememberLastVideo && value == false) {
      next = Settings.lastVideo.put(next, '');
    }
    config.update(next, immediate: immediate);
  }
}

extension ReadSetting on BuildContext {
  T watchSetting<T>(SettingKey<T> key) =>
      select<Config, T>((config) => config.get(key));
}
