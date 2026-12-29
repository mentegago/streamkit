import 'package:flutter/widgets.dart';

import '../models/enums/app_language.dart';
import 'generated/app_localizations.dart';

export 'generated/app_localizations.dart' show AppLocalizations;

extension InterfaceLanguage on AppLanguage {
  Locale? get locale => this == AppLanguage.system ? null : Locale(name);

  /// Keep each option readable to someone navigating an unfamiliar language.
  String label(AppLocalizations current) => switch (locale) {
    final value? => lookupAppLocalizations(value).languageName,
    null => current.systemLanguage,
  };
}

extension LocalizedContext on BuildContext {
  AppLocalizations get l10n => AppLocalizations.of(this);
}
