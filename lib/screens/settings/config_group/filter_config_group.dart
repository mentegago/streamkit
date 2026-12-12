import 'package:flutter/material.dart';
import 'package:streamkit_tts/widgets/config_container.dart';
import 'package:streamkit_tts/widgets/menu_settings.dart';
import 'package:streamkit_tts/widgets/settings.dart';

class FilterConfig extends StatelessWidget {
  const FilterConfig({super.key});

  @override
  Widget build(BuildContext context) {
    return ConfigContainer(
      title: "Filters",
      children: [
        const SkipCommandsSetting(),
        const Divider(
          height: 1,
          indent: 50,
        ),
        MenuSettings.submenu(
          title: "User Filter",
          onPressed: () {
            Navigator.pushNamed(
              context,
              '/settings/user_filter',
            );
          },
          left: const Icon(Icons.people_alt_outlined),
        ),
        const Divider(
          height: 1,
          indent: 50,
        ),
        MenuSettings.submenu(
          title: "Word Filter",
          onPressed: () {
            Navigator.pushNamed(
              context,
              '/settings/word_filter',
            );
          },
          left: const Icon(Icons.short_text_outlined),
        ),
      ],
    );
  }
}
