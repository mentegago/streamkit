import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../design/controls.dart';
import '../../design/dialogs.dart';
import '../../design/panels.dart';
import '../../design/streamkit_theme.dart';
import '../../l10n/l10n.dart';
import '../../models/enums/app_theme_mode.dart';
import '../../services/settings_files.dart';
import '../../services/sources/source_manager.dart';
import '../../services/version_check_service.dart';
import '../shared/app_language_icon.dart';
import '../shared/settings_binding.dart';
import 'update_settings.dart';

class GeneralSettings extends StatelessWidget {
  const GeneralSettings({super.key});

  @override
  Widget build(BuildContext context) {
    final updates = context.select<VersionCheckService, bool>(
      (service) => service.key.isNotEmpty,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _LanguagePreference(),
        sectionGap,
        SectionHeader(context.l10n.appearance),
        ChoiceBar<AppThemeMode>(
          value: context.watchSetting(Settings.themeMode),
          onChanged: (mode) => context.setSetting(Settings.themeMode, mode),
          options: [
            Choice(
              AppThemeMode.dark,
              context.l10n.darkTheme,
              icon: const Icon(Icons.dark_mode_outlined, size: 18),
            ),
            Choice(
              AppThemeMode.light,
              context.l10n.lightTheme,
              icon: const Icon(Icons.light_mode_outlined, size: 18),
            ),
          ],
        ),
        if (updates) ...[sectionGap, const UpdateSettings()],
        sectionGap,
        const _StorageSettings(),
      ],
    );
  }
}

class _LanguagePreference extends StatelessWidget {
  const _LanguagePreference();

  @override
  Widget build(BuildContext context) {
    final strings = context.l10n;
    return ControlGroup(
      title: strings.appLanguage,
      children: [
        Semantics(
          label: strings.appLanguage,
          child: DropdownButtonHideUnderline(
            child: DropdownButton<AppLanguage>(
              value: context.watchSetting(Settings.appLanguage),
              isExpanded: true,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              style: context.type.bodyMedium,
              dropdownColor: context.colors.surfaceContainer,
              borderRadius: StreamKitTheme.panelRadius,
              items: [
                for (final language in AppLanguage.values)
                  DropdownMenuItem(
                    value: language,
                    child: Row(
                      spacing: 12,
                      children: [
                        AppLanguageIcon(language),
                        Expanded(child: Text(language.label(strings), locale: language.locale)),
                      ],
                    ),
                  ),
              ],
              onChanged: (value) {
                if (value != null) context.read<SettingsController>().chooseAppLanguage(value);
              },
            ),
          ),
        ),
      ],
    );
  }
}

class _StorageSettings extends StatelessWidget {
  const _StorageSettings();

  @override
  Widget build(BuildContext context) {
    final files = context.read<SettingsFiles>();

    Future<void> run(Future<void> Function() action) async {
      try {
        await action();
      } catch (_) {
        if (context.mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text(context.l10n.fileError)));
        }
      }
    }

    Future<void> replace(AppSettings next) async {
      if (!context.mounted) return;
      final yes = await confirmAction(
        context,
        title: context.l10n.replaceSettings,
        description: context.l10n.replaceSettingsBody,
        action: context.l10n.replace,
        destructive: true,
      );
      if (!yes || !context.mounted) return;
      // Older exports predate interface localization. Keep the user's choice.
      final current = context.read<SettingsController>().current;
      if (!next.hasAppLanguage && current.hasAppLanguage) {
        next = Settings.appLanguage.put(next, current.get(Settings.appLanguage));
      }
      context.read<SourceManager>().stopAll(replacement: next);
    }

    return ControlGroup(
      title: context.l10n.configuration,
      children: [
        ControlRow(
          title: context.l10n.openSettingsFolder,
          leading: const Icon(Icons.folder_open),
          trailing: const Icon(Icons.open_in_new, size: 16),
          onTap: () => run(files.openFolder),
        ),
        ControlRow(
          title: context.l10n.exportSettings,
          leading: const Icon(Icons.file_upload_outlined),
          onTap: () => run(() async {
            if (await files.export() && context.mounted) {
              ScaffoldMessenger.of(
                context,
              ).showSnackBar(SnackBar(content: Text(context.l10n.settingsExported)));
            }
          }),
        ),
        ControlRow(
          title: context.l10n.importSettings,
          leading: const Icon(Icons.file_download_outlined),
          onTap: () => run(() async {
            final next = await files.pickSettings();
            if (next != null) await replace(next);
          }),
        ),
        ControlRow(
          title: context.l10n.resetSettings,
          leading: const Icon(Icons.restore),
          destructive: true,
          onTap: () =>
              replace(Settings.appLanguage.put(const AppSettings(), AppLanguage.system)),
        ),
      ],
    );
  }
}
