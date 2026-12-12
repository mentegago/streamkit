import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/config_model.dart';
import 'switch_settings.dart';

class SettingsSwitch extends StatelessWidget {
  final String title;
  final Widget icon;
  final String? subtitle;
  final SettingKey<bool> setting;
  final SettingKey<bool>? visibleWhen;
  final bool inverted;
  const SettingsSwitch(
      {super.key,
      required this.title,
      required this.icon,
      this.subtitle,
      required this.setting,
      this.visibleWhen,
      this.inverted = false});
  @override
  Widget build(BuildContext context) {
    final visible = visibleWhen == null || context.watchSetting(visibleWhen!);
    final value = context.watchSetting(setting);
    final row = SwitchSettings(
      title: title,
      subtitle: subtitle,
      left: icon,
      isChecked: value != inverted,
      onChanged: (next) =>
          setting.set(context.read<Config>(), next != inverted),
    );
    if (visibleWhen == null) return row;
    return AnimatedSize(
        alignment: Alignment.topCenter,
        duration: Durations.short4,
        child: visible
            ? Column(children: [const Divider(height: 1, indent: 50), row])
            : const SizedBox(width: double.infinity, height: 0));
  }
}

class RemoveEmotesSetting extends StatelessWidget {
  const RemoveEmotesSetting({super.key});
  @override
  Widget build(BuildContext context) => const SettingsSwitch(
        title: "Don't read emotes",
        icon: Icon(Icons.emoji_emotions),
        setting: Settings.ignoreEmotes,
      );
}

class RemoveBttvEmotesSetting extends StatelessWidget {
  const RemoveBttvEmotesSetting({super.key});
  @override
  Widget build(BuildContext context) => SettingsSwitch(
        title: "Don't read BetterTTV emotes (Twitch)",
        icon: SizedBox.square(
            dimension: 24,
            child: Center(
                child: SvgPicture.asset(
              'assets/images/betterttv_icon.svg',
              width: 18,
              height: 18,
              colorFilter: ColorFilter.mode(
                  Theme.of(context).colorScheme.onSurface, BlendMode.srcIn),
            ))),
        setting: Settings.ignoreBttvEmotes,
        visibleWhen: Settings.ignoreEmotes,
      );
}

class RemoveUrlsSetting extends StatelessWidget {
  const RemoveUrlsSetting({super.key});
  @override
  Widget build(BuildContext context) => const SettingsSwitch(
        title: "Don't read links / URLs",
        icon: Icon(Icons.link_rounded),
        setting: Settings.ignoreUrls,
      );
}

class ReadUsernameSetting extends StatelessWidget {
  const ReadUsernameSetting({super.key});
  @override
  Widget build(BuildContext context) => const SettingsSwitch(
        title: "Read chat sender's name",
        icon: Icon(Icons.speaker_notes_rounded),
        setting: Settings.readUsername,
      );
}

class ReadEmptyNameSetting extends StatelessWidget {
  const ReadEmptyNameSetting({super.key});
  @override
  Widget build(BuildContext context) => const SettingsSwitch(
        title: "Read name even when there is no readable message",
        subtitle:
            "Read the sender's name even if message clean-up removes all text.",
        icon: Icon(Icons.chat_bubble),
        setting: Settings.ignoreEmptyMessage,
        visibleWhen: Settings.readUsername,
        inverted: true,
      );
}

class SkipCommandsSetting extends StatelessWidget {
  const SkipCommandsSetting({super.key});
  @override
  Widget build(BuildContext context) => const SettingsSwitch(
        title: "Skip messages starting with \"!\"",
        icon: Icon(Icons.warning_amber_rounded),
        setting: Settings.ignoreExclamationMark,
      );
}

class ReadBsrSetting extends StatelessWidget {
  const ReadBsrSetting({super.key});
  @override
  Widget build(BuildContext context) => const SettingsSwitch(
        title: "Announce !bsr song request",
        icon: Icon(Icons.notification_important),
        setting: Settings.readBsr,
      );
}

class ReadSongNameSetting extends StatelessWidget {
  const ReadSongNameSetting({super.key});
  @override
  Widget build(BuildContext context) => const SettingsSwitch(
        title: "Read the requested song name",
        subtitle: "Enable to include the song name in the announcement",
        icon: Icon(Icons.music_note),
        setting: Settings.readBsrSafely,
        visibleWhen: Settings.readBsr,
        inverted: true,
      );
}
