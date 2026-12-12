import 'package:provider/provider.dart';
import 'package:file_selector/file_selector.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../models/config_model.dart';
import '../../services/sources/source_manager.dart';
import '../../widgets/settings.dart';
import '../../widgets/config_container.dart';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:streamkit_tts/screens/settings/config_group/theme_config_group.dart';
import 'package:streamkit_tts/screens/settings/config_group/filter_config_group.dart';
import 'package:streamkit_tts/screens/settings/config_group/username_config_group.dart';
import 'package:streamkit_tts/screens/settings/config_group/integrations_config_group.dart';
import 'package:streamkit_tts/screens/settings/config_group/language_detection_config_group.dart';
import 'package:streamkit_tts/screens/settings/config_group/message_cleanup_config_group.dart';
import 'package:streamkit_tts/widgets/inner_screen.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) => const InnerScreen(
        title: "Settings",
        children: [
          ConfigContainer(
              title: 'Platforms',
              children: [ResumeTwitchSetting(), RememberVideoSetting()]),
          LanguageDetectionConfigGroup(),
          MessageCleanUpConfig(),
          UsernameConfig(),
          FilterConfig(),
          IntegrationsConfigGroup(),
          ThemeConfigGroup(),
          _StorageSettings(),
        ],
      );
}

class _StorageSettings extends StatelessWidget {
  const _StorageSettings();
  @override
  Widget build(BuildContext context) {
    final config = context.read<Config>();
    final repo = config.repository;
    const types = [
      XTypeGroup(label: 'StreamKit settings', extensions: ['json'])
    ];
    Future<void> run(Future<void> Function() action) async {
      try {
        await action();
      } catch (_) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
              content: Text(
                  'Could not complete settings operation. Check the file and permissions.')));
        }
      }
    }

    Future<void> replace(AppSettings next) async {
      if (!context.mounted) return;
      final yes = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
                  title: const Text('Replace settings?'),
                  content: const Text(
                      'Both chats will stop and your current preferences will be replaced.'),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('Cancel')),
                    FilledButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('Replace'))
                  ]));
      if (yes == true && context.mounted) {
        context.read<SourceManager>().stopAll();
        config.update(next, immediate: true);
      }
    }

    return ConfigContainer(title: 'Configuration', children: [
      ListTile(
          title: const Text('Open settings folder'),
          leading: const Icon(Icons.folder_open),
          onTap: () => run(() async {
                if (!await launchUrl(repo.directory.uri)) {
                  throw const FileSystemException();
                }
              })),
      ListTile(
          title: const Text('Export settings'),
          leading: const Icon(Icons.file_upload_outlined),
          onTap: () => run(() async {
                final save = await getSaveLocation(
                    suggestedName: 'StreamKit-settings.json',
                    acceptedTypeGroups: types);
                if (save != null) {
                  final file = File(save.path);
                  if (file.parent.absolute.path.toLowerCase() ==
                      repo.directory.absolute.path.toLowerCase()) {
                    throw const FileSystemException();
                  }
                  await file.writeAsString(repo.current.toJson(export: true));
                }
              })),
      ListTile(
          title: const Text('Import settings'),
          leading: const Icon(Icons.file_download_outlined),
          onTap: () => run(() async {
                final file = await openFile(acceptedTypeGroups: types);
                if (file != null) {
                  await replace(AppSettings.fromJson(await file.readAsString(),
                      importing: true));
                }
              })),
      ListTile(
          title: const Text('Reset to defaults'),
          leading: const Icon(Icons.restore),
          onTap: () => replace(const AppSettings()))
    ]);
  }
}
