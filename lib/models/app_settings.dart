import 'dart:convert';

import 'enums/app_language.dart';
import 'enums/app_theme_mode.dart';
import 'enums/languages_enum.dart';
import 'enums/message_source.dart';
import 'enums/tts_source.dart';
import 'text_rule.dart';

export 'enums/app_language.dart';

/// Keys own the JSON path, default and codec. Writes are typed on the key.
class SettingKey<T> {
  final String path;
  final T fallback;
  final T Function(dynamic)? decode;
  final Object Function(T)? encode;
  final T Function(T)? normalize;

  const SettingKey(this.path, this.fallback, {this.decode, this.encode, this.normalize});

  // Normalize edits and loaded values identically. An in-memory edit must
  // preserve unchanged objects (including their compiled rule matchers).
  T _value(T value) => normalize?.call(value) ?? value;
  T parse(dynamic raw) => _value(decode == null ? raw as T : decode!(raw));
  Object? serialize(Object? value) => encode == null ? value : encode!(value as T);
  AppSettings put(AppSettings settings, T value) =>
      AppSettings._({...settings._values, this: _value(value)});
}

/// A source owns the same set of preferences across the UI, session manager,
/// speech filters and JSON codec. Keep the persisted identifiers stable.
class SourceKeys {
  SourceKeys._(String id)
    : channel = SettingKey('sources.$id.channel', ''),
      configured = SettingKey('sources.$id.configured', false),
      users = _users('sources.$id.users'),
      whitelist = SettingKey('sources.$id.whitelist', false),
      wasRunning = SettingKey('session.${id}WasRunning', false);

  final SettingKey<String> channel;
  final SettingKey<bool> configured;
  final SettingKey<Set<String>> users;
  final SettingKey<bool> whitelist;
  final SettingKey<bool> wasRunning;

  List<SettingKey<dynamic>> get _keys => [channel, configured, users, whitelist, wasRunning];
}

SettingKey<Set<String>> _users(String path) => SettingKey<Set<String>>(
  path,
  const {},
  decode: (value) => (value as List).cast<String>().toSet(),
  normalize: Set<String>.unmodifiable,
  encode: (value) => value.toList(),
);

abstract final class Settings {
  static final appLanguage = SettingKey<AppLanguage>(
    'appearance.language',
    AppLanguage.system,
    decode: (code) => AppLanguage.values.byName(code),
    encode: _name,
  );
  static const themeMode = SettingKey<AppThemeMode>(
    'appearance.themeMode',
    AppThemeMode.dark,
    decode: _theme,
    encode: _name,
  );
  static AppThemeMode _theme(dynamic v) => AppThemeMode.values.byName(v);
  static String _name(Enum v) => v.name;
  static final ttsSource = SettingKey<TtsSource>(
    'speech.ttsSource',
    TtsSource.google,
    decode: (v) => TtsSource.values.byName(v),
    encode: _name,
  );
  static final volume = SettingKey<double>(
    'speech.volume',
    100,
    decode: (v) => (v as num).toDouble(),
    normalize: (value) => value.clamp(0, 100).toDouble(),
  );
  static final languages = SettingKey<Set<Language>>(
    'speech.languages',
    const {Language.english, Language.indonesian, Language.japanese},
    decode: (v) =>
        (v as List).cast<String>().map(Language.fromGoogle).whereType<Language>().toSet(),
    normalize: Set<Language>.unmodifiable,
    encode: (v) => v.map((l) => l.google).toList(),
  );
  static final wordFilterRules = _rules('filters.wordFilterRules', WordFilterRule.fromMap);
  static final replaceStringRules = _rules(
    'filters.replaceStringRules',
    ReplaceStringRule.fromMap,
  );

  static SettingKey<List<T>> _rules<T extends TextRule>(
    String path,
    T Function(Map<String, dynamic>) parse,
  ) => SettingKey<List<T>>(
    path,
    List<T>.empty(),
    decode: (raw) => (raw as List).cast<Map<String, dynamic>>().map(parse).toList(),
    normalize: (rules) {
      final ids = <String>{};
      for (final rule in rules) {
        if (rule.pattern.isEmpty || !ids.add(rule.id)) {
          throw const FormatException('Invalid or duplicate rule');
        }
      }
      return List<T>.unmodifiable(rules);
    },
    encode: (rules) => rules.map((rule) => rule.toMap()).toList(),
  );

  static final twitch = SourceKeys._('twitch');
  static final youtube = SourceKeys._('youtube');
  static SourceKeys forSource(MessageSource source) => switch (source) {
    MessageSource.twitch => twitch,
    MessageSource.youtube => youtube,
  };

