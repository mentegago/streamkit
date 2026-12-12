import 'package:flutter/material.dart';
import 'package:streamkit_tts/widgets/settings.dart';
import 'package:streamkit_tts/widgets/config_container.dart';

class UsernameConfig extends StatelessWidget {
  const UsernameConfig({super.key});
  @override
  Widget build(BuildContext context) =>
      const ConfigContainer(title: 'Sender', children: [
        ReadUsernameSetting(),
        ReadEmptyNameSetting(),
        AnnouncePlatformSetting()
      ]);
}
