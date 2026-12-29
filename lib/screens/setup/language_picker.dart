import 'package:flutter/material.dart';

import '../../design/centered_content.dart';
import '../../design/setup_choices.dart';
import '../../design/streamkit_theme.dart';
import '../../l10n/l10n.dart';
import '../../models/enums/app_language.dart';
import '../shared/app_language_icon.dart';

class LanguagePickerScreen extends StatelessWidget {
  const LanguagePickerScreen({super.key, required this.onSelected});

  final ValueChanged<AppLanguage> onSelected;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.transparent,
    body: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 32),
      child: CenteredContent(
        topInset: StreamKitTheme.windowBarHeight,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SetupChoices(
              title: context.l10n.chooseLanguage,
              options: [
                for (final language in AppLanguage.values)
                  if (language != AppLanguage.system)
                    SetupOption(
                      leading: AppLanguageIcon(language, width: 28),
                      title: language.label(context.l10n),
                      locale: language.locale,
                      autofocus: language.locale == Localizations.localeOf(context),
                      onPressed: () => onSelected(language),
                    ),
              ],
            ),
            const SizedBox(height: 10),
            TextButton.icon(
              onPressed: () => onSelected(AppLanguage.system),
              style: TextButton.styleFrom(foregroundColor: context.colors.onSurfaceVariant),
              icon: const AppLanguageIcon(AppLanguage.system, width: 18),
              label: Text(context.l10n.systemLanguage),
            ),
          ],
        ),
      ),
    ),
  );
}
