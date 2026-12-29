import 'dart:async';

import 'package:collection/collection.dart';
import 'package:flutter/foundation.dart';

import '../models/app_settings.dart';
import '../models/enums/languages_enum.dart';
import '../models/enums/message_source.dart';
import 'settings_repository.dart';

export '../models/app_settings.dart';
export 'settings_repository.dart' show SettingsIssue, SettingsNotice;

enum UserInputError { invalid, duplicate }

/// Editing commands and typed reads share the repository's single notification
/// stream. No screen or controller keeps a second copy of the settings.
class SettingsController implements Listenable {
  SettingsController(this.repository);

  final SettingsRepository repository;
  AppSettings get current => repository.current;
  bool get saveFailed => repository.failed;
  Future<void> retrySave() => repository.flush();
  SettingsNotice? get notice => repository.notice;

  T get<T>(SettingKey<T> key) => current.get(key);
  Stream<T> watch<T>(SettingKey<T> key) => Stream<T>.multi((sink) {
    void emit() => sink.add(get(key));
    addListener(emit);
    sink.onCancel = () => removeListener(emit);
    emit();
  }).distinct(const DeepCollectionEquality().equals);
  void update(AppSettings next, {bool immediate = false}) =>
      repository.update(next, immediate: immediate);

  // Show the recovery notice directly when the profile can't save a choice.
  bool get needsAppLanguage => !current.hasAppLanguage && !repository.readOnly;

  void chooseAppLanguage(AppLanguage language) {
    // An explicit System default differs from an unanswered first launch.
    if (current.hasAppLanguage && get(Settings.appLanguage) == language) return;
    update(Settings.appLanguage.put(current, language), immediate: true);
  }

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
      source == MessageSource.youtube ? input.trim() : input.trim().toLowerCase();

  UserInputError? validateUser(MessageSource source, String input, String? previous) {
    final id = normalizeUser(source, input);
    if (id.isEmpty ||
        id.contains(RegExp(r'\s')) ||
        (source == MessageSource.youtube && id.startsWith('@'))) {
      return UserInputError.invalid;
    }
    if (id != previous && get(Settings.forSource(source).users).contains(id)) {
      return UserInputError.duplicate;
    }
    return null;
  }

  void editUser(MessageSource source, {String? previous, String? value}) {
    final key = Settings.forSource(source).users;
    final users = {...get(key)}..remove(previous);
    if (value != null) {
      users.add(normalizeUser(source, value));
    }
    var next = key.put(current, users);
    if (previous != null && source == MessageSource.youtube) {
      next = Settings.legacyIds.put(next, {...get(Settings.legacyIds)}..remove(previous));
    }
    update(next);
  }

  @override
  void addListener(VoidCallback listener) => repository.addListener(listener);

  @override
  void removeListener(VoidCallback listener) => repository.removeListener(listener);

  void dispose() => repository.dispose();
}

extension WriteSetting<T> on SettingKey<T> {
  void set(SettingsController config, T value, {bool immediate = false}) {
    if (const DeepCollectionEquality().equals(config.get(this), value)) return;
    config.update(put(config.current, value), immediate: immediate);
  }
}
