import '../../widgets/menu_settings.dart';
import 'config_group/update_config_group.dart';
import 'package:provider/provider.dart';
import 'package:file_selector/file_selector.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../models/config_model.dart';
import '../../services/sources/source_manager.dart';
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
          LanguageDetectionConfigGroup(),
          MessageCleanUpConfig(),
          UsernameConfig(),
          FilterConfig(),
          IntegrationsConfigGroup(),
          ThemeConfigGroup(),
          UpdateConfigGroup(),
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
      MenuSettings(
          title: 'Open settings folder',
          left: const Icon(Icons.folder_open),
          onPressed: () => run(() async {
                if (!await launchUrl(repo.directory.uri)) {
                  throw const FileSystemException();
                }
              })),
      const Divider(height: 1, indent: 50),
      MenuSettings(
          title: 'Export settings',
          left: const Icon(Icons.file_upload_outlined),
          onPressed: () => run(() async {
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
      const Divider(height: 1, indent: 50),
      MenuSettings(
          title: 'Import settings',
          left: const Icon(Icons.file_download_outlined),
          onPressed: () => run(() async {
                final file = await openFile(acceptedTypeGroups: types);
                if (file != null) {
                  await replace(AppSettings.fromJson(await file.readAsString(),
                      importing: true));
                }
              })),
      const Divider(height: 1, indent: 50),
      MenuSettings(
          title: 'Reset to defaults',
          left: const Icon(Icons.restore),
          onPressed: () => replace(const AppSettings()))
    ]);
  }
}
