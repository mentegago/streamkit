import 'dart:convert';
import 'enums/app_theme_mode.dart';
import 'enums/languages_enum.dart';
import 'enums/message_source.dart';
import 'enums/tts_source.dart';
import 'replace_string_rule.dart';
import 'word_filter_rule.dart';

enum Announcement { never, multiple, always }

/// Keys own the JSON path, default and codec. Writes are typed on the key.
class SettingKey<T> {
  final String path;
  final T fallback;
  final T Function(dynamic)? decode;
  final Object Function(T)? encode;
  const SettingKey(this.path, this.fallback, {this.decode, this.encode});
  T parse(dynamic raw) => decode == null ? raw as T : decode!(raw);
  Object? serialize(Object? value) =>
      encode == null ? value : encode!(value as T);
  AppSettings put(AppSettings settings, T value) =>
      AppSettings._({...settings._values, this: parse(serialize(value))});
}

abstract final class Settings {
  static const themeMode = SettingKey<AppThemeMode>(
      'appearance.themeMode', AppThemeMode.dark,
      decode: _theme, encode: _name);
  static AppThemeMode _theme(dynamic v) => AppThemeMode.values.byName(v);
  static String _name(Enum v) => v.name;
  static final ttsSource = SettingKey<TtsSource>(
      'speech.ttsSource', TtsSource.google,
      decode: (v) => TtsSource.values.byName(v), encode: _name);
  static final announce = SettingKey<Announcement>(
      'speech.announce', Announcement.never,
      decode: (v) => Announcement.values.byName(v), encode: _name);
  static final volume = SettingKey<double>('speech.volume', 100,
      decode: (v) => (v as num).clamp(0, 100).toDouble());
  static final languages = SettingKey<Set<Language>>('speech.languages',
      const {Language.english, Language.indonesian, Language.japanese},
      decode: (v) => Set<Language>.unmodifiable((v as List)
          .cast<String>()
          .map(LanguageParser.fromGoogle)
          .whereType<Language>()),
      encode: (v) => v.map((l) => l.google).toList());
  static final wordFilterRules = SettingKey<List<WordFilterRule>>(
      'filters.wordFilterRules', const [],
      decode: (v) => List<WordFilterRule>.unmodifiable(
          (v as List).map((r) => WordFilterRule.fromMap(r))),
      encode: (v) => v.map((r) => r.toMap()).toList());
  static final replaceStringRules = SettingKey<List<ReplaceStringRule>>(
      'filters.replaceStringRules', const [],
      decode: (v) => List<ReplaceStringRule>.unmodifiable(
          (v as List).map((r) => ReplaceStringRule.fromMap(r))),
      encode: (v) => v.map((r) => r.toMap()).toList());
  static const channel = SettingKey<String>('sources.twitch.channel', '');
  static const lastVideo = SettingKey<String>('session.lastVideo', '');
  static SettingKey<Set<String>> _users(String path) =>
      SettingKey<Set<String>>(path, const {},
          decode: (v) => Set<String>.unmodifiable((v as List).cast<String>()),
          encode: (v) => v.toList());
  static final twitchUsers = _users('sources.twitch.users');
  static final youtubeUsers = _users('sources.youtube.users');
  static final legacyIds = _users('sources.youtube.legacyIds');
  static SettingKey<Set<String>> users(MessageSource s) =>
      s == MessageSource.youtube ? youtubeUsers : twitchUsers;
  static SettingKey<bool> whitelist(MessageSource s) =>
      s == MessageSource.youtube ? youtubeWhitelist : twitchWhitelist;
  static SettingKey<bool> configured(MessageSource s) =>
      s == MessageSource.youtube ? youtubeConfigured : twitchConfigured;
  static const readUsername = SettingKey<bool>('speech.readUsername', true);
  static const ignoreExclamationMark =
      SettingKey<bool>('cleanup.ignoreExclamationMark', true);
  static const ignoreEmotes = SettingKey<bool>('cleanup.ignoreEmotes', true);
  static const ignoreUrls = SettingKey<bool>('cleanup.ignoreUrls', true);
  static const ignoreEmptyMessage =
      SettingKey<bool>('cleanup.ignoreEmptyMessage', true);
  static const disableAKeongFilter =
      SettingKey<bool>('cleanup.disableAKeongFilter', false);
  static const readBsr = SettingKey<bool>('integrations.readBsr', false);
  static const readBsrSafely =
      SettingKey<bool>('integrations.readBsrSafely', false);
  static const ignoreBttvEmotes =
      SettingKey<bool>('sources.twitch.ignoreBttvEmotes', true);
  static const resumeOnLaunch =
      SettingKey<bool>('sources.twitch.resumeOnLaunch', true);
  static const twitchConfigured =
      SettingKey<bool>('sources.twitch.configured', false);
  static const youtubeConfigured =
      SettingKey<bool>('sources.youtube.configured', false);
  static const rememberLastVideo =
      SettingKey<bool>('sources.youtube.rememberLastVideo', false);
  static const twitchWhitelist =
      SettingKey<bool>('sources.twitch.whitelist', false);
  static const youtubeWhitelist =
      SettingKey<bool>('sources.youtube.whitelist', false);
  static const isWordlistWhitelist =
      SettingKey<bool>('filters.isWordlistWhitelist', false);
  static const twitchWasRunning =
      SettingKey<bool>('session.twitchWasRunning', false);
  static final _all = <SettingKey<dynamic>>[
    themeMode,
    ttsSource,
    announce,
    volume,
    languages,
    wordFilterRules,
    replaceStringRules,
    channel,
    lastVideo,
    twitchUsers,
    youtubeUsers,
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
    resumeOnLaunch,
    twitchConfigured,
    youtubeConfigured,
    rememberLastVideo,
    twitchWhitelist,
    youtubeWhitelist,
    isWordlistWhitelist,
    twitchWasRunning
  ];
}