  static final legacyIds = _users('sources.youtube.legacyIds');
  static const readUsername = SettingKey<bool>('speech.readUsername', true);
  static const ignoreExclamationMark = SettingKey<bool>('cleanup.ignoreExclamationMark', true);
  static const ignoreEmotes = SettingKey<bool>('cleanup.ignoreEmotes', true);
  static const ignoreUrls = SettingKey<bool>('cleanup.ignoreUrls', true);
  static const ignoreEmptyMessage = SettingKey<bool>('cleanup.ignoreEmptyMessage', true);
  static const disableAKeongFilter = SettingKey<bool>('cleanup.disableAKeongFilter', false);
  static const readBsr = SettingKey<bool>('integrations.readBsr', false);
  static const readBsrSafely = SettingKey<bool>('integrations.readBsrSafely', false);
  static const ignoreBttvEmotes = SettingKey<bool>('sources.twitch.ignoreBttvEmotes', true);
  static const isWordlistWhitelist = SettingKey<bool>('filters.isWordlistWhitelist', false);

  static final _all = <SettingKey<dynamic>>[
    themeMode,
    appLanguage,
    ttsSource,
    volume,
    languages,
    wordFilterRules,
    replaceStringRules,
    for (final source in MessageSource.values) ...forSource(source)._keys,
    legacyIds,
    readUsername,
    ignoreExclamationMark,
    ignoreEmotes,
    ignoreUrls,
    ignoreEmptyMessage,
    disableAKeongFilter,
    readBsr,
    readBsrSafely,
    ignoreBttvEmotes,
    isWordlistWhitelist,
  ];
}

class AppSettings {
  final Map<SettingKey<dynamic>, Object?> _values;
  const AppSettings._(this._values);
  const AppSettings() : _values = const {};
  T get<T>(SettingKey<T> key) => (_values[key] ?? key.fallback) as T;

  // An absent language follows the OS until the user makes a choice.
  // Choosing System default explicitly must survive a restart too.
  bool get hasAppLanguage => _values.containsKey(Settings.appLanguage);

  String toJson({bool export = false}) {
    final root = <String, dynamic>{'schemaVersion': 2};
    for (final k in Settings._all) {
      if (k == Settings.appLanguage && !hasAppLanguage) continue;
      if (export && k.path.startsWith('session.')) continue;
      final parts = k.path.split('.');
      Map<String, dynamic> target = root;
      for (final part in parts.take(parts.length - 1)) {
        target = target.putIfAbsent(part, () => <String, dynamic>{});
      }
      target[parts.last] = k.serialize(get(k));
    }
    return const JsonEncoder.withIndent('  ').convert(root);
  }

  factory AppSettings.fromJson(
    String raw, {
    bool importing = false,
    void Function(String)? invalid,
  }) {
    final data = jsonDecode(raw) as Map<String, dynamic>;
    if (data['schemaVersion'] != 2) {
      throw const FormatException('Unsupported settings version');
    }
    final values = <SettingKey<dynamic>, Object?>{};
    for (final k in Settings._all) {
      if (importing && k.path.startsWith('session.')) continue;
      try {
        dynamic value = data;
        for (final part in k.path.split('.')) {
          if (value == null) break;
          value = (value as Map<String, dynamic>)[part];
        }
        if (value != null) values[k] = k.parse(value);
      } catch (_) {
        if (invalid == null) rethrow;
        invalid(k.path);
      }
    }
    if (values.isEmpty) throw const FormatException('No settings found');
    return AppSettings._(values);
  }

  factory AppSettings.migrate(Map<String, dynamic>? twitch, Map<String, dynamic>? youtube) {
    final shared = twitch ?? youtube ?? const <String, dynamic>{};
    final values = <SettingKey<dynamic>, Object?>{};
    for (final k in Settings._all) {
      // Legacy app versions had speech languages but no interface language.
      if (k == Settings.appLanguage ||
          k.path.startsWith('sources.') ||
          k.path.startsWith('session.')) {
        continue;
      }
      final name = k.path.split('.').last;
      final raw = shared[name];
      if (raw != null) {
        try {
          values[k] = k.parse(raw);
        } catch (_) {
          // Legacy files remain intact. Import other preferences independently.
          continue;
        }
      }
    }
    final channel = (twitch?['channels'] as List?)?.firstOrNull as String? ?? '';
    values[Settings.twitch.channel] = channel;
    values[Settings.twitch.configured] = channel.isNotEmpty;
    values[Settings.twitch.wasRunning] = channel.isNotEmpty && twitch?['enabled'] == true;
    values[Settings.ignoreBttvEmotes] = twitch?['ignoreBttvEmotes'] != false;
    values[Settings.youtube.configured] = youtube != null;
    values[Settings.twitch.whitelist] = twitch?['isWhitelistingFilter'] == true;
    values[Settings.twitch.users] = Set<String>.unmodifiable(
      Settings.twitch.users
          .parse(twitch?['filteredUsernames'] ?? const <String>[])
          .map((u) => u.toLowerCase()),
    );
    if (twitch == null && youtube != null) {
      values[Settings.youtube.whitelist] = youtube['isWhitelistingFilter'] == true;
      final ids = Settings.youtube.users.parse(
        youtube['filteredUsernames'] ?? const <String>[],
      );
      values[Settings.youtube.users] = ids;
      values[Settings.legacyIds] = Set<String>.unmodifiable(
        ids.where((u) => u == u.toLowerCase()),
      );
    }
    return AppSettings._(values);
  }
}
