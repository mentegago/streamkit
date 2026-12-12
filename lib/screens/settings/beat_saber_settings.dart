import 'package:flutter/material.dart';
import 'package:streamkit_tts/widgets/config_container.dart';
import 'package:streamkit_tts/widgets/inner_screen.dart';
import 'package:streamkit_tts/widgets/settings.dart';

class BeatSaberSettingsScreen extends StatelessWidget {
  const BeatSaberSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) => const InnerScreen(
        title: "Beat Saber Integration",
        children: [
          _BeatSaberConfigGroup(),
        ],
      );
}

class _BeatSaberConfigGroup extends StatelessWidget {
  const _BeatSaberConfigGroup();

  @override
  Widget build(BuildContext context) {
    return const ConfigContainer(
      title: "Song request",
      children: [
        ReadBsrSetting(),
        ReadSongNameSetting(),
      ],
    );
  }
}
