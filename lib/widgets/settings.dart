import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/config_model.dart';
import 'switch_settings.dart';

class SettingsSwitch extends StatelessWidget {
  final String title;
  final IconData icon;
  final SettingKey<bool> setting;
  final SettingKey<bool>? visibleWhen;
  final bool inverted;
  const SettingsSwitch(
      {super.key,
      required this.title,
      required this.icon,
      required this.setting,
      this.visibleWhen,
      this.inverted = false});
  @override
  Widget build(BuildContext context) {
    final visible = visibleWhen == null || context.watchSetting(visibleWhen!);
    final value = context.watchSetting(setting);
    return AnimatedSize(
        duration: Durations.short4,
        child: visible
            ? SwitchSettings(
                title: title,
                left: Icon(icon),
                isChecked: value != inverted,
                onChanged: (next) =>
                    setting.set(context.read<Config>(), next != inverted),
              )
            : const SizedBox.shrink());
  }
}

class RemoveEmotesSetting extends StatelessWidget {
  const RemoveEmotesSetting({super.key});
  @override
  Widget build(BuildContext context) => const SettingsSwitch(
        title: "Don't read emotes",
        icon: Icons.emoji_emotions_outlined,
        setting: Settings.ignoreEmotes,
      );
}

class RemoveBttvEmotesSetting extends StatelessWidget {
  const RemoveBttvEmotesSetting({super.key});
  @override
  Widget build(BuildContext context) => const SettingsSwitch(
        title: "Don't read BetterTTV emotes (Twitch)",
        icon: Icons.extension_outlined,
        setting: Settings.ignoreBttvEmotes,
        visibleWhen: Settings.ignoreEmotes,
      );
}

class RemoveUrlsSetting extends StatelessWidget {
  const RemoveUrlsSetting({super.key});
  @override
  Widget build(BuildContext context) => const SettingsSwitch(
        title: "Don't read links / URLs",
        icon: Icons.link_off,
        setting: Settings.ignoreUrls,
      );
}

class ReadUsernameSetting extends StatelessWidget {
  const ReadUsernameSetting({super.key});
  @override
  Widget build(BuildContext context) => const SettingsSwitch(
        title: "Read chat sender’s name",
        icon: Icons.speaker_notes_rounded,
        setting: Settings.readUsername,
      );
}

class ReadEmptyNameSetting extends StatelessWidget {
  const ReadEmptyNameSetting({super.key});
  @override
  Widget build(BuildContext context) => const SettingsSwitch(
        title: "Read the name even when no readable text remains",
        icon: Icons.chat_bubble,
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
        icon: Icons.warning_amber_rounded,
        setting: Settings.ignoreExclamationMark,
      );
}

class ReadBsrSetting extends StatelessWidget {
  const ReadBsrSetting({super.key});
  @override
  Widget build(BuildContext context) => const SettingsSwitch(
        title: "Announce !bsr song request",
        icon: Icons.notification_important,
        setting: Settings.readBsr,
      );
}

class ReadSongNameSetting extends StatelessWidget {
  const ReadSongNameSetting({super.key});
  @override
  Widget build(BuildContext context) => const SettingsSwitch(
        title: "Read the requested song name",
        icon: Icons.music_note,
        setting: Settings.readBsrSafely,
        visibleWhen: Settings.readBsr,
        inverted: true,
      );
}

class ResumeTwitchSetting extends StatelessWidget {
  const ResumeTwitchSetting({super.key});
  @override
  Widget build(BuildContext context) => const SettingsSwitch(
        title: "Resume Twitch if running at exit",
        icon: Icons.restart_alt,
        setting: Settings.resumeOnLaunch,
      );
}

class RememberVideoSetting extends StatelessWidget {
  const RememberVideoSetting({super.key});
  @override
  Widget build(BuildContext context) => const SettingsSwitch(
        title: "Remember last YouTube video for manual reuse",
        icon: Icons.history,
        setting: Settings.rememberLastVideo,
      );
}

class AnnouncePlatformSetting extends StatelessWidget {
  const AnnouncePlatformSetting({super.key});
  @override
  Widget build(BuildContext context) => ListTile(
      leading: const Icon(Icons.campaign_outlined),
      title: const Text('Announce platform'),
      trailing: DropdownButton<Announcement>(
          value: context.watchSetting(Settings.announce),
          onChanged: (v) {
            if (v != null) Settings.announce.set(context.read<Config>(), v);
          },
          items: const [
            DropdownMenuItem(value: Announcement.never, child: Text('Never')),
            DropdownMenuItem(
                value: Announcement.multiple,
                child: Text('When both connected')),
            DropdownMenuItem(value: Announcement.always, child: Text('Always'))
          ]));
}
