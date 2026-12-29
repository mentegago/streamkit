import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:provider/provider.dart';

import '../../design/asset_icon.dart';
import '../../design/controls.dart';
import '../../design/language_flag.dart';
import '../../design/panels.dart';
import '../../l10n/l10n.dart';
import '../../models/enums/languages_enum.dart';
import '../shared/setting_toggle.dart';
import '../shared/settings_binding.dart';

class SpeechSettings extends StatelessWidget {
  const SpeechSettings({super.key});

  @override
  Widget build(BuildContext context) =>
      const Column(children: [LanguageSettings(), sectionGap, NameSettings()]);
}

class LanguageSettings extends HookWidget {
  const LanguageSettings({super.key});

  @override
  Widget build(BuildContext context) {
    final expanded = useState(false);
    final enabled = context.watchSetting(Settings.languages);
    final visible = Language.values.where(
      (language) =>
          expanded.value ||
          Settings.languages.fallback.contains(language) ||
          enabled.contains(language),
    );

    return ControlGroup(
      title: context.l10n.detection,
      description: context.l10n.detectionHint,
      children: [
        ControlRows(
          animateSize: true,
          children: [
            for (final language in visible)
              _LanguageToggle(
                key: ValueKey(language),
                language: language,
                enabled: enabled.contains(language),
              ),
          ],
        ),
        if (expanded.value || visible.length < Language.values.length)
          Semantics(
            expanded: expanded.value,
            child: ControlRow(
              title: expanded.value
                  ? context.l10n.showFewerLanguages
                  : context.l10n.showMoreLanguages,
              leading: AnimatedRotation(
                duration: MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : ControlRows.duration,
                turns: expanded.value ? 0.5 : 0,
                child: const Icon(Icons.expand_more),
              ),
              onTap: () => expanded.value = !expanded.value,
            ),
          ),
      ],
    );
  }
}

class _LanguageToggle extends StatelessWidget {
  const _LanguageToggle({super.key, required this.language, required this.enabled});

  final Language language;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final strings = context.l10n;
    final (name, flag) = switch (language) {
      Language.english => (strings.english, FlagsCode.US),
      Language.indonesian => (strings.indonesian, FlagsCode.ID),
      Language.japanese => (strings.japanese, FlagsCode.JP),
      Language.french => (strings.french, FlagsCode.FR),
      Language.thai => (strings.thai, FlagsCode.TH),
      Language.arabic => (strings.arabic, FlagsCode.SA),
      Language.hindi => (strings.hindi, FlagsCode.IN),
      Language.russian => (strings.russian, FlagsCode.RU),
    };
    return ToggleRow(
      leading: LanguageFlag(flag),
      title: name,
      value: enabled,
      onChanged: (value) =>
          context.read<SettingsController>().setLanguage(language, enabled: value),
    );
  }
}

class NameSettings extends StatelessWidget {
  const NameSettings({super.key});

  @override
  Widget build(BuildContext context) => ControlGroup(
    title: context.l10n.senderNames,
    children: [
      SettingToggle(
        title: context.l10n.readName,
        icon: const Icon(Icons.record_voice_over_outlined),
        setting: Settings.readUsername,
        dependent: SettingToggle(
          title: context.l10n.readEmptyNames,
          subtitle: context.l10n.readEmptyHint,
          icon: const Icon(Icons.chat_bubble_outline_rounded),
          setting: Settings.ignoreEmptyMessage,
          inverted: true,
        ),
      ),
    ],
  );
}

class CleanupSettings extends StatelessWidget {
  const CleanupSettings({super.key});

  @override
  Widget build(BuildContext context) => ControlGroup(
    title: context.l10n.cleanup,
    description: context.l10n.cleanupHint,
    children: [
      SettingToggle(
        title: context.l10n.skipEmotes,
        icon: const Icon(Icons.emoji_emotions_outlined),
        setting: Settings.ignoreEmotes,
        dependent: SettingToggle(
          title: context.l10n.skipBttv,
          icon: const AssetIcon('assets/images/betterttv_icon.svg', size: 18),
          setting: Settings.ignoreBttvEmotes,
        ),
      ),
      SettingToggle(
        title: context.l10n.skipLinks,
        icon: const Icon(Icons.link_rounded),
        setting: Settings.ignoreUrls,
      ),
      SettingToggle(
        title: context.l10n.skipCommands,
        subtitle: context.l10n.skipCommandsHint,
        icon: const Icon(Icons.terminal_rounded),
        setting: Settings.ignoreExclamationMark,
      ),
    ],
  );
}

class BeatSaberSettings extends StatelessWidget {
  const BeatSaberSettings({super.key});

  @override
  Widget build(BuildContext context) => ControlGroup(
    title: context.l10n.beatSaber,
    description: context.l10n.beatSaberHint,
    children: [
      SettingToggle(
        title: context.l10n.announceRequests,
        icon: const AssetIcon('assets/images/beatsaber_icon.svg', size: 20),
        setting: Settings.readBsr,
        dependent: SettingToggle(
          title: context.l10n.readSong,
          subtitle: context.l10n.readSongHint,
          icon: const Icon(Icons.music_note_outlined),
          setting: Settings.readBsrSafely,
          inverted: true,
        ),
      ),
    ],
  );
}
