import 'package:flutter/material.dart';
import 'package:streamkit_tts/widgets/settings.dart';
import 'package:streamkit_tts/widgets/config_container.dart';
import 'package:streamkit_tts/widgets/menu_settings.dart';

class MessageCleanUpConfig extends StatelessWidget {
  const MessageCleanUpConfig({super.key});
  @override
  Widget build(BuildContext context) =>
      const ConfigContainer(title: 'Message Clean-up', children: [
        RemoveEmotesSetting(),
        RemoveBttvEmotesSetting(),
        Divider(height: 1, indent: 50),
        RemoveUrlsSetting(),
        Divider(height: 1, indent: 50),
        _FindAndReplaceConfig()
      ]);
}

class _FindAndReplaceConfig extends StatelessWidget {
  const _FindAndReplaceConfig();

  @override
  Widget build(BuildContext context) {
    return MenuSettings.submenu(
      title: "Find & Replace",
      onPressed: () {
        Navigator.pushNamed(
          context,
          '/settings/replace_strings',
        );
      },
      left: const Icon(Icons.find_replace),
    );
  }
}