class AppSettings {
  final Map<SettingKey<dynamic>, Object?> _values;
  const AppSettings._(this._values);
  const AppSettings() : _values = const {};
  T get<T>(SettingKey<T> key) => (_values[key] ?? key.fallback) as T;
  String toJson({bool export = false}) {
    final root = <String, dynamic>{'schemaVersion': 2};
    for (final k in Settings._all) {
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

  factory AppSettings.fromJson(String raw,
      {bool importing = false, void Function(String)? invalid}) {
    final data = jsonDecode(raw) as Map<String, dynamic>;
    if (data['schemaVersion'] != 2) {
      throw const FormatException('Unsupported settings version');
    }
    final values = <SettingKey<dynamic>, Object?>{};
    for (final k in Settings._all) {
      if (importing && k.path.startsWith('session.')) continue;
      dynamic value = data;
      for (final part in k.path.split('.')) {
        if (value == null) break;
        value = value[part];
      }
      if (value == null) continue;
      try {
        values[k] = k.parse(value);
      } catch (_) {
        if (invalid == null) rethrow;
        invalid(k.path);
      }
    }
    if (values[Settings.rememberLastVideo] != true) {
      values.remove(Settings.lastVideo);
    }
    if (values.isEmpty) throw const FormatException('No settings found');
    return AppSettings._(values);
  }

  factory AppSettings.migrate(
      Map<String, dynamic>? twitch, Map<String, dynamic>? youtube,
      {bool preferYoutube = false}) {
    final shared =
        (preferYoutube ? youtube : twitch) ?? twitch ?? youtube ?? {};
    final values = <SettingKey<dynamic>, Object?>{};
    for (final k in Settings._all) {
      if (k.path.startsWith('sources.') || k.path.startsWith('session.')) {
        continue;
      }
      final name = k.path.split('.').last;
      final raw = shared[name] ?? twitch?[name] ?? youtube?[name];
      if (raw != null) {
        try {
          values[k] = k.parse(raw);
        } catch (_) {
          // Legacy files remain intact. Import other preferences independently.
          continue;
        }
      }
    }
    final channel =
        (twitch?['channels'] as List?)?.firstOrNull as String? ?? '';
    values[Settings.channel] = channel;
    values[Settings.twitchConfigured] = channel.isNotEmpty;
    values[Settings.twitchWasRunning] =
        channel.isNotEmpty && twitch?['enabled'] == true;
    values[Settings.ignoreBttvEmotes] = twitch?['ignoreBttvEmotes'] != false;
    values[Settings.youtubeConfigured] = youtube != null;
    values[Settings.twitchWhitelist] = twitch?['isWhitelistingFilter'] == true;
    values[Settings.youtubeWhitelist] =
        youtube?['isWhitelistingFilter'] == true;
    values[Settings.twitchUsers] = Set<String>.unmodifiable(Settings.twitchUsers
        .parse(twitch?['filteredUsernames'] ?? [])
        .map((u) => u.toLowerCase()));
    final ids =
        Settings.youtubeUsers.parse(youtube?['filteredUsernames'] ?? []);
    values[Settings.youtubeUsers] = ids;
    values[Settings.legacyIds] =
        Set<String>.unmodifiable(ids.where((u) => u == u.toLowerCase()));
    return AppSettings._(values);
  }
}
